import Decimal from 'decimal.js';
import { Op, QueryTypes, Transaction } from 'sequelize';
import { sequelize } from '../config/database';
import { redisCache } from '../config/redis';
import { AppError } from '../errors/AppError';
import { ErrorCodes } from '../errors/errorCodes';
import {
  Attachment,
  AuditEvent,
  BankAccount,
  BankTransaction,
  CashMovement,
  Cheque,
  ChequeEvent,
  Contractor,
  ContractorExtract,
  ContractorProjectAccount,
  DisbursementOrder,
  DisbursementOrderPayment,
  ExpenseCategory,
  Project,
  ProjectCostEntry,
  ProjectRevenue,
  User,
  Voucher,
  VoucherDirection,
  VoucherLine,
  VoucherPurpose,
  PaymentMethod,
  VoucherStatus,
} from '../models';
import { formatMoney, sumMoney, toDecimal } from '../utils/decimal';
import { runIdempotentTransaction } from '../utils/idempotency';
import { computeContractorAccountStatement } from './contractorService';
import { assertCustodyOutflowAllowed, lockUserCustodyAndGetBalance } from './custodyService';
import { notifyRoles, notifyUsers } from './notificationService';
import {
  DEFAULT_EXPENSE_CATEGORY_NAMES,
  DEFAULT_FALLBACK_EXPENSE_CATEGORY_NAME,
} from './projectService';
import { assertSupervisorProjectAccess } from './supervisorScopeService';
import { ensureUserSupervisorCode } from './userService';

export interface VoucherLineInput {
  amount: string;
  projectId?: number | null;
  contractorAccountId?: number | null;
  expenseCategoryId?: number | null;
  revenueEntryId?: number | null;
  costEntryId?: number | null;
  extractId?: number | null;
  relatedLineId?: number | null;
  description?: string | null;
}

export interface CreateVoucherInput {
  companyId?: number;
  direction: VoucherDirection;
  purpose: VoucherPurpose;
  paymentMethod: PaymentMethod;
  amount: string;
  voucherDate: string;
  partyName: string;
  description?: string | null;
  relatedVoucherId?: number | null;
  bankAccountId?: number | null;
  bankReference?: string | null;
  bankExecutionDate?: string | null;
  cheque?: {
    bankAccountId?: number;
    chequeNo: string;
    issuedOn: string;
    dueOn: string;
  } | null;
  extractOverrideReason?: string | null;
  lines: VoucherLineInput[];
}

export interface ConfirmVoucherInput {
  bankAccountId?: number;
  bankReference?: string;
  bankExecutionDate?: string;
  cheque?: {
    bankAccountId?: number;
    chequeNo: string;
    issuedOn: string;
    dueOn: string;
  };
}

async function generateVoucherNumber(
  _direction: VoucherDirection,
  _voucherDate: string,
  actorUserId: number,
  companyId: number,
  transaction: Transaction,
): Promise<string> {
  const supervisorCode = await ensureUserSupervisorCode(actorUserId, transaction);
  const prefix = `SUP-${supervisorCode}`;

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

  const seq = rows[0].last_seq;
  const serial = String(seq).padStart(4, '0');
  return `${supervisorCode}-${serial}`;
}

function assertVoucherPurposeCompatibility(
  purpose: VoucherPurpose,
  direction: VoucherDirection,
  paymentMethod: PaymentMethod,
): void {
  if ((purpose === 'contractor_payment' || purpose === 'direct_expense') && direction !== 'disbursement') {
    throw AppError.badRequest(
      ErrorCodes.VALIDATION_ERROR,
      'سندات دفعات المقاولين والمصروفات المباشرة يجب أن تكون سندات صرف (disbursement)',
    );
  }
  if (purpose === 'client_receipt' && direction !== 'receipt') {
    throw AppError.badRequest(
      ErrorCodes.VALIDATION_ERROR,
      'سند قبض العميل يجب أن يكون سند قبض (receipt)',
    );
  }
  if (
    purpose === 'custody_funding' &&
    (direction !== 'receipt' || (paymentMethod !== 'cash' && paymentMethod !== 'bank_transfer'))
  ) {
    throw AppError.badRequest(
      ErrorCodes.VALIDATION_ERROR,
      'تمويل العهدة يجب أن يكون سند قبض نقدًا أو عبر التحويل البنكي (receipt + cash/bank_transfer)',
    );
  }
  if (purpose === 'custody_return' && (direction !== 'disbursement' || paymentMethod !== 'bank_transfer')) {
    throw AppError.badRequest(
      ErrorCodes.VALIDATION_ERROR,
      'إرجاع العهدة يجب أن يكون سند صرف عبر التحويل البنكي (disbursement + bank_transfer)',
    );
  }
}

async function assertCorrectionLinesWithinReversibleLimit(
  requestedByOrigLine: Map<number, Decimal>,
  origLineMap: Map<number, VoucherLine>,
  transaction: Transaction,
  excludeLineIds?: number[],
): Promise<void> {
  for (const [origLineId, totalRequestedForOrigLine] of requestedByOrigLine.entries()) {
    const origLine = origLineMap.get(origLineId)!;
    const whereClause: Record<string, unknown> = { related_line_id: origLineId };
    if (excludeLineIds && excludeLineIds.length > 0) {
      whereClause.id = { [Op.notIn]: excludeLineIds };
    }

    const existingCorrections = await VoucherLine.findAll({
      where: whereClause,
      include: [
        {
          model: Voucher,
          as: 'voucher',
          where: { status: 'confirmed' },
          required: true,
        },
      ],
      transaction,
    });

    const alreadyConfirmedCorrected = sumMoney(existingCorrections.map((l) => l.amount));
    if (alreadyConfirmedCorrected.plus(totalRequestedForOrigLine).greaterThan(toDecimal(origLine.amount))) {
      throw AppError.unprocessable(
        ErrorCodes.EXCEEDS_REVERSIBLE_AMOUNT,
        'مبلغ التصحيح أو الاسترجاع يتجاوز المبلغ المتبقي القابل للعكس في السطر الأصلي',
        {
          relatedLineId: origLineId,
          originalLineAmount: origLine.amount,
          alreadyCorrected: formatMoney(alreadyConfirmedCorrected),
          requestedAmount: formatMoney(totalRequestedForOrigLine),
        },
      );
    }
  }
}

async function resolveFallbackExpenseCategoryId(transaction: Transaction): Promise<number> {
  const existingFallback = await ExpenseCategory.findOne({
    where: { name: DEFAULT_FALLBACK_EXPENSE_CATEGORY_NAME, is_active: true },
    transaction,
  });
  if (existingFallback) {
    return existingFallback.id;
  }

  const anyActive = await ExpenseCategory.findOne({
    where: { is_active: true },
    order: [['id', 'ASC']],
    transaction,
  });
  if (anyActive) {
    return anyActive.id;
  }

  await ExpenseCategory.bulkCreate(
    DEFAULT_EXPENSE_CATEGORY_NAMES.map((name) => ({
      name,
      is_active: true,
    })),
    { ignoreDuplicates: true, transaction },
  );

  const [fallback, created] = await ExpenseCategory.findOrCreate({
    where: { name: DEFAULT_FALLBACK_EXPENSE_CATEGORY_NAME },
    defaults: { name: DEFAULT_FALLBACK_EXPENSE_CATEGORY_NAME, is_active: true },
    transaction,
  });
  if (!created && !fallback.is_active) {
    fallback.is_active = true;
    await fallback.save({ transaction });
  }
  await redisCache.invalidatePrefix('expense_categories:');
  return fallback.id;
}

