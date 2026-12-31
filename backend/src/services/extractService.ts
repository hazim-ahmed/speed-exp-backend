import Decimal from 'decimal.js';
import { Op, QueryTypes, Transaction } from 'sequelize';
import { sequelize } from '../config/database';
import { redisCache } from '../config/redis';
import { AppError } from '../errors/AppError';
import { ErrorCodes } from '../errors/errorCodes';
import {
  Attachment,
  AuditEvent,
  Contractor,
  ContractorExtract,
  ContractorProjectAccount,
  ExpenseCategory,
  ExtractStatus,
  Project,
  ProjectCostEntry,
  User,
  Voucher,
  VoucherLine,
} from '../models';
import { formatMoney, toDecimal } from '../utils/decimal';
import { computeContractorAccountStatement } from './contractorService';
import { notifyRoles, notifyUsers } from './notificationService';
import { assertSupervisorProjectAccess } from './supervisorScopeService';
import { ensureUserSupervisorCode } from './userService';

export interface CreateExtractInput {
  contractorAccountId: number;
  amount: string;
  extractDate: string;
  workSummary: string;
  notes?: string | null;
  printDetails?: import('../models/ContractorExtract').ExtractPrintDetails | null;
}

export interface ListExtractsFilters {
  status?: ExtractStatus;
  contractorAccountId?: number;
  projectId?: number;
  supervisorUserId?: number;
  q?: string;
}

export interface ActorContext {
  id: number;
  role: string;
  companyId?: number;
}

async function hydratePendingDraftVoucher(
  extracts: ContractorExtract[],
  transaction?: Transaction,
): Promise<void> {
  const ids = extracts.map((extract) => extract.id);
  if (ids.length === 0) return;
  const lines = await VoucherLine.findAll({
    where: { extract_id: { [Op.in]: ids } },
    attributes: ['extract_id'],
    include: [
      {
        model: Voucher,
        as: 'voucher',
        required: true,
        where: { status: 'draft' },
        attributes: ['id', 'amount', 'payment_method', 'voucher_date', 'created_by'],
      },
    ],
    order: [['id', 'ASC']],
    transaction,
  });
  const byExtract = new Map<number, {
    id: number;
    amount: string;
    paymentMethod: string;
    voucherDate: string;
    createdBy: number;
  }>();
  for (const line of lines) {
    const extractId = line.extract_id;
    const voucher = (line as VoucherLine & { voucher?: Voucher }).voucher;
    if (extractId && voucher && !byExtract.has(extractId)) {
      byExtract.set(extractId, {
        id: voucher.id,
        amount: voucher.amount,
        paymentMethod: voucher.payment_method,
        voucherDate: voucher.voucher_date,
        createdBy: voucher.created_by,
      });
    }
  }
  for (const extract of extracts) {
    const draft = byExtract.get(extract.id);
    const pendingDraftVoucher = draft
      ? {
          id: draft.id,
          amount: draft.amount,
          paymentMethod: draft.paymentMethod,
          voucherDate: draft.voucherDate,
          createdBy: draft.createdBy,
        }
      : null;
    const model = extract as unknown as {
      setDataValue?: (key: string, value: unknown) => void;
      pendingDraftVoucher?: unknown;
    };
    if (model.setDataValue) {
      model.setDataValue('pendingDraftVoucher', pendingDraftVoucher);
    } else {
      model.pendingDraftVoucher = pendingDraftVoucher;
    }
  }
}

async function generateExtractNumber(
  actorUserId: number,
  companyId: number,
  transaction: Transaction,
): Promise<string> {
  const supervisorCode = await ensureUserSupervisorCode(actorUserId, transaction);
  const prefix = `EXT-${supervisorCode}`;

  const rows = (await sequelize.query(
    `
    INSERT INTO voucher_sequences (company_id, prefix, year, last_seq)
    VALUES (:companyId, :prefix, 0, 1001)
    ON CONFLICT (company_id, prefix, year)
    DO UPDATE SET last_seq = GREATEST(voucher_sequences.last_seq + 1, 1001)
    RETURNING last_seq;
    `,
    {
      replacements: { companyId, prefix },
      type: QueryTypes.SELECT,
      transaction,
    },
  )) as Array<{ last_seq: number }>;

  const serial = String(rows[0].last_seq).padStart(4, '0');
  return `M-${supervisorCode}-${serial}`;
}

