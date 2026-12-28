import { Sequelize } from 'sequelize';
import { initUserModel, User } from './User';
import { initProjectModel, Project } from './Project';
import { initContractorModel, Contractor } from './Contractor';
import {
  initContractorProjectAccountModel,
  ContractorProjectAccount,
} from './ContractorProjectAccount';
import {
  initContractorAccountAdjustmentModel,
  ContractorAccountAdjustment,
} from './ContractorAccountAdjustment';
import { initExpenseCategoryModel, ExpenseCategory } from './ExpenseCategory';
import { initCashCustodyModel, CashCustody } from './CashCustody';
import { initCashMovementModel, CashMovement } from './CashMovement';
import { initBankAccountModel, BankAccount } from './BankAccount';
import { initBankTransactionModel, BankTransaction } from './BankTransaction';
import { initVoucherSequenceModel, VoucherSequence } from './VoucherSequence';
import { initVoucherModel, Voucher } from './Voucher';
import { initVoucherLineModel, VoucherLine } from './VoucherLine';
import { initChequeModel, Cheque } from './Cheque';
import { initChequeEventModel, ChequeEvent } from './ChequeEvent';
import { initAttachmentModel, Attachment } from './Attachment';
import { initProjectRevenueModel, ProjectRevenue } from './ProjectRevenue';
import { initProjectCostEntryModel, ProjectCostEntry } from './ProjectCostEntry';
import { initAuditEventModel, AuditEvent } from './AuditEvent';
import { initContractorExtractModel, ContractorExtract } from './ContractorExtract';
import { initSupervisorProjectModel, SupervisorProject } from './SupervisorProject';
import { initNotificationModel, Notification } from './Notification';
import { initDeviceTokenModel, DeviceToken } from './DeviceToken';
import { initContractorOrderModel, ContractorOrder } from './ContractorOrder';
import { initContractorOrderItemModel, ContractorOrderItem } from './ContractorOrderItem';
import { initWebPushSubscriptionModel, WebPushSubscription } from './WebPushSubscription';
import { initDatabaseBackupModel, DatabaseBackup } from './DatabaseBackup';
import { initDisbursementOrderModel, DisbursementOrder } from './DisbursementOrder';
import {
  initDisbursementOrderPaymentModel,
  DisbursementOrderPayment,
} from './DisbursementOrderPayment';
import { initIdempotencyKeyModel, IdempotencyKey } from './IdempotencyKey';
import { initCompanyModel, Company } from './Company';
import { initUserCompanyModel, UserCompany } from './UserCompany';

