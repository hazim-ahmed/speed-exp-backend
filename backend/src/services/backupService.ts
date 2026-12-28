import crypto from 'crypto';
import { Op, QueryTypes, Transaction } from 'sequelize';
import { sequelize } from '../config/database';
import { AppError } from '../errors/AppError';
import { ErrorCodes } from '../errors/errorCodes';
import {
  Attachment,
  AuditEvent,
  BankAccount,
  BankTransaction,
  CashCustody,
  CashMovement,
  Cheque,
  ChequeEvent,
  Company,
  Contractor,
  ContractorAccountAdjustment,
  ContractorExtract,
  ContractorOrder,
  ContractorOrderItem,
  ContractorProjectAccount,
  DatabaseBackup,
  DeviceToken,
  DisbursementOrder,
  DisbursementOrderPayment,
  ExpenseCategory,
  IdempotencyKey,
  Notification,
  Project,
  ProjectCostEntry,
  ProjectRevenue,
  SupervisorProject,
  User,
  UserCompany,
  Voucher,
  VoucherLine,
  VoucherSequence,
  WebPushSubscription,
} from '../models';
import type { BackupType } from '../models/DatabaseBackup';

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

function sha256Hex(content: string): string {
  return crypto.createHash('sha256').update(content, 'utf8').digest('hex');
}

