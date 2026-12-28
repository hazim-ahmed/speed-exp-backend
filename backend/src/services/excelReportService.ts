import ExcelJS from 'exceljs';
import { Op, WhereOptions } from 'sequelize';
import {
  CashMovement,
  Cheque,
  ChequeEvent,
  ExpenseCategory,
  PaymentMethod,
  Project,
  ProjectCostEntry,
  ProjectRevenue,
  Voucher,
  VoucherLine,
} from '../models';
import { formatMoney, sumMoney, toDecimal } from '../utils/decimal';
import { getCompanyDisplayName } from './companyService';
import { resolveChequeStatusAsOf } from './contractorService';
import { getProjectPnlReport } from './reportService';

export interface ExpensesReportFilters {
  fromDate?: string;
  toDate?: string;
  projectId?: number;
  costCenterCode?: string;
  expenseCategoryId?: number;
  paymentMethod?: PaymentMethod;
  generalOnly?: boolean;
  companyId?: number;
}

export interface ExpensesReportItem {
  voucherLineId: number;
  voucherId: number;
  voucherNo: string;
  voucherDate: string;
  settlementDate: string;
  rowType: 'disbursement' | 'refund';
  purpose: string;
  paymentMethod: PaymentMethod;
  chequeStatus?: string | null;
  partyName: string;
  projectId: number | null;
  costCenterCode: string | null;
  projectName: string | null;
  expenseCategoryId: number | null;
  expenseCategoryName: string | null;
  description: string | null;
  bankReference: string | null;
  amount: string;
}

export interface PendingChequeReportItem {
  voucherLineId: number;
  voucherId: number;
  voucherNo: string;
  voucherDate: string;
  chequeId: number;
  chequeNumber: string;
  dueDate: string;
  chequeStatus: string;
  partyName: string;
  projectId: number | null;
  costCenterCode: string | null;
  projectName: string | null;
  expenseCategoryId: number | null;
  expenseCategoryName: string | null;
  description: string | null;
  amount: string;
}

export interface ExpensesReportResult {
  filters: ExpensesReportFilters;
  summary: {
    count: number;
    grossPaid: string;
    totalRefunds: string;
    netPaid: string;
    pendingChequesCount: number;
    pendingChequesTotal: string;
    totalAmount: string;
  };
  items: ExpensesReportItem[];
  rows: ExpensesReportItem[];
  pendingCheques: PendingChequeReportItem[];
}

const MONEY_NUM_FMT = '#,##0.00';
const TEXT_NUM_FMT = '@';

const HEADER_FILL: ExcelJS.Fill = {
  type: 'pattern',
  pattern: 'solid',
  fgColor: { argb: 'FF0F4C5C' },
};

const SUBHEADER_FILL: ExcelJS.Fill = {
  type: 'pattern',
  pattern: 'solid',
  fgColor: { argb: 'FFEEF6F7' },
};

const TOTAL_FILL: ExcelJS.Fill = {
  type: 'pattern',
  pattern: 'solid',
  fgColor: { argb: 'FFE2EDF0' },
};

const THIN_BORDER: Partial<ExcelJS.Borders> = {
  top: { style: 'thin', color: { argb: 'FFBCCCDA' } },
  bottom: { style: 'thin', color: { argb: 'FFBCCCDA' } },
  left: { style: 'thin', color: { argb: 'FFBCCCDA' } },
  right: { style: 'thin', color: { argb: 'FFBCCCDA' } },
};

function paymentMethodAr(method: PaymentMethod): string {
  switch (method) {
    case 'cash':
      return 'نقدي (عهدة)';
    case 'bank_transfer':
      return 'تحويل بنكي';
    case 'cheque':
      return 'شيك';
    default:
      return method;
  }
}

function resultTypeAr(resultType: string): string {
  if (resultType === 'profit') return 'ربح';
  if (resultType === 'loss') return 'خسارة';
  return 'تعادل';
}

function sanitizeFilenamePart(value: string): string {
  return value.replace(/[^a-zA-Z0-9._-]/g, '_');
}

function styleTableHeaderRow(row: ExcelJS.Row, colCount: number): void {
  row.height = 24;
  for (let c = 1; c <= colCount; c++) {
    const cell = row.getCell(c);
    cell.fill = HEADER_FILL;
    cell.font = { bold: true, color: { argb: 'FFFFFFFF' }, size: 11 };
    cell.alignment = { horizontal: 'right', vertical: 'middle', wrapText: true };
    cell.border = THIN_BORDER;
  }
}

function styleDataRow(row: ExcelJS.Row, colCount: number): void {
  for (let c = 1; c <= colCount; c++) {
    const cell = row.getCell(c);
    cell.border = THIN_BORDER;
    if (!cell.alignment) {
      cell.alignment = { horizontal: 'right', vertical: 'middle', wrapText: true };
    }
  }
}

function styleTotalRow(row: ExcelJS.Row, colCount: number): void {
  row.height = 22;
  for (let c = 1; c <= colCount; c++) {
    const cell = row.getCell(c);
    cell.fill = TOTAL_FILL;
    cell.font = { bold: true, size: 11 };
    cell.border = THIN_BORDER;
  }
}