export function initModels(sequelize: Sequelize) {
  initUserModel(sequelize);
  initProjectModel(sequelize);
  initContractorModel(sequelize);
  initContractorProjectAccountModel(sequelize);
  initContractorAccountAdjustmentModel(sequelize);
  initExpenseCategoryModel(sequelize);
  initCashCustodyModel(sequelize);
  initCashMovementModel(sequelize);
  initBankAccountModel(sequelize);
  initBankTransactionModel(sequelize);
  initVoucherSequenceModel(sequelize);
  initVoucherModel(sequelize);
  initVoucherLineModel(sequelize);
  initChequeModel(sequelize);
  initChequeEventModel(sequelize);
  initAttachmentModel(sequelize);
  initProjectRevenueModel(sequelize);
  initProjectCostEntryModel(sequelize);
  initAuditEventModel(sequelize);
  initContractorExtractModel(sequelize);
  initSupervisorProjectModel(sequelize);
  initNotificationModel(sequelize);
  initDeviceTokenModel(sequelize);
  initContractorOrderModel(sequelize);
  initContractorOrderItemModel(sequelize);
  initWebPushSubscriptionModel(sequelize);
  initDatabaseBackupModel(sequelize);
  initDisbursementOrderModel(sequelize);
  initDisbursementOrderPaymentModel(sequelize);
  initIdempotencyKeyModel(sequelize);
  initCompanyModel(sequelize);
  initUserCompanyModel(sequelize);

  // Contractor <-> Project accounts
  Contractor.hasMany(ContractorProjectAccount, { foreignKey: 'contractor_id', as: 'accounts' });
  ContractorProjectAccount.belongsTo(Contractor, { foreignKey: 'contractor_id', as: 'contractor' });

  Project.hasMany(ContractorProjectAccount, { foreignKey: 'project_id', as: 'contractorAccounts' });
  ContractorProjectAccount.belongsTo(Project, { foreignKey: 'project_id', as: 'project' });

  ExpenseCategory.hasMany(ContractorProjectAccount, {
    foreignKey: 'expense_category_id',
    as: 'contractorAccounts',
  });
  ContractorProjectAccount.belongsTo(ExpenseCategory, {
    foreignKey: 'expense_category_id',
    as: 'expenseCategory',
  });

  ContractorProjectAccount.hasMany(ContractorAccountAdjustment, {
    foreignKey: 'account_id',
    as: 'adjustments',
  });
  ContractorAccountAdjustment.belongsTo(ContractorProjectAccount, {
    foreignKey: 'account_id',
    as: 'account',
  });
  ContractorAccountAdjustment.belongsTo(User, { foreignKey: 'recorded_by', as: 'recordedBy' });

  // Cash custody & movements
  User.hasOne(CashCustody, { foreignKey: 'holder_user_id', as: 'cashCustody' });
  CashCustody.belongsTo(User, { foreignKey: 'holder_user_id', as: 'holder' });

  CashCustody.hasMany(CashMovement, { foreignKey: 'custody_id', as: 'movements' });
  CashMovement.belongsTo(CashCustody, { foreignKey: 'custody_id', as: 'custody' });
  CashMovement.belongsTo(Voucher, { foreignKey: 'voucher_id', as: 'voucher' });
  Company.hasMany(UserCompany, { foreignKey: 'company_id', as: 'memberships' });
  UserCompany.belongsTo(Company, { foreignKey: 'company_id', as: 'company' });
  User.hasMany(UserCompany, { foreignKey: 'user_id', as: 'companyMemberships' });
  UserCompany.belongsTo(User, { foreignKey: 'user_id', as: 'user' });
  Company.hasMany(Project, { foreignKey: 'company_id', as: 'projects' });
  Project.belongsTo(Company, { foreignKey: 'company_id', as: 'company' });
  Company.hasMany(CashCustody, { foreignKey: 'company_id', as: 'custodies' });
  CashCustody.belongsTo(Company, { foreignKey: 'company_id', as: 'company' });

  // Bank accounts & transactions
  BankAccount.hasMany(BankTransaction, { foreignKey: 'bank_account_id', as: 'transactions' });
  BankTransaction.belongsTo(BankAccount, { foreignKey: 'bank_account_id', as: 'bankAccount' });
  BankTransaction.belongsTo(Voucher, { foreignKey: 'voucher_id', as: 'voucher' });
  BankTransaction.belongsTo(ChequeEvent, { foreignKey: 'cheque_event_id', as: 'chequeEvent' });

  // Vouchers & lines
  Voucher.hasMany(VoucherLine, { foreignKey: 'voucher_id', as: 'lines' });
  VoucherLine.belongsTo(Voucher, { foreignKey: 'voucher_id', as: 'voucher' });

  Voucher.belongsTo(User, { foreignKey: 'created_by', as: 'creator' });
  Voucher.belongsTo(User, { foreignKey: 'confirmed_by', as: 'confirmer' });
  Voucher.belongsTo(BankAccount, { foreignKey: 'bank_account_id', as: 'bankAccount' });
  Voucher.belongsTo(Voucher, { foreignKey: 'related_voucher_id', as: 'relatedVoucher' });
  Voucher.hasMany(Voucher, { foreignKey: 'related_voucher_id', as: 'correctionVouchers' });
  Voucher.hasOne(CashMovement, { foreignKey: 'voucher_id', as: 'cashMovement' });
  Voucher.hasMany(BankTransaction, { foreignKey: 'voucher_id', as: 'bankTransactions' });
  Voucher.hasOne(Cheque, { foreignKey: 'voucher_id', as: 'cheque' });
  Voucher.hasMany(Attachment, { foreignKey: 'voucher_id', as: 'attachments' });

  VoucherLine.belongsTo(Project, { foreignKey: 'project_id', as: 'project' });
  VoucherLine.belongsTo(ContractorProjectAccount, {
    foreignKey: 'contractor_account_id',
    as: 'contractorAccount',
  });
  VoucherLine.belongsTo(ExpenseCategory, {
    foreignKey: 'expense_category_id',
    as: 'expenseCategory',
  });
  VoucherLine.belongsTo(ProjectRevenue, { foreignKey: 'revenue_entry_id', as: 'revenueEntry' });
  VoucherLine.belongsTo(ProjectCostEntry, { foreignKey: 'cost_entry_id', as: 'costEntry' });
  VoucherLine.belongsTo(ContractorExtract, { foreignKey: 'extract_id', as: 'extract' });
  VoucherLine.belongsTo(VoucherLine, { foreignKey: 'related_line_id', as: 'relatedLine' });

  // Contractor extracts (المستخلصات)
  ContractorProjectAccount.hasMany(ContractorExtract, {
    foreignKey: 'contractor_account_id',
    as: 'extracts',
  });
  ContractorExtract.belongsTo(ContractorProjectAccount, {
    foreignKey: 'contractor_account_id',
    as: 'contractorAccount',
  });
  ContractorExtract.belongsTo(User, { foreignKey: 'supervisor_user_id', as: 'supervisor' });
  ContractorExtract.belongsTo(User, { foreignKey: 'rejected_by', as: 'rejectedByUser' });
  ContractorExtract.hasMany(VoucherLine, { foreignKey: 'extract_id', as: 'voucherLines' });
  ContractorExtract.hasMany(Attachment, { foreignKey: 'extract_id', as: 'attachments' });

  // Cheques & events
  BankAccount.hasMany(Cheque, { foreignKey: 'bank_account_id', as: 'cheques' });
  Cheque.belongsTo(BankAccount, { foreignKey: 'bank_account_id', as: 'bankAccount' });
  Cheque.belongsTo(Voucher, { foreignKey: 'voucher_id', as: 'voucher' });

  Cheque.hasMany(ChequeEvent, { foreignKey: 'cheque_id', as: 'events' });
  ChequeEvent.belongsTo(Cheque, { foreignKey: 'cheque_id', as: 'cheque' });
  ChequeEvent.belongsTo(User, { foreignKey: 'recorded_by', as: 'recordedBy' });
  ChequeEvent.hasMany(Attachment, { foreignKey: 'cheque_event_id', as: 'attachments' });
  ChequeEvent.hasOne(BankTransaction, { foreignKey: 'cheque_event_id', as: 'bankTransaction' });

  // Attachments
  Attachment.belongsTo(Voucher, { foreignKey: 'voucher_id', as: 'voucher' });
  Attachment.belongsTo(ChequeEvent, { foreignKey: 'cheque_event_id', as: 'chequeEvent' });
  Attachment.belongsTo(ContractorExtract, { foreignKey: 'extract_id', as: 'extract' });
  Attachment.belongsTo(User, { foreignKey: 'uploaded_by', as: 'uploader' });

  // Project revenues & costs
  Project.hasMany(ProjectRevenue, { foreignKey: 'project_id', as: 'revenues' });
  ProjectRevenue.belongsTo(Project, { foreignKey: 'project_id', as: 'project' });
  ProjectRevenue.belongsTo(User, { foreignKey: 'created_by', as: 'creator' });
  ProjectRevenue.belongsTo(ProjectRevenue, { foreignKey: 'related_entry_id', as: 'relatedEntry' });

  Project.hasMany(ProjectCostEntry, { foreignKey: 'project_id', as: 'costEntries' });
  ProjectCostEntry.belongsTo(Project, { foreignKey: 'project_id', as: 'project' });
  ProjectCostEntry.belongsTo(ContractorProjectAccount, {
    foreignKey: 'contractor_account_id',
    as: 'contractorAccount',
  });
  ProjectCostEntry.belongsTo(ExpenseCategory, {
    foreignKey: 'expense_category_id',
    as: 'expenseCategory',
  });
  ProjectCostEntry.belongsTo(ContractorExtract, { foreignKey: 'extract_id', as: 'extract' });
  ContractorExtract.hasOne(ProjectCostEntry, { foreignKey: 'extract_id', as: 'costEntry' });
  ProjectCostEntry.belongsTo(User, { foreignKey: 'created_by', as: 'creator' });
  ProjectCostEntry.belongsTo(ProjectCostEntry, {
    foreignKey: 'related_entry_id',
    as: 'relatedEntry',
  });

  // Audit events
  AuditEvent.belongsTo(User, { foreignKey: 'actor_user_id', as: 'actor' });

  // Supervisor <-> Project assignments
  User.belongsToMany(Project, {
    through: SupervisorProject,
    foreignKey: 'supervisor_user_id',
    otherKey: 'project_id',
    as: 'assignedProjects',
  });
  Project.belongsToMany(User, {
    through: SupervisorProject,
    foreignKey: 'project_id',
    otherKey: 'supervisor_user_id',
    as: 'assignedSupervisors',
  });
  SupervisorProject.belongsTo(User, { foreignKey: 'supervisor_user_id', as: 'supervisor' });
  SupervisorProject.belongsTo(Project, { foreignKey: 'project_id', as: 'project' });

  // Notifications
  User.hasMany(Notification, { foreignKey: 'user_id', as: 'notifications' });
  Notification.belongsTo(User, { foreignKey: 'user_id', as: 'user' });

  User.hasMany(DeviceToken, { foreignKey: 'user_id', as: 'deviceTokens' });
  DeviceToken.belongsTo(User, { foreignKey: 'user_id', as: 'user' });

  // Contractor orders & user <-> contractor link
  Contractor.hasMany(User, { foreignKey: 'contractor_id', as: 'users' });
  User.belongsTo(Contractor, { foreignKey: 'contractor_id', as: 'contractor' });

  Contractor.hasMany(ContractorOrder, { foreignKey: 'contractor_id', as: 'orders' });
  ContractorOrder.belongsTo(Contractor, { foreignKey: 'contractor_id', as: 'contractor' });

  Project.hasMany(ContractorOrder, { foreignKey: 'project_id', as: 'orders' });
  ContractorOrder.belongsTo(Project, { foreignKey: 'project_id', as: 'project' });

  User.hasMany(ContractorOrder, { foreignKey: 'created_by_user_id', as: 'createdOrders' });
  ContractorOrder.belongsTo(User, { foreignKey: 'created_by_user_id', as: 'creator' });

  User.hasMany(ContractorOrder, { foreignKey: 'reviewed_by_user_id', as: 'reviewedOrders' });
  ContractorOrder.belongsTo(User, { foreignKey: 'reviewed_by_user_id', as: 'reviewer' });

  User.hasMany(ContractorOrder, { foreignKey: 'delivered_by_user_id', as: 'deliveredOrders' });
  ContractorOrder.belongsTo(User, { foreignKey: 'delivered_by_user_id', as: 'receiver' });

  User.hasMany(ContractorOrder, { foreignKey: 'procurement_by_user_id', as: 'procuredOrders' });
  ContractorOrder.belongsTo(User, { foreignKey: 'procurement_by_user_id', as: 'procurementUser' });

  ContractorOrder.hasMany(ContractorOrderItem, { foreignKey: 'order_id', as: 'items' });
  ContractorOrderItem.belongsTo(ContractorOrder, { foreignKey: 'order_id', as: 'order' });

  User.hasMany(DisbursementOrder, { foreignKey: 'created_by_user_id', as: 'createdDisbursementOrders' });
  DisbursementOrder.belongsTo(User, { foreignKey: 'created_by_user_id', as: 'creator' });
  User.hasMany(DisbursementOrder, { foreignKey: 'rejected_by', as: 'rejectedDisbursementOrders' });
  DisbursementOrder.belongsTo(User, { foreignKey: 'rejected_by', as: 'rejector' });
  Project.hasMany(DisbursementOrder, { foreignKey: 'project_id', as: 'disbursementOrders' });
  DisbursementOrder.belongsTo(Project, { foreignKey: 'project_id', as: 'project' });
  ExpenseCategory.hasMany(DisbursementOrder, {
    foreignKey: 'expense_category_id',
    as: 'disbursementOrders',
  });
  DisbursementOrder.belongsTo(ExpenseCategory, {
    foreignKey: 'expense_category_id',
    as: 'expenseCategory',
  });
  Voucher.hasMany(DisbursementOrder, { foreignKey: 'paid_voucher_id', as: 'disbursementOrders' });
  DisbursementOrder.belongsTo(Voucher, { foreignKey: 'paid_voucher_id', as: 'paidVoucher' });

  DisbursementOrder.hasMany(DisbursementOrderPayment, {
    foreignKey: 'disbursement_order_id',
    as: 'payments',
  });
  DisbursementOrderPayment.belongsTo(DisbursementOrder, {
    foreignKey: 'disbursement_order_id',
    as: 'disbursementOrder',
  });
  Voucher.hasOne(DisbursementOrderPayment, {
    foreignKey: 'voucher_id',
    as: 'disbursementOrderPayment',
  });
  DisbursementOrderPayment.belongsTo(Voucher, {
    foreignKey: 'voucher_id',
    as: 'voucher',
  });
  User.hasMany(DisbursementOrderPayment, {
    foreignKey: 'created_by_user_id',
    as: 'disbursementOrderPayments',
  });
  DisbursementOrderPayment.belongsTo(User, {
    foreignKey: 'created_by_user_id',
    as: 'creator',
  });

  return {
    User,
    Project,
    Contractor,
    ContractorProjectAccount,
    ContractorAccountAdjustment,
    ExpenseCategory,
    CashCustody,
    CashMovement,
    BankAccount,
    BankTransaction,
    VoucherSequence,
    Voucher,
    VoucherLine,
    Cheque,
    ChequeEvent,
    Attachment,
    ProjectRevenue,
    ProjectCostEntry,
    AuditEvent,
    ContractorExtract,
    SupervisorProject,
    Notification,
    DeviceToken,
    ContractorOrder,
    ContractorOrderItem,
    WebPushSubscription,
    DatabaseBackup,
    DisbursementOrder,
    DisbursementOrderPayment,
    IdempotencyKey,
    Company,
    UserCompany,
  };
}