export async function getExtractById(
  extractId: number,
  transaction?: Transaction,
  actor?: ActorContext,
) {
  const extract = await ContractorExtract.findByPk(extractId, {
    include: [
      {
        model: User,
        as: 'supervisor',
        attributes: ['id', 'full_name', 'supervisor_code'],
      },
      {
        model: ContractorProjectAccount,
        as: 'contractorAccount',
        include: [
          { model: Contractor, as: 'contractor' },
          { model: Project, as: 'project' },
          { model: ExpenseCategory, as: 'expenseCategory', required: false },
        ],
      },
      {
        model: Attachment,
        as: 'attachments',
        required: false,
      },
      {
        model: VoucherLine,
        as: 'voucherLines',
        required: false,
        include: [
          {
            model: Voucher,
            as: 'voucher',
            attributes: ['id', 'voucher_no', 'voucher_date', 'status', 'payment_method', 'amount'],
          },
        ],
      },
    ],
    transaction,
  });

  if (!extract) {
    throw AppError.notFound('المستخلص غير موجود');
  }

  if (actor?.companyId) {
    const hydrated = extract as ContractorExtract & {
      contractorAccount?: { project?: Project | null } | null;
    };
    if (hydrated.contractorAccount?.project?.company_id !== actor.companyId) {
      throw AppError.notFound('المستخلص غير موجود');
    }
  }

  if (actor?.role === 'supervisor' && extract.supervisor_user_id !== actor.id) {
    throw AppError.forbidden('لا يمكنك الوصول إلى مستخلص لمشرف آخر');
  }

  await hydratePendingDraftVoucher([extract], transaction);
  return extract;
}