const CATEGORY_MONEY_COLUMNS = [
  ['contractedAmount', 'قيمة العقود'],
  ['recognizedCost', 'التكلفة المثبتة'],
  ['directPaidAmount', 'مدفوع مباشر'],
  ['contractorsPaidAmount', 'مدفوع للمقاولين'],
  ['paidAmount', 'إجمالي المدفوع'],
  ['pendingCheques', 'شيكات معلقة'],
  ['openDisbursementOrders', 'أوامر صرف مفتوحة'],
  ['pendingCommitments', 'إجمالي الالتزامات'],
  ['unpaidIncurred', 'المستحق غير المدفوع'],
  ['remainingContractAmount', 'المتبقي من العقود'],
] as const;

type CategoryBreakdownRow = Awaited<
  ReturnType<typeof getProjectPnlReport>
>['categoryBreakdown'][number];

function addCategoryBreakdownSheet(
  workbook: ExcelJS.Workbook,
  rows: CategoryBreakdownRow[],
): void {
  const sheet = workbook.addWorksheet('الصرف والتكلفة حسب البند', {
    views: [{ rightToLeft: true }],
  });
  const colCount = CATEGORY_MONEY_COLUMNS.length + 3;
  sheet.columns = [
    { width: 28 },
    ...CATEGORY_MONEY_COLUMNS.map(() => ({ width: 18 })),
    { width: 16 },
    { width: 14 },
  ];

  const header = sheet.addRow([
    'البند',
    ...CATEGORY_MONEY_COLUMNS.map(([, label]) => label),
    'نسبة من المدفوع %',
    'عدد المقاولين',
  ]);
  styleTableHeaderRow(header, colCount);

  if (rows.length === 0) {
    const emptyRow = sheet.addRow(['لا توجد بنود صرف أو تكلفة لهذا المشروع']);
    sheet.mergeCells(2, 1, 2, colCount);
    styleDataRow(emptyRow, colCount);
    return;
  }

  for (const row of rows) {
    const r = sheet.addRow([
      row.expenseCategoryName,
      ...CATEGORY_MONEY_COLUMNS.map(([key]) => Number(row[key])),
      Number(row.shareOfPaidPercent),
      row.contractorsCount,
    ]);
    for (let col = 2; col <= colCount - 1; col++) {
      r.getCell(col).numFmt = MONEY_NUM_FMT;
      r.getCell(col).alignment = { horizontal: 'left', vertical: 'middle' };
    }
    styleDataRow(r, colCount);
  }

  const lastRow = rows.length + 1;
  const sumCell = (col: number, values: string[]) => {
    const letter = sheet.getColumn(col).letter;
    return {
      formula: `SUM(${letter}2:${letter}${lastRow})`,
      result: Number(formatMoney(sumMoney(values))),
    };
  };
  const totalRow = sheet.addRow([
    'الإجمالي',
    ...CATEGORY_MONEY_COLUMNS.map(([key], idx) =>
      sumCell(
        idx + 2,
        rows.map((row) => row[key]),
      ),
    ),
    sumCell(
      colCount - 1,
      rows.map((row) => row.shareOfPaidPercent),
    ),
    {
      formula: `SUM(${sheet.getColumn(colCount).letter}2:${sheet.getColumn(colCount).letter}${lastRow})`,
      result: rows.reduce((total, row) => total + row.contractorsCount, 0),
    },
  ]);
  for (let col = 2; col <= colCount - 1; col++) {
    totalRow.getCell(col).numFmt = MONEY_NUM_FMT;
    totalRow.getCell(col).alignment = { horizontal: 'left', vertical: 'middle' };
  }
  styleTotalRow(totalRow, colCount);
}