export {
  User,
  Project,
  Contractor,
  ContractorProjectAccount,
  ContractorAccountAdjustment,
  ExpenseCategory,
  CashCustody,
  CashMovement,
  BankAccount,
  BankTransaction,
  VoucherSequence,
  Voucher,
  VoucherLine,
  Cheque,
  ChequeEvent,
  Attachment,
  ProjectRevenue,
  ProjectCostEntry,
  AuditEvent,
  ContractorExtract,
  SupervisorProject,
  Notification,
  DeviceToken,
  ContractorOrder,
  ContractorOrderItem,
  WebPushSubscription,
  DatabaseBackup,
  DisbursementOrder,
  DisbursementOrderPayment,
  IdempotencyKey,
  Company,
  UserCompany,
};

export type { ProjectStatus } from './Project';
export type { AgreementMode, ContractorAccountStatus } from './ContractorProjectAccount';
export type { AdjustmentType } from './ContractorAccountAdjustment';
export type { CashMovementType } from './CashMovement';
export type { BankTransactionType, BankTransactionDirection } from './BankTransaction';
export type {
  VoucherDirection,
  VoucherPurpose,
  PaymentMethod,
  VoucherStatus,
} from './Voucher';
export type { ChequeStatus } from './Cheque';
export type { EntryStatus } from './ProjectRevenue';
export type { ProjectCostType } from './ProjectCostEntry';
export type { ExtractStatus } from './ContractorExtract';