async function validateAndNormalizeLines(
  input: {
    companyId?: number;
    direction: VoucherDirection;
    purpose: VoucherPurpose;
    paymentMethod: PaymentMethod;
    amount: string;
    relatedVoucherId?: number | null;
    lines: VoucherLineInput[];
  },
  transaction: Transaction,
): Promise<VoucherLineInput[]> {
  assertVoucherPurposeCompatibility(input.purpose, input.direction, input.paymentMethod);

  if (!input.lines.length) {
    throw AppError.badRequest(ErrorCodes.VALIDATION_ERROR, 'يجب إضافة سطر واحد على الأقل للسند');
  }

  const linesTotal = sumMoney(input.lines.map((l) => l.amount));
  const headerTotal = toDecimal(input.amount);
  if (!linesTotal.equals(headerTotal)) {
    throw AppError.badRequest(
      ErrorCodes.VOUCHER_LINES_MISMATCH,
      'مجموع مبالغ سطور السند لا يطابق إجمالي مبلغ السند',
      {
        headerAmount: formatMoney(headerTotal),
        linesTotal: formatMoney(linesTotal),
      },
    );
  }

  const normalized: VoucherLineInput[] = [];

  for (const line of input.lines) {
    let projectId = line.projectId ?? null;
    const contractorAccountId = line.contractorAccountId ?? null;
    let expenseCategoryId = line.expenseCategoryId ?? null;
    const revenueEntryId = line.revenueEntryId ?? null;
    const costEntryId = line.costEntryId ?? null;
    const extractId = line.extractId ?? null;
    const relatedLineId = line.relatedLineId ?? null;

    if (input.purpose === 'custody_funding' || input.purpose === 'custody_return') {
      if (projectId || contractorAccountId || revenueEntryId || costEntryId || extractId) {
        throw AppError.badRequest(
          ErrorCodes.INVALID_LINE_ASSOCIATION,
          'التحويل الداخلي بين البنك والعهدة لا يرتبط بمشروع أو إيراد أو تكلفة أو مستخلص',
        );
      }
      normalized.push({
        amount: line.amount,
        projectId: null,
        contractorAccountId: null,
        expenseCategoryId: null,
        revenueEntryId: null,
        costEntryId: null,
        extractId: null,
        relatedLineId: null,
        description: line.description ?? null,
      });
      continue;
    }

    if (extractId && input.purpose !== 'contractor_payment' && input.purpose !== 'correction') {
      throw AppError.badRequest(
        ErrorCodes.INVALID_LINE_ASSOCIATION,
        'لا يمكن ربط المستخلص إلا بسند دفعة مقاول',
      );
    }

    if (input.purpose === 'contractor_payment') {
      if (!contractorAccountId) {
        throw AppError.badRequest(
          ErrorCodes.INVALID_LINE_ASSOCIATION,
          'يجب تحديد حساب المقاول في المشروع لسطر دفعة المقاول',
        );
      }
      const account = await ContractorProjectAccount.findByPk(contractorAccountId, { transaction });
      if (!account) {
        throw AppError.notFound('حساب المقاول في المشروع غير موجود');
      }
      if (projectId && projectId !== account.project_id) {
        throw AppError.badRequest(
          ErrorCodes.INVALID_LINE_ASSOCIATION,
          'المشروع المحدد في السطر لا يطابق مشروع حساب المقاول',
        );
      }
      projectId = account.project_id;
      if (expenseCategoryId) {
        const cat = await ExpenseCategory.findByPk(expenseCategoryId, { transaction });
        if (!cat) {
          throw AppError.notFound('بند المصروف غير موجود');
        }
      } else {
        expenseCategoryId = account.expense_category_id ?? null;
      }
      if (extractId) {
        const extract = await ContractorExtract.findByPk(extractId, { transaction });
        if (!extract) {
          throw AppError.notFound('المستخلص المحدد غير موجود');
        }
        if (extract.contractor_account_id !== contractorAccountId) {
          throw AppError.badRequest(
            ErrorCodes.INVALID_LINE_ASSOCIATION,
            'المستخلص المحدد لا ينتمي لحساب المقاول في السطر',
          );
        }
        if (extract.status !== 'issued' && extract.status !== 'partially_paid') {
          throw AppError.conflict(
            ErrorCodes.CONFLICT,
            'لا يمكن الصرف على مستخلص مكتمل الصرف أو ملغى',
          );
        }
        const remaining = toDecimal(extract.amount).minus(toDecimal(extract.paid_amount));
        if (toDecimal(line.amount).greaterThan(remaining)) {
          throw AppError.unprocessable(
            ErrorCodes.EXCEEDS_CONTRACTOR_AVAILABLE_AMOUNT,
            'مبلغ السطر يتجاوز الرصيد المتبقي للصرف في المستخلص المحدد',
            {
              extractId,
              requestedAmount: line.amount,
              extractRemaining: formatMoney(remaining),
            },
          );
        }
      }
    } else if (input.purpose === 'direct_expense') {
      if (!projectId) {
        throw AppError.badRequest(
          ErrorCodes.INVALID_LINE_ASSOCIATION,
          'يجب تحديد المشروع (مركز التكلفة) لسطر المصروف المباشر',
        );
      }
      if (!expenseCategoryId && !costEntryId) {
        expenseCategoryId = await resolveFallbackExpenseCategoryId(transaction);
      } else if (expenseCategoryId) {
        const cat = await ExpenseCategory.findByPk(expenseCategoryId, { transaction });
        if (!cat) {
          throw AppError.notFound('بند المصروف غير موجود');
        }
      }
      if (costEntryId) {
        const cost = await ProjectCostEntry.findByPk(costEntryId, { transaction });
        if (!cost || cost.status !== 'active' || cost.cost_type !== 'direct_expense') {
          throw AppError.badRequest(
            ErrorCodes.INVALID_LINE_ASSOCIATION,
            'التكلفة المثبتة المرتبطة غير صالحة أو غير نشطة',
          );
        }
        if (cost.project_id !== projectId) {
          throw AppError.badRequest(
            ErrorCodes.INVALID_LINE_ASSOCIATION,
            'التكلفة المثبتة لا تنتمي لنفس المشروع في السطر',
          );
        }
        if (!expenseCategoryId && cost.expense_category_id) {
          expenseCategoryId = cost.expense_category_id;
        }
      }
    } else if (input.purpose === 'client_receipt') {
      if (!projectId) {
        throw AppError.badRequest(
          ErrorCodes.INVALID_LINE_ASSOCIATION,
          'يجب تحديد المشروع لسطر قبض العميل',
        );
      }
      if (revenueEntryId) {
        const rev = await ProjectRevenue.findByPk(revenueEntryId, { transaction });
        if (!rev || rev.status !== 'active') {
          throw AppError.badRequest(
            ErrorCodes.INVALID_LINE_ASSOCIATION,
            'إيراد العميل المرتبط غير صالح أو ملغى',
          );
        }
        if (rev.project_id !== projectId) {
          throw AppError.badRequest(
            ErrorCodes.INVALID_LINE_ASSOCIATION,
            'إيراد العميل لا ينتمي لنفس المشروع في السطر',
          );
        }
      }
    } else if (input.purpose === 'correction') {
      if (!input.relatedVoucherId || !relatedLineId) {
        throw AppError.badRequest(
          ErrorCodes.INVALID_LINE_ASSOCIATION,
          'سند التصحيح يجب أن يرتبط بالسند الأصلي وبسطر الدفعة الأصلية',
        );
      }
    }

    if (projectId) {
      const project = await Project.findByPk(projectId, { transaction });
      if (!project || (input.companyId && project.company_id !== input.companyId)) {
        throw AppError.notFound('المشروع المحدد في السطر غير موجود');
      }
    }

    if (contractorAccountId && input.purpose !== 'contractor_payment' && input.companyId) {
      const account = await ContractorProjectAccount.findByPk(contractorAccountId, { transaction });
      const accountProject = account
        ? await Project.findByPk(account.project_id, { transaction })
        : null;
      if (!accountProject || accountProject.company_id !== input.companyId) {
        throw AppError.notFound('حساب المقاول في المشروع غير موجود');
      }
    }

    if (input.purpose === 'other' && expenseCategoryId) {
      const cat = await ExpenseCategory.findByPk(expenseCategoryId, { transaction });
      if (!cat) {
        throw AppError.notFound('بند المصروف غير موجود');
      }
    }

    normalized.push({
      amount: line.amount,
      projectId,
      contractorAccountId,
      expenseCategoryId,
      revenueEntryId,
      costEntryId,
      extractId,
      relatedLineId,
      description: line.description ?? null,
    });
  }

  return normalized;
}

export interface VoucherActorContext {
  id: number;
  role: string;
  companyId?: number;
}

export async function getVoucherById(
  voucherId: number,
  transaction?: Transaction,
  actor?: VoucherActorContext,
) {
  const voucher = await Voucher.findByPk(voucherId, {
    include: [
      {
        model: VoucherLine,
        as: 'lines',
        include: [
          { model: Project, as: 'project' },
          { model: ContractorProjectAccount, as: 'contractorAccount' },
          { model: ExpenseCategory, as: 'expenseCategory' },
          { model: ContractorExtract, as: 'extract', required: false },
        ],
      },
      { model: BankAccount, as: 'bankAccount' },
      { model: CashMovement, as: 'cashMovement' },
      { model: BankTransaction, as: 'bankTransactions' },
      {
        model: Cheque,
        as: 'cheque',
        include: [{ model: ChequeEvent, as: 'events' }],
      },
      { model: Attachment, as: 'attachments' },
      { model: User, as: 'creator', attributes: ['id', 'full_name', 'login_name'] },
      { model: User, as: 'confirmer', attributes: ['id', 'full_name', 'login_name'] },
    ],
    transaction,
  });
  if (voucher && actor?.companyId && voucher.company_id !== actor.companyId) {
    throw AppError.notFound('السند غير موجود في الشركة الحالية');
  }

  if (!voucher) {
    throw AppError.notFound('السند غير موجود');
  }
  if (actor?.role === 'supervisor' && voucher.created_by !== actor.id) {
    throw AppError.forbidden('لا يمكنك الوصول إلى سندات مستخدم آخر');
  }
  return voucher;
}

async function assertSupervisorVoucherRules(
  actorUserId: number,
  direction: VoucherDirection,
  purpose: VoucherPurpose,
  paymentMethod: PaymentMethod,
  transaction: Transaction,
): Promise<void> {
  const actor = await User.findByPk(actorUserId, { transaction });
  if (actor?.role !== 'supervisor') return;

  if (direction === 'receipt') {
    throw AppError.forbidden(
      'المشرف لا يصدر سندات قبض؛ يتم تغذية عهدته من الصندوق مباشرة',
    );
  }
  if (paymentMethod !== 'cash') {
    throw AppError.forbidden('المشرف يصدر سندات صرف نقدية من عهدته فقط');
  }
  if (purpose !== 'direct_expense' && purpose !== 'other') {
    throw AppError.forbidden(
      'المشرف يسجل مصروفات المشاريع أو النثريات من عهدته فقط',
    );
  }
}

