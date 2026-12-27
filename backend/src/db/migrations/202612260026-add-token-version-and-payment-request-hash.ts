import { DataTypes, QueryInterface } from 'sequelize';

export async function up(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.addColumn('users', 'token_version', {
    type: DataTypes.INTEGER,
    allowNull: false,
    defaultValue: 1,
  });

  await queryInterface.addColumn('disbursement_order_payments', 'request_hash', {
    type: DataTypes.STRING(64),
    allowNull: true,
  });

  // Backfill only unambiguous single-voucher legacy payments where paid_amount
  // matches the linked voucher's exact amount. Multi-payment legacy orders
  // (where paid_amount != v.amount) are intentionally left for explicit
  // reconciliation rather than misattributing the full total to the last voucher.
  await queryInterface.sequelize.query(`
    INSERT INTO disbursement_order_payments (
      disbursement_order_id,
      voucher_id,
      amount,
      idempotency_key,
      request_hash,
      created_by_user_id,
      created_at
    )
    SELECT
      o.id,
      o.paid_voucher_id,
      v.amount,
      NULL,
      NULL,
      COALESCE(v.confirmed_by, v.created_by, o.created_by_user_id),
      COALESCE(v.confirmed_at, o.updated_at, o.created_at, NOW())
    FROM disbursement_orders o
    INNER JOIN vouchers v ON v.id = o.paid_voucher_id
    WHERE o.paid_voucher_id IS NOT NULL
      AND o.paid_amount > 0
      AND v.amount = o.paid_amount
      AND NOT EXISTS (
        SELECT 1
        FROM disbursement_order_payments p
        WHERE p.voucher_id = o.paid_voucher_id
      );
  `);
}

export async function down(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.removeColumn('disbursement_order_payments', 'request_hash');
  await queryInterface.removeColumn('users', 'token_version');
}
