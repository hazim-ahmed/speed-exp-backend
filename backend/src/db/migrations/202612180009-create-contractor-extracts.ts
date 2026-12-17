import { DataTypes, QueryInterface } from 'sequelize';

export async function up(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.createTable('contractor_extracts', {
    id: {
      type: DataTypes.INTEGER,
      autoIncrement: true,
      primaryKey: true,
    },
    extract_no: {
      type: DataTypes.STRING(30),
      allowNull: false,
      unique: true,
    },
    contractor_account_id: {
      type: DataTypes.INTEGER,
      allowNull: false,
      references: { model: 'contractor_project_accounts', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
    },
    supervisor_user_id: {
      type: DataTypes.INTEGER,
      allowNull: false,
      references: { model: 'users', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
    },
    extract_date: {
      type: DataTypes.DATEONLY,
      allowNull: false,
    },
    amount: {
      type: DataTypes.DECIMAL(14, 2),
      allowNull: false,
    },
    paid_amount: {
      type: DataTypes.DECIMAL(14, 2),
      allowNull: false,
      defaultValue: '0.00',
    },
    work_summary: {
      type: DataTypes.TEXT,
      allowNull: false,
    },
    notes: {
      type: DataTypes.TEXT,
      allowNull: true,
    },
    status: {
      type: DataTypes.STRING(30),
      allowNull: false,
      defaultValue: 'issued',
    },
    created_at: {
      type: DataTypes.DATE,
      allowNull: false,
      defaultValue: DataTypes.NOW,
    },
    updated_at: {
      type: DataTypes.DATE,
      allowNull: false,
      defaultValue: DataTypes.NOW,
    },
  });

  await queryInterface.sequelize.query(`
    ALTER TABLE contractor_extracts
    ADD CONSTRAINT chk_ce_amount_positive CHECK (amount > 0),
    ADD CONSTRAINT chk_ce_paid_non_negative CHECK (paid_amount >= 0),
    ADD CONSTRAINT chk_ce_status CHECK (status IN ('issued', 'partially_paid', 'paid', 'cancelled'));
  `);

  await queryInterface.addIndex('contractor_extracts', ['contractor_account_id'], {
    name: 'idx_ce_contractor_account',
  });
  await queryInterface.addIndex('contractor_extracts', ['supervisor_user_id'], {
    name: 'idx_ce_supervisor',
  });
  await queryInterface.addIndex('contractor_extracts', ['status'], {
    name: 'idx_ce_status',
  });

  await queryInterface.addColumn('voucher_lines', 'extract_id', {
    type: DataTypes.INTEGER,
    allowNull: true,
    references: { model: 'contractor_extracts', key: 'id' },
    onUpdate: 'CASCADE',
    onDelete: 'RESTRICT',
  });

  await queryInterface.addIndex('voucher_lines', ['extract_id'], {
    name: 'idx_voucher_lines_extract',
  });
}

export async function down(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.removeIndex('voucher_lines', 'idx_voucher_lines_extract');
  await queryInterface.removeColumn('voucher_lines', 'extract_id');
  await queryInterface.dropTable('contractor_extracts');
}
