import { Op } from 'sequelize';
import {
  AuditEvent,
  BankAccount,
  BankTransaction,
  CashCustody,
  CashMovement,
  Cheque,
  ChequeEvent,
  Contractor,
  ContractorAccountAdjustment,
  ContractorExtract,
  ContractorOrder,
  ContractorOrderItem,
  ContractorProjectAccount,
  DatabaseBackup,
  ExpenseCategory,
  Notification,
  Project,
  ProjectCostEntry,
  ProjectRevenue,
  SupervisorProject,
  User,
  Voucher,
  VoucherLine,
} from '../models';
import type { BackupType } from '../models/DatabaseBackup';
import { AppError } from '../errors/AppError';

const MAX_RETAINED_BACKUPS = 14;

export interface BackupSummaryDto {
  id: number;
  backupType: BackupType;
  createdByUserId: number | null;
  status: string;
  sizeBytes: number;
  rowCounts: Record<string, number>;
  createdAt: Date;
}

function toSummaryDto(backup: DatabaseBackup): BackupSummaryDto {
  return {
    id: backup.id,
    backupType: backup.backup_type,
    createdByUserId: backup.created_by_user_id,
    status: backup.status,
    sizeBytes: backup.size_bytes,
    rowCounts: backup.row_counts ?? {},
    createdAt: backup.created_at,
  };
}

export async function createDatabaseBackup(options: {
  backupType: BackupType;
  createdByUserId?: number | null;
}): Promise<BackupSummaryDto> {
  const [
    users,
    projects,
    expenseCategories,
    contractors,
    contractorAccounts,
    contractorAdjustments,
    cashCustodies,
    cashMovements,
    bankAccounts,
    bankTransactions,
    vouchers,
    voucherLines,
    cheques,
    chequeEvents,
    contractorExtracts,
    contractorOrders,
    contractorOrderItems,
    projectRevenues,
    projectCostEntries,
    supervisorProjects,
    auditEvents,
    notifications,
  ] = await Promise.all([
    User.findAll({ attributes: { exclude: ['password_hash'] }, raw: true }),
    Project.findAll({ raw: true }),
    ExpenseCategory.findAll({ raw: true }),
    Contractor.findAll({ raw: true }),
    ContractorProjectAccount.findAll({ raw: true }),
    ContractorAccountAdjustment.findAll({ raw: true }),
    CashCustody.findAll({ raw: true }),
    CashMovement.findAll({ raw: true }),
    BankAccount.findAll({ raw: true }),
    BankTransaction.findAll({ raw: true }),
    Voucher.findAll({ raw: true }),
    VoucherLine.findAll({ raw: true }),
    Cheque.findAll({ raw: true }),
    ChequeEvent.findAll({ raw: true }),
    ContractorExtract.findAll({ raw: true }),
    ContractorOrder.findAll({ raw: true }),
    ContractorOrderItem.findAll({ raw: true }),
    ProjectRevenue.findAll({ raw: true }),
    ProjectCostEntry.findAll({ raw: true }),
    SupervisorProject.findAll({ raw: true }),
    AuditEvent.findAll({ raw: true }),
    Notification.findAll({ raw: true }),
  ]);

  const tables = {
    users,
    projects,
    expenseCategories,
    contractors,
    contractorAccounts,
    contractorAdjustments,
    cashCustodies,
    cashMovements,
    bankAccounts,
    bankTransactions,
    vouchers,
    voucherLines,
    cheques,
    chequeEvents,
    contractorExtracts,
    contractorOrders,
    contractorOrderItems,
    projectRevenues,
    projectCostEntries,
    supervisorProjects,
    auditEvents,
    notifications,
  };

  const rowCounts: Record<string, number> = {};
  for (const [key, list] of Object.entries(tables)) {
    rowCounts[key] = list.length;
  }

  const snapshot = {
    exportedAt: new Date().toISOString(),
    backupType: options.backupType,
    rowCounts,
    tables,
  };

  const payloadJson = JSON.stringify(snapshot);
  const sizeBytes = Buffer.byteLength(payloadJson, 'utf8');

  const created = await DatabaseBackup.create({
    backup_type: options.backupType,
    created_by_user_id: options.createdByUserId ?? null,
    status: 'completed',
    size_bytes: sizeBytes,
    row_counts: rowCounts,
    payload_json: payloadJson,
    created_at: new Date(),
  });

  // Retain only the latest MAX_RETAINED_BACKUPS snapshots
  const oldRows = await DatabaseBackup.findAll({
    attributes: ['id'],
    order: [
      ['created_at', 'DESC'],
      ['id', 'DESC'],
    ],
    offset: MAX_RETAINED_BACKUPS,
  });

  if (oldRows.length > 0) {
    await DatabaseBackup.destroy({
      where: {
        id: { [Op.in]: oldRows.map((r) => r.id) },
      },
    });
  }

  return toSummaryDto(created);
}

export async function listDatabaseBackups(limit = 20): Promise<BackupSummaryDto[]> {
  const safeLimit = Math.min(Math.max(1, limit), 50);
  const rows = await DatabaseBackup.findAll({
    attributes: ['id', 'backup_type', 'created_by_user_id', 'status', 'size_bytes', 'row_counts', 'created_at'],
    order: [
      ['created_at', 'DESC'],
      ['id', 'DESC'],
    ],
    limit: safeLimit,
  });
  return rows.map(toSummaryDto);
}

export async function getDatabaseBackupDownload(
  backupId: number,
): Promise<{ filename: string; payloadJson: string }> {
  const backup = await DatabaseBackup.findByPk(backupId);
  if (!backup) {
    throw AppError.notFound('النسخة الاحتياطية غير موجودة');
  }
  const datePart = new Date(backup.created_at).toISOString().slice(0, 10);
  return {
    filename: `bunyan-backup-${datePart}-${backup.id}.json`,
    payloadJson: backup.payload_json,
  };
}
