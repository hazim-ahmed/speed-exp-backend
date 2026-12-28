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
  ContractorExtract,
  ContractorProjectAccount,
  DisbursementOrder,
  ExpenseCategory,
  Project,
  ProjectCostEntry,
  ProjectCostType,
  ProjectRevenue,
  User,
  UserCompany,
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
        company_id: project.company_id,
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
      if (!input.relatedEntryId) {
        const activeExtractsCount = await ContractorExtract.count({
          where: {
            contractor_account_id: account.id,
            status: { [Op.notIn]: ['cancelled', 'rejected'] },
          },
          transaction,
        });
        if (activeExtractsCount > 0) {
          throw AppError.conflict(
            ErrorCodes.CONFLICT,
            'هذا المقاول يستخدم نظام المستخلصات؛ يتم إثبات تكلفة الأعمال المنفذة تلقائيًا عند إصدار المستخلص (أو يمكنك إدخال تعديل مرتبط بسجل تكلفة قائم)',
          );
        }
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
        extract_id: null,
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
        company_id: project.company_id,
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

type MoneyStatus = 'paid' | 'pending' | 'none';

interface CategoryBucket {
  expenseCategoryId: number | null;
  expenseCategoryName: string;
  contractedAmount: Decimal;
  recognizedCost: Decimal;
  directPaidAmount: Decimal;
  contractorsPaidAmount: Decimal;
  pendingCheques: Decimal;
  openDisbursementOrders: Decimal;
  contractorsCount: number;
}

interface SpendRow {
  line: VoucherLine;
  voucher: Voucher;
  categoryId: number | null;
  moneyStatus: MoneyStatus;
}

const UNCATEGORIZED_KEY = 'uncategorized';

function toCategoryKey(categoryId: number | null): string {
  return categoryId === null ? UNCATEGORIZED_KEY : String(categoryId);
}

function createCategoryBucket(
  categoryId: number | null,
  categoryName?: string | null,
): CategoryBucket {
  return {
    expenseCategoryId: categoryId,
    expenseCategoryName: categoryName?.trim() || 'غير مصنف',
    contractedAmount: new Decimal(0),
    recognizedCost: new Decimal(0),
    directPaidAmount: new Decimal(0),
    contractorsPaidAmount: new Decimal(0),
    pendingCheques: new Decimal(0),
    openDisbursementOrders: new Decimal(0),
    contractorsCount: 0,
  };
}

function toCategoryDto(bucket: CategoryBucket, totalPaid: Decimal) {
  const paidAmount = bucket.directPaidAmount.plus(bucket.contractorsPaidAmount);
  return {
    expenseCategoryId: bucket.expenseCategoryId,
    expenseCategoryName: bucket.expenseCategoryName,
    contractedAmount: formatMoney(bucket.contractedAmount),
    recognizedCost: formatMoney(bucket.recognizedCost),
    incurredCost: formatMoney(bucket.recognizedCost),
    directPaidAmount: formatMoney(bucket.directPaidAmount),
    contractorsPaidAmount: formatMoney(bucket.contractorsPaidAmount),
    paidAmount: formatMoney(paidAmount),
    pendingCheques: formatMoney(bucket.pendingCheques),
    openDisbursementOrders: formatMoney(bucket.openDisbursementOrders),
    pendingCommitments: formatMoney(bucket.pendingCheques.plus(bucket.openDisbursementOrders)),
    unpaidIncurred: formatMoney(bucket.recognizedCost.minus(paidAmount)),
    remainingContractAmount: formatMoney(bucket.contractedAmount.minus(paidAmount)),
    shareOfPaidPercent: totalPaid.isZero()
      ? '0.00'
      : paidAmount.times(100).dividedBy(totalPaid).toFixed(2),
    contractorsCount: bucket.contractorsCount,
  };
}

async function collectProjectFinancials(project: Project, asOfDate?: string) {
  const projectId = project.id;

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

  const categoryMap = new Map<string, CategoryBucket>();
  const ensureCatBucket = (catId: number | null, catName?: string | null) => {
    const key = toCategoryKey(catId);
    let bucket = categoryMap.get(key);
    if (!bucket) {
      bucket = createCategoryBucket(catId, catName);
      categoryMap.set(key, bucket);
    } else if (catName && bucket.expenseCategoryName === 'غير مصنف') {
      bucket.expenseCategoryName = catName.trim();
    }
    return bucket;
  };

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
    order: [
      ['effective_date', 'ASC'],
      ['id', 'ASC'],
    ],
  });
  let contractorWorkCost = new Decimal(0);
  let directExpenseCost = new Decimal(0);
  for (const c of costEntries) {
    const amt = toDecimal(c.amount);
    if (c.cost_type === 'contractor_work') {
      contractorWorkCost = contractorWorkCost.plus(amt);
    } else {
      directExpenseCost = directExpenseCost.plus(amt);
    }
    const cat = (c as ProjectCostEntry & { expenseCategory?: ExpenseCategory | null })
      .expenseCategory;
    const bucket = ensureCatBucket(c.expense_category_id ?? null, cat?.name);
    bucket.recognizedCost = bucket.recognizedCost.plus(amt);
  }
  const totalRecognizedCosts = contractorWorkCost.plus(directExpenseCost);
  const projectResult = netRecognizedRevenue.minus(totalRecognizedCosts);

  // 3. Contractor statements inside this project
  const accounts = await ContractorProjectAccount.findAll({
    where: { project_id: projectId, company_id: project.company_id },
    order: [['id', 'ASC']],
  });

  const contractors: ContractorAccountStatement[] = [];
  const accountCategoryById = new Map<number, number | null>();
  let totalContractorsPaid = new Decimal(0);
  let totalContractorsPendingCheques = new Decimal(0);
  let totalContractorsRemainingFromAgreement = new Decimal(0);
  let totalContractorsDueForExecutedWork = new Decimal(0);

  for (const acc of accounts) {
    const st = await computeContractorAccountStatement(acc.id, { asOfDate });
    contractors.push(st);
    accountCategoryById.set(acc.id, st.expenseCategoryId);

    const bucket = ensureCatBucket(st.expenseCategoryId, st.expenseCategoryName);
    bucket.contractorsCount += 1;
    bucket.contractedAmount = bucket.contractedAmount.plus(toDecimal(st.currentAgreedAmount));
    // Opening paid has no voucher line, so it is attributed to the account category.
    bucket.contractorsPaidAmount = bucket.contractorsPaidAmount.plus(
      toDecimal(st.openingPaidAmount),
    );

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

  // 4. Independent cash-flow / collections / payments / pending cheques up to asOfDate
  const accountIds = accounts.map((a) => a.id);
  const projectLines = await VoucherLine.findAll({
    where: accountIds.length
      ? {
          [Op.or]: [
            { project_id: projectId },
            { contractor_account_id: { [Op.in]: accountIds } },
          ],
        }
      : { project_id: projectId },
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
        where: { status: 'confirmed', company_id: project.company_id },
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
    order: [['id', 'ASC']],
  });

  let totalCollected = new Decimal(0);
  let totalDirectExpensesPaid = new Decimal(0);
  let pendingClientCheques = new Decimal(0);
  let pendingDirectExpenseCheques = new Decimal(0);
  const spendRows: SpendRow[] = [];

  // A correction of a correction must be classified by the voucher that started the chain.
  const lineById = new Map(projectLines.map((l) => [l.id, l as VoucherLine & { voucher: Voucher }]));
  const resolveRootPurpose = (line: VoucherLine & { voucher: Voucher }) => {
    let current = line;
    while (current.voucher.purpose === 'correction' && current.related_line_id) {
      const parent = lineById.get(current.related_line_id);
      if (!parent) break;
      current = parent;
    }
    return current.voucher.purpose;
  };

  for (const line of projectLines) {
    const hydratedLine = line as VoucherLine & {
      expenseCategory?: ExpenseCategory | null;
      contractorAccount?: (ContractorProjectAccount & {
        expenseCategory?: ExpenseCategory | null;
      }) | null;
      voucher: Voucher & {
        cheque?: (Cheque & { events?: ChequeEvent[] }) | null;
      };
    };
    const voucher = hydratedLine.voucher;

    // Exclude internal custody transfers explicitly
    if (voucher.purpose === 'custody_funding' || voucher.purpose === 'custody_return') {
      continue;
    }

    const lineAmt = toDecimal(line.amount);
    const afterAsOf = Boolean(asOfDate && voucher.voucher_date > asOfDate);

    const getMoneyStatusUpToDate = (): MoneyStatus => {
      if (voucher.payment_method === 'cash') {
        return afterAsOf ? 'none' : 'paid';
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

    let status = getMoneyStatusUpToDate();
    const categoryId =
      line.expense_category_id ?? hydratedLine.contractorAccount?.expense_category_id ?? null;
    const categoryName = line.expense_category_id
      ? hydratedLine.expenseCategory?.name
      : hydratedLine.contractorAccount?.expenseCategory?.name;
    const isContractorLine =
      line.contractor_account_id != null && accountCategoryById.has(line.contractor_account_id);
    let sign: 1 | -1 = 1;

    if (isContractorLine) {
      // Same rules as computeContractorAccountStatement so category totals match netPaid exactly.
      if (afterAsOf) continue;
      if (voucher.direction === 'receipt') {
        if (voucher.purpose !== 'correction' && line.related_line_id === null) continue;
        sign = -1;
        status = 'paid';
      }
    } else {
      if (line.project_id !== projectId) continue;
      if (voucher.purpose === 'client_receipt' && voucher.direction === 'receipt') {
        if (status === 'paid') totalCollected = totalCollected.plus(lineAmt);
        if (status === 'pending') pendingClientCheques = pendingClientCheques.plus(lineAmt);
        continue;
      }
      if (voucher.purpose === 'correction') {
        const rootPurpose = resolveRootPurpose(hydratedLine);
        const reversesClientReceipt =
          rootPurpose === 'client_receipt' ||
          (rootPurpose === 'correction' &&
            (Boolean(line.revenue_entry_id) ||
              (voucher.direction === 'disbursement' && !line.cost_entry_id)));
        if (reversesClientReceipt) {
          if (status === 'paid') {
            totalCollected =
              voucher.direction === 'receipt'
                ? totalCollected.plus(lineAmt)
                : totalCollected.minus(lineAmt);
          }
          continue;
        }
        if (voucher.direction === 'receipt') sign = -1;
      } else if (
        voucher.direction !== 'disbursement' ||
        (voucher.purpose !== 'direct_expense' &&
          voucher.purpose !== 'contractor_payment' &&
          voucher.purpose !== 'other')
      ) {
        continue;
      }
    }

    if (!afterAsOf || status !== 'none') {
      spendRows.push({ line, voucher, categoryId, moneyStatus: status });
    }
    if (status === 'none') continue;

    const bucket = ensureCatBucket(categoryId, categoryName);
    if (status === 'pending') {
      bucket.pendingCheques = bucket.pendingCheques.plus(lineAmt);
      if (!isContractorLine) {
        pendingDirectExpenseCheques = pendingDirectExpenseCheques.plus(lineAmt);
      }
    } else if (isContractorLine) {
      bucket.contractorsPaidAmount = bucket.contractorsPaidAmount.plus(lineAmt.times(sign));
    } else {
      bucket.directPaidAmount = bucket.directPaidAmount.plus(lineAmt.times(sign));
      totalDirectExpensesPaid = totalDirectExpensesPaid.plus(lineAmt.times(sign));
    }
  }

  // 5. Open disbursement orders committed against this project
  const orderWhere: Record<string, unknown> = {
    project_id: projectId,
    company_id: project.company_id,
  };
  if (asOfDate) {
    orderWhere.order_date = { [Op.lte]: asOfDate };
  }
  const disbursementOrders = await DisbursementOrder.findAll({
    where: orderWhere,
    include: [{ model: ExpenseCategory, as: 'expenseCategory', required: false }],
    order: [
      ['order_date', 'ASC'],
      ['id', 'ASC'],
    ],
  });
  for (const order of disbursementOrders) {
    if (order.status !== 'issued' && order.status !== 'partially_paid') continue;
    const cat = (order as DisbursementOrder & { expenseCategory?: ExpenseCategory | null })
      .expenseCategory;
    const bucket = ensureCatBucket(order.expense_category_id ?? null, cat?.name);
    bucket.openDisbursementOrders = bucket.openDisbursementOrders.plus(
      toDecimal(order.amount).minus(toDecimal(order.paid_amount)),
    );
  }

  const remainingToCollect = netRecognizedRevenue.minus(totalCollected);
  const totalPaid = totalContractorsPaid.plus(totalDirectExpensesPaid);
  const totalPendingCheques = totalContractorsPendingCheques.plus(pendingDirectExpenseCheques);

  const sortWeight = (b: CategoryBucket) =>
    Decimal.max(
      b.directPaidAmount.plus(b.contractorsPaidAmount),
      b.recognizedCost,
      b.contractedAmount,
    );

  const report = {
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
      .sort((a, b) => sortWeight(b).comparedTo(sortWeight(a)))
      .map((bucket) => toCategoryDto(bucket, totalPaid)),
  };

  return { report, totalPaid, costEntries, spendRows, disbursementOrders };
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
  const { report } = await collectProjectFinancials(project, asOfDate);
  return report;
}

export async function getProjectCategoryBreakdownDetail(
  projectId: number,
  categoryKey: string,
  asOfDate?: string,
  companyId?: number,
) {
  const project = await Project.findByPk(projectId);
  if (!project || (companyId && project.company_id !== companyId)) {
    throw AppError.notFound('المشروع غير موجود');
  }
  const categoryId = categoryKey === UNCATEGORIZED_KEY ? null : Number(categoryKey);
  const { report, totalPaid, costEntries, spendRows, disbursementOrders } =
    await collectProjectFinancials(project, asOfDate);

  let category = report.categoryBreakdown.find((c) => c.expenseCategoryId === categoryId);
  if (!category) {
    const found = categoryId === null ? null : await ExpenseCategory.findByPk(categoryId);
    if (categoryId !== null && !found) {
      throw AppError.notFound('بند المصروف غير موجود');
    }
    category = toCategoryDto(createCategoryBucket(categoryId, found?.name), totalPaid);
  }

  const contractorAccounts = report.contractors.filter((c) => c.expenseCategoryId === categoryId);
  const contractorNameByAccount = new Map(
    contractorAccounts.map((c) => [c.accountId, c.contractorName]),
  );

  let extracts: ContractorExtract[] = [];
  if (contractorAccounts.length > 0) {
    const extractWhere: Record<string, unknown> = {
      contractor_account_id: { [Op.in]: contractorAccounts.map((c) => c.accountId) },
    };
    if (asOfDate) {
      extractWhere.extract_date = { [Op.lte]: asOfDate };
    }
    extracts = await ContractorExtract.findAll({
      where: extractWhere,
      order: [
        ['extract_date', 'ASC'],
        ['id', 'ASC'],
      ],
    });
  }

  return {
    project: report.project,
    asOfDate: report.asOfDate,
    category,
    contractorAccounts,
    extracts: extracts.map((e) => ({
      id: e.id,
      extractNo: e.extract_no,
      extractDate: e.extract_date,
      contractorName: contractorNameByAccount.get(e.contractor_account_id) ?? '',
      workSummary: e.work_summary,
      amount: formatMoney(e.amount),
      paidAmount: formatMoney(e.paid_amount),
      status: e.status,
    })),
    vouchers: spendRows
      .filter((row) => row.categoryId === categoryId)
      .sort((a, b) =>
        a.voucher.voucher_date === b.voucher.voucher_date
          ? a.line.id - b.line.id
          : a.voucher.voucher_date.localeCompare(b.voucher.voucher_date),
      )
      .map(({ line, voucher, moneyStatus }) => ({
        voucherId: voucher.id,
        lineId: line.id,
        voucherNo: voucher.voucher_no,
        voucherDate: voucher.voucher_date,
        direction: voucher.direction,
        purpose: voucher.purpose,
        paymentMethod: voucher.payment_method,
        partyName: voucher.party_name,
        description: line.description ?? voucher.description ?? null,
        amount: formatMoney(line.amount),
        moneyStatus,
      })),
    costEntries: costEntries
      .filter((c) => (c.expense_category_id ?? null) === categoryId)
      .map((c) => ({
        id: c.id,
        costType: c.cost_type,
        effectiveDate: c.effective_date,
        referenceNo: c.reference_no,
        description: c.description,
        amount: formatMoney(c.amount),
        extractId: c.extract_id ?? null,
      })),
    disbursementOrders: disbursementOrders
      .filter((o) => (o.expense_category_id ?? null) === categoryId)
      .map((o) => ({
        id: o.id,
        orderNo: o.order_no,
        orderDate: o.order_date,
        beneficiaryName: o.beneficiary_name,
        purposeSummary: o.purpose_summary,
        amount: formatMoney(o.amount),
        paidAmount: formatMoney(o.paid_amount),
        remainingAmount: formatMoney(toDecimal(o.amount).minus(toDecimal(o.paid_amount))),
        status: o.status,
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

  const supervisorWhere: Record<string, unknown> = { role: 'supervisor' };
  if (companyId) {
    const memberships = await UserCompany.findAll({
      where: { company_id: companyId },
      attributes: ['user_id'],
    });
    supervisorWhere.id = { [Op.in]: memberships.map((m) => m.user_id) };
  }
  const supervisorUsers = await User.findAll({
    where: supervisorWhere,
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
    const pnl = await getProjectPnlReport(project.id, asOfDate, companyId);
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