async function assertSupervisorLineProjects(
  actorUserId: number,
  lines: Array<{ projectId?: number | null }>,
  transaction: Transaction,
): Promise<void> {
  const user = await User.findByPk(actorUserId, {
    attributes: ['id', 'role'],
    transaction,
  });
  if (!user || user.role !== 'supervisor') return;

  const projectIds = new Set<number>();
  for (const line of lines) {
    if (line.projectId != null) {
      projectIds.add(line.projectId);
    }
  }
  for (const projectId of projectIds) {
    await assertSupervisorProjectAccess(
      { id: user.id, role: user.role },
      projectId,
      transaction,
    );
  }
}

export async function resolveContractorExtractOverrideReason(
  actorUserId: number,
  purpose: VoucherPurpose,
  lines: Array<{ extractId?: number | null }>,
  extractOverrideReason: string | null | undefined,
  transaction?: Transaction,
): Promise<string | null> {
  if (purpose !== 'contractor_payment') {
    return null;
  }
  const hasUnlinkedContractorLine = lines.some((l) => !l.extractId);
  if (!hasUnlinkedContractorLine) {
    return null;
  }
  const actor = await User.findByPk(actorUserId, {
    attributes: ['id', 'role'],
    transaction,
  });
  if (!actor || actor.role !== 'admin') {
    throw AppError.unprocessable(
      ErrorCodes.VALIDATION_ERROR,
      'لا يمكن صرف دفعة مقاول إلا بموجب مستخلص معتمد من المشرف',
    );
  }
  const trimmedReason = extractOverrideReason?.trim() ?? '';
  if (trimmedReason.length < 3) {
    throw AppError.unprocessable(
      ErrorCodes.VALIDATION_ERROR,
      'يتطلب الصرف بدون مستخلص إدخال سبب استثناء واضح من المحاسب العام',
    );
  }
  return trimmedReason;
}

async function lockExtractsAndAssertNoActiveDraft(
  lines: Array<{ extractId?: number | null }>,
  transaction: Transaction,
  currentVoucherId?: number,
): Promise<void> {
  const extractIds = [...new Set(lines.map((line) => line.extractId).filter((id): id is number => Boolean(id)))].sort(
    (a, b) => a - b,
  );
  if (extractIds.length === 0) return;

  // Always acquire extract locks in the same order. This serializes draft creation,
  // updates, confirmation and cancellation for a given extract.
  await ContractorExtract.findAll({
    where: { id: { [Op.in]: extractIds } },
    attributes: ['id'],
    transaction,
    lock: Transaction.LOCK.UPDATE,
  });

  for (const extractId of extractIds) {
    const existing = await VoucherLine.findOne({
      where: { extract_id: extractId },
      include: [
        {
          model: Voucher,
          as: 'voucher',
          required: true,
          where: {
            status: 'draft',
            ...(currentVoucherId ? { id: { [Op.ne]: currentVoucherId } } : {}),
          },
          attributes: ['id'],
        },
      ],
      transaction,
    });
    const existingVoucherId = (existing as (VoucherLine & { voucher?: Voucher }) | null)?.voucher?.id;
    if (existingVoucherId) {
      throw AppError.conflict(
        ErrorCodes.CONFLICT,
        `يوجد مسودة سند صرف قائمة لهذا المستخلص برقم #${existingVoucherId}. يمكنك تعديلها أو تأكيدها بدلاً من إنشاء مسودة جديدة.`,
        { extractId, existingDraftVoucherId: existingVoucherId },
      );
    }
  }
}

export async function createDraftVoucherInternal(
  actorUserId: number,
  input: CreateVoucherInput,
  transaction: Transaction,
) {
  await assertSupervisorVoucherRules(
    actorUserId,
    input.direction,
    input.purpose,
    input.paymentMethod,
    transaction,
  );
    const extractOverrideReason = await resolveContractorExtractOverrideReason(
      actorUserId,
      input.purpose,
      input.lines,
      input.extractOverrideReason,
      transaction,
    );
    const bankAccountId = input.cheque?.bankAccountId ?? input.bankAccountId ?? null;
    if (bankAccountId) {
      const bank = await BankAccount.findByPk(bankAccountId, { transaction });
      if (!bank || (input.companyId && bank.company_id !== input.companyId)) {
        throw AppError.notFound('الحساب البنكي غير موجود');
      }
    }

    const lines = await validateAndNormalizeLines(
      {
        companyId: input.companyId,
        direction: input.direction,
        purpose: input.purpose,
        paymentMethod: input.paymentMethod,
        amount: input.amount,
        relatedVoucherId: input.relatedVoucherId,
        lines: input.lines,
      },
      transaction,
    );

    await assertSupervisorLineProjects(actorUserId, lines, transaction);
    await lockExtractsAndAssertNoActiveDraft(lines, transaction);

    const voucher = await Voucher.create(
      {
        voucher_no: null,
        company_id: input.companyId ?? 1,
        direction: input.direction,
        purpose: input.purpose,
        payment_method: input.paymentMethod,
        amount: input.amount,
        voucher_date: input.voucherDate,
        party_name: input.partyName,
        description: input.description ?? null,
        status: 'draft',
        related_voucher_id: input.relatedVoucherId ?? null,
        bank_account_id: bankAccountId,
        bank_reference: input.bankReference ?? null,
        bank_execution_date: input.bankExecutionDate ?? null,
        draft_cheque_no: input.cheque?.chequeNo ?? null,
        draft_cheque_issued_on: input.cheque?.issuedOn ?? null,
        draft_cheque_due_on: input.cheque?.dueOn ?? null,
        extract_override_reason: extractOverrideReason,
        created_by: actorUserId,
      },
      { transaction },
    );

    await VoucherLine.bulkCreate(
      lines.map((l) => ({
        voucher_id: voucher.id,
        amount: l.amount,
        project_id: l.projectId ?? null,
        contractor_account_id: l.contractorAccountId ?? null,
        expense_category_id: l.expenseCategoryId ?? null,
        revenue_entry_id: l.revenueEntryId ?? null,
        cost_entry_id: l.costEntryId ?? null,
        extract_id: l.extractId ?? null,
        related_line_id: l.relatedLineId ?? null,
        description: l.description ?? null,
      })),
      { transaction },
    );

    await AuditEvent.create(
      {
        entity_type: 'voucher',
        entity_id: voucher.id,
        action: 'draft_created',
        company_id: voucher.company_id,
        actor_user_id: actorUserId,
      },
      { transaction },
    );

    return getVoucherById(voucher.id, transaction);
}

export async function createDraftVoucher(actorUserId: number, input: CreateVoucherInput) {
  return sequelize.transaction(async (transaction) => {
    return createDraftVoucherInternal(actorUserId, input, transaction);
  });
}

export async function createDraftVoucherIdempotent(
  actorUserId: number,
  input: CreateVoucherInput,
  idempotencyKey?: string | null,
) {
  return runIdempotentTransaction({
    userId: actorUserId,
    scope: 'voucher_create',
    companyId: input.companyId,
    idempotencyKey,
    normalizedPayload: input,
    statusCode: 201,
    work: (transaction) => createDraftVoucherInternal(actorUserId, input, transaction),
  });
}