export async function buildProjectPnlWorkbook(
  projectId: number,
  asOfDate?: string,
  companyId?: number,
): Promise<{ buffer: Buffer; filename: string }> {
  const report = await getProjectPnlReport(projectId, asOfDate, companyId);

  const revenueWhere: WhereOptions = {
    project_id: projectId,
    status: 'active',
  };
  const costWhere: WhereOptions = {
    project_id: projectId,
    status: 'active',
  };
  if (asOfDate) {
    Object.assign(revenueWhere, { effective_date: { [Op.lte]: asOfDate } });
    Object.assign(costWhere, { effective_date: { [Op.lte]: asOfDate } });
  }

  const [revenues, costs] = await Promise.all([
    ProjectRevenue.findAll({
      where: revenueWhere,
      order: [
        ['effective_date', 'ASC'],
        ['id', 'ASC'],
      ],
    }),
    ProjectCostEntry.findAll({
      where: costWhere,
      include: [{ model: ExpenseCategory, as: 'expenseCategory' }],
      order: [
        ['effective_date', 'ASC'],
        ['id', 'ASC'],
      ],
    }),
  ]);

  const projectCompanyId =
    companyId ?? (await Project.findByPk(projectId, { attributes: ['company_id'] }))!.company_id;
  const companyName = await getCompanyDisplayName(projectCompanyId);

  const workbook = new ExcelJS.Workbook();
  workbook.creator = companyName;
  workbook.created = new Date();

  // Sheet 1: ملخص المشروع
  const summarySheet = workbook.addWorksheet('ملخص المشروع', {
    views: [{ rightToLeft: true }],
  });
  summarySheet.columns = [
    { key: 'label', width: 38 },
    { key: 'value', width: 24 },
    { key: 'note', width: 28 },
  ];

  const titleRow = summarySheet.addRow([`${companyName} — تقرير ربح وخسارة المشروع`]);
  titleRow.font = { bold: true, size: 14, color: { argb: 'FF0F4C5C' } };
  summarySheet.mergeCells('A1:C1');

  summarySheet.addRow([]);

  const metaHeader = summarySheet.addRow(['بيانات المشروع', 'القيمة', 'ملاحظات']);
  styleTableHeaderRow(metaHeader, 3);

  const codeRow = summarySheet.addRow(['رقم مركز التكلفة', String(report.project.costCenterCode), '']);
  codeRow.getCell(2).numFmt = TEXT_NUM_FMT;
  styleDataRow(codeRow, 3);

  const nameRow = summarySheet.addRow(['اسم المشروع', report.project.name, '']);
  styleDataRow(nameRow, 3);

  const dateRow = summarySheet.addRow(['حتى تاريخ', report.asOfDate ?? 'حتى اليوم', '']);
  dateRow.getCell(2).numFmt = TEXT_NUM_FMT;
  styleDataRow(dateRow, 3);

  summarySheet.addRow([]);

  const pnlHeader = summarySheet.addRow(['ملخص الربح والخسارة (محاسبي)', 'المبلغ (ريال)', 'النوع']);
  styleTableHeaderRow(pnlHeader, 3);

  const pnlRows: Array<[string, string, string]> = [
    ['صافي الإيرادات المثبتة', report.profitAndLoss.netRecognizedRevenue, 'إيرادات'],
    ['تكلفة أعمال المقاولين المنفذة', report.profitAndLoss.contractorWorkCost, 'تكاليف مقاولين'],
    ['تكلفة المصروفات المباشرة', report.profitAndLoss.directExpenseCost, 'مصروفات مباشرة'],
    ['إجمالي التكاليف المثبتة', report.profitAndLoss.totalRecognizedCosts, 'إجمالي التكاليف'],
    [
      'نتيجة المشروع (ربح / خسارة)',
      report.profitAndLoss.projectResult,
      resultTypeAr(report.profitAndLoss.resultType),
    ],
  ];

  for (let i = 0; i < pnlRows.length; i++) {
    const [label, amountStr, note] = pnlRows[i];
    const r = summarySheet.addRow([label, Number(amountStr), note]);
    r.getCell(2).numFmt = MONEY_NUM_FMT;
    r.getCell(2).alignment = { horizontal: 'left', vertical: 'middle' };
    if (i === pnlRows.length - 1) {
      styleTotalRow(r, 3);
    } else {
      styleDataRow(r, 3);
    }
  }

  summarySheet.addRow([]);

  const cfHeader = summarySheet.addRow([
    'ملخص التدفقات النقدية والأرصدة (مستقل)',
    'المبلغ (ريال)',
    'ملاحظات',
  ]);
  styleTableHeaderRow(cfHeader, 3);

  const cfRows: Array<[string, string, string]> = [
    ['إجمالي المحصّل من العميل', report.cashFlowSummary.totalCollected, ''],
    ['المتبقي للتحصيل من العميل', report.cashFlowSummary.remainingToCollect, ''],
    ['إجمالي المدفوع فعليًا', report.cashFlowSummary.totalPaid, ''],
    ['الشيكات المعلقة', report.cashFlowSummary.totalPendingCheques, ''],
    [
      'المتبقي للمقاولين من الاتفاق',
      report.cashFlowSummary.totalContractorsRemainingFromAgreement,
      '',
    ],
  ];

  for (const [label, amountStr, note] of cfRows) {
    const r = summarySheet.addRow([label, Number(amountStr), note]);
    r.getCell(2).numFmt = MONEY_NUM_FMT;
    r.getCell(2).alignment = { horizontal: 'left', vertical: 'middle' };
    styleDataRow(r, 3);
  }

  addCategoryBreakdownSheet(workbook, report.categoryBreakdown);

  // Sheet 3: المقاولون
  const contractorsSheet = workbook.addWorksheet('المقاولون', {
    views: [{ rightToLeft: true }],
  });
  contractorsSheet.columns = [
    { key: 'contractorName', width: 28 },
    { key: 'currentAgreedAmount', width: 18 },
    { key: 'executedWorkAmount', width: 18 },
    { key: 'netPaid', width: 18 },
    { key: 'pendingCheques', width: 18 },
    { key: 'remainingFromAgreement', width: 20 },
    { key: 'dueForExecutedWork', width: 20 },
  ];

  const cHeader = contractorsSheet.addRow([
    'اسم المقاول',
    'الاتفاق الحالي',
    'العمل المنفذ',
    'المدفوع فعليًا',
    'الشيكات المعلقة',
    'المتبقي من الاتفاق',
    'المستحق للمنفذ',
  ]);
  styleTableHeaderRow(cHeader, 7);

  if (report.contractors.length === 0) {
    const emptyRow = contractorsSheet.addRow(['لا يوجد مقاولون مسجلون على هذا المشروع']);
    contractorsSheet.mergeCells(`A2:G2`);
    styleDataRow(emptyRow, 7);
  } else {
    const firstRow = 2;
    for (const c of report.contractors) {
      const r = contractorsSheet.addRow([
        c.contractorName,
        Number(c.currentAgreedAmount),
        Number(c.executedWorkAmount),
        Number(c.netPaid),
        Number(c.pendingCheques),
        Number(c.remainingFromAgreement),
        Number(c.dueForExecutedWork),
      ]);
      for (let col = 2; col <= 7; col++) {
        r.getCell(col).numFmt = MONEY_NUM_FMT;
        r.getCell(col).alignment = { horizontal: 'left', vertical: 'middle' };
      }
      styleDataRow(r, 7);
    }
    const lastRow = firstRow + report.contractors.length - 1;
    const totalRow = contractorsSheet.addRow([
      'الإجمالي',
      {
        formula: `SUM(B${firstRow}:B${lastRow})`,
        result: Number(
          formatMoney(sumMoney(report.contractors.map((c) => c.currentAgreedAmount))),
        ),
      },
      {
        formula: `SUM(C${firstRow}:C${lastRow})`,
        result: Number(
          formatMoney(sumMoney(report.contractors.map((c) => c.executedWorkAmount))),
        ),
      },
      {
        formula: `SUM(D${firstRow}:D${lastRow})`,
        result: Number(formatMoney(sumMoney(report.contractors.map((c) => c.netPaid)))),
      },
      {
        formula: `SUM(E${firstRow}:E${lastRow})`,
        result: Number(formatMoney(sumMoney(report.contractors.map((c) => c.pendingCheques)))),
      },
      {
        formula: `SUM(F${firstRow}:F${lastRow})`,
        result: Number(
          formatMoney(sumMoney(report.contractors.map((c) => c.remainingFromAgreement))),
        ),
      },
      {
        formula: `SUM(G${firstRow}:G${lastRow})`,
        result: Number(
          formatMoney(sumMoney(report.contractors.map((c) => c.dueForExecutedWork))),
        ),
      },
    ]);
    for (let col = 2; col <= 7; col++) {
      totalRow.getCell(col).numFmt = MONEY_NUM_FMT;
      totalRow.getCell(col).alignment = { horizontal: 'left', vertical: 'middle' };
    }
    styleTotalRow(totalRow, 7);
  }

  // Sheet 4: تفاصيل الإيرادات والتكاليف
  const detailsSheet = workbook.addWorksheet('تفاصيل الإيرادات والتكاليف', {
    views: [{ rightToLeft: true }],
  });
  detailsSheet.columns = [
    { key: 'type', width: 22 },
    { key: 'effectiveDate', width: 16 },
    { key: 'referenceNo', width: 20 },
    { key: 'description', width: 42 },
    { key: 'amount', width: 18 },
  ];

  const dHeader = detailsSheet.addRow([
    'النوع',
    'التاريخ',
    'المرجع',
    'البيان / التفاصيل',
    'المبلغ (ريال)',
  ]);
  styleTableHeaderRow(dHeader, 5);

  const detailItems: Array<{
    type: string;
    effectiveDate: string;
    referenceNo: string;
    description: string;
    amount: string;
  }> = [];

  for (const rev of revenues) {
    detailItems.push({
      type: 'إيراد عميل',
      effectiveDate: rev.effective_date,
      referenceNo: rev.reference_no ?? '',
      description: rev.description ? `${rev.client_name} - ${rev.description}` : rev.client_name,
      amount: formatMoney(rev.amount),
    });
  }

  for (const cost of costs) {
    const cat = (cost as ProjectCostEntry & { expenseCategory?: ExpenseCategory | null })
      .expenseCategory;
    const typeLabel =
      cost.cost_type === 'contractor_work'
        ? 'عمل مقاول منفذ'
        : cat
          ? `مصروف مباشر (${cat.name})`
          : 'مصروف مباشر';
    detailItems.push({
      type: typeLabel,
      effectiveDate: cost.effective_date,
      referenceNo: cost.reference_no ?? '',
      description: cost.description ?? '—',
      amount: formatMoney(cost.amount),
    });
  }

  detailItems.sort((a, b) => a.effectiveDate.localeCompare(b.effectiveDate));

  if (detailItems.length === 0) {
    const emptyRow = detailsSheet.addRow(['لا توجد إيرادات أو تكاليف مثبتة لهذا المشروع']);
    detailsSheet.mergeCells('A2:E2');
    styleDataRow(emptyRow, 5);
  } else {
    for (const item of detailItems) {
      const r = detailsSheet.addRow([
        item.type,
        item.effectiveDate,
        item.referenceNo,
        item.description,
        Number(item.amount),
      ]);
      r.getCell(2).numFmt = TEXT_NUM_FMT;
      r.getCell(3).numFmt = TEXT_NUM_FMT;
      r.getCell(5).numFmt = MONEY_NUM_FMT;
      r.getCell(5).alignment = { horizontal: 'left', vertical: 'middle' };
      styleDataRow(r, 5);
    }
  }

  const rawBuffer = await workbook.xlsx.writeBuffer();
  const safeCode = sanitizeFilenamePart(report.project.costCenterCode);
  const filename = `project-${safeCode}-pnl${asOfDate ? `-${asOfDate}` : ''}.xlsx`;

  return {
    buffer: Buffer.from(rawBuffer),
    filename,
  };
}

