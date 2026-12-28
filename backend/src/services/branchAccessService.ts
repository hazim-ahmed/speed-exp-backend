import { AppError } from '../errors/AppError';
import { Project, Contractor, ExpenseCategory, CashCustody, BankAccount, Voucher, DisbursementOrder, ContractorProjectAccount, ContractorExtract, ContractorOrder, ProjectRevenue, ProjectCostEntry, VoucherLine, Cheque, ChequeEvent, Attachment, UserCompany } from '../models';

export async function assertBranchRecord(kind: string, id: number, companyId: number): Promise<void> {
  const deny = () => { throw AppError.notFound('السجل غير موجود في الشركة الحالية'); };
  if (!Number.isSafeInteger(id) || id <= 0) return deny();
  // Contractors and expense categories are group-wide catalogs with no company scope.
  if (kind === 'contractors') {
    if (!await Contractor.findByPk(id)) deny();
    return;
  }
  if (kind === 'expense-categories') {
    if (!await ExpenseCategory.findByPk(id)) deny();
    return;
  }
  const direct = { projects: Project, 'contractor-accounts': ContractorProjectAccount, custody: CashCustody, 'bank-accounts': BankAccount, vouchers: Voucher, 'disbursement-orders': DisbursementOrder };
  if (kind in direct) {
    const model = direct[kind as keyof typeof direct];
    const row = await (model as unknown as typeof Project).findByPk(id);
    if (!row || row.company_id !== companyId) deny();
    return;
  }
  if (kind === 'users') {
    if (!await UserCompany.findOne({ where: { user_id: id, company_id: companyId } })) deny();
    return;
  }
  const relations: Record<string, [typeof ContractorProjectAccount, string, string]> = {
    extracts: [ContractorExtract as unknown as typeof ContractorProjectAccount, 'contractor_account_id', 'contractor-accounts'],
    orders: [ContractorOrder as unknown as typeof ContractorProjectAccount, 'project_id', 'projects'],
    revenues: [ProjectRevenue as unknown as typeof ContractorProjectAccount, 'project_id', 'projects'],
    costs: [ProjectCostEntry as unknown as typeof ContractorProjectAccount, 'project_id', 'projects'],
    lines: [VoucherLine as unknown as typeof ContractorProjectAccount, 'voucher_id', 'vouchers'],
    'cheque-events': [ChequeEvent as unknown as typeof ContractorProjectAccount, 'cheque_id', 'cheques'],
  };
  if (relations[kind]) {
    const [model, field, parent] = relations[kind];
    const row = await model.findByPk(id);
    if (!row) return deny();
    await assertBranchRecord(parent, Number(row.get(field)), companyId);
    return;
  }
  if (kind === 'cheques') {
    const row = await Cheque.findByPk(id);
    if (!row) return deny();
    await assertBranchRecord('bank-accounts', row.bank_account_id, companyId);
    await assertBranchRecord('vouchers', row.voucher_id, companyId);
    return;
  }
  if (kind === 'attachments') {
    const row = await Attachment.findByPk(id);
    if (!row) return deny();
    if (row.voucher_id) await assertBranchRecord('vouchers', row.voucher_id, companyId);
    if (row.extract_id) await assertBranchRecord('extracts', row.extract_id, companyId);
    if (row.cheque_event_id) await assertBranchRecord('cheque-events', row.cheque_event_id, companyId);
    if (!row.voucher_id && !row.extract_id && !row.cheque_event_id) deny();
    return;
  }
  deny();
}
