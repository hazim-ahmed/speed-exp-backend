import Decimal from 'decimal.js';
import { Op, Transaction } from 'sequelize';
import { sequelize } from '../config/database';
import { redisCache } from '../config/redis';
import { AppError } from '../errors/AppError';
import { ErrorCodes } from '../errors/errorCodes';
import {
  AuditEvent,
  CashCustody,
  CashMovement,
  Cheque,
  ChequeEvent,
  ContractorProjectAccount,
  ExpenseCategory,
  Project,
  ProjectCostEntry,
  ProjectCostType,
  ProjectRevenue,
  User,
  Voucher,
  VoucherLine,
} from '../models';
import { formatMoney, toDecimal } from '../utils/decimal';
import {
  computeContractorAccountStatement,
  ContractorAccountStatement,
  resolveChequeStatusAsOf,
} from './contractorService';

export async function createProjectRevenue(
  projectId: number,
  actorUserId: number,
  input: {
    clientName: string;
    amount: string;
    effectiveDate: string;
    referenceNo?: string | null;
    description?: string | null;
    relatedEntryId?: number | null;
  },
  companyId?: number,
) {
  const created = await sequelize.transaction(async (transaction) => {
    const project = await Project.findByPk(projectId, { transaction });
    if (!project || (companyId && project.company_id !== companyId)) {
      throw AppError.notFound('المشروع غير موجود');
    }

    const amountDec = toDecimal(input.amount);
    if (input.relatedEntryId) {
      const related = await ProjectRevenue.findByPk(input.relatedEntryId, {
        transaction,
        lock: Transaction.LOCK.UPDATE,
      });
      if (!related || related.project_id !== projectId || related.status !== 'active') {
        throw AppError.badRequest(
          ErrorCodes.INVALID_LINE_ASSOCIATION,
          'سجل الإيراد المرتبط غير موجود أو غير نشط ضمن هذا المشروع',
        );
      }
      if (related.related_entry_id !== null) {
        throw AppError.badRequest(
          ErrorCodes.INVALID_LINE_ASSOCIATION,
          'لا يمكن ربط التصحيح بسجل تصحيح آخر؛ اربطه بسجل الإيراد الأصلي',
        );
      }
      if (amountDec.isNegative()) {
        const existingCorrections = await ProjectRevenue.findAll({
          where: { related_entry_id: related.id, status: 'active' },
          transaction,
        });
        let netRemaining = toDecimal(related.amount);
        for (const corr of existingCorrections) {
          netRemaining = netRemaining.plus(toDecimal(corr.amount));
        }
        if (netRemaining.plus(amountDec).isNegative()) {
          throw AppError.unprocessable(
            ErrorCodes.EXCEEDS_REVERSIBLE_AMOUNT,
            `مبلغ التخفيض يتجاوز صافي الإيراد القابل للتصحيح (${formatMoney(netRemaining)})`,
          );
        }
      }
    } else if (amountDec.lessThanOrEqualTo(0)) {
      throw AppError.badRequest(
        ErrorCodes.VALIDATION_ERROR,
        'الإيراد الجديد يجب أن يكون موجبًا؛ المبالغ السالبة تُسجل كتصحيح مرتبط بسجل إيراد قائم',
      );
    }

    const entry = await ProjectRevenue.create(
      {
        project_id: projectId,
        client_name: input.clientName,
        amount: input.amount,
        effective_date: input.effectiveDate,
        reference_no: input.referenceNo ?? null,
        description: input.description ?? null,
        status: 'active',
        related_entry_id: input.relatedEntryId ?? null,
        created_by: actorUserId,
      },
      { transaction },
    );

    await AuditEvent.create(
      {
        entity_type: 'project_revenue',
        entity_id: entry.id,
        action: input.relatedEntryId ? 'corrected' : 'created',
        actor_user_id: actorUserId,
        metadata: {
          projectId,
          amount: input.amount,
          effectiveDate: input.effectiveDate,
          relatedEntryId: input.relatedEntryId ?? null,
        },
      },
      { transaction },
    );

    return entry;
  });

  await redisCache.invalidateAllAccounting();
  return created;
}

