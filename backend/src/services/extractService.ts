import Decimal from 'decimal.js';
import { Op, QueryTypes, Transaction } from 'sequelize';
import { sequelize } from '../config/database';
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

async function generateExtractNumber(
  actorUserId: number,
  transaction: Transaction,
): Promise<string> {
  const supervisorCode = await ensureUserSupervisorCode(actorUserId, transaction);
  const prefix = `EXT-${supervisorCode}`;

  const rows = (await sequelize.query(
    `
    INSERT INTO voucher_sequences (prefix, year, last_seq)
    VALUES (:prefix, 0, 1001)
    ON CONFLICT (prefix, year)
    DO UPDATE SET last_seq = GREATEST(voucher_sequences.last_seq + 1, 1001)
    RETURNING last_seq;
    `,
    {
      replacements: { prefix },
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

  if (actor?.role === 'supervisor' && extract.supervisor_user_id !== actor.id) {
    throw AppError.forbidden('لا يمكنك الوصول إلى مستخلص لمشرف آخر');
  }

  return extract;
}

export async function createExtract(
  actorUserId: number,
  input: CreateExtractInput,
  actorRole?: string,
) {
  return sequelize.transaction(async (transaction) => {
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

    const extractNo = await generateExtractNumber(actorUserId, transaction);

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
        status: 'issued',
      },
      { transaction },
    );

    await AuditEvent.create(
      {
        entity_type: 'contractor_extract',
        entity_id: extract.id,
        action: 'created',
        actor_user_id: actorUserId,
        metadata: {
          extractNo,
          contractorAccountId: input.contractorAccountId,
          amount: input.amount,
        },
      },
      { transaction },
    );

    const [contractor, project, supervisor] = await Promise.all([
      Contractor.findByPk(account.contractor_id, {
        attributes: ['id', 'name'],
        transaction,
      }),
      Project.findByPk(account.project_id, {
        attributes: ['id', 'name', 'cost_center_code'],
        transaction,
      }),
      User.findByPk(actorUserId, {
        attributes: ['id', 'full_name'],
        transaction,
      }),
    ]);

    const contractorName = contractor?.name ?? 'مقاول';
    const projectPart = project ? ` • مشروع ${project.name}` : '';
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
      },
      { excludeUserId: actorUserId, transaction },
    );

    return getExtractById(extract.id, transaction);
  });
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

  return ContractorExtract.findAll({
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
}

export async function cancelExtract(
  extractId: number,
  actor: ActorContext,
  reason?: string,
) {
  return sequelize.transaction(async (transaction) => {
    const extract = await ContractorExtract.findByPk(extractId, {
      transaction,
      lock: Transaction.LOCK.UPDATE,
    });
    if (!extract) {
      throw AppError.notFound('المستخلص غير موجود');
    }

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

    extract.status = 'cancelled';
    await extract.save({ transaction });

    await AuditEvent.create(
      {
        entity_type: 'contractor_extract',
        entity_id: extract.id,
        action: 'cancelled',
        actor_user_id: actor.id,
        reason: reason ?? null,
        metadata: { extractNo: extract.extract_no },
      },
      { transaction },
    );

    return getExtractById(extract.id, transaction);
  });
}

export async function rejectExtract(
  extractId: number,
  actor: ActorContext,
  reason: string,
) {
  return sequelize.transaction(async (transaction) => {
    const extract = await ContractorExtract.findByPk(extractId, {
      transaction,
      lock: Transaction.LOCK.UPDATE,
    });
    if (!extract) {
      throw AppError.notFound('المستخلص غير موجود');
    }

    if (extract.status !== 'issued' || toDecimal(extract.paid_amount).greaterThan(0)) {
      throw AppError.conflict(
        ErrorCodes.CONFLICT,
        'لا يمكن رفض المستخلص إلا إذا كان بحالة صادر ولم يتم صرف أي دفعة منه',
      );
    }

    const trimmedReason = reason.trim();
    extract.status = 'rejected';
    extract.reject_reason = trimmedReason;
    extract.rejected_by = actor.id;
    extract.rejected_at = new Date();
    await extract.save({ transaction });

    await AuditEvent.create(
      {
        entity_type: 'contractor_extract',
        entity_id: extract.id,
        action: 'rejected',
        actor_user_id: actor.id,
        reason: trimmedReason,
        metadata: { extractNo: extract.extract_no },
      },
      { transaction },
    );

    const account = await ContractorProjectAccount.findByPk(extract.contractor_account_id, {
      include: [{ model: Contractor, as: 'contractor', attributes: ['id', 'name'] }],
      transaction,
    });
    const contractorName = (account as (ContractorProjectAccount & { contractor?: Contractor | null }) | null)
      ?.contractor?.name;
    const contractorPart = contractorName ? ` للمقاول ${contractorName}` : '';

    await notifyUsers(
      [extract.supervisor_user_id],
      {
        type: 'extract_rejected',
        title: `تم رفض مستخلص${contractorPart}`,
        body: `تم رفض المستخلص رقم ${extract.extract_no}${contractorPart}: ${trimmedReason}`,
        entityType: 'extract',
        entityId: extract.id,
      },
      transaction,
    );

    return getExtractById(extract.id, transaction);
  });
}
