import Decimal from 'decimal.js';
import { Op, Transaction } from 'sequelize';
import { sequelize } from '../config/database';
import { AppError } from '../errors/AppError';
import { ErrorCodes } from '../errors/errorCodes';
import {
  AdjustmentType,
  AgreementMode,
  AuditEvent,
  Cheque,
  ChequeEvent,
  ChequeStatus,
  Contractor,
  ContractorAccountAdjustment,
  ContractorProjectAccount,
  ExpenseCategory,
  Project,
  ProjectCostEntry,
  Voucher,
  VoucherLine,
} from '../models';
import { formatMoney, toDecimal } from '../utils/decimal';
import {
  assertSupervisorProjectAccess,
  getSupervisorProjectIds,
  ScopeActor,
} from './supervisorScopeService';

export function resolveChequeStatusAsOf(
  cheque: Cheque & { events?: ChequeEvent[] },
  asOfDate?: string,
): ChequeStatus | null {
  if (!asOfDate) {
    return cheque.current_status;
  }
  const eligibleEvents = (cheque.events ?? [])
    .filter((e) => e.event_date <= asOfDate)
    .sort((a, b) => {
      if (a.event_date !== b.event_date) {
        return a.event_date < b.event_date ? -1 : 1;
      }
      return a.id - b.id;
    });
  if (eligibleEvents.length === 0) {
    return null;
  }
  return eligibleEvents[eligibleEvents.length - 1].status;
}

export interface ContractorAccountStatement {
  accountId: number;
  contractorId: number;
  contractorName: string;
  projectId: number;
  costCenterCode: string;
  projectName: string;
  expenseCategoryId: number | null;
  expenseCategoryName: string | null;
  agreedOn: string;
  workDescription: string;
  agreementReference: string | null;
  agreementMode: AgreementMode;
  status: string;
  originalAgreedAmount: string;
  openingPaidAmount: string;
  openingPaidNote: string | null;
  openingPaidAsOf: string | null;
  totalIncreases: string;
  totalDecreases: string;
  currentAgreedAmount: string;
  paidCash: string;
  paidBankTransfer: string;
  paidChequesCleared: string;
  refundedAmount: string;
  netPaid: string;
  pendingCheques: string;
  remainingFromAgreement: string;
  availableToPay: string;
  executedWorkAmount: string;
  dueForExecutedWork: string;
}