export async function listProjectRevenues(projectId: number, companyId?: number) {
  const project = await Project.findByPk(projectId);
  if (!project || (companyId && project.company_id !== companyId)) {
    throw AppError.notFound('المشروع غير موجود');
  }
  return ProjectRevenue.findAll({
    where: { project_id: projectId },
    order: [
      ['effective_date', 'ASC'],
      ['id', 'ASC'],
    ],
  });
}

export async function createProjectCostEntry(
  projectId: number,
  actorUserId: number,
  input: {
    costType: ProjectCostType;
    contractorAccountId?: number | null;
    expenseCategoryId?: number | null;
    amount: string;
    effectiveDate: string;
    referenceNo?: string | null;
    description?: string | null;
    relatedEntryId?: number | null;
  },
  companyId?: number,
) {
  const created = await sequelize.transaction(async (transaction) => {
    const project = await Project.findByPk(projectId, { transaction });
    if (!project || (companyId && project.company_id !== companyId)) {
      throw AppError.notFound('المشروع غير موجود');
    }

    let resolvedCategoryId = input.expenseCategoryId ?? null;
    if (input.costType === 'contractor_work') {
      if (!input.contractorAccountId) {
        throw AppError.badRequest(
          ErrorCodes.INVALID_LINE_ASSOCIATION,
          'قيمة العمل المنفذ للمقاول تتطلب تحديد حساب المقاول داخل المشروع',
        );
      }
      const account = await ContractorProjectAccount.findByPk(input.contractorAccountId, {
        transaction,
      });
      if (!account || account.project_id !== projectId) {
        throw AppError.badRequest(
          ErrorCodes.INVALID_LINE_ASSOCIATION,
          'حساب المقاول المحدد لا ينتمي لهذا المشروع',
        );
      }
      if (resolvedCategoryId) {
        const cat = await ExpenseCategory.findByPk(resolvedCategoryId, { transaction });
        if (!cat) throw AppError.notFound('بند المصروف غير موجود');
      } else {
        resolvedCategoryId = account.expense_category_id ?? null;
      }
    } else {
      if (input.contractorAccountId) {
        throw AppError.badRequest(
          ErrorCodes.INVALID_LINE_ASSOCIATION,
          'المصروف المباشر لا يرتبط بحساب مقاول',
        );
      }
      if (resolvedCategoryId) {
        const cat = await ExpenseCategory.findByPk(resolvedCategoryId, { transaction });
        if (!cat) throw AppError.notFound('بند المصروف غير موجود');
      }
    }

    const amountDec = toDecimal(input.amount);
    if (input.relatedEntryId) {
      const related = await ProjectCostEntry.findByPk(input.relatedEntryId, {
        transaction,
        lock: Transaction.LOCK.UPDATE,
      });
      if (!related || related.project_id !== projectId || related.status !== 'active') {
        throw AppError.badRequest(
          ErrorCodes.INVALID_LINE_ASSOCIATION,
          'سجل التكلفة المرتبط غير موجود أو غير نشط ضمن هذا المشروع',
        );
      }
      if (related.related_entry_id !== null) {
        throw AppError.badRequest(
          ErrorCodes.INVALID_LINE_ASSOCIATION,
          'لا يمكن ربط التصحيح بسجل تصحيح آخر؛ اربطه بسجل التكلفة الأصلي',
        );
      }
      if (related.cost_type !== input.costType) {
        throw AppError.badRequest(
          ErrorCodes.INVALID_LINE_ASSOCIATION,
          'نوع سجل التصحيح يجب أن يطابق نوع سجل التكلفة الأصلي',
        );
      }
      if (
        input.costType === 'contractor_work' &&
        related.contractor_account_id !== input.contractorAccountId
      ) {
        throw AppError.badRequest(
          ErrorCodes.INVALID_LINE_ASSOCIATION,
          'حساب المقاول في التصحيح يجب أن يطابق حساب المقاول في السجل الأصلي',
        );
      }
      if (amountDec.isNegative()) {
        const existingCorrections = await ProjectCostEntry.findAll({
          where: { related_entry_id: related.id, status: 'active' },
          transaction,
        });
        let netRemaining = toDecimal(related.amount);
        for (const corr of existingCorrections) {
          netRemaining = netRemaining.plus(toDecimal(corr.amount));
        }
        if (netRemaining.plus(amountDec).isNegative()) {
          throw AppError.unprocessable(
            ErrorCodes.EXCEEDS_REVERSIBLE_AMOUNT,
            `مبلغ التخفيض يتجاوز صافي التكلفة القابل للتصحيح (${formatMoney(netRemaining)})`,
          );
        }
      }
    } else if (amountDec.lessThanOrEqualTo(0)) {
      throw AppError.badRequest(
        ErrorCodes.VALIDATION_ERROR,
        'سجل التكلفة الجديد يجب أن يكون موجبًا؛ التصحيح السالب يُربط بسجل تكلفة قائم',
      );
    }

    const entry = await ProjectCostEntry.create(
      {
        project_id: projectId,
        contractor_account_id:
          input.costType === 'contractor_work' ? input.contractorAccountId! : null,
        expense_category_id: resolvedCategoryId,
        cost_type: input.costType,
        amount: input.amount,
        effective_date: input.effectiveDate,
        reference_no: input.referenceNo ?? null,
        description: input.description ?? null,
        status: 'active',
        related_entry_id: input.relatedEntryId ?? null,
        created_by: actorUserId,
      },
      { transaction },
    );

    await AuditEvent.create(
      {
        entity_type: 'project_cost_entry',
        entity_id: entry.id,
        action: input.relatedEntryId ? 'corrected' : 'created',
        actor_user_id: actorUserId,
        metadata: {
          projectId,
          costType: input.costType,
          contractorAccountId:
            input.costType === 'contractor_work' ? input.contractorAccountId! : null,
          amount: input.amount,
          effectiveDate: input.effectiveDate,
          relatedEntryId: input.relatedEntryId ?? null,
        },
      },
      { transaction },
    );

    return entry;
  });

  await redisCache.invalidateAllAccounting();
  return created;
}