export async function updateDraftVoucher(
  voucherId: number,
  actorUserId: number,
  input: CreateVoucherInput,
  actorRole?: string,
) {
  return sequelize.transaction(async (transaction) => {
    const voucher = await Voucher.findByPk(voucherId, {
      transaction,
      lock: Transaction.LOCK.UPDATE,
    });
    if (!voucher) {
      throw AppError.notFound('السند غير موجود');
    }
    if (actorRole === 'supervisor' && voucher.created_by !== actorUserId) {
      throw AppError.forbidden('لا يمكنك الوصول إلى سندات مستخدم آخر');
    }
    if (input.companyId && voucher.company_id !== input.companyId) {
      throw AppError.notFound('السند غير موجود في الشركة الحالية');
    }
    if (voucher.status !== 'draft') {
      throw AppError.conflict(
        ErrorCodes.VOUCHER_INVALID_STATE,
        'لا يمكن تعديل السند بعد تأكيده أو إلغائه',
      );
    }

    await assertSupervisorVoucherRules(
      actorUserId,
      input.direction,
      input.purpose,
      input.paymentMethod,
      transaction,
    );
    const extractOverrideReason = await resolveContractorExtractOverrideReason(
      actorUserId,
      input.purpose,
      input.lines,
      input.extractOverrideReason,
      transaction,
    );

    const bankAccountId = input.cheque?.bankAccountId ?? input.bankAccountId ?? null;
    if (bankAccountId) {
      const bank = await BankAccount.findByPk(bankAccountId, { transaction });
      if (!bank || bank.company_id !== voucher.company_id) {
        throw AppError.notFound('الحساب البنكي غير موجود');
      }
    }

    const lines = await validateAndNormalizeLines(
      {
        companyId: voucher.company_id,
        direction: input.direction,
        purpose: input.purpose,
        paymentMethod: input.paymentMethod,
        amount: input.amount,
        relatedVoucherId: input.relatedVoucherId,
        lines: input.lines,
      },
      transaction,
    );

    await assertSupervisorLineProjects(actorUserId, lines, transaction);
    await lockExtractsAndAssertNoActiveDraft(lines, transaction, voucher.id);

    voucher.direction = input.direction;
    voucher.purpose = input.purpose;
    voucher.payment_method = input.paymentMethod;
    voucher.amount = input.amount;
    voucher.voucher_date = input.voucherDate;
    voucher.party_name = input.partyName;
    voucher.description = input.description ?? null;
    voucher.related_voucher_id = input.relatedVoucherId ?? null;
    voucher.bank_account_id = bankAccountId;
    voucher.bank_reference = input.bankReference ?? null;
    voucher.bank_execution_date = input.bankExecutionDate ?? null;
    voucher.draft_cheque_no = input.cheque?.chequeNo ?? null;
    voucher.draft_cheque_issued_on = input.cheque?.issuedOn ?? null;
    voucher.draft_cheque_due_on = input.cheque?.dueOn ?? null;
    voucher.extract_override_reason = extractOverrideReason;
    await voucher.save({ transaction });

    await VoucherLine.destroy({ where: { voucher_id: voucher.id }, transaction });
    await VoucherLine.bulkCreate(
      lines.map((l) => ({
        voucher_id: voucher.id,
        amount: l.amount,
        project_id: l.projectId ?? null,
        contractor_account_id: l.contractorAccountId ?? null,
        expense_category_id: l.expenseCategoryId ?? null,
        revenue_entry_id: l.revenueEntryId ?? null,
        cost_entry_id: l.costEntryId ?? null,
        extract_id: l.extractId ?? null,
        related_line_id: l.relatedLineId ?? null,
        description: l.description ?? null,
      })),
      { transaction },
    );

    await AuditEvent.create(
      {
        entity_type: 'voucher',
        entity_id: voucher.id,
        action: 'draft_updated',
        company_id: voucher.company_id,
        actor_user_id: actorUserId,
      },
      { transaction },
    );

    return getVoucherById(voucher.id, transaction);
  });
}

export async function cancelDraftVoucher(
  voucherId: number,
  actorUserId: number,
  reason?: string,
  actorRole?: string,
  companyId?: number,
) {
  return sequelize.transaction(async (transaction) => {
    const voucher = await Voucher.findByPk(voucherId, {
      transaction,
      lock: Transaction.LOCK.UPDATE,
    });
    if (!voucher || (companyId && voucher.company_id !== companyId)) {
      throw AppError.notFound('السند غير موجود');
    }
    if (actorRole === 'supervisor' && voucher.created_by !== actorUserId) {
      throw AppError.forbidden('لا يمكنك الوصول إلى سندات مستخدم آخر');
    }
    if (voucher.status !== 'draft') {
      throw AppError.conflict(
        ErrorCodes.VOUCHER_INVALID_STATE,
        'لا يمكن إلغاء المسودة لأن السند مؤكد أو ملغى بالفعل',
      );
    }
    voucher.status = 'cancelled';
    await voucher.save({ transaction });

    await AuditEvent.create(
      {
        entity_type: 'voucher',
        entity_id: voucher.id,
        action: 'draft_cancelled',
        company_id: voucher.company_id,
        actor_user_id: actorUserId,
        reason: reason ?? null,
      },
      { transaction },
    );

    return getVoucherById(voucher.id, transaction);
  });
}

