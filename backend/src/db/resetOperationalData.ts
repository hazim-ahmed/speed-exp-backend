import { sequelize } from '../config/database';
import { logger } from '../config/logger';
import { redisCache } from '../config/redis';
import { AuditEvent, User } from '../models';

/**
 * Runs a single-use operational data reset when ONE_TIME_RESET_TOKEN is set.
 * Preserves companies, users and their company memberships, expense_categories, and
 * custodies (their balances return to zero).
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
    if (!primaryAdmin) {
      throw new Error('Operational reset requires an admin user to record the audit marker');
    }

    // No CASCADE: users.contractor_id references contractors, so cascading would wipe users.
    await sequelize.query(
      `
      TRUNCATE TABLE
        disbursement_order_payments,
        disbursement_orders,
        idempotency_keys,
        contractor_order_items,
        contractor_orders,
        contractor_extracts,
        attachments,
        cheque_events,
        cheques,
        bank_transactions,
        cash_movements,
        voucher_lines,
        vouchers,
        voucher_sequences,
        project_revenues,
        project_cost_entries,
        contractor_account_adjustments,
        contractor_project_accounts,
        supervisor_projects,
        projects,
        bank_accounts,
        notifications,
        audit_events
      RESTART IDENTITY;
      `,
      { transaction },
    );

    await sequelize.query(
      `
      UPDATE users SET contractor_id = NULL WHERE contractor_id IS NOT NULL;
      DELETE FROM contractors;
      SELECT setval(pg_get_serial_sequence('contractors', 'id'), 1, false);
      `,
      { transaction },
    );

    await sequelize.query(
      `
      INSERT INTO cash_movements (custody_id, voucher_id, movement_type, amount, effective_date, note, created_at)
      SELECT id, NULL, 'opening', 0.00, opened_on, 'الرصيد الافتتاحي للعهدة', NOW()
      FROM cash_custody;
      `,
      { transaction },
    );

    await AuditEvent.create(
      {
        entity_type: 'system',
        entity_id: 0,
        action: 'operational_reset',
        actor_user_id: primaryAdmin.id,
        company_id: null,
        reason: token,
        metadata: {
          preservedCompanies: true,
          preservedUsers: true,
          preservedExpenseCategories: true,
          custodyBalancesReset: true,
        },
      },
      { transaction },
    );
  });

  await redisCache.invalidateAllAccounting();
  await redisCache.invalidatePrefix('projects:');

  logger.info({ token }, 'One-time operational database reset completed');
  return true;
}