export async function listProjectCostEntries(projectId: number, companyId?: number) {
  const project = await Project.findByPk(projectId);
  if (!project || (companyId && project.company_id !== companyId)) {
    throw AppError.notFound('المشروع غير موجود');
  }
  return ProjectCostEntry.findAll({
    where: { project_id: projectId },
    include: [
      { model: ContractorProjectAccount, as: 'contractorAccount', required: false },
      { model: ExpenseCategory, as: 'expenseCategory', required: false },
    ],
    order: [
      ['effective_date', 'ASC'],
      ['id', 'ASC'],
    ],
  });
}

export async function getProjectPnlReport(
  projectId: number,
  asOfDate?: string,
  companyId?: number,
) {
  const project = await Project.findByPk(projectId);
  if (!project || (companyId && project.company_id !== companyId)) {
    throw AppError.notFound('المشروع غير موجود');
  }

  // 1. Net recognized revenue up to asOfDate (by effective_date)
  const revWhere: Record<string, unknown> = {
    project_id: projectId,
    status: 'active',
  };
  if (asOfDate) {
    revWhere.effective_date = { [Op.lte]: asOfDate };
  }
  const revenues = await ProjectRevenue.findAll({ where: revWhere });
  let netRecognizedRevenue = new Decimal(0);
  for (const rev of revenues) {
    netRecognizedRevenue = netRecognizedRevenue.plus(toDecimal(rev.amount));
  }

  // 2. Net recognized costs up to asOfDate (by effective_date)
  const costWhere: Record<string, unknown> = {
    project_id: projectId,
    status: 'active',
  };
  if (asOfDate) {
    costWhere.effective_date = { [Op.lte]: asOfDate };
  }
  const costEntries = await ProjectCostEntry.findAll({
    where: costWhere,
    include: [{ model: ExpenseCategory, as: 'expenseCategory', required: false }],
  });
  let contractorWorkCost = new Decimal(0);
  let directExpenseCost = new Decimal(0);
  const categoryMap = new Map<
    string,
    {
      expenseCategoryId: number | null;
      expenseCategoryName: string;
      recognizedCost: Decimal;
      paidAmount: Decimal;
      pendingCheques: Decimal;
    }
  >();
  const ensureCatBucket = (catId: number | null, catName?: string | null) => {
    const key = catId === null ? 'uncategorized' : String(catId);
    let bucket = categoryMap.get(key);
    if (!bucket) {
      bucket = {
        expenseCategoryId: catId,
        expenseCategoryName: catName?.trim() || 'غير مصنف',
        recognizedCost: new Decimal(0),
        paidAmount: new Decimal(0),
        pendingCheques: new Decimal(0),
      };
      categoryMap.set(key, bucket);
    } else if (catName && bucket.expenseCategoryName === 'غير مصنف') {
      bucket.expenseCategoryName = catName.trim();
    }
    return bucket;
  };

  for (const c of costEntries) {
    const amt = toDecimal(c.amount);
    if (c.cost_type === 'contractor_work') {
      contractorWorkCost = contractorWorkCost.plus(amt);
    } else {
      directExpenseCost = directExpenseCost.plus(amt);
    }
    const cat = (c as ProjectCostEntry & { expenseCategory?: ExpenseCategory | null })
      .expenseCategory;
    ensureCatBucket(c.expense_category_id ?? null, cat?.name).recognizedCost = ensureCatBucket(
      c.expense_category_id ?? null,
      cat?.name,
    ).recognizedCost.plus(amt);
  }
  const totalRecognizedCosts = contractorWorkCost.plus(directExpenseCost);
  const projectResult = netRecognizedRevenue.minus(totalRecognizedCosts);

  // 3. Independent cash-flow / collections / payments / pending cheques up to asOfDate
  const projectLines = await VoucherLine.findAll({
    where: { project_id: projectId },
    include: [
      { model: ExpenseCategory, as: 'expenseCategory', required: false },
      {
        model: ContractorProjectAccount,
        as: 'contractorAccount',
        required: false,
        include: [{ model: ExpenseCategory, as: 'expenseCategory', required: false }],
      },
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
  });

  let totalCollected = new Decimal(0);
  let totalDirectExpensesPaid = new Decimal(0);
  let pendingClientCheques = new Decimal(0);
  let pendingDirectExpenseCheques = new Decimal(0);

  for (const line of projectLines) {
    const voucher = (
      line as VoucherLine & {
        voucher: Voucher & {
          cheque?: (Cheque & { events?: ChequeEvent[] }) | null;
        };
      }
    ).voucher;

    // Exclude internal custody transfers explicitly
    if (voucher.purpose === 'custody_funding' || voucher.purpose === 'custody_return') {
      continue;
    }

    const lineAmt = toDecimal(line.amount);

    const getMoneyStatusUpToDate = (): 'paid' | 'pending' | 'none' => {
      if (voucher.payment_method === 'cash') {
        if (!asOfDate || voucher.voucher_date <= asOfDate) return 'paid';
        return 'none';
      }
      if (voucher.payment_method === 'bank_transfer') {
        const execDate = voucher.bank_execution_date || voucher.voucher_date;
        if (!asOfDate || execDate <= asOfDate) return 'paid';
        return 'none';
      }
      if (voucher.payment_method === 'cheque' && voucher.cheque) {
        const effectiveStatus = resolveChequeStatusAsOf(voucher.cheque, asOfDate);
        if (effectiveStatus === 'cleared') return 'paid';
        if (effectiveStatus === 'delivered') return 'pending';
        return 'none';
      }
      return 'none';
    };

    const status = getMoneyStatusUpToDate();

    if (voucher.purpose === 'client_receipt' && voucher.direction === 'receipt') {
      if (status === 'paid') totalCollected = totalCollected.plus(lineAmt);
      if (status === 'pending') pendingClientCheques = pendingClientCheques.plus(lineAmt);
    } else if (voucher.purpose === 'direct_expense' && voucher.direction === 'disbursement') {
      if (status === 'paid') totalDirectExpensesPaid = totalDirectExpensesPaid.plus(lineAmt);
      if (status === 'pending') pendingDirectExpenseCheques = pendingDirectExpenseCheques.plus(lineAmt);
    } else if (voucher.purpose === 'correction') {
      // If correction reverses a client receipt or direct expense
      if (line.revenue_entry_id || (voucher.direction === 'disbursement' && !line.contractor_account_id)) {
        if (status === 'paid') totalCollected = totalCollected.minus(lineAmt);
      } else if (line.cost_entry_id && !line.contractor_account_id && voucher.direction === 'receipt') {
        if (status === 'paid') totalDirectExpensesPaid = totalDirectExpensesPaid.minus(lineAmt);
      }
    }

    // Category spending breakdown (direct expenses + contractor payments + other disbursements)
    const hydratedLine = line as VoucherLine & {
      expenseCategory?: ExpenseCategory | null;
      contractorAccount?: (ContractorProjectAccount & {
        expenseCategory?: ExpenseCategory | null;
      }) | null;
    };
    const catId =
      line.expense_category_id ?? hydratedLine.contractorAccount?.expense_category_id ?? null;
    const catName =
      hydratedLine.expenseCategory?.name ??
      hydratedLine.contractorAccount?.expenseCategory?.name ??
      null;

    if (
      voucher.direction === 'disbursement' &&
      (voucher.purpose === 'direct_expense' ||
        voucher.purpose === 'contractor_payment' ||
        voucher.purpose === 'other')
    ) {
      const bucket = ensureCatBucket(catId, catName);
      if (status === 'paid') bucket.paidAmount = bucket.paidAmount.plus(lineAmt);
      if (status === 'pending') bucket.pendingCheques = bucket.pendingCheques.plus(lineAmt);
    } else if (
      voucher.purpose === 'correction' &&
      voucher.direction === 'receipt' &&
      !line.revenue_entry_id &&
      status === 'paid'
    ) {
      const bucket = ensureCatBucket(catId, catName);
      bucket.paidAmount = bucket.paidAmount.minus(lineAmt);
    }
  }

  // 4. Contractor statements inside this project
  const accounts = await ContractorProjectAccount.findAll({
    where: { project_id: projectId },
    order: [['id', 'ASC']],
  });

  const contractors: ContractorAccountStatement[] = [];
  let totalContractorsPaid = new Decimal(0);
  let totalContractorsPendingCheques = new Decimal(0);
  let totalContractorsRemainingFromAgreement = new Decimal(0);
  let totalContractorsDueForExecutedWork = new Decimal(0);

  for (const acc of accounts) {
    const st = await computeContractorAccountStatement(acc.id, { asOfDate });
    contractors.push(st);
    totalContractorsPaid = totalContractorsPaid.plus(toDecimal(st.netPaid));
    totalContractorsPendingCheques = totalContractorsPendingCheques.plus(
      toDecimal(st.pendingCheques),
    );
    totalContractorsRemainingFromAgreement = totalContractorsRemainingFromAgreement.plus(
      toDecimal(st.remainingFromAgreement),
    );
    totalContractorsDueForExecutedWork = totalContractorsDueForExecutedWork.plus(
      toDecimal(st.dueForExecutedWork),
    );
  }

  const remainingToCollect = netRecognizedRevenue.minus(totalCollected);
  const totalPaid = totalContractorsPaid.plus(totalDirectExpensesPaid);
  const totalPendingCheques = totalContractorsPendingCheques.plus(pendingDirectExpenseCheques);

  return {
    project: {
      id: project.id,
      costCenterCode: project.cost_center_code,
      name: project.name,
      status: project.status,
    },
    asOfDate: asOfDate ?? null,
    // Accounting P&L (Recognized Revenues - Recognized Costs)
    profitAndLoss: {
      netRecognizedRevenue: formatMoney(netRecognizedRevenue),
      contractorWorkCost: formatMoney(contractorWorkCost),
      directExpenseCost: formatMoney(directExpenseCost),
      totalRecognizedCosts: formatMoney(totalRecognizedCosts),
      projectResult: formatMoney(projectResult),
      resultType: projectResult.greaterThan(0)
        ? 'profit'
        : projectResult.lessThan(0)
          ? 'loss'
          : 'breakeven',
    },
    // Cash Flow & Balances (Independent from P&L)
    cashFlowSummary: {
      totalCollected: formatMoney(totalCollected),
      remainingToCollect: formatMoney(remainingToCollect),
      pendingClientCheques: formatMoney(pendingClientCheques),
      totalContractorsPaid: formatMoney(totalContractorsPaid),
      totalDirectExpensesPaid: formatMoney(totalDirectExpensesPaid),
      totalPaid: formatMoney(totalPaid),
      totalPendingCheques: formatMoney(totalPendingCheques),
      totalContractorsRemainingFromAgreement: formatMoney(totalContractorsRemainingFromAgreement),
      totalContractorsDueForExecutedWork: formatMoney(totalContractorsDueForExecutedWork),
    },
    contractors,
    categoryBreakdown: Array.from(categoryMap.values())
      .sort((a, b) => {
        const totalB = b.paidAmount.plus(b.recognizedCost);
        const totalA = a.paidAmount.plus(a.recognizedCost);
        return totalB.comparedTo(totalA);
      })
      .map((item) => ({
        expenseCategoryId: item.expenseCategoryId,
        expenseCategoryName: item.expenseCategoryName,
        recognizedCost: formatMoney(item.recognizedCost),
        paidAmount: formatMoney(item.paidAmount),
        pendingCheques: formatMoney(item.pendingCheques),
      })),
  };
}

async function sumCustodyMovements(custodyId: number, asOfDate?: string) {
  const where: Record<string, unknown> = { custody_id: custodyId };
  if (asOfDate) {
    where.effective_date = { [Op.lte]: asOfDate };
  }
  const movements = await CashMovement.findAll({ where });

  let inflow = new Decimal(0);
  let outflow = new Decimal(0);
  for (const m of movements) {
    const amt = toDecimal(m.amount);
    if (m.movement_type === 'opening' || m.movement_type === 'inflow') {
      inflow = inflow.plus(amt);
    } else if (m.movement_type === 'outflow') {
      outflow = outflow.plus(amt);
    }
  }
  return {
    inflow,
    outflow,
    balance: inflow.minus(outflow),
  };
}

export async function getExecutiveOverview(asOfDate?: string, companyId?: number) {
  const custodies = await CashCustody.findAll({
    where: companyId ? { company_id: companyId } : undefined,
    include: [
      {
        model: User,
        as: 'holder',
        attributes: ['id', 'full_name', 'login_name', 'role', 'supervisor_code'],
      },
    ],
    order: [['id', 'ASC']],
  });

  let treasuryInflow = new Decimal(0);
  let treasuryOutflow = new Decimal(0);
  let treasuryBalance = new Decimal(0);

  const custodyByUserId = new Map<number, CashCustody>();
  for (const custody of custodies) {
    custodyByUserId.set(custody.holder_user_id, custody);
    const holder = (custody as CashCustody & {
      holder?: User & { supervisor_code?: string | null };
    }).holder;
    if (holder && (holder.role === 'treasury' || holder.role === 'admin')) {
      const totals = await sumCustodyMovements(custody.id, asOfDate);
      treasuryInflow = treasuryInflow.plus(totals.inflow);
      treasuryOutflow = treasuryOutflow.plus(totals.outflow);
      treasuryBalance = treasuryBalance.plus(totals.balance);
    }
  }

  const supervisorUsers = await User.findAll({
    where: { role: 'supervisor' },
    attributes: ['id', 'full_name', 'login_name', 'role', 'supervisor_code'],
    order: [['id', 'ASC']],
  });

  const supervisorsSummary = [];
  for (const sup of supervisorUsers) {
    const supUser = sup as User & { supervisor_code?: string | null };
    const custody = custodyByUserId.get(sup.id) ?? null;
    const totals = custody
      ? await sumCustodyMovements(custody.id, asOfDate)
      : { inflow: new Decimal(0), outflow: new Decimal(0), balance: new Decimal(0) };

    supervisorsSummary.push({
      userId: sup.id,
      custodyId: custody?.id ?? null,
      custodyName: custody?.name ?? null,
      name: sup.full_name,
      loginName: sup.login_name,
      role: sup.role,
      supervisorCode: supUser.supervisor_code ?? null,
      currentBalance: formatMoney(totals.balance),
      totalSpent: formatMoney(totals.outflow),
      totalFunded: formatMoney(totals.inflow),
    });
  }

  const projects = await Project.findAll({
    where: companyId ? { company_id: companyId } : undefined,
    order: [['id', 'ASC']],
  });
  let totalNetRevenue = new Decimal(0);
  let totalRecognizedCosts = new Decimal(0);
  let totalPaid = new Decimal(0);

  let totalAgreed = new Decimal(0);
  let totalNetPaid = new Decimal(0);
  let totalPendingCheques = new Decimal(0);
  let totalRemaining = new Decimal(0);

  for (const project of projects) {
    const pnl = await getProjectPnlReport(project.id, asOfDate);
    totalNetRevenue = totalNetRevenue.plus(toDecimal(pnl.profitAndLoss.netRecognizedRevenue));
    totalRecognizedCosts = totalRecognizedCosts.plus(
      toDecimal(pnl.profitAndLoss.totalRecognizedCosts),
    );
    totalPaid = totalPaid.plus(toDecimal(pnl.cashFlowSummary.totalPaid));

    for (const c of pnl.contractors) {
      totalAgreed = totalAgreed.plus(toDecimal(c.currentAgreedAmount));
      totalNetPaid = totalNetPaid.plus(toDecimal(c.netPaid));
      totalPendingCheques = totalPendingCheques.plus(toDecimal(c.pendingCheques));
      totalRemaining = totalRemaining.plus(toDecimal(c.remainingFromAgreement));
    }
  }

  return {
    asOfDate: asOfDate ?? null,
    treasurySummary: {
      balance: formatMoney(treasuryBalance),
      totalInflow: formatMoney(treasuryInflow),
      totalOutflow: formatMoney(treasuryOutflow),
    },
    supervisorsSummary,
    projectsSummary: {
      count: projects.length,
      totalNetRevenue: formatMoney(totalNetRevenue),
      totalRecognizedCosts: formatMoney(totalRecognizedCosts),
      totalPaid: formatMoney(totalPaid),
    },
    contractorsSummary: {
      totalAgreed: formatMoney(totalAgreed),
      totalNetPaid: formatMoney(totalNetPaid),
      totalPendingCheques: formatMoney(totalPendingCheques),
      totalRemaining: formatMoney(totalRemaining),
    },
  };
}