export async function confirmVoucherInternal(
  voucherId: number,
  actorUserId: number,
  confirmInput: ConfirmVoucherInput | undefined,
  transaction: Transaction,
  actorRole?: string,
  companyId?: number,
): Promise<{ voucher: Voucher; idempotent: boolean }> {
  const voucher = await Voucher.findByPk(voucherId, {
    transaction,
    lock: Transaction.LOCK.UPDATE,
  });
  if (!voucher) {
    throw AppError.notFound('السند غير موجود');
  }
  if (companyId && voucher.company_id !== companyId) {
    throw AppError.notFound('السند غير موجود في الشركة الحالية');
  }
  if (actorRole === 'supervisor' && voucher.created_by !== actorUserId) {
    throw AppError.forbidden('لا يمكنك الوصول إلى سندات مستخدم آخر');
  }

  // Idempotent retry protection
  if (voucher.status === 'confirmed') {
    const existing = await getVoucherById(voucher.id, transaction);
    return { voucher: existing, idempotent: true };
  }

  if (voucher.status !== 'draft') {
    throw AppError.conflict(ErrorCodes.VOUCHER_INVALID_STATE, 'لا يمكن تأكيد سند ملغى');
  }

  assertVoucherPurposeCompatibility(voucher.purpose, voucher.direction, voucher.payment_method);
  await assertSupervisorVoucherRules(
    actorUserId,
    voucher.direction,
    voucher.purpose,
    voucher.payment_method,
    transaction,
  );

  // Apply optional bank/cheque details supplied at confirmation
  if (confirmInput?.bankAccountId) {
    voucher.bank_account_id = confirmInput.bankAccountId;
  }
  if (confirmInput?.bankReference) {
    voucher.bank_reference = confirmInput.bankReference;
  }
  if (confirmInput?.bankExecutionDate) {
    voucher.bank_execution_date = confirmInput.bankExecutionDate;
  }
  if (confirmInput?.cheque) {
    if (confirmInput.cheque.bankAccountId) {
      voucher.bank_account_id = confirmInput.cheque.bankAccountId;
    }
    voucher.draft_cheque_no = confirmInput.cheque.chequeNo;
    voucher.draft_cheque_issued_on = confirmInput.cheque.issuedOn;
    voucher.draft_cheque_due_on = confirmInput.cheque.dueOn;
  }

  if ((confirmInput?.bankAccountId || confirmInput?.cheque?.bankAccountId) && voucher.bank_account_id) {
    const bank = await BankAccount.findByPk(voucher.bank_account_id, { transaction });
    if (!bank || bank.company_id !== voucher.company_id) {
      throw AppError.notFound('الحساب البنكي غير موجود');
    }
  }

  const lines = await VoucherLine.findAll({
    where: { voucher_id: voucher.id },
    order: [['id', 'ASC']],
    transaction,
  });

  if (lines.length === 0) {
    throw AppError.badRequest(ErrorCodes.VALIDATION_ERROR, 'السند لا يحتوي على أي سطور');
  }

  await assertSupervisorLineProjects(
    actorUserId,
    lines.map((l) => ({ projectId: l.project_id })),
    transaction,
  );

  const linesTotal = sumMoney(lines.map((l) => l.amount));
  if (!linesTotal.equals(toDecimal(voucher.amount))) {
    throw AppError.badRequest(
      ErrorCodes.VOUCHER_LINES_MISMATCH,
      'مجموع سطور السند لا يطابق مبلغ السند',
    );
  }

  // Re-verify reversible limit under lock when confirming a correction voucher
  if (voucher.purpose === 'correction') {
    if (!voucher.related_voucher_id) {
      throw AppError.badRequest(
        ErrorCodes.INVALID_LINE_ASSOCIATION,
        'سند التصحيح يجب أن يرتبط بالسند الأصلي',
      );
    }
    const origVoucher = await Voucher.findByPk(voucher.related_voucher_id, {
      transaction,
      lock: Transaction.LOCK.UPDATE,
    });
    if (origVoucher && origVoucher.company_id !== voucher.company_id) {
      throw AppError.notFound('السند الأصلي غير موجود في الشركة الحالية');
    }
    if (!origVoucher || origVoucher.status !== 'confirmed') {
      throw AppError.conflict(
        ErrorCodes.VOUCHER_NOT_CONFIRMED,
        'السند الأصلي المرتبط بالتصحيح غير مؤكد',
      );
    }
    if (origVoucher.payment_method === 'cheque') {
      const cheque = await Cheque.findOne({
        where: { voucher_id: origVoucher.id },
        transaction,
      });
      if (!cheque || cheque.current_status !== 'cleared') {
        throw AppError.conflict(
          ErrorCodes.INVALID_CHEQUE_TRANSITION,
          'لا يمكن تصحيح أو استرجاع سند شيك إلا بعد صرف الشيك وتسويته',
          {
            voucherId: origVoucher.id,
            chequeStatus: cheque?.current_status ?? null,
          },
        );
      }
    }

    const requestedByOrigLine = new Map<number, Decimal>();
    const origLineMap = new Map<number, VoucherLine>();
    for (const line of lines) {
      if (!line.related_line_id) {
        throw AppError.badRequest(
          ErrorCodes.INVALID_LINE_ASSOCIATION,
          'سطر التصحيح يجب أن يرتبط بسطر الدفعة الأصلية',
        );
      }
      let origLine = origLineMap.get(line.related_line_id);
      if (!origLine) {
        const found = await VoucherLine.findByPk(line.related_line_id, { transaction });
        if (!found || found.voucher_id !== origVoucher.id) {
          throw AppError.badRequest(
            ErrorCodes.INVALID_LINE_ASSOCIATION,
            'السطر المرتبط بالتصحيح لا ينتمي للسند الأصلي',
          );
        }
        origLine = found;
        origLineMap.set(origLine.id, origLine);
      }
      const prev = requestedByOrigLine.get(origLine.id) ?? new Decimal(0);
      requestedByOrigLine.set(origLine.id, prev.plus(toDecimal(line.amount)));
    }

    await assertCorrectionLinesWithinReversibleLimit(
      requestedByOrigLine,
      origLineMap,
      transaction,
      lines.map((l) => l.id),
    );

    // Reverse paid_amount on any ContractorExtract linked to the original lines
    const extractReversalTotals = new Map<number, Decimal>();
    for (const line of lines) {
      const origLine = origLineMap.get(line.related_line_id!);
      const extId = line.extract_id ?? origLine?.extract_id ?? null;
      if (extId) {
        const prev = extractReversalTotals.get(extId) ?? new Decimal(0);
        extractReversalTotals.set(extId, prev.plus(toDecimal(line.amount)));
      }
    }
    const sortedReversalExtracts = Array.from(extractReversalTotals.entries()).sort(([a], [b]) => a - b);
    for (const [extractId, reversedAmount] of sortedReversalExtracts) {
      const extract = await ContractorExtract.findByPk(extractId, {
        transaction,
        lock: Transaction.LOCK.UPDATE,
      });
      if (extract) {
        const newPaid = Decimal.max(
          new Decimal(0),
          toDecimal(extract.paid_amount).minus(reversedAmount),
        );
        extract.paid_amount = formatMoney(newPaid);
        if (extract.status !== 'cancelled') {
          extract.status = newPaid.greaterThan(0) ? 'partially_paid' : 'issued';
        }
        await extract.save({ transaction });
      }
    }
  }

  // Check contractor available amounts before confirming contractor disbursements
  if (voucher.purpose === 'contractor_payment' && voucher.direction === 'disbursement') {
    const hasUnlinkedExtractLine = lines.some((l) => !l.extract_id);
    if (hasUnlinkedExtractLine) {
      const overrideReason = voucher.extract_override_reason?.trim() ?? '';
      if (overrideReason.length < 3) {
        const actor = await User.findByPk(actorUserId, {
          attributes: ['id', 'role'],
          transaction,
        });
        if (!actor || actor.role !== 'admin') {
          throw AppError.unprocessable(
            ErrorCodes.VALIDATION_ERROR,
            'لا يمكن صرف دفعة مقاول إلا بموجب مستخلص معتمد من المشرف',
          );
        }
        throw AppError.unprocessable(
          ErrorCodes.VALIDATION_ERROR,
          'يتطلب الصرف بدون مستخلص إدخال سبب استثناء واضح من المحاسب العام',
        );
      }

      await AuditEvent.create(
        {
          entity_type: 'voucher',
          entity_id: voucher.id,
          action: 'extract_override',
          company_id: voucher.company_id,
          actor_user_id: actorUserId,
          reason: overrideReason,
        },
        { transaction },
      );
    }

    const amountByAccount = new Map<number, Decimal>();
    for (const line of lines) {
      if (!line.contractor_account_id) {
        throw AppError.badRequest(
          ErrorCodes.INVALID_LINE_ASSOCIATION,
          'سطر دفعة المقاول يجب أن يرتبط بحساب المقاول في المشروع',
        );
      }
      const prev = amountByAccount.get(line.contractor_account_id) ?? new Decimal(0);
      amountByAccount.set(line.contractor_account_id, prev.plus(toDecimal(line.amount)));
    }

    const sortedAccountEntries = Array.from(amountByAccount.entries()).sort(([a], [b]) => a - b);
    for (const [accountId, requestedAmount] of sortedAccountEntries) {
      const account = await ContractorProjectAccount.findByPk(accountId, {
        transaction,
        lock: Transaction.LOCK.UPDATE,
      });
      if (!account) {
        throw AppError.notFound('حساب المقاول في المشروع غير موجود');
      }
      const statement = await computeContractorAccountStatement(accountId, { transaction });
      if (statement.agreementMode !== 'open') {
        const available = toDecimal(statement.availableToPay);
        if (requestedAmount.greaterThan(available)) {
          throw AppError.unprocessable(
            ErrorCodes.EXCEEDS_CONTRACTOR_AVAILABLE_AMOUNT,
            'مبلغ الدفعة يتجاوز المبلغ المتاح للدفع للمقاول بعد احتساب الشيكات المعلقة',
            {
              contractorAccountId: accountId,
              requestedAmount: formatMoney(requestedAmount),
              availableToPay: statement.availableToPay,
              pendingCheques: statement.pendingCheques,
            },
          );
        }
      }
    }

    // Lock and update any linked ContractorExtracts
    const extractPayments = new Map<number, { amount: Decimal; accountIds: Set<number> }>();
    for (const line of lines) {
      if (line.extract_id) {
        const entry = extractPayments.get(line.extract_id) ?? {
          amount: new Decimal(0),
          accountIds: new Set<number>(),
        };
        entry.amount = entry.amount.plus(toDecimal(line.amount));
        if (line.contractor_account_id) {
          entry.accountIds.add(line.contractor_account_id);
        }
        extractPayments.set(line.extract_id, entry);
      }
    }

    const sortedExtractEntries = Array.from(extractPayments.entries()).sort(([a], [b]) => a - b);
    for (const [extractId, info] of sortedExtractEntries) {
      const extract = await ContractorExtract.findByPk(extractId, {
        transaction,
        lock: Transaction.LOCK.UPDATE,
      });
      if (!extract) {
        throw AppError.notFound('المستخلص المحدد غير موجود');
      }
      for (const accId of info.accountIds) {
        if (extract.contractor_account_id !== accId) {
          throw AppError.badRequest(
            ErrorCodes.INVALID_LINE_ASSOCIATION,
            'المستخلص المحدد لا ينتمي لحساب المقاول في السطر',
          );
        }
      }
      if (extract.status !== 'issued' && extract.status !== 'partially_paid') {
        throw AppError.conflict(
          ErrorCodes.CONFLICT,
          'لا يمكن الصرف على مستخلص مكتمل الصرف أو ملغى',
        );
      }
      const remaining = toDecimal(extract.amount).minus(toDecimal(extract.paid_amount));
      if (info.amount.greaterThan(remaining)) {
        throw AppError.unprocessable(
          ErrorCodes.EXCEEDS_CONTRACTOR_AVAILABLE_AMOUNT,
          'مبلغ السطر يتجاوز الرصيد المتبقي للصرف في المستخلص المحدد',
          {
            extractId,
            requestedAmount: formatMoney(info.amount),
            extractRemaining: formatMoney(remaining),
          },
        );
      }

      const newPaid = toDecimal(extract.paid_amount).plus(info.amount);
      extract.paid_amount = formatMoney(newPaid);
      extract.status = newPaid.greaterThanOrEqualTo(toDecimal(extract.amount))
        ? 'paid'
        : 'partially_paid';
      await extract.save({ transaction });

      const accountWithContractor = await ContractorProjectAccount.findByPk(
        extract.contractor_account_id,
        {
          include: [{ model: Contractor, as: 'contractor', attributes: ['id', 'name'] }],
          transaction,
        },
      );
      const contractorName = (
        accountWithContractor as (ContractorProjectAccount & { contractor?: Contractor | null }) | null
      )?.contractor?.name;
      const contractorPart = contractorName ? ` للمقاول ${contractorName}` : '';

      await notifyUsers(
        [extract.supervisor_user_id],
        {
          type: 'extract_paid',
          title:
            extract.status === 'paid'
              ? `تم صرف المستخلص بالكامل${contractorPart}`
              : `تم صرف دفعة من المستخلص${contractorPart}`,
          body:
            extract.status === 'paid'
              ? `تم اعتماد صرف المستخلص رقم ${extract.extract_no}${contractorPart} بالكامل بمبلغ ${formatMoney(info.amount)} ريال`
              : `تم اعتماد صرف دفعة بمبلغ ${formatMoney(info.amount)} ريال من المستخلص رقم ${extract.extract_no}${contractorPart}`,
          entityType: 'extract',
          entityId: extract.id,
          companyId: voucher.company_id,
        },
        transaction,
      );
    }
  }

  // Generate unique concurrency-safe voucher number
  const voucherNo = await generateVoucherNumber(
    voucher.direction,
    voucher.voucher_date,
    actorUserId,
    voucher.company_id,
    transaction,
  );

  // Direct expense: create recognized cost entry if none linked yet
  if (voucher.purpose === 'direct_expense' && voucher.direction === 'disbursement') {
    for (const line of lines) {
      if (!line.project_id) {
        throw AppError.badRequest(
          ErrorCodes.INVALID_LINE_ASSOCIATION,
          'سطر المصروف المباشر يجب أن يرتبط بمشروع',
        );
      }
      if (line.cost_entry_id) {
        const existingCost = await ProjectCostEntry.findByPk(line.cost_entry_id, { transaction });
        if (
          !existingCost ||
          existingCost.status !== 'active' ||
          existingCost.project_id !== line.project_id ||
          existingCost.cost_type !== 'direct_expense' ||
          (line.expense_category_id !== null &&
            existingCost.expense_category_id !== null &&
            existingCost.expense_category_id !== line.expense_category_id)
        ) {
          throw AppError.badRequest(
            ErrorCodes.INVALID_LINE_ASSOCIATION,
            'سجل التكلفة المرتبط غير صالح أو لا يطابق المشروع أو البند أو نوع المصروف',
          );
        }
        const costProject = await Project.findByPk(existingCost.project_id, {
          attributes: ['company_id'],
          transaction,
        });
        if (!costProject || costProject.company_id !== voucher.company_id) {
          throw AppError.badRequest(
            ErrorCodes.INVALID_LINE_ASSOCIATION,
            'سجل التكلفة لا ينتمي إلى شركة السند',
          );
        }
      } else {
        const createdCost = await ProjectCostEntry.create(
          {
            project_id: line.project_id,
            contractor_account_id: null,
            expense_category_id: line.expense_category_id,
            cost_type: 'direct_expense',
            amount: line.amount,
            effective_date: voucher.voucher_date,
            reference_no: voucherNo,
            description: line.description ?? voucher.description ?? voucher.party_name,
            extract_id: null,
            status: 'active',
            related_entry_id: null,
            created_by: actorUserId,
          },
          { transaction },
        );
        line.cost_entry_id = createdCost.id;
        await line.save({ transaction });
      }
    }
  }

  // Correcting a direct expense moves the recognized cost by the same amount as the paid figure:
  // a refund lowers it, and reversing that refund restores it.
  if (voucher.purpose === 'correction') {
    for (const line of lines) {
      if (!line.cost_entry_id || line.contractor_account_id) continue;
      const origCost = await ProjectCostEntry.findByPk(line.cost_entry_id, { transaction });
      if (!origCost || origCost.status !== 'active' || origCost.cost_type !== 'direct_expense') {
        continue;
      }
      await ProjectCostEntry.create(
        {
          project_id: origCost.project_id,
          contractor_account_id: null,
          expense_category_id: origCost.expense_category_id,
          extract_id: null,
          cost_type: 'direct_expense',
          amount: formatMoney(
            voucher.direction === 'receipt'
              ? toDecimal(line.amount).negated()
              : toDecimal(line.amount),
          ),
          effective_date: voucher.voucher_date,
          reference_no: voucherNo,
          description: line.description ?? voucher.description,
          status: 'active',
          related_entry_id: origCost.related_entry_id ?? origCost.id,
          created_by: actorUserId,
        },
        { transaction },
      );
    }
  }

  // Execute financial movement according to purpose and payment_method
  const voucherAmt = toDecimal(voucher.amount);

  if (voucher.purpose === 'custody_funding' && voucher.payment_method === 'cash') {
    const { custody } = await lockUserCustodyAndGetBalance(actorUserId, transaction, voucher.company_id);

    await CashMovement.create(
      {
        custody_id: custody.id,
        voucher_id: voucher.id,
        movement_type: 'inflow',
        amount: voucher.amount,
        effective_date: voucher.voucher_date,
        note: voucher.description ?? `تمويل العهدة نقدًا (${voucher.party_name})`,
      },
      { transaction },
    );
  } else if (voucher.purpose === 'custody_funding' && !voucher.bank_account_id) {
    const effectiveDate = voucher.bank_execution_date || voucher.voucher_date;
    const { custody } = await lockUserCustodyAndGetBalance(actorUserId, transaction, voucher.company_id);
    const refPart = voucher.bank_reference ? ` - مرجع: ${voucher.bank_reference}` : '';

    await CashMovement.create(
      {
        custody_id: custody.id,
        voucher_id: voucher.id,
        movement_type: 'inflow',
        amount: voucher.amount,
        effective_date: effectiveDate,
        note: voucher.description ?? `تغذية العهدة بحوالة (${voucher.party_name}${refPart})`,
      },
      { transaction },
    );
  } else if (voucher.purpose === 'custody_funding' || voucher.purpose === 'custody_return') {
    if (!voucher.bank_account_id || !voucher.bank_reference) {
      throw AppError.badRequest(
        ErrorCodes.BANK_DETAILS_REQUIRED,
        'حركة التمويل بين البنك والعهدة تتطلب الحساب البنكي والمرجع البنكي',
      );
    }
    const bankAccount = await BankAccount.findByPk(voucher.bank_account_id, { transaction });
    if (!bankAccount) {
      throw AppError.notFound('الحساب البنكي غير موجود');
    }

    const effectiveDate = voucher.bank_execution_date || voucher.voucher_date;
    const { custody, balance } = await lockUserCustodyAndGetBalance(actorUserId, transaction, voucher.company_id);

    if (voucher.purpose === 'custody_funding') {
      // Bank outflow + Custody inflow
      await CashMovement.create(
        {
          custody_id: custody.id,
          voucher_id: voucher.id,
          movement_type: 'inflow',
          amount: voucher.amount,
          effective_date: effectiveDate,
          note: `تمويل العهدة من البنك (${voucher.bank_reference})`,
        },
        { transaction },
      );

      await BankTransaction.create(
        {
          bank_account_id: bankAccount.id,
          voucher_id: voucher.id,
          cheque_event_id: null,
          transaction_type: 'custody_funding',
          direction: 'outflow',
          amount: voucher.amount,
          effective_date: effectiveDate,
          bank_reference: voucher.bank_reference,
          note: `تمويل العهدة النقدية - سند ${voucherNo}`,
        },
        { transaction },
      );
    } else {
      // Custody return to bank: check chronological custody balance (same-date outflows ordered after existing movements)
      await assertCustodyOutflowAllowed(custody, voucherAmt, effectiveDate, transaction);

      await CashMovement.create(
        {
          custody_id: custody.id,
          voucher_id: voucher.id,
          movement_type: 'outflow',
          amount: voucher.amount,
          effective_date: effectiveDate,
          note: `إرجاع من العهدة إلى البنك (${voucher.bank_reference})`,
        },
        { transaction },
      );

      await BankTransaction.create(
        {
          bank_account_id: bankAccount.id,
          voucher_id: voucher.id,
          cheque_event_id: null,
          transaction_type: 'custody_return',
          direction: 'inflow',
          amount: voucher.amount,
          effective_date: effectiveDate,
          bank_reference: voucher.bank_reference,
          note: `إرجاع فائض العهدة إلى البنك - سند ${voucherNo}`,
        },
        { transaction },
      );
    }
  } else if (voucher.payment_method === 'cash') {
    const { custody } = await lockUserCustodyAndGetBalance(actorUserId, transaction, voucher.company_id);

    if (voucher.direction === 'disbursement') {
      // Same-date ordering rule: effective_date ASC, id ASC (new outflow placed after existing movements on voucher_date)
      await assertCustodyOutflowAllowed(custody, voucherAmt, voucher.voucher_date, transaction);
      await CashMovement.create(
        {
          custody_id: custody.id,
          voucher_id: voucher.id,
          movement_type: 'outflow',
          amount: voucher.amount,
          effective_date: voucher.voucher_date,
          note: voucher.description ?? voucher.party_name,
        },
        { transaction },
      );
    } else {
      await CashMovement.create(
        {
          custody_id: custody.id,
          voucher_id: voucher.id,
          movement_type: 'inflow',
          amount: voucher.amount,
          effective_date: voucher.voucher_date,
          note: voucher.description ?? voucher.party_name,
        },
        { transaction },
      );
    }
  } else if (voucher.payment_method === 'bank_transfer') {
    if (!voucher.bank_account_id || !voucher.bank_reference || !voucher.bank_execution_date) {
      throw AppError.badRequest(
        ErrorCodes.BANK_DETAILS_REQUIRED,
        'تأكيد التحويل البنكي يتطلب تحديد الحساب البنكي والمرجع البنكي وتاريخ التنفيذ',
      );
    }
    const bankAccount = await BankAccount.findByPk(voucher.bank_account_id, { transaction });
    if (!bankAccount) {
      throw AppError.notFound('الحساب البنكي غير موجود');
    }

    const proofCount = await Attachment.count({
      where: { voucher_id: voucher.id },
      transaction,
    });
    if (proofCount === 0) {
      throw AppError.badRequest(
        ErrorCodes.BANK_PROOF_REQUIRED,
        'يتطلب تأكيد التحويل البنكي إرفاق مستند إثبات واحد على الأقل',
      );
    }

    await BankTransaction.create(
      {
        bank_account_id: bankAccount.id,
        voucher_id: voucher.id,
        cheque_event_id: null,
        transaction_type: 'bank_transfer',
        direction: voucher.direction === 'receipt' ? 'inflow' : 'outflow',
        amount: voucher.amount,
        effective_date: voucher.bank_execution_date,
        bank_reference: voucher.bank_reference,
        note: voucher.description ?? voucher.party_name,
      },
      { transaction },
    );
  } else if (voucher.payment_method === 'cheque') {
    if (
      !voucher.bank_account_id ||
      !voucher.draft_cheque_no ||
      !voucher.draft_cheque_issued_on ||
      !voucher.draft_cheque_due_on
    ) {
      throw AppError.badRequest(
        ErrorCodes.BANK_DETAILS_REQUIRED,
        'تأكيد سند الشيك يتطلب الحساب البنكي ورقم الشيك وتاريخ الإصدار وتاريخ الاستحقاق',
      );
    }
    const bankAccount = await BankAccount.findByPk(voucher.bank_account_id, { transaction });
    if (!bankAccount) {
      throw AppError.notFound('الحساب البنكي غير موجود');
    }

    const existingCheque = await Cheque.findOne({
      where: { bank_account_id: bankAccount.id, cheque_no: voucher.draft_cheque_no },
      transaction,
    });
    if (existingCheque) {
      throw AppError.conflict(
        ErrorCodes.DUPLICATE_RECORD,
        `رقم الشيك "${voucher.draft_cheque_no}" مسجل مسبقًا على هذا الحساب البنكي`,
      );
    }

    const cheque = await Cheque.create(
      {
        voucher_id: voucher.id,
        bank_account_id: bankAccount.id,
        cheque_no: voucher.draft_cheque_no,
        issued_on: voucher.draft_cheque_issued_on,
        due_on: voucher.draft_cheque_due_on,
        current_status: 'issued',
      },
      { transaction },
    );

    await ChequeEvent.create(
      {
        cheque_id: cheque.id,
        status: 'issued',
        event_date: voucher.draft_cheque_issued_on,
        recorded_by: actorUserId,
        note: `إصدار شيك للسند ${voucherNo}`,
      },
      { transaction },
    );
  }

  voucher.voucher_no = voucherNo;
  voucher.status = 'confirmed';
  voucher.confirmed_by = actorUserId;
  voucher.confirmed_at = new Date();
  await voucher.save({ transaction });

  await AuditEvent.create(
    {
      entity_type: 'voucher',
      entity_id: voucher.id,
      action: 'confirmed',
      company_id: voucher.company_id,
      actor_user_id: actorUserId,
      metadata: { voucherNo },
    },
    { transaction },
  );

  const hydrated = await getVoucherById(voucher.id, transaction);

  if (voucher.direction === 'disbursement') {
    const actor = await User.findByPk(actorUserId, {
      attributes: ['id', 'full_name', 'role'],
      transaction,
    });
    const effectiveRole = actorRole ?? actor?.role;
    if (effectiveRole === 'supervisor') {
      const hydratedLines = (
        hydrated as Voucher & {
          lines?: Array<
            VoucherLine & {
              project?: Project | null;
              expenseCategory?: ExpenseCategory | null;
            }
          >;
        }
      ).lines;
      const firstLine = hydratedLines?.[0];
      const projectLabel = firstLine?.project?.name ? `مشروع ${firstLine.project.name}` : null;
      const categoryLabel = firstLine?.expenseCategory?.name ?? null;
      const descLabel = firstLine?.description || voucher.description || voucher.party_name || null;
      const detailParts = [projectLabel, categoryLabel, descLabel].filter(Boolean);
      const detailText = detailParts.length > 0 ? ` (${detailParts.join(' • ')})` : '';
      const supervisorName = actor?.full_name ?? 'المشرف';

      await notifyRoles(
        ['admin', 'treasury'],
        {
          type: 'supervisor_disbursement',
          title: `صرفية يومية جديدة من ${supervisorName}`,
          body: `صرف ${supervisorName} مبلغ ${formatMoney(voucher.amount)} ريال${detailText} • سند رقم ${voucherNo}`,
          entityType: 'voucher',
          entityId: voucher.id,
          companyId: voucher.company_id,
        },
        { excludeUserId: actorUserId, transaction },
      );
    }
  }

  return { voucher: hydrated, idempotent: false };
}