export async function createExtract(
  actorUserId: number,
  input: CreateExtractInput,
  actorRole?: string,
  companyId?: number,
) {
  const created = await sequelize.transaction(async (transaction) => {
    const account = await ContractorProjectAccount.findByPk(input.contractorAccountId, {
      transaction,
      lock: Transaction.LOCK.UPDATE,
    });
    if (!account) {
      throw AppError.notFound('حساب المقاول في المشروع غير موجود');
    }

    await assertSupervisorProjectAccess(
      actorRole ? { id: actorUserId, role: actorRole } : undefined,
      account.project_id,
      transaction,
    );

    const accountProject = await Project.findByPk(account.project_id, {
      attributes: ['id', 'name', 'cost_center_code', 'company_id'],
      transaction,
    });
    if (!accountProject || (companyId && accountProject.company_id !== companyId)) {
      throw AppError.notFound('حساب المقاول في المشروع غير موجود');
    }

    const statement = await computeContractorAccountStatement(input.contractorAccountId, {
      transaction,
    });
    if (statement.agreementMode !== 'open') {
      const availableToPay = toDecimal(statement.availableToPay);

      const openExtracts = await ContractorExtract.findAll({
        where: {
          contractor_account_id: input.contractorAccountId,
          status: { [Op.in]: ['issued', 'partially_paid'] },
        },
        transaction,
        lock: Transaction.LOCK.UPDATE,
      });

      let unpaidExtractsTotal = new Decimal(0);
      for (const ext of openExtracts) {
        const rem = toDecimal(ext.amount).minus(toDecimal(ext.paid_amount));
        if (rem.greaterThan(0)) {
          unpaidExtractsTotal = unpaidExtractsTotal.plus(rem);
        }
      }

      const availableForNewExtract = Decimal.max(
        new Decimal(0),
        availableToPay.minus(unpaidExtractsTotal),
      );
      const requested = toDecimal(input.amount);

      if (requested.greaterThan(availableForNewExtract)) {
        throw AppError.unprocessable(
          ErrorCodes.EXCEEDS_CONTRACTOR_AVAILABLE_AMOUNT,
          'مبلغ المستخلص يتجاوز الرصيد المتاح للصرف على حساب المقاول بعد احتساب المستخلصات المفتوحة',
          {
            contractorAccountId: input.contractorAccountId,
            requestedAmount: formatMoney(requested),
            availableToPay: statement.availableToPay,
            unpaidExtractsTotal: formatMoney(unpaidExtractsTotal),
            availableForNewExtract: formatMoney(availableForNewExtract),
          },
        );
      }
    }

    const extractNo = await generateExtractNumber(
      actorUserId,
      accountProject.company_id,
      transaction,
    );

    const extract = await ContractorExtract.create(
      {
        extract_no: extractNo,
        contractor_account_id: input.contractorAccountId,
        supervisor_user_id: actorUserId,
        extract_date: input.extractDate,
        amount: input.amount,
        paid_amount: '0.00',
        work_summary: input.workSummary,
        notes: input.notes ?? null,
        print_details: input.printDetails ?? null,
        status: 'issued',
      },
      { transaction },
    );

    await ProjectCostEntry.create(
      {
        project_id: account.project_id,
        contractor_account_id: account.id,
        expense_category_id: account.expense_category_id ?? null,
        extract_id: extract.id,
        cost_type: 'contractor_work',
        amount: input.amount,
        effective_date: input.extractDate,
        reference_no: extractNo,
        description: `مستخلص رقم ${extractNo}: ${input.workSummary}`,
        status: 'active',
        related_entry_id: null,
        created_by: actorUserId,
      },
      { transaction },
    );

    await AuditEvent.create(
      {
        entity_type: 'contractor_extract',
        entity_id: extract.id,
        action: 'created',
        company_id: accountProject.company_id,
        actor_user_id: actorUserId,
        metadata: {
          extractNo,
          contractorAccountId: input.contractorAccountId,
          amount: input.amount,
        },
      },
      { transaction },
    );

    const [contractor, supervisor] = await Promise.all([
      Contractor.findByPk(account.contractor_id, {
        attributes: ['id', 'name'],
        transaction,
      }),
      User.findByPk(actorUserId, {
        attributes: ['id', 'full_name'],
        transaction,
      }),
    ]);

    const contractorName = contractor?.name ?? 'مقاول';
    const projectPart = ` • مشروع ${accountProject.name}`;
    const supervisorPart = supervisor?.full_name
      ? `المشرف ${supervisor.full_name}`
      : 'المشرف';

    await notifyRoles(
      ['admin', 'treasury'],
      {
        type: 'extract_issued',
        title: `مستخلص جديد للمقاول ${contractorName}`,
        body: `أصدر ${supervisorPart} مستخلص رقم ${extractNo} للمقاول ${contractorName}${projectPart} بمبلغ ${formatMoney(input.amount)} ريال`,
        entityType: 'extract',
        entityId: extract.id,
        companyId: accountProject.company_id,
      },
      { excludeUserId: actorUserId, transaction },
    );

    return getExtractById(extract.id, transaction);
  });
  await redisCache.invalidateAllAccounting();
  return created;
}

async function getExtractProjectCompanyId(
  extract: ContractorExtract,
  transaction: Transaction,
): Promise<number | null> {
  const account = await ContractorProjectAccount.findByPk(extract.contractor_account_id, {
    transaction,
  });
  const project = account
    ? await Project.findByPk(account.project_id, { transaction })
    : null;
  return project?.company_id ?? null;
}

async function assertNoActiveDraftVoucher(
  extractId: number,
  transaction: Transaction,
): Promise<void> {
  const line = await VoucherLine.findOne({
    where: { extract_id: extractId },
    include: [
      {
        model: Voucher,
        as: 'voucher',
        required: true,
        where: { status: 'draft' },
        attributes: ['id'],
      },
    ],
    transaction,
  });
  const voucherId = (line as (VoucherLine & { voucher?: Voucher }) | null)?.voucher?.id;
  if (voucherId) {
    throw AppError.conflict(
      ErrorCodes.CONFLICT,
      `يوجد مسودة سند صرف قائمة لهذا المستخلص (#${voucherId}). يرجى إلغاء المسودة أولاً.`,
      { extractId, existingDraftVoucherId: voucherId },
    );
  }
}

async function cancelExtractCostEntries(
  extractId: number,
  transaction: Transaction,
): Promise<void> {
  const entries = await ProjectCostEntry.findAll({
    where: { extract_id: extractId },
    attributes: ['id'],
    transaction,
  });
  if (entries.length === 0) return;
  const ids = entries.map((entry) => entry.id);
  // Manual corrections of an extract cost must be cancelled with it, or they leave a negative cost.
  await ProjectCostEntry.update(
    { status: 'cancelled' },
    {
      where: { [Op.or]: [{ id: { [Op.in]: ids } }, { related_entry_id: { [Op.in]: ids } }] },
      transaction,
    },
  );
}