function isDateInRange(dateStr: string, fromDate?: string, toDate?: string): boolean {
  if (fromDate && dateStr < fromDate) return false;
  if (toDate && dateStr > toDate) return false;
  return true;
}

export async function getExpensesReportData(
  filters: ExpensesReportFilters,
): Promise<ExpensesReportResult> {
  let resolvedProjectId = filters.projectId;
  if (!filters.generalOnly && !resolvedProjectId && filters.costCenterCode) {
    const project = await Project.findOne({
      where: filters.companyId
        ? { cost_center_code: filters.costCenterCode.trim(), company_id: filters.companyId }
        : { cost_center_code: filters.costCenterCode.trim() },
    });
    if (!project) {
      return {
        filters,
        summary: {
          count: 0,
          grossPaid: '0.00',
          totalRefunds: '0.00',
          netPaid: '0.00',
          pendingChequesCount: 0,
          pendingChequesTotal: '0.00',
          totalAmount: '0.00',
        },
        items: [],
        rows: [],
        pendingCheques: [],
      };
    }
    resolvedProjectId = project.id;
  }

  const voucherWhere: WhereOptions = {
    status: 'confirmed',
    direction: 'disbursement',
    purpose: { [Op.in]: ['direct_expense', 'contractor_payment', 'other'] },
  };
  if (filters.companyId) {
    Object.assign(voucherWhere, { company_id: filters.companyId });
  }

  if (filters.paymentMethod) {
    Object.assign(voucherWhere, { payment_method: filters.paymentMethod });
  }

  const lineWhere: WhereOptions = {};
  if (filters.generalOnly) {
    Object.assign(lineWhere, { project_id: { [Op.is]: null } });
  } else if (resolvedProjectId) {
    Object.assign(lineWhere, { project_id: resolvedProjectId });
  }

  if (filters.expenseCategoryId) {
    Object.assign(lineWhere, { expense_category_id: filters.expenseCategoryId });
  }

  const lines = await VoucherLine.findAll({
    where: lineWhere,
    include: [
      {
        model: Voucher,
        as: 'voucher',
        where: voucherWhere,
        required: true,
        include: [
          { model: CashMovement, as: 'cashMovement', required: false },
          {
            model: Cheque,
            as: 'cheque',
            required: false,
            include: [{ model: ChequeEvent, as: 'events', required: false }],
          },
        ],
      },
      {
        model: Project,
        as: 'project',
        required: false,
      },
      {
        model: ExpenseCategory,
        as: 'expenseCategory',
        required: false,
      },
    ],
    order: [
      [{ model: Voucher, as: 'voucher' }, 'voucher_date', 'ASC'],
      [{ model: Voucher, as: 'voucher' }, 'id', 'ASC'],
      ['id', 'ASC'],
    ],
  });

  const paidItems: ExpensesReportItem[] = [];
  const pendingCheques: PendingChequeReportItem[] = [];

  for (const line of lines) {
    const hydrated = line as VoucherLine & {
      voucher: Voucher & {
        cashMovement?: CashMovement | null;
        cheque?: (Cheque & { events?: ChequeEvent[] }) | null;
      };
      project?: Project | null;
      expenseCategory?: ExpenseCategory | null;
    };
    const v = hydrated.voucher;

    if (v.payment_method === 'cheque') {
      const cheque = v.cheque;
      if (!cheque) continue;
      const statusAsOf = resolveChequeStatusAsOf(cheque, filters.toDate);
      if (statusAsOf === 'cleared') {
        const clearedEvent = (cheque.events ?? [])
          .filter(
            (e) =>
              e.status === 'cleared' &&
              (!filters.toDate || e.event_date <= filters.toDate),
          )
          .sort((a, b) =>
            a.event_date !== b.event_date
              ? a.event_date.localeCompare(b.event_date)
              : a.id - b.id,
          )
          .pop();
        const settlementDate = clearedEvent?.event_date ?? v.voucher_date;
        if (isDateInRange(settlementDate, filters.fromDate, filters.toDate)) {
          paidItems.push({
            voucherLineId: line.id,
            voucherId: v.id,
            voucherNo: v.voucher_no ?? '',
            voucherDate: v.voucher_date,
            settlementDate,
            rowType: 'disbursement',
            purpose: v.purpose,
            paymentMethod: v.payment_method,
            chequeStatus: 'cleared',
            partyName: v.party_name,
            projectId: line.project_id ?? null,
            costCenterCode: hydrated.project?.cost_center_code ?? null,
            projectName: hydrated.project?.name ?? null,
            expenseCategoryId: line.expense_category_id ?? null,
            expenseCategoryName: hydrated.expenseCategory?.name ?? null,
            description: line.description ?? v.description ?? null,
            bankReference: v.bank_reference ?? null,
            amount: formatMoney(line.amount),
          });
        }
      } else if (statusAsOf === 'delivered') {
        pendingCheques.push({
          voucherLineId: line.id,
          voucherId: v.id,
          voucherNo: v.voucher_no ?? '',
          voucherDate: v.voucher_date,
          chequeId: cheque.id,
          chequeNumber: cheque.cheque_no,
          dueDate: cheque.due_on,
          chequeStatus: 'delivered',
          partyName: v.party_name,
          projectId: line.project_id ?? null,
          costCenterCode: hydrated.project?.cost_center_code ?? null,
          projectName: hydrated.project?.name ?? null,
          expenseCategoryId: line.expense_category_id ?? null,
          expenseCategoryName: hydrated.expenseCategory?.name ?? null,
          description: line.description ?? v.description ?? null,
          amount: formatMoney(line.amount),
        });
      }
      // bounced or cancelled cheques on/before toDate are excluded from both paid and pending
      continue;
    }

    const settlementDate =
      v.payment_method === 'cash'
        ? (v.cashMovement?.effective_date ?? v.voucher_date)
        : (v.bank_execution_date ?? v.voucher_date);

    if (isDateInRange(settlementDate, filters.fromDate, filters.toDate)) {
      paidItems.push({
        voucherLineId: line.id,
        voucherId: v.id,
        voucherNo: v.voucher_no ?? '',
        voucherDate: v.voucher_date,
        settlementDate,
        rowType: 'disbursement',
        purpose: v.purpose,
        paymentMethod: v.payment_method,
        chequeStatus: null,
        partyName: v.party_name,
        projectId: line.project_id ?? null,
        costCenterCode: hydrated.project?.cost_center_code ?? null,
        projectName: hydrated.project?.name ?? null,
        expenseCategoryId: line.expense_category_id ?? null,
        expenseCategoryName: hydrated.expenseCategory?.name ?? null,
        description: line.description ?? v.description ?? null,
        bankReference: v.bank_reference ?? null,
        amount: formatMoney(line.amount),
      });
    }
  }

  // Refunds / Corrections: confirmed receipt lines with purpose='correction' and related_line_id != null
  const refundVoucherWhere: WhereOptions = {
    status: 'confirmed',
    direction: 'receipt',
    purpose: 'correction',
  };
  if (filters.companyId) {
    Object.assign(refundVoucherWhere, { company_id: filters.companyId });
  }
  if (filters.paymentMethod) {
    Object.assign(refundVoucherWhere, { payment_method: filters.paymentMethod });
  }

  const correctionLines = await VoucherLine.findAll({
    where: { related_line_id: { [Op.not]: null } },
    include: [
      {
        model: Voucher,
        as: 'voucher',
        where: refundVoucherWhere,
        required: true,
        include: [{ model: CashMovement, as: 'cashMovement', required: false }],
      },
    ],
  });

  const relatedLineIds = Array.from(
    new Set(
      correctionLines
        .map((l) => l.related_line_id)
        .filter((id): id is number => id != null),
    ),
  );

  const originalLinesMap = new Map<
    number,
    VoucherLine & {
      voucher: Voucher;
      project?: Project | null;
      expenseCategory?: ExpenseCategory | null;
    }
  >();

  if (relatedLineIds.length > 0) {
    const origLines = await VoucherLine.findAll({
      where: { id: { [Op.in]: relatedLineIds } },
      include: [
        {
          model: Voucher,
          as: 'voucher',
          where: {
            status: 'confirmed',
            direction: 'disbursement',
            purpose: { [Op.in]: ['direct_expense', 'contractor_payment', 'other'] },
          },
          required: true,
        },
        { model: Project, as: 'project', required: false },
        { model: ExpenseCategory, as: 'expenseCategory', required: false },
      ],
    });
    for (const ol of origLines) {
      originalLinesMap.set(
        ol.id,
        ol as VoucherLine & {
          voucher: Voucher;
          project?: Project | null;
          expenseCategory?: ExpenseCategory | null;
        },
      );
    }
  }

  const refundItems: ExpensesReportItem[] = [];
  for (const rLine of correctionLines) {
    if (!rLine.related_line_id) continue;
    const origLine = originalLinesMap.get(rLine.related_line_id);
    if (!origLine) continue;

    // Apply project/generalOnly/category filters against original disbursement line
    if (filters.generalOnly && origLine.project_id !== null) continue;
    if (!filters.generalOnly && resolvedProjectId && origLine.project_id !== resolvedProjectId) {
      continue;
    }
    if (
      filters.expenseCategoryId &&
      origLine.expense_category_id !== filters.expenseCategoryId
    ) {
      continue;
    }

    const rv = (
      rLine as VoucherLine & {
        voucher: Voucher & { cashMovement?: CashMovement | null };
      }
    ).voucher;

    const settlementDate =
      rv.payment_method === 'cash'
        ? (rv.cashMovement?.effective_date ?? rv.voucher_date)
        : rv.payment_method === 'bank_transfer'
          ? (rv.bank_execution_date ?? rv.voucher_date)
          : rv.voucher_date;

    if (!isDateInRange(settlementDate, filters.fromDate, filters.toDate)) {
      continue;
    }

    refundItems.push({
      voucherLineId: rLine.id,
      voucherId: rv.id,
      voucherNo: rv.voucher_no ?? '',
      voucherDate: rv.voucher_date,
      settlementDate,
      rowType: 'refund',
      purpose: rv.purpose,
      paymentMethod: rv.payment_method,
      chequeStatus: null,
      partyName: rv.party_name,
      projectId: origLine.project_id ?? null,
      costCenterCode: origLine.project?.cost_center_code ?? null,
      projectName: origLine.project?.name ?? null,
      expenseCategoryId: origLine.expense_category_id ?? null,
      expenseCategoryName: origLine.expenseCategory?.name ?? null,
      description: rLine.description ?? rv.description ?? null,
      bankReference: rv.bank_reference ?? null,
      amount: formatMoney(toDecimal(rLine.amount).negated()),
    });
  }

  const items = [...paidItems, ...refundItems].sort((a, b) => {
    if (a.settlementDate !== b.settlementDate) {
      return a.settlementDate.localeCompare(b.settlementDate);
    }
    if (a.voucherId !== b.voucherId) {
      return a.voucherId - b.voucherId;
    }
    return a.voucherLineId - b.voucherLineId;
  });

  const grossPaidDec = sumMoney(paidItems.map((i) => i.amount));
  const totalRefundsDec = sumMoney(
    refundItems.map((i) => toDecimal(i.amount).abs()),
  );
  const netPaidDec = grossPaidDec.minus(totalRefundsDec);
  const pendingChequesTotalDec = sumMoney(pendingCheques.map((c) => c.amount));

  const grossPaid = formatMoney(grossPaidDec);
  const totalRefunds = formatMoney(totalRefundsDec);
  const netPaid = formatMoney(netPaidDec);
  const pendingChequesTotal = formatMoney(pendingChequesTotalDec);

  return {
    filters,
    summary: {
      count: items.length,
      grossPaid,
      totalRefunds,
      netPaid,
      pendingChequesCount: pendingCheques.length,
      pendingChequesTotal,
      totalAmount: netPaid,
    },
    items,
    rows: items,
    pendingCheques,
  };
}