export async function confirmVoucher(
  voucherId: number,
  actorUserId: number,
  confirmInput?: ConfirmVoucherInput,
  actorRole?: string,
  companyId?: number,
) {
  const result = await sequelize.transaction(async (transaction) => {
    return confirmVoucherInternal(voucherId, actorUserId, confirmInput, transaction, actorRole, companyId);
  });
  await redisCache.invalidateAllAccounting();
  return result;
}

export async function correctVoucher(
  originalVoucherId: number,
  actorUserId: number,
  input: {
    paymentMethod?: 'cash' | 'bank_transfer';
    voucherDate: string;
    reason: string;
    partyName?: string;
    description?: string | null;
    bankAccountId?: number | null;
    bankReference?: string | null;
    bankExecutionDate?: string | null;
    lines: Array<{
      relatedLineId: number;
      amount: string;
      description?: string | null;
    }>;
  },
  companyId?: number,
) {
  const result = await sequelize.transaction(async (transaction) => {
    const original = await Voucher.findByPk(originalVoucherId, {
      transaction,
      lock: Transaction.LOCK.UPDATE,
    });

    if (!original || (companyId && original.company_id !== companyId)) {
      throw AppError.notFound('السند الأصلي غير موجود');
    }
    if (original.status !== 'confirmed') {
      throw AppError.conflict(
        ErrorCodes.VOUCHER_NOT_CONFIRMED,
        'لا يمكن تسجيل تصحيح أو استرجاع إلا لسند مؤكد',
      );
    }

    if (original.payment_method === 'cheque') {
      const cheque = await Cheque.findOne({
        where: { voucher_id: original.id },
        transaction,
      });
      if (!cheque || cheque.current_status !== 'cleared') {
        throw AppError.conflict(
          ErrorCodes.INVALID_CHEQUE_TRANSITION,
          'لا يمكن تصحيح أو استرجاع سند شيك إلا بعد صرف الشيك وتسويته',
          {
            voucherId: original.id,
            chequeStatus: cheque?.current_status ?? null,
          },
        );
      }
    }

    const originalLines = await VoucherLine.findAll({
      where: { voucher_id: original.id },
      transaction,
    });
    const origLineMap = new Map<number, VoucherLine>(originalLines.map((l) => [l.id, l]));

    const requestedByOrigLine = new Map<number, Decimal>();
    const correctionLines: VoucherLineInput[] = [];
    for (const item of input.lines) {
      const origLine = origLineMap.get(item.relatedLineId);
      if (!origLine) {
        throw AppError.badRequest(
          ErrorCodes.INVALID_LINE_ASSOCIATION,
          `السطر رقم ${item.relatedLineId} لا ينتمي إلى السند الأصلي`,
        );
      }

      const prev = requestedByOrigLine.get(origLine.id) ?? new Decimal(0);
      requestedByOrigLine.set(origLine.id, prev.plus(toDecimal(item.amount)));

      correctionLines.push({
        amount: item.amount,
        projectId: origLine.project_id,
        contractorAccountId: origLine.contractor_account_id,
        expenseCategoryId: origLine.expense_category_id,
        revenueEntryId: origLine.revenue_entry_id,
        costEntryId: origLine.cost_entry_id,
        extractId: origLine.extract_id,
        relatedLineId: origLine.id,
        description: item.description ?? `تصحيح / استرجاع: ${input.reason}`,
      });
    }

    await assertCorrectionLinesWithinReversibleLimit(
      requestedByOrigLine,
      origLineMap,
      transaction,
    );

    const totalCorrection = sumMoney(correctionLines.map((l) => l.amount));
    const oppositeDirection: VoucherDirection =
      original.direction === 'disbursement' ? 'receipt' : 'disbursement';
    const paymentMethod: PaymentMethod =
      input.paymentMethod ?? (original.payment_method === 'cheque' ? 'bank_transfer' : original.payment_method);

    if (input.bankAccountId) {
      const bank = await BankAccount.findByPk(input.bankAccountId, { transaction });
      if (!bank || bank.company_id !== original.company_id) {
        throw AppError.notFound('الحساب البنكي غير موجود');
      }
    }

    const correctionVoucher = await Voucher.create(
      {
        voucher_no: null,
        company_id: original.company_id,
        direction: oppositeDirection,
        purpose: 'correction',
        payment_method: paymentMethod,
        amount: formatMoney(totalCorrection),
        voucher_date: input.voucherDate,
        party_name: input.partyName ?? original.party_name,
        description: input.description ?? `تصحيح السند ${original.voucher_no}: ${input.reason}`,
        status: 'draft',
        related_voucher_id: original.id,
        bank_account_id: input.bankAccountId ?? original.bank_account_id,
        bank_reference: input.bankReference ?? null,
        bank_execution_date: input.bankExecutionDate ?? input.voucherDate,
        created_by: actorUserId,
      },
      { transaction },
    );

    await VoucherLine.bulkCreate(
      correctionLines.map((l) => ({
        voucher_id: correctionVoucher.id,
        amount: l.amount,
        project_id: l.projectId ?? null,
        contractor_account_id: l.contractorAccountId ?? null,
        expense_category_id: l.expenseCategoryId ?? null,
        revenue_entry_id: l.revenueEntryId ?? null,
        cost_entry_id: l.costEntryId ?? null,
        extract_id: l.extractId ?? null,
        related_line_id: l.relatedLineId ?? null,
        description: l.description ?? null,
      })),
      { transaction },
    );

    // If bank_transfer correction, note that proof attachment can be uploaded before confirming if bank_transfer,
    // OR for cash corrections confirm immediately! Let's confirm immediately if cash, or if bank_transfer and proof exists (if not, return draft so proof can be uploaded!).
    let confirmed = false;
    if (paymentMethod === 'cash') {
      await confirmVoucherInternal(correctionVoucher.id, actorUserId, undefined, transaction);
      confirmed = true;
    }

    await AuditEvent.create(
      {
        entity_type: 'voucher',
        entity_id: original.id,
        action: 'corrected',
        company_id: original.company_id,
        actor_user_id: actorUserId,
        reason: input.reason,
        metadata: {
          correctionVoucherId: correctionVoucher.id,
          confirmed,
        },
      },
      { transaction },
    );

    const hydrated = await getVoucherById(correctionVoucher.id, transaction);
    return { correctionVoucher: hydrated, confirmed };
  });
  await redisCache.invalidateAllAccounting();
  return result;
}

