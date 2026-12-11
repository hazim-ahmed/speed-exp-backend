import { DataTypes, QueryInterface } from 'sequelize';

export async function up(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.createTable('cash_custody', {
    id: {
      type: DataTypes.INTEGER,
      autoIncrement: true,
      primaryKey: true,
    },
    holder_user_id: {
      type: DataTypes.INTEGER,
      allowNull: false,
      unique: true,
      references: { model: 'users', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
    },
    name: {
      type: DataTypes.STRING(150),
      allowNull: false,
    },
    opened_on: {
      type: DataTypes.DATEONLY,
      allowNull: false,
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

  await queryInterface.createTable('bank_accounts', {
    id: {
      type: DataTypes.INTEGER,
      autoIncrement: true,
      primaryKey: true,
    },
    bank_name: {
      type: DataTypes.STRING(150),
      allowNull: false,
    },
    account_label: {
      type: DataTypes.STRING(150),
      allowNull: false,
    },
    account_last4: {
      type: DataTypes.STRING(4),
      allowNull: false,
    },
    opened_on: {
      type: DataTypes.DATEONLY,
      allowNull: false,
    },
    is_active: {
      type: DataTypes.BOOLEAN,
      allowNull: false,
      defaultValue: true,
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

  await queryInterface.createTable('project_revenues', {
    id: {
      type: DataTypes.INTEGER,
      autoIncrement: true,
      primaryKey: true,
    },
    project_id: {
      type: DataTypes.INTEGER,
      allowNull: false,
      references: { model: 'projects', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
    },
    client_name: {
      type: DataTypes.STRING(200),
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
    reference_no: {
      type: DataTypes.STRING(100),
      allowNull: true,
    },
    description: {
      type: DataTypes.TEXT,
      allowNull: true,
    },
    status: {
      type: DataTypes.STRING(30),
      allowNull: false,
      defaultValue: 'active',
    },
    related_entry_id: {
      type: DataTypes.INTEGER,
      allowNull: true,
      references: { model: 'project_revenues', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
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
  });

  await queryInterface.sequelize.query(`
    ALTER TABLE project_revenues
    ADD CONSTRAINT chk_project_revenues_status CHECK (status IN ('active', 'cancelled')),
    ADD CONSTRAINT chk_project_revenues_amount_nonzero CHECK (amount <> 0);
  `);
  await queryInterface.addIndex('project_revenues', ['project_id', 'effective_date'], {
    name: 'idx_project_revenues_project_date',
  });

  await queryInterface.createTable('project_cost_entries', {
    id: {
      type: DataTypes.INTEGER,
      autoIncrement: true,
      primaryKey: true,
    },
    project_id: {
      type: DataTypes.INTEGER,
      allowNull: false,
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
    cost_type: {
      type: DataTypes.STRING(30),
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
    reference_no: {
      type: DataTypes.STRING(100),
      allowNull: true,
    },
    description: {
      type: DataTypes.TEXT,
      allowNull: true,
    },
    status: {
      type: DataTypes.STRING(30),
      allowNull: false,
      defaultValue: 'active',
    },
    related_entry_id: {
      type: DataTypes.INTEGER,
      allowNull: true,
      references: { model: 'project_cost_entries', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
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
  });

  await queryInterface.sequelize.query(`
    ALTER TABLE project_cost_entries
    ADD CONSTRAINT chk_pce_cost_type CHECK (cost_type IN ('contractor_work', 'direct_expense')),
    ADD CONSTRAINT chk_pce_status CHECK (status IN ('active', 'cancelled')),
    ADD CONSTRAINT chk_pce_amount_nonzero CHECK (amount <> 0),
    ADD CONSTRAINT chk_pce_type_refs CHECK (
      (cost_type = 'contractor_work' AND contractor_account_id IS NOT NULL)
      OR
      (cost_type = 'direct_expense' AND contractor_account_id IS NULL)
    );
  `);
  await queryInterface.addIndex('project_cost_entries', ['project_id', 'effective_date'], {
    name: 'idx_project_cost_entries_project_date',
  });
}

export async function down(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.dropTable('project_cost_entries');
  await queryInterface.dropTable('project_revenues');
  await queryInterface.dropTable('bank_accounts');
  await queryInterface.dropTable('cash_custody');
}