export async function listExtracts(filters: ListExtractsFilters, actor: ActorContext) {
  const where: Record<string, unknown> = {};

  if (actor.role === 'supervisor') {
    where.supervisor_user_id = actor.id;
  } else if (filters.supervisorUserId) {
    where.supervisor_user_id = filters.supervisorUserId;
  }

  if (filters.status) {
    where.status = filters.status;
  }
  if (filters.contractorAccountId) {
    where.contractor_account_id = filters.contractorAccountId;
  }
  if (filters.q) {
    where[Op.or as unknown as string] = [
      { extract_no: { [Op.iLike]: `%${filters.q}%` } },
      { work_summary: { [Op.iLike]: `%${filters.q}%` } },
    ];
  }

  const extracts = await ContractorExtract.findAll({
    where,
    include: [
      {
        model: User,
        as: 'supervisor',
        attributes: ['id', 'full_name', 'supervisor_code'],
      },
      {
        model: ContractorProjectAccount,
        as: 'contractorAccount',
        required: Boolean(filters.projectId || actor.companyId),
        where: filters.projectId ? { project_id: filters.projectId } : undefined,
        include: [
          { model: Contractor, as: 'contractor' },
          {
            model: Project,
            as: 'project',
            required: Boolean(actor.companyId),
            where: actor.companyId ? { company_id: actor.companyId } : undefined,
          },
          { model: ExpenseCategory, as: 'expenseCategory', required: false },
        ],
      },
      {
        model: Attachment,
        as: 'attachments',
        required: false,
      },
    ],
    order: [
      ['extract_date', 'DESC'],
      ['id', 'DESC'],
    ],
  });
  await hydratePendingDraftVoucher(extracts);
  return extracts;
}

export async function cancelExtract(
  extractId: number,
  actor: ActorContext,
  reason?: string,
) {
  const cancelled = await sequelize.transaction(async (transaction) => {
    const extract = await ContractorExtract.findByPk(extractId, {
      transaction,
      lock: Transaction.LOCK.UPDATE,
    });
    if (!extract) {
      throw AppError.notFound('المستخلص غير موجود');
    }
    await assertNoActiveDraftVoucher(extract.id, transaction);

    if (actor.role === 'supervisor' && extract.supervisor_user_id !== actor.id) {
      throw AppError.forbidden('يمكن للمشرف إلغاء مستخلصاته فقط');
    }

    if (extract.status === 'cancelled') {
      throw AppError.conflict(ErrorCodes.CONFLICT, 'المستخلص ملغى بالفعل');
    }
    if (extract.status === 'rejected') {
      throw AppError.conflict(ErrorCodes.CONFLICT, 'لا يمكن إلغاء مستخلص مرفوض');
    }

    if (toDecimal(extract.paid_amount).greaterThan(0)) {
      throw AppError.conflict(
        ErrorCodes.CONFLICT,
        'لا يمكن إلغاء مستخلص تم صرف جزء منه أو كله',
      );
    }

    const companyId = await getExtractProjectCompanyId(extract, transaction);
    if (actor.companyId && companyId !== actor.companyId) {
      throw AppError.notFound('المستخلص غير موجود');
    }

    extract.status = 'cancelled';
    await extract.save({ transaction });
    await cancelExtractCostEntries(extract.id, transaction);

    await AuditEvent.create(
      {
        entity_type: 'contractor_extract',
        entity_id: extract.id,
        action: 'cancelled',
        company_id: companyId,
        actor_user_id: actor.id,
        reason: reason ?? null,
        metadata: { extractNo: extract.extract_no },
      },
      { transaction },
    );

    return getExtractById(extract.id, transaction);
  });
  await redisCache.invalidateAllAccounting();
  return cancelled;
}