export async function listVouchers(
  filters: {
    status?: VoucherStatus;
    direction?: VoucherDirection;
    purpose?: VoucherPurpose;
    paymentMethod?: PaymentMethod;
    projectId?: number;
    contractorId?: number;
    bankAccountId?: number;
    fromDate?: string;
    toDate?: string;
    q?: string;
    page?: number;
    limit?: number;
  },
  actor?: VoucherActorContext,
) {
  const where: Record<string | symbol, unknown> = {};
  if (actor?.companyId) where.company_id = actor.companyId;
  if (actor?.role === 'supervisor') {
    where.created_by = actor.id;
  }
  if (filters.status) where.status = filters.status;
  if (filters.direction) where.direction = filters.direction;
  if (filters.purpose) where.purpose = filters.purpose;
  if (filters.paymentMethod) where.payment_method = filters.paymentMethod;
  if (filters.bankAccountId) where.bank_account_id = filters.bankAccountId;
  if (filters.fromDate || filters.toDate) {
    const df: Record<symbol, string> = {};
    if (filters.fromDate) df[Op.gte] = filters.fromDate;
    if (filters.toDate) df[Op.lte] = filters.toDate;
    where.voucher_date = df;
  }
  const search = filters.q?.trim();
  if (search) {
    const pattern = `%${search}%`;
    where[Op.or] = [
      { voucher_no: { [Op.iLike]: pattern } },
      { party_name: { [Op.iLike]: pattern } },
      { description: { [Op.iLike]: pattern } },
      { bank_reference: { [Op.iLike]: pattern } },
      { draft_cheque_no: { [Op.iLike]: pattern } },
    ];
  }

  const lineWhere: Record<string, unknown> = {};
  let requireLines = false;
  if (filters.projectId) {
    lineWhere.project_id = filters.projectId;
    requireLines = true;
  }

  const contractorAccountInclude = filters.contractorId
    ? {
        model: ContractorProjectAccount,
        as: 'contractorAccount',
        where: { contractor_id: filters.contractorId },
        required: true,
      }
    : {
        model: ContractorProjectAccount,
        as: 'contractorAccount',
        required: false,
      };

  if (filters.contractorId) {
    requireLines = true;
  }

  const page = filters.page && filters.page > 0 ? filters.page : undefined;
  const limit = filters.limit && filters.limit > 0 ? Math.min(filters.limit, 200) : undefined;
  const offset = page && limit ? (page - 1) * limit : undefined;

  return Voucher.findAll({
    where,
    include: [
      {
        model: VoucherLine,
        as: 'lines',
        where: Object.keys(lineWhere).length ? lineWhere : undefined,
        required: requireLines,
        include: [
          { model: Project, as: 'project' },
          contractorAccountInclude,
        ],
      },
      { model: BankAccount, as: 'bankAccount' },
      { model: Cheque, as: 'cheque' },
    ],
    order: [
      ['voucher_date', 'DESC'],
      ['id', 'DESC'],
    ],
    ...(limit ? { limit } : {}),
    ...(offset !== undefined ? { offset } : {}),
  });
}

