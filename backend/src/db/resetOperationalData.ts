import { QueryTypes } from 'sequelize';
import { sequelize } from '../config/database';
import { logger } from '../config/logger';
import { redisCache } from '../config/redis';
import { AuditEvent, User } from '../models';

/**
 * Runs a single-use operational data reset when ONE_TIME_RESET_TOKEN is set.
 * Preserves schema (sequelize_meta), expense_categories, and the primary admin user.
 * Records the token in audit_events so subsequent restarts are guaranteed no-ops.
 */
export async function runOneTimeOperationalResetIfConfigured(): Promise<boolean> {
  const token = process.env.ONE_TIME_RESET_TOKEN?.trim();
  if (!token) {
    return false;
  }

  const alreadyExecuted = await AuditEvent.findOne({
    where: {
      entity_type: 'system',
      action: 'operational_reset',
      reason: token,
    },
  });

  if (alreadyExecuted) {
    logger.info({ token }, 'One-time operational reset already executed; skipping');
    return false;
  }

  await sequelize.transaction(async (transaction) => {
    const primaryAdmin = await User.findOne({
      where: { role: 'admin' },
      order: [['id', 'ASC']],
      transaction,
    });

    await sequelize.query(
      `
      TRUNCATE TABLE
        contractor_order_items,
        contractor_orders,
        device_tokens,
        notifications,
        supervisor_projects,
        contractor_extracts,
        audit_events,
        attachments,
        bank_transactions,
        cheque_events,
        cheques,
        cash_movements,
        voucher_lines,
        vouchers,
        voucher_sequences,
        project_cost_entries,
        project_revenues,
        bank_accounts,
        cash_custody,
        contractor_account_adjustments,
        contractor_project_accounts,
        contractors,
        projects
      RESTART IDENTITY CASCADE;
      `,
      { transaction },
    );

    if (primaryAdmin) {
      await sequelize.query('DELETE FROM users WHERE id <> :adminId', {
        replacements: { adminId: primaryAdmin.id },
        type: QueryTypes.DELETE,
        transaction,
      });
    } else {
      await sequelize.query("DELETE FROM users WHERE role <> 'admin'", {
        type: QueryTypes.DELETE,
        transaction,
      });
    }

    await sequelize.query(
      "SELECT setval(pg_get_serial_sequence('users', 'id'), COALESCE((SELECT MAX(id) FROM users), 1))",
      { transaction },
    );

    if (primaryAdmin) {
      await AuditEvent.create(
        {
          entity_type: 'system',
          entity_id: 0,
          action: 'operational_reset',
          actor_user_id: primaryAdmin.id,
          reason: token,
          metadata: {
            preservedAdminId: primaryAdmin.id,
            preservedExpenseCategories: true,
          },
        },
        { transaction },
      );
    }
  });

  await redisCache.invalidateAllAccounting();
  await redisCache.invalidatePrefix('projects:');

  logger.info({ token }, 'One-time operational database reset completed');
  return true;
}