export async function computeContractorAccountStatement(
  accountId: number,
  options?: { transaction?: Transaction; asOfDate?: string },
): Promise<ContractorAccountStatement> {
  const transaction = options?.transaction;
  const asOfDate = options?.asOfDate;

  const account = await ContractorProjectAccount.findByPk(accountId, {
    include: [
      { model: Contractor, as: 'contractor' },
      { model: Project, as: 'project' },
      { model: ExpenseCategory, as: 'expenseCategory', required: false },
    ],
    transaction,
  });

  if (!account) {
    throw AppError.notFound('حساب المقاول في المشروع غير موجود');
  }

  const hydrated = account as ContractorProjectAccount & {
    contractor?: Contractor;
    project?: Project;
    expenseCategory?: ExpenseCategory | null;
  };
  const contractor = hydrated.contractor!;
  const project = hydrated.project!;
  const expenseCategory = hydrated.expenseCategory ?? null;

  const adjWhere: Record<string, unknown> = { account_id: accountId };
  if (asOfDate) {
    adjWhere.effective_date = { [Op.lte]: asOfDate };
  }
  const adjustments = await ContractorAccountAdjustment.findAll({
    where: adjWhere,
    transaction,
  });

  let increases = new Decimal(0);
  let decreases = new Decimal(0);
  for (const adj of adjustments) {
    if (adj.adjustment_type === 'increase') {
      increases = increases.plus(toDecimal(adj.amount));
    } else {
      decreases = decreases.plus(toDecimal(adj.amount));
    }
  }

  const currentAgreed = toDecimal(account.original_agreed_amount).plus(increases).minus(decreases);

  const lines = await VoucherLine.findAll({
    where: { contractor_account_id: accountId },
    include: [
      {
        model: Voucher,
        as: 'voucher',
        where: { status: 'confirmed' },
        required: true,
        include: [
          {
            model: Cheque,
            as: 'cheque',
            required: false,
            include: [{ model: ChequeEvent, as: 'events', required: false }],
          },
        ],
      },
    ],
    transaction,
  });

  let paidCash = new Decimal(0);
  let paidBankTransfer = new Decimal(0);
  let paidChequesCleared = new Decimal(0);
  let pendingCheques = new Decimal(0);
  let refundedAmount = new Decimal(0);

  for (const line of lines) {
    const voucher = (
      line as VoucherLine & {
        voucher: Voucher & {
          cheque?: (Cheque & { events?: ChequeEvent[] }) | null;
        };
      }
    ).voucher;

    if (asOfDate && voucher.voucher_date > asOfDate) {
      continue;
    }

    const lineAmount = toDecimal(line.amount);

    if (voucher.direction === 'disbursement') {
      if (voucher.payment_method === 'cash') {
        paidCash = paidCash.plus(lineAmount);
      } else if (voucher.payment_method === 'bank_transfer') {
        const execDate = voucher.bank_execution_date || voucher.voucher_date;
        if (!asOfDate || execDate <= asOfDate) {
          paidBankTransfer = paidBankTransfer.plus(lineAmount);
        }
      } else if (voucher.payment_method === 'cheque' && voucher.cheque) {
        const effectiveStatus = resolveChequeStatusAsOf(voucher.cheque, asOfDate);
        if (effectiveStatus === 'cleared') {
          paidChequesCleared = paidChequesCleared.plus(lineAmount);
        } else if (effectiveStatus === 'delivered') {
          pendingCheques = pendingCheques.plus(lineAmount);
        }
      }
    } else if (voucher.direction === 'receipt') {
      if (voucher.purpose === 'correction' || line.related_line_id !== null) {
        refundedAmount = refundedAmount.plus(lineAmount);
      }
    }
  }

  const effectiveOpeningPaid =
    asOfDate && account.opening_paid_as_of && asOfDate < account.opening_paid_as_of
      ? new Decimal(0)
      : toDecimal(account.opening_paid_amount || '0.00');

  const netPaid = effectiveOpeningPaid
    .plus(paidCash)
    .plus(paidBankTransfer)
    .plus(paidChequesCleared)
    .minus(refundedAmount);
  const remainingFromAgreement = currentAgreed.minus(netPaid);
  const availableToPay = remainingFromAgreement.minus(pendingCheques);

  const costWhere: Record<string, unknown> = {
    contractor_account_id: accountId,
    cost_type: 'contractor_work',
    status: 'active',
  };
  if (asOfDate) {
    costWhere.effective_date = { [Op.lte]: asOfDate };
  }
  const executedEntries = await ProjectCostEntry.findAll({
    where: costWhere,
    transaction,
  });

  let executedWork = new Decimal(0);
  for (const entry of executedEntries) {
    executedWork = executedWork.plus(toDecimal(entry.amount));
  }

  const dueForExecutedWork = executedWork.minus(netPaid);

  return {
    accountId: account.id,
    contractorId: contractor.id,
    contractorName: contractor.name,
    projectId: project.id,
    costCenterCode: project.cost_center_code,
    projectName: project.name,
    expenseCategoryId: account.expense_category_id ?? null,
    expenseCategoryName: expenseCategory?.name ?? null,
    agreedOn: account.agreed_on,
    workDescription: account.work_description,
    agreementReference: account.agreement_reference,
    agreementMode: account.agreement_mode ?? 'fixed',
    status: account.status,
    originalAgreedAmount: formatMoney(account.original_agreed_amount),
    openingPaidAmount: formatMoney(effectiveOpeningPaid),
    openingPaidNote: account.opening_paid_note ?? null,
    openingPaidAsOf: account.opening_paid_as_of ?? null,
    totalIncreases: formatMoney(increases),
    totalDecreases: formatMoney(decreases),
    currentAgreedAmount: formatMoney(currentAgreed),
    paidCash: formatMoney(paidCash),
    paidBankTransfer: formatMoney(paidBankTransfer),
    paidChequesCleared: formatMoney(paidChequesCleared),
    refundedAmount: formatMoney(refundedAmount),
    netPaid: formatMoney(netPaid),
    pendingCheques: formatMoney(pendingCheques),
    remainingFromAgreement: formatMoney(remainingFromAgreement),
    availableToPay: formatMoney(availableToPay),
    executedWorkAmount: formatMoney(executedWork),
    dueForExecutedWork: formatMoney(dueForExecutedWork),
  };
}

export async function createContractor(
  input: {
    name: string;
    phone?: string | null;
    referenceNo?: string | null;
  },
  companyId = 1,
) {
  if (input.referenceNo) {
    const existing = await Contractor.findOne({ where: { reference_no: input.referenceNo } });
    if (existing) {
      throw AppError.conflict(
        ErrorCodes.DUPLICATE_RECORD,
        `الرقم المرجعي "${input.referenceNo}" مستخدم لمقاول آخر بالفعل`,
      );
    }
  }
  return Contractor.create({
    name: input.name,
    phone: input.phone ?? null,
    reference_no: input.referenceNo ?? null,
    is_active: true,
    company_id: companyId,
  });
}

