import { DataTypes, QueryInterface } from 'sequelize';

export async function up(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.sequelize.query(`
    ALTER TABLE disbursement_orders
      ADD CONSTRAINT chk_disbursement_orders_amount_positive CHECK (amount > 0),
      ADD CONSTRAINT chk_disbursement_orders_paid_bounds CHECK (paid_amount >= 0 AND paid_amount <= amount);
  `);

  await queryInterface.createTable('disbursement_order_payments', {
    id: {
      type: DataTypes.INTEGER,
      autoIncrement: true,
      primaryKey: true,
    },
    disbursement_order_id: {
      type: DataTypes.INTEGER,
      allowNull: false,
      references: { model: 'disbursement_orders', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'CASCADE',
    },
    voucher_id: {
      type: DataTypes.INTEGER,
      allowNull: false,
      unique: true,
      references: { model: 'vouchers', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
    },
    amount: {
      type: DataTypes.DECIMAL(14, 2),
      allowNull: false,
    },
    idempotency_key: {
      type: DataTypes.STRING(120),
      allowNull: true,
    },
    created_by_user_id: {
      type: DataTypes.INTEGER,
      allowNull: false,
      references: { model: 'users', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
    },
    created_at: {
      type: DataTypes.DATE,
      allowNull: false,
      defaultValue: DataTypes.NOW,
    },
  });

  await queryInterface.sequelize.query(`
    ALTER TABLE disbursement_order_payments
      ADD CONSTRAINT chk_disbursement_order_payments_amount_positive CHECK (amount > 0);
  `);

  await queryInterface.sequelize.query(`
    CREATE UNIQUE INDEX uq_disbursement_order_payments_order_idem
      ON disbursement_order_payments (disbursement_order_id, idempotency_key)
      WHERE idempotency_key IS NOT NULL;
  `);
}

export async function down(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.dropTable('disbursement_order_payments');
  await queryInterface.sequelize.query(`
    ALTER TABLE disbursement_orders
      DROP CONSTRAINT IF EXISTS chk_disbursement_orders_paid_bounds,
      DROP CONSTRAINT IF EXISTS chk_disbursement_orders_amount_positive;
  `);
}