export async function listVouchersPaginated(
  filters: Parameters<typeof listVouchers>[0],
  actor?: VoucherActorContext,
) {
  const page = filters.page && filters.page > 0 ? filters.page : 1;
  const limit = filters.limit && filters.limit > 0 ? Math.min(filters.limit, 200) : 25;
  const [items, total] = await Promise.all([
    listVouchers({ ...filters, page, limit }, actor),
    countVouchers(filters, actor),
  ]);
  return {
    items,
    meta: {
      total,
      page,
      limit,
      totalPages: Math.max(1, Math.ceil(total / limit)),
    },
  };
}

async function countVouchers(
  filters: Parameters<typeof listVouchers>[0],
  actor?: VoucherActorContext,
): Promise<number> {
  const where: Record<string | symbol, unknown> = {};
  if (actor?.companyId) where.company_id = actor.companyId;
  if (actor?.role === 'supervisor') {
    where.created_by = actor.id;
  }
  if (filters.status) where.status = filters.status;
  if (filters.direction) where.direction = filters.direction;
  if (filters.purpose) where.purpose = filters.purpose;
  if (filters.paymentMethod) where.payment_method = filters.paymentMethod;
  if (filters.bankAccountId) where.bank_account_id = filters.bankAccountId;
  if (filters.fromDate || filters.toDate) {
    const df: Record<symbol, string> = {};
    if (filters.fromDate) df[Op.gte] = filters.fromDate;
    if (filters.toDate) df[Op.lte] = filters.toDate;
    where.voucher_date = df;
  }
  const search = filters.q?.trim();
  if (search) {
    const pattern = `%${search}%`;
    where[Op.or] = [
      { voucher_no: { [Op.iLike]: pattern } },
      { party_name: { [Op.iLike]: pattern } },
      { description: { [Op.iLike]: pattern } },
      { bank_reference: { [Op.iLike]: pattern } },
      { draft_cheque_no: { [Op.iLike]: pattern } },
    ];
  }
  const lineWhere: Record<string, unknown> = {};
  let requireLines = false;
  if (filters.projectId) {
    lineWhere.project_id = filters.projectId;
    requireLines = true;
  }
  const contractorAccountInclude = filters.contractorId
    ? {
        model: ContractorProjectAccount,
        as: 'contractorAccount',
        where: { contractor_id: filters.contractorId },
        required: true,
      }
    : undefined;
  if (filters.contractorId) {
    requireLines = true;
  }

  return Voucher.count({
    where,
    distinct: true,
    col: 'id',
    include: requireLines
      ? [
          {
            model: VoucherLine,
            as: 'lines',
            where: Object.keys(lineWhere).length ? lineWhere : undefined,
            required: true,
            include: contractorAccountInclude ? [contractorAccountInclude] : undefined,
          },
        ]
      : undefined,
  });
}

export async function safeDeleteVoucher(
  voucherId: number,
  actorUserId: number,
  reason?: string | null,
  companyId?: number,
) {
  const result = await sequelize.transaction(async (transaction) => {
    const voucher = await Voucher.findByPk(voucherId, {
      transaction,
      lock: Transaction.LOCK.UPDATE,
    });
    if (!voucher || (companyId && voucher.company_id !== companyId)) {
      throw AppError.notFound('السند غير موجود');
    }
    if (voucher.status !== 'draft' && voucher.status !== 'cancelled') {
      throw AppError.conflict(
        ErrorCodes.VOUCHER_INVALID_STATE,
        'لا يمكن حذف السند إلا إذا كان في حالة مسودة أو ملغى؛ السندات المؤكدة يجب تصحيحها أو عكسها أولاً',
      );
    }

    const [
      cashMovementsCount,
      bankTxCount,
      chequesCount,
      disbursementOrdersCount,
      disbursementPaymentsCount,
      relatedVouchersCount,
    ] = await Promise.all([
      CashMovement.count({ where: { voucher_id: voucher.id }, transaction }),
      BankTransaction.count({ where: { voucher_id: voucher.id }, transaction }),
      Cheque.count({ where: { voucher_id: voucher.id }, transaction }),
      DisbursementOrder.count({ where: { paid_voucher_id: voucher.id }, transaction }),
      DisbursementOrderPayment.count({ where: { voucher_id: voucher.id }, transaction }),
      Voucher.count({ where: { related_voucher_id: voucher.id }, transaction }),
    ]);

    if (
      cashMovementsCount +
        bankTxCount +
        chequesCount +
        disbursementOrdersCount +
        disbursementPaymentsCount +
        relatedVouchersCount >
      0
    ) {
      throw AppError.conflict(
        ErrorCodes.CONFLICT,
        'لا يمكن حذف السند لارتباطه بحركات مالية أو مستندات أخرى',
      );
    }

    await Attachment.destroy({ where: { voucher_id: voucher.id }, transaction });
    await VoucherLine.destroy({ where: { voucher_id: voucher.id }, transaction });
    await voucher.destroy({ transaction });

    await AuditEvent.create(
      {
        entity_type: 'voucher',
        entity_id: voucherId,
        action: 'deleted',
        company_id: voucher.company_id,
        actor_user_id: actorUserId,
        reason: reason?.trim() || null,
        metadata: {
          voucherNo: voucher.voucher_no,
          previousStatus: voucher.status,
        },
      },
      { transaction },
    );

    return {
      id: voucherId,
      voucherNo: voucher.voucher_no,
      deleted: true,
    };
  });

  await redisCache.invalidateAllAccounting();
  return result;
}