export async function createDatabaseBackup(options: {
  backupType: BackupType;
  createdByUserId?: number | null;
}): Promise<BackupSummaryDto> {
  try {
    // Capture a consistent point-in-time snapshot across all tables using
    // PostgreSQL REPEATABLE READ + READ ONLY transaction isolation.
    const { tables, appliedMigrations, migrationInventoryStatus } = await sequelize.transaction(
      { isolationLevel: Transaction.ISOLATION_LEVELS.REPEATABLE_READ },
      async (transaction) => {
        await sequelize.query('SET TRANSACTION READ ONLY', { transaction });

        let migrationInventoryStatus: 'ok' | 'unavailable' = 'ok';
        const [
          companies,
          users,
          userCompanies,
          projects,
          expenseCategories,
          contractors,
          contractorAccounts,
          contractorAdjustments,
          cashCustodies,
          cashMovements,
          bankAccounts,
          bankTransactions,
          voucherSequences,
          vouchers,
          voucherLines,
          cheques,
          chequeEvents,
          contractorExtracts,
          contractorOrders,
          contractorOrderItems,
          disbursementOrders,
          disbursementOrderPayments,
          projectRevenues,
          projectCostEntries,
          supervisorProjects,
          attachments,
          deviceTokens,
          webPushSubscriptions,
          auditEvents,
          notifications,
          idempotencyKeys,
          migrationsRows,
        ] = await Promise.all([
          Company.findAll({ raw: true, transaction }),
          User.findAll({ attributes: { exclude: ['password_hash'] }, raw: true, transaction }),
          UserCompany.findAll({ raw: true, transaction }),
          Project.findAll({ raw: true, transaction }),
          ExpenseCategory.findAll({ raw: true, transaction }),
          Contractor.findAll({ raw: true, transaction }),
          ContractorProjectAccount.findAll({ raw: true, transaction }),
          ContractorAccountAdjustment.findAll({ raw: true, transaction }),
          CashCustody.findAll({ raw: true, transaction }),
          CashMovement.findAll({ raw: true, transaction }),
          BankAccount.findAll({ raw: true, transaction }),
          BankTransaction.findAll({ raw: true, transaction }),
          VoucherSequence.findAll({ raw: true, transaction }),
          Voucher.findAll({ raw: true, transaction }),
          VoucherLine.findAll({ raw: true, transaction }),
          Cheque.findAll({ raw: true, transaction }),
          ChequeEvent.findAll({ raw: true, transaction }),
          ContractorExtract.findAll({ raw: true, transaction }),
          ContractorOrder.findAll({ raw: true, transaction }),
          ContractorOrderItem.findAll({ raw: true, transaction }),
          DisbursementOrder.findAll({ raw: true, transaction }),
          DisbursementOrderPayment.findAll({ raw: true, transaction }),
          ProjectRevenue.findAll({ raw: true, transaction }),
          ProjectCostEntry.findAll({ raw: true, transaction }),
          SupervisorProject.findAll({ raw: true, transaction }),
          Attachment.findAll({
            attributes: { exclude: ['file_data'] },
            raw: true,
            transaction,
          }),
          DeviceToken.findAll({ raw: true, transaction }),
          WebPushSubscription.findAll({ raw: true, transaction }),
          AuditEvent.findAll({ raw: true, transaction }),
          Notification.findAll({ raw: true, transaction }),
          IdempotencyKey.findAll({ raw: true, transaction }),
          sequelize
            .query<{ name: string }>('SELECT name FROM sequelize_meta ORDER BY name ASC', {
              type: QueryTypes.SELECT,
              transaction,
            })
            .catch(() => {
              migrationInventoryStatus = 'unavailable';
              return [] as Array<{ name: string }>;
            }),
        ]);

        return {
          tables: {
            companies,
            users,
            userCompanies,
            projects,
            expenseCategories,
            contractors,
            contractorAccounts,
            contractorAdjustments,
            cashCustodies,
            cashMovements,
            bankAccounts,
            bankTransactions,
            voucherSequences,
            vouchers,
            voucherLines,
            cheques,
            chequeEvents,
            contractorExtracts,
            contractorOrders,
            contractorOrderItems,
            disbursementOrders,
            disbursementOrderPayments,
            projectRevenues,
            projectCostEntries,
            supervisorProjects,
            attachments,
            deviceTokens,
            webPushSubscriptions,
            auditEvents,
            notifications,
            idempotencyKeys,
          },
          appliedMigrations: migrationsRows.map((m) => m.name),
          migrationInventoryStatus,
        };
      },
    );

    const rowCounts: Record<string, number> = {};
    for (const [key, list] of Object.entries(tables)) {
      rowCounts[key] = list.length;
    }

    const tablesChecksumSha256 = sha256Hex(JSON.stringify(tables));

    const snapshot = {
      exportedAt: new Date().toISOString(),
      backupType: options.backupType,
      manifest: {
        format: 'logical_json_snapshot_v2',
        isolationLevel: 'REPEATABLE READ (READ ONLY)',
        isFullDisasterRecoveryBackup: false,
        excludedSensitiveOrBinaryFields: ['users.password_hash', 'attachments.file_data'],
        disasterRecoveryNote:
          'هذا التصدير لقطة منطقية متسقة للبيانات بدون كلمات المرور وبايتات المرفقات. للاستعادة الكاملة للنظام استخدم pg_dump ونسخة المرفقات المشفرة عبر scripts/backup-office.ps1.',
        checksumSha256: tablesChecksumSha256,
        migrationInventoryStatus,
        appliedMigrationsCount: appliedMigrations.length,
        appliedMigrations,
      },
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

    if (options.createdByUserId) {
      await AuditEvent.create({
        entity_type: 'database_backup',
        entity_id: created.id,
        action: 'created',
        actor_user_id: options.createdByUserId,
        metadata: {
          backupType: options.backupType,
          sizeBytes,
          checksumSha256: tablesChecksumSha256,
        },
      });
    }

    // Prune only old COMPLETED backups so failed runs never evict valid snapshots.
    const oldRows = await DatabaseBackup.findAll({
      attributes: ['id'],
      where: { status: 'completed' },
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
  } catch (err) {
    const message = err instanceof Error ? err.message : 'Unknown backup error';
    await DatabaseBackup.create({
      backup_type: options.backupType,
      created_by_user_id: options.createdByUserId ?? null,
      status: 'failed',
      size_bytes: 0,
      row_counts: {},
      payload_json: JSON.stringify({
        failedAt: new Date().toISOString(),
        error: message,
      }),
      created_at: new Date(),
    }).catch(() => {});
    throw err;
  }
}

export async function listDatabaseBackups(limit = 20): Promise<BackupSummaryDto[]> {
  const safeLimit = Math.min(Math.max(1, limit), 50);
  const rows = await DatabaseBackup.findAll({
    attributes: [
      'id',
      'backup_type',
      'created_by_user_id',
      'status',
      'size_bytes',
      'row_counts',
      'created_at',
    ],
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
  actorUserId?: number,
): Promise<{ filename: string; payloadJson: string; checksumSha256: string }> {
  const backup = await DatabaseBackup.findByPk(backupId);
  if (!backup) {
    throw AppError.notFound('النسخة الاحتياطية غير موجودة');
  }
  if (backup.status !== 'completed') {
    throw AppError.conflict(ErrorCodes.CONFLICT, 'لا يمكن تنزيل نسخة احتياطية فاشلة');
  }

  // Strictly parse and verify backup JSON & embedded manifest checksum
  let parsed: { manifest?: { checksumSha256?: string }; tables?: unknown };
  try {
    parsed = JSON.parse(backup.payload_json) as {
      manifest?: { checksumSha256?: string };
      tables?: unknown;
    };
  } catch {
    throw new AppError(
      500,
      ErrorCodes.INTERNAL_ERROR,
      'ملف النسخة الاحتياطية تالف ولا يمكن تحليله كـ JSON صالح',
    );
  }

  if (!parsed || typeof parsed !== 'object' || parsed.tables === undefined) {
    throw new AppError(
      500,
      ErrorCodes.INTERNAL_ERROR,
      'ملف النسخة الاحتياطية غير مكتمل ويفتقد بيانات الجداول',
    );
  }

  if (parsed.manifest?.checksumSha256) {
    const actual = sha256Hex(JSON.stringify(parsed.tables));
    if (actual !== parsed.manifest.checksumSha256) {
      throw new AppError(
        500,
        ErrorCodes.INTERNAL_ERROR,
        'فشل التحقق من سلامة النسخة الاحتياطية (تعارض Checksum)',
      );
    }
  }

  const checksumSha256 = sha256Hex(backup.payload_json);

  if (actorUserId) {
    await AuditEvent.create({
      entity_type: 'database_backup',
      entity_id: backup.id,
      action: 'downloaded',
      actor_user_id: actorUserId,
      metadata: { checksumSha256 },
    });
  }

  const datePart = new Date(backup.created_at).toISOString().slice(0, 10);
  return {
    filename: `bunyan-backup-${datePart}-${backup.id}.json`,
    payloadJson: backup.payload_json,
    checksumSha256,
  };
}