export async function listContractors(actor?: ScopeActor, companyId?: number) {
  const baseWhere: Record<string, unknown> = companyId ? { company_id: companyId } : {};
  if (actor?.role === 'supervisor') {
    const assignedProjectIds = await getSupervisorProjectIds(actor.id);
    if (assignedProjectIds.length === 0) {
      return [];
    }
    const accounts = await ContractorProjectAccount.findAll({
      where: {
        project_id: { [Op.in]: assignedProjectIds },
        status: 'active',
      },
      attributes: ['contractor_id'],
    });
    const contractorIds = Array.from(new Set(accounts.map((a) => a.contractor_id)));
    if (contractorIds.length === 0) {
      return [];
    }
    return Contractor.findAll({
      where: { ...baseWhere, id: { [Op.in]: contractorIds } },
      order: [['name', 'ASC']],
    });
  }
  return Contractor.findAll({ where: baseWhere, order: [['name', 'ASC']] });
}

export async function getContractorWithSummary(
  contractorId: number,
  actor?: ScopeActor,
  companyId?: number,
) {
  const contractor = await Contractor.findByPk(contractorId);
  if (!contractor || (companyId && contractor.company_id !== companyId)) {
    throw AppError.notFound('المقاول غير موجود');
  }

  const accountWhere: Record<string, unknown> = { contractor_id: contractorId };
  if (actor?.role === 'supervisor') {
    const assignedProjectIds = await getSupervisorProjectIds(actor.id);
    if (assignedProjectIds.length === 0) {
      throw AppError.forbidden('لا توجد مشاريع مخصصة لحسابك لعرض المقاولين');
    }
    accountWhere.project_id = { [Op.in]: assignedProjectIds };
  }

  const accounts = await ContractorProjectAccount.findAll({
    where: accountWhere,
    order: [['id', 'ASC']],
  });

  if (actor?.role === 'supervisor' && accounts.length === 0) {
    throw AppError.forbidden('هذا المقاول غير مرتبط بأي مشروع مخصص لك');
  }

  const projectStatements: ContractorAccountStatement[] = [];
  let totalAgreed = new Decimal(0);
  let totalExecuted = new Decimal(0);
  let totalNetPaid = new Decimal(0);
  let totalPendingCheques = new Decimal(0);
  let totalRemainingFromAgreement = new Decimal(0);
  let totalAvailableToPay = new Decimal(0);
  let totalDueForExecutedWork = new Decimal(0);

  for (const acc of accounts) {
    const st = await computeContractorAccountStatement(acc.id);
    projectStatements.push(st);
    totalAgreed = totalAgreed.plus(toDecimal(st.currentAgreedAmount));
    totalExecuted = totalExecuted.plus(toDecimal(st.executedWorkAmount));
    totalNetPaid = totalNetPaid.plus(toDecimal(st.netPaid));
    totalPendingCheques = totalPendingCheques.plus(toDecimal(st.pendingCheques));
    totalRemainingFromAgreement = totalRemainingFromAgreement.plus(
      toDecimal(st.remainingFromAgreement),
    );
    totalAvailableToPay = totalAvailableToPay.plus(toDecimal(st.availableToPay));
    totalDueForExecutedWork = totalDueForExecutedWork.plus(toDecimal(st.dueForExecutedWork));
  }

  return {
    contractor,
    projectAccounts: projectStatements,
    summary: {
      totalAgreedAmount: formatMoney(totalAgreed),
      totalExecutedWorkAmount: formatMoney(totalExecuted),
      totalNetPaid: formatMoney(totalNetPaid),
      totalPendingCheques: formatMoney(totalPendingCheques),
      totalRemainingFromAgreement: formatMoney(totalRemainingFromAgreement),
      totalAvailableToPay: formatMoney(totalAvailableToPay),
      totalDueForExecutedWork: formatMoney(totalDueForExecutedWork),
    },
  };
}

export async function updateContractor(
  contractorId: number,
  input: { name?: string; phone?: string | null; referenceNo?: string | null; isActive?: boolean },
  companyId?: number,
) {
  const contractor = await Contractor.findByPk(contractorId);
  if (!contractor || (companyId && contractor.company_id !== companyId)) {
    throw AppError.notFound('المقاول غير موجود');
  }
  if (input.name !== undefined) contractor.name = input.name;
  if (input.phone !== undefined) contractor.phone = input.phone;
  if (input.referenceNo !== undefined) contractor.reference_no = input.referenceNo;
  if (input.isActive !== undefined) contractor.is_active = input.isActive;
  await contractor.save();
  return contractor;
}

