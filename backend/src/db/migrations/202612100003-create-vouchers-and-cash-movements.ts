import { DataTypes, QueryInterface } from 'sequelize';

export async function up(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.createTable('voucher_sequences', {
    prefix: {
      type: DataTypes.STRING(20),
      primaryKey: true,
    },
    year: {
      type: DataTypes.INTEGER,
      primaryKey: true,
    },
    last_seq: {
      type: DataTypes.INTEGER,
      allowNull: false,
      defaultValue: 0,
    },
  });

  await queryInterface.createTable('vouchers', {
    id: {
      type: DataTypes.INTEGER,
      autoIncrement: true,
      primaryKey: true,
    },
    voucher_no: {
      type: DataTypes.STRING(50),
      allowNull: true,
      unique: true,
    },
    direction: {
      type: DataTypes.STRING(20),
      allowNull: false,
    },
    purpose: {
      type: DataTypes.STRING(40),
      allowNull: false,
    },
    payment_method: {
      type: DataTypes.STRING(30),
      allowNull: false,
    },
    amount: {
      type: DataTypes.DECIMAL(14, 2),
      allowNull: false,
    },
    voucher_date: {
      type: DataTypes.DATEONLY,
      allowNull: false,
    },
    party_name: {
      type: DataTypes.STRING(200),
      allowNull: false,
    },
    description: {
      type: DataTypes.TEXT,
      allowNull: true,
    },
    status: {
      type: DataTypes.STRING(20),
      allowNull: false,
      defaultValue: 'draft',
    },
    related_voucher_id: {
      type: DataTypes.INTEGER,
      allowNull: true,
      references: { model: 'vouchers', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
    },
    bank_account_id: {
      type: DataTypes.INTEGER,
      allowNull: true,
      references: { model: 'bank_accounts', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
    },
    bank_reference: {
      type: DataTypes.STRING(150),
      allowNull: true,
    },
    bank_execution_date: {
      type: DataTypes.DATEONLY,
      allowNull: true,
    },
    created_by: {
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
    confirmed_by: {
      type: DataTypes.INTEGER,
      allowNull: true,
      references: { model: 'users', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
    },
    confirmed_at: {
      type: DataTypes.DATE,
      allowNull: true,
    },
    updated_at: {
      type: DataTypes.DATE,
      allowNull: false,
      defaultValue: DataTypes.NOW,
    },
  });

  await queryInterface.sequelize.query(`
    ALTER TABLE vouchers
    ADD CONSTRAINT chk_vouchers_direction CHECK (direction IN ('receipt', 'disbursement')),
    ADD CONSTRAINT chk_vouchers_purpose CHECK (purpose IN (
      'contractor_payment', 'direct_expense', 'client_receipt',
      'custody_funding', 'custody_return', 'correction', 'other'
    )),
    ADD CONSTRAINT chk_vouchers_payment_method CHECK (payment_method IN ('cash', 'bank_transfer', 'cheque')),
    ADD CONSTRAINT chk_vouchers_status CHECK (status IN ('draft', 'confirmed', 'cancelled')),
    ADD CONSTRAINT chk_vouchers_amount_positive CHECK (amount > 0);
  `);

  await queryInterface.addIndex('vouchers', ['voucher_date', 'status'], {
    name: 'idx_vouchers_date_status',
  });

  await queryInterface.createTable('voucher_lines', {
    id: {
      type: DataTypes.INTEGER,
      autoIncrement: true,
      primaryKey: true,
    },
    voucher_id: {
      type: DataTypes.INTEGER,
      allowNull: false,
      references: { model: 'vouchers', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'CASCADE',
    },
    amount: {
      type: DataTypes.DECIMAL(14, 2),
      allowNull: false,
    },
    project_id: {
      type: DataTypes.INTEGER,
      allowNull: true,
      references: { model: 'projects', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
    },
    contractor_account_id: {
      type: DataTypes.INTEGER,
      allowNull: true,
      references: { model: 'contractor_project_accounts', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
    },
    expense_category_id: {
      type: DataTypes.INTEGER,
      allowNull: true,
      references: { model: 'expense_categories', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
    },
    revenue_entry_id: {
      type: DataTypes.INTEGER,
      allowNull: true,
      references: { model: 'project_revenues', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
    },
    cost_entry_id: {
      type: DataTypes.INTEGER,
      allowNull: true,
      references: { model: 'project_cost_entries', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
    },
    related_line_id: {
      type: DataTypes.INTEGER,
      allowNull: true,
      references: { model: 'voucher_lines', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
    },
    description: {
      type: DataTypes.TEXT,
      allowNull: true,
    },
  });

  await queryInterface.sequelize.query(`
    ALTER TABLE voucher_lines
    ADD CONSTRAINT chk_voucher_lines_amount_positive CHECK (amount > 0);
  `);
  await queryInterface.addIndex('voucher_lines', ['voucher_id'], { name: 'idx_voucher_lines_voucher' });
  await queryInterface.addIndex('voucher_lines', ['project_id'], { name: 'idx_voucher_lines_project' });
  await queryInterface.addIndex('voucher_lines', ['contractor_account_id'], {
    name: 'idx_voucher_lines_contractor_account',
  });

  await queryInterface.createTable('cash_movements', {
    id: {
      type: DataTypes.INTEGER,
      autoIncrement: true,
      primaryKey: true,
    },
    custody_id: {
      type: DataTypes.INTEGER,
      allowNull: false,
      references: { model: 'cash_custody', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
    },
    voucher_id: {
      type: DataTypes.INTEGER,
      allowNull: true,
      references: { model: 'vouchers', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
    },
    movement_type: {
      type: DataTypes.STRING(20),
      allowNull: false,
    },
    amount: {
      type: DataTypes.DECIMAL(14, 2),
      allowNull: false,
    },
    effective_date: {
      type: DataTypes.DATEONLY,
      allowNull: false,
    },
    note: {
      type: DataTypes.TEXT,
      allowNull: true,
    },
    created_at: {
      type: DataTypes.DATE,
      allowNull: false,
      defaultValue: DataTypes.NOW,
    },
  });

  await queryInterface.sequelize.query(`
    ALTER TABLE cash_movements
    ADD CONSTRAINT chk_cash_movements_type CHECK (movement_type IN ('opening', 'inflow', 'outflow')),
    ADD CONSTRAINT chk_cash_movements_amount_non_negative CHECK (amount >= 0);
  `);

  await queryInterface.sequelize.query(`
    CREATE UNIQUE INDEX uq_cash_movements_voucher
    ON cash_movements (voucher_id)
    WHERE voucher_id IS NOT NULL;
  `);

  await queryInterface.sequelize.query(`
    CREATE UNIQUE INDEX uq_cash_movements_opening
    ON cash_movements (custody_id)
    WHERE movement_type = 'opening';
  `);

  await queryInterface.addIndex('cash_movements', ['custody_id', 'effective_date'], {
    name: 'idx_cash_movements_custody_date',
  });
}

export async function down(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.dropTable('cash_movements');
  await queryInterface.dropTable('voucher_lines');
  await queryInterface.dropTable('vouchers');
  await queryInterface.dropTable('voucher_sequences');
}
