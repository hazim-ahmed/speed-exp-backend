import bcrypt from 'bcryptjs';
import { sequelize } from '../../src/config/database';
import { runMigrations } from '../../src/db/migrator';
import { CashCustody, CashMovement, initModels, User } from '../../src/models';

let initialized = false;

export async function ensureTestDbReady(): Promise<void> {
  if (!initialized) {
    initModels(sequelize);
    await sequelize.authenticate();
    await runMigrations(sequelize);
    initialized = true;
  }
}

export async function resetTestData(): Promise<void> {
  await sequelize.query(`
    TRUNCATE TABLE
      idempotency_keys,
      database_backups,
      notifications,
      disbursement_order_payments,
      disbursement_orders,
      contractor_order_items,
      contractor_orders,
      contractor_extracts,
      supervisor_projects,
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
      expense_categories,
      contractor_account_adjustments,
      contractor_project_accounts,
      contractors,
      projects,
      users
    RESTART IDENTITY CASCADE;
  `);
}

export async function seedTestAdmin(
  loginName = 'admin',
  password = 'AdminPassword123!',
  fullName = 'المدير المسؤول',
): Promise<User> {
  const passwordHash = await bcrypt.hash(password, 6);
  return User.create({
    full_name: fullName,
    login_name: loginName,
    password_hash: passwordHash,
    role: 'admin',
    is_active: true,
  });
}

export async function seedCustodyWithOpening(
  holderUserId: number,
  openingAmount: string,
  openedOn = '2026-01-01',
): Promise<CashCustody> {
  const custody = await CashCustody.create({
    holder_user_id: holderUserId,
    name: 'العهدة النقدية الرئيسية',
    opened_on: openedOn,
  });
  await CashMovement.create({
    custody_id: custody.id,
    voucher_id: null,
    movement_type: 'opening',
    amount: openingAmount,
    effective_date: openedOn,
    note: 'رصيد افتتاحي',
  });
  return custody;
}