export async function createContractorProjectAccount(
  input: {
    contractorId: number;
    projectId: number;
    expenseCategoryId?: number | null;
    agreementMode?: AgreementMode;
    originalAgreedAmount?: string;
    openingPaidAmount?: string;
    openingPaidNote?: string | null;
    openingPaidAsOf?: string | null;
    agreedOn: string;
    workDescription: string;
    agreementReference?: string | null;
  },
  companyId?: number,
) {
  const agreementMode: AgreementMode = input.agreementMode ?? 'fixed';
  const openingPaid = toDecimal(input.openingPaidAmount || '0.00');
  const originalAgreed = toDecimal(input.originalAgreedAmount ?? '0.00');
  if (agreementMode === 'fixed' && openingPaid.greaterThan(originalAgreed)) {
    throw AppError.unprocessable(
      ErrorCodes.VALIDATION_ERROR,
      'لا يمكن أن يتجاوز المدفوع السابق قيمة الاتفاق الأصلية',
    );
  }

  const categoryId = input.expenseCategoryId ?? null;
  const [contractor, project, category] = await Promise.all([
    Contractor.findByPk(input.contractorId),
    Project.findByPk(input.projectId),
    categoryId ? ExpenseCategory.findByPk(categoryId) : Promise.resolve(null),
  ]);
  if (!contractor || (companyId && contractor.company_id !== companyId)) {
    throw AppError.notFound('المقاول غير موجود');
  }
  if (!project || (companyId && project.company_id !== companyId)) {
    throw AppError.notFound('المشروع غير موجود');
  }
  if (contractor.company_id !== project.company_id) {
    throw AppError.forbidden('لا يمكن ربط مقاول بمشروع من شركة أخرى');
  }
  if (categoryId && (!category || (companyId && category.company_id !== companyId))) {
    throw AppError.notFound('بند المصروف المحدد غير موجود');
  }

  const existing = await ContractorProjectAccount.findOne({
    where: {
      contractor_id: input.contractorId,
      project_id: input.projectId,
      expense_category_id: categoryId,
    },
  });
  if (existing) {
    throw AppError.conflict(
      ErrorCodes.DUPLICATE_RECORD,
      categoryId
        ? 'يوجد للمقاول حساب اتفاق قائم بالفعل لهذا البند داخل المشروع'
        : 'يوجد للمقاول حساب اتفاق عام قائم بالفعل داخل هذا المشروع؛ حدد بندًا منفصلًا لفتح عقد إضافي',
    );
  }

  return ContractorProjectAccount.create({
    contractor_id: input.contractorId,
    project_id: input.projectId,
    expense_category_id: categoryId,
    agreement_mode: agreementMode,
    original_agreed_amount: formatMoney(originalAgreed),
    opening_paid_amount: formatMoney(openingPaid),
    opening_paid_note: input.openingPaidNote ?? null,
    opening_paid_as_of: input.openingPaidAsOf ?? null,
    agreed_on: input.agreedOn,
    work_description: input.workDescription,
    agreement_reference: input.agreementReference ?? null,
    status: 'active',
  });
}

export async function addContractorAccountAdjustment(
  accountId: number,
  actorUserId: number,
  input: {
    adjustmentType: AdjustmentType;
    amount: string;
    effectiveDate: string;
    reason: string;
  },
) {
  return sequelize.transaction(async (transaction) => {
    const account = await ContractorProjectAccount.findByPk(accountId, {
      transaction,
      lock: Transaction.LOCK.UPDATE,
    });
    if (!account) {
      throw AppError.notFound('حساب المقاول في المشروع غير موجود');
    }

    if (input.adjustmentType === 'decrease') {
      const statement = await computeContractorAccountStatement(accountId, { transaction });
      const committedAmount = toDecimal(statement.netPaid).plus(toDecimal(statement.pendingCheques));
      const newAgreed = toDecimal(statement.currentAgreedAmount).minus(toDecimal(input.amount));
      if (newAgreed.lessThan(0) || newAgreed.lessThan(committedAmount)) {
        throw AppError.unprocessable(
          ErrorCodes.VALIDATION_ERROR,
          'لا يمكن تخفيض قيمة الاتفاق إلى أقل من مجموع المدفوع والشيكات المعلقة',
          {
            currentAgreedAmount: statement.currentAgreedAmount,
            committedAmount: formatMoney(committedAmount),
          },
        );
      }
    }

    const adjustment = await ContractorAccountAdjustment.create(
      {
        account_id: accountId,
        adjustment_type: input.adjustmentType,
        amount: input.amount,
        effective_date: input.effectiveDate,
        reason: input.reason,
        recorded_by: actorUserId,
      },
      { transaction },
    );

    await AuditEvent.create(
      {
        entity_type: 'contractor_project_account',
        entity_id: accountId,
        action: `adjustment_${input.adjustmentType}`,
        actor_user_id: actorUserId,
        reason: input.reason,
        metadata: { amount: input.amount, effectiveDate: input.effectiveDate },
      },
      { transaction },
    );

    const statement = await computeContractorAccountStatement(accountId, { transaction });
    return { adjustment, statement };
  });
}