export async function rejectExtract(
  extractId: number,
  actor: ActorContext,
  reason: string,
) {
  const rejected = await sequelize.transaction(async (transaction) => {
    const extract = await ContractorExtract.findByPk(extractId, {
      transaction,
      lock: Transaction.LOCK.UPDATE,
    });
    if (!extract) {
      throw AppError.notFound('المستخلص غير موجود');
    }
    await assertNoActiveDraftVoucher(extract.id, transaction);

    if (extract.status !== 'issued' || toDecimal(extract.paid_amount).greaterThan(0)) {
      throw AppError.conflict(
        ErrorCodes.CONFLICT,
        'لا يمكن رفض المستخلص إلا إذا كان بحالة صادر ولم يتم صرف أي دفعة منه',
      );
    }

    const account = await ContractorProjectAccount.findByPk(extract.contractor_account_id, {
      include: [
        { model: Contractor, as: 'contractor', attributes: ['id', 'name'] },
        { model: Project, as: 'project', attributes: ['id', 'company_id'] },
      ],
      transaction,
    });
    const hydratedAccount = account as
      | (ContractorProjectAccount & { contractor?: Contractor | null; project?: Project | null })
      | null;
    const companyId = hydratedAccount?.project?.company_id ?? null;
    if (actor.companyId && companyId !== actor.companyId) {
      throw AppError.notFound('المستخلص غير موجود');
    }

    const trimmedReason = reason.trim();
    extract.status = 'rejected';
    extract.reject_reason = trimmedReason;
    extract.rejected_by = actor.id;
    extract.rejected_at = new Date();
    await extract.save({ transaction });
    await cancelExtractCostEntries(extract.id, transaction);

    await AuditEvent.create(
      {
        entity_type: 'contractor_extract',
        entity_id: extract.id,
        action: 'rejected',
        company_id: companyId,
        actor_user_id: actor.id,
        reason: trimmedReason,
        metadata: { extractNo: extract.extract_no },
      },
      { transaction },
    );

    const contractorName = hydratedAccount?.contractor?.name;
    const contractorPart = contractorName ? ` للمقاول ${contractorName}` : '';

    await notifyUsers(
      [extract.supervisor_user_id],
      {
        type: 'extract_rejected',
        title: `تم رفض مستخلص${contractorPart}`,
        body: `تم رفض المستخلص رقم ${extract.extract_no}${contractorPart}: ${trimmedReason}`,
        entityType: 'extract',
        entityId: extract.id,
        companyId,
      },
      transaction,
    );

    return getExtractById(extract.id, transaction);
  });
  await redisCache.invalidateAllAccounting();
  return rejected;
}

export async function safeDeleteExtract(
  extractId: number,
  actor: ActorContext,
  reason?: string | null,
) {
  const result = await sequelize.transaction(async (transaction) => {
    const extract = await ContractorExtract.findByPk(extractId, {
      transaction,
      lock: Transaction.LOCK.UPDATE,
    });
    if (!extract) {
      throw AppError.notFound('المستخلص غير موجود');
    }

    const companyId = await getExtractProjectCompanyId(extract, transaction);
    if (actor.companyId && companyId !== actor.companyId) {
      throw AppError.notFound('المستخلص غير موجود');
    }

    if (toDecimal(extract.paid_amount).greaterThan(0)) {
      throw AppError.conflict(
        ErrorCodes.CONFLICT,
        'لا يمكن حذف مستخلص تم صرف جزء منه أو كله',
      );
    }

    const linkedLinesCount = await VoucherLine.count({
      where: { extract_id: extract.id },
      transaction,
    });
    if (linkedLinesCount > 0) {
      throw AppError.conflict(
        ErrorCodes.CONFLICT,
        'لا يمكن حذف مستخلص مرتبط بسندات صرف',
      );
    }

    await ProjectCostEntry.destroy({ where: { extract_id: extract.id }, transaction });
    await Attachment.destroy({ where: { extract_id: extract.id }, transaction });
    await extract.destroy({ transaction });

    await AuditEvent.create(
      {
        entity_type: 'contractor_extract',
        entity_id: extractId,
        action: 'deleted',
        company_id: companyId,
        actor_user_id: actor.id,
        reason: reason?.trim() || null,
        metadata: {
          extractNo: extract.extract_no,
          previousStatus: extract.status,
        },
      },
      { transaction },
    );

    return {
      id: extractId,
      extractNo: extract.extract_no,
      deleted: true,
    };
  });

  await redisCache.invalidateAllAccounting();
  return result;
}