export async function buildExpensesWorkbook(
  filters: ExpensesReportFilters,
): Promise<{ buffer: Buffer; filename: string }> {
  const data = await getExpensesReportData(filters);

  const companyName = await getCompanyDisplayName(filters.companyId ?? 1);

  const workbook = new ExcelJS.Workbook();
  workbook.creator = companyName;
  workbook.created = new Date();

  const sheet = workbook.addWorksheet('تقرير المصروفات', {
    views: [{ rightToLeft: true }],
  });

  sheet.columns = [
    { key: 'voucherDate', width: 15 },
    { key: 'settlementDate', width: 15 },
    { key: 'voucherNo', width: 18 },
    { key: 'partyName', width: 24 },
    { key: 'project', width: 28 },
    { key: 'category', width: 20 },
    { key: 'description', width: 34 },
    { key: 'paymentMethod', width: 16 },
    { key: 'bankReference', width: 18 },
    { key: 'amount', width: 18 },
  ];

  const titleRow = sheet.addRow([`${companyName} — تقرير المصروفات`]);
  titleRow.font = { bold: true, size: 14, color: { argb: 'FF0F4C5C' } };
  sheet.mergeCells('A1:J1');

  let scopeLabel = 'جميع المصروفات (المشاريع + المكتب العام)';
  if (filters.generalOnly) {
    scopeLabel = 'مصاريف المكتب العامة فقط';
  } else if (filters.projectId || filters.costCenterCode) {
    const firstProject = data.items[0] ?? data.pendingCheques[0];
    scopeLabel = firstProject?.costCenterCode
      ? `المشروع: ${firstProject.costCenterCode} - ${firstProject.projectName ?? ''}`
      : filters.costCenterCode
        ? `مركز التكلفة: ${filters.costCenterCode}`
        : `معرف المشروع: ${filters.projectId}`;
  }

  const periodLabel =
    filters.fromDate || filters.toDate
      ? `من ${filters.fromDate ?? 'البداية'} إلى ${filters.toDate ?? 'اليوم'}`
      : 'كافة التواريخ';
  const methodLabel = filters.paymentMethod ? paymentMethodAr(filters.paymentMethod) : 'جميع طرق الدفع';

  const summaryRow1 = sheet.addRow(['النطاق:', scopeLabel, '', 'الفترة:', periodLabel]);
  summaryRow1.eachCell((cell) => {
    cell.fill = SUBHEADER_FILL;
    cell.font = { bold: true, size: 10.5 };
  });
  sheet.mergeCells('B2:C2');
  sheet.mergeCells('E2:J2');

  const summaryRow2 = sheet.addRow([
    'طريقة الدفع:',
    methodLabel,
    '',
    'عدد السطور:',
    data.summary.count,
  ]);
  summaryRow2.eachCell((cell) => {
    cell.fill = SUBHEADER_FILL;
    cell.font = { bold: true, size: 10.5 };
  });
  sheet.mergeCells('B3:C3');
  sheet.mergeCells('E3:J3');

  const summaryRowsData: Array<[string, string]> = [
    ['إجمالي المدفوعات', data.summary.grossPaid],
    ['إجمالي الاسترجاعات', data.summary.totalRefunds],
    ['صافي المصروفات المدفوعة', data.summary.netPaid],
    ['إجمالي الشيكات المعلقة', data.summary.pendingChequesTotal],
  ];
  for (const [label, val] of summaryRowsData) {
    const sRow = sheet.addRow([label, Number(val)]);
    sRow.getCell(1).font = { bold: true, size: 10.5 };
    sRow.getCell(2).numFmt = MONEY_NUM_FMT;
    sRow.getCell(2).font = { bold: true, size: 10.5 };
    sRow.getCell(2).alignment = { horizontal: 'left', vertical: 'middle' };
    sRow.eachCell((cell) => {
      cell.fill = SUBHEADER_FILL;
    });
  }

  sheet.addRow([]);

  const headerRow = sheet.addRow([
    'تاريخ السند',
    'تاريخ التسوية',
    'رقم السند',
    'المستفيد',
    'المشروع / مركز التكلفة',
    'البند',
    'البيان',
    'طريقة الدفع',
    'مرجع البنك',
    'المبلغ',
  ]);
  styleTableHeaderRow(headerRow, 10);

  if (data.items.length === 0) {
    const emptyRow = sheet.addRow(['لا توجد مصروفات مطابقة للفلاتر المحددة']);
    sheet.mergeCells(`A${emptyRow.number}:J${emptyRow.number}`);
    styleDataRow(emptyRow, 10);
    emptyRow.getCell(1).alignment = { horizontal: 'center', vertical: 'middle' };
  } else {
    const firstDataRow = headerRow.number + 1;
    for (const item of data.items) {
      const projectDisplay = item.costCenterCode
        ? `${item.costCenterCode} - ${item.projectName ?? ''}`
        : 'مصاريف المكتب العامة';
      const r = sheet.addRow([
        item.voucherDate,
        item.settlementDate,
        item.voucherNo,
        item.partyName,
        projectDisplay,
        item.expenseCategoryName ?? '—',
        item.description ?? '—',
        paymentMethodAr(item.paymentMethod),
        item.bankReference ?? '—',
        Number(item.amount),
      ]);
      r.getCell(1).numFmt = TEXT_NUM_FMT;
      r.getCell(2).numFmt = TEXT_NUM_FMT;
      r.getCell(3).numFmt = TEXT_NUM_FMT;
      r.getCell(5).numFmt = TEXT_NUM_FMT;
      r.getCell(9).numFmt = TEXT_NUM_FMT;
      r.getCell(10).numFmt = MONEY_NUM_FMT;
      r.getCell(10).alignment = { horizontal: 'left', vertical: 'middle' };
      styleDataRow(r, 10);
    }
    const lastDataRow = firstDataRow + data.items.length - 1;
    const totalRow = sheet.addRow([
      'صافي المصروفات المدفوعة',
      '',
      '',
      '',
      '',
      '',
      '',
      '',
      '',
      {
        formula: `SUM(J${firstDataRow}:J${lastDataRow})`,
        result: Number(data.summary.netPaid),
      },
    ]);
    sheet.mergeCells(`A${totalRow.number}:I${totalRow.number}`);
    totalRow.getCell(10).numFmt = MONEY_NUM_FMT;
    totalRow.getCell(10).alignment = { horizontal: 'left', vertical: 'middle' };
    styleTotalRow(totalRow, 10);
  }

  if (data.pendingCheques.length > 0) {
    sheet.addRow([]);
    const pendingTitleRow = sheet.addRow(['الشيكات المعلقة']);
    pendingTitleRow.font = { bold: true, size: 12, color: { argb: 'FF0F4C5C' } };
    sheet.mergeCells(`A${pendingTitleRow.number}:I${pendingTitleRow.number}`);

    const pendingHeaderRow = sheet.addRow([
      'تاريخ السند',
      'رقم السند',
      'رقم الشيك',
      'تاريخ الاستحقاق',
      'المستفيد',
      'المشروع / مركز التكلفة',
      'البند',
      'البيان',
      'المبلغ',
    ]);
    styleTableHeaderRow(pendingHeaderRow, 9);

    const firstPendingRow = pendingHeaderRow.number + 1;
    for (const pc of data.pendingCheques) {
      const projectDisplay = pc.costCenterCode
        ? `${pc.costCenterCode} - ${pc.projectName ?? ''}`
        : 'مصاريف المكتب العامة';
      const r = sheet.addRow([
        pc.voucherDate,
        pc.voucherNo,
        pc.chequeNumber,
        pc.dueDate,
        pc.partyName,
        projectDisplay,
        pc.expenseCategoryName ?? '—',
        pc.description ?? '—',
        Number(pc.amount),
      ]);
      r.getCell(1).numFmt = TEXT_NUM_FMT;
      r.getCell(2).numFmt = TEXT_NUM_FMT;
      r.getCell(3).numFmt = TEXT_NUM_FMT;
      r.getCell(4).numFmt = TEXT_NUM_FMT;
      r.getCell(6).numFmt = TEXT_NUM_FMT;
      r.getCell(9).numFmt = MONEY_NUM_FMT;
      r.getCell(9).alignment = { horizontal: 'left', vertical: 'middle' };
      styleDataRow(r, 9);
    }
    const lastPendingRow = firstPendingRow + data.pendingCheques.length - 1;
    const pendingTotalRow = sheet.addRow([
      'إجمالي الشيكات المعلقة',
      '',
      '',
      '',
      '',
      '',
      '',
      '',
      {
        formula: `SUM(I${firstPendingRow}:I${lastPendingRow})`,
        result: Number(data.summary.pendingChequesTotal),
      },
    ]);
    sheet.mergeCells(`A${pendingTotalRow.number}:H${pendingTotalRow.number}`);
    pendingTotalRow.getCell(9).numFmt = MONEY_NUM_FMT;
    pendingTotalRow.getCell(9).alignment = { horizontal: 'left', vertical: 'middle' };
    styleTotalRow(pendingTotalRow, 9);
  }

  const rawBuffer = await workbook.xlsx.writeBuffer();
  const suffixParts: string[] = [];
  if (filters.generalOnly) {
    suffixParts.push('general');
  } else if (filters.costCenterCode) {
    suffixParts.push(`project-${sanitizeFilenamePart(filters.costCenterCode)}`);
  } else if (filters.projectId) {
    suffixParts.push(`project-${filters.projectId}`);
  }
  if (filters.fromDate) suffixParts.push(filters.fromDate);
  if (filters.toDate) suffixParts.push(`to-${filters.toDate}`);
  const filename = `expenses-report${suffixParts.length ? `-${suffixParts.join('-')}` : ''}.xlsx`;

  return {
    buffer: Buffer.from(rawBuffer),
    filename,
  };
}
