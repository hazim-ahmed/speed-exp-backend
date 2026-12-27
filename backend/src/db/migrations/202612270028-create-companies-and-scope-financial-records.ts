import { DataTypes, QueryInterface, Sequelize } from 'sequelize';

export async function up(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.createTable('companies', {
    id: { type: DataTypes.INTEGER, autoIncrement: true, primaryKey: true },
    code: { type: DataTypes.STRING(50), allowNull: false, unique: true },
    name: { type: DataTypes.STRING(200), allowNull: false },
    is_active: { type: DataTypes.BOOLEAN, allowNull: false, defaultValue: true },
    created_at: { type: DataTypes.DATE, allowNull: false, defaultValue: Sequelize.literal('CURRENT_TIMESTAMP') },
    updated_at: { type: DataTypes.DATE, allowNull: false, defaultValue: Sequelize.literal('CURRENT_TIMESTAMP') },
  });

  await queryInterface.sequelize.query(`
    INSERT INTO companies (code, name, created_at, updated_at) VALUES
      ('holding', 'القابضة', NOW(), NOW()),
      ('advanced', 'المتقدمة', NOW(), NOW())
    ON CONFLICT (code) DO NOTHING;
  `);

  await queryInterface.createTable('user_companies', {
    user_id: { type: DataTypes.INTEGER, allowNull: false, primaryKey: true, references: { model: 'users', key: 'id' }, onDelete: 'CASCADE', onUpdate: 'CASCADE' },
    company_id: { type: DataTypes.INTEGER, allowNull: false, primaryKey: true, references: { model: 'companies', key: 'id' }, onDelete: 'CASCADE', onUpdate: 'CASCADE' },
    is_default: { type: DataTypes.BOOLEAN, allowNull: false, defaultValue: false },
  });
  await queryInterface.sequelize.query(`
    INSERT INTO user_companies (user_id, company_id, is_default)
    SELECT u.id, c.id, c.code = 'holding'
    FROM users u CROSS JOIN companies c
    ON CONFLICT DO NOTHING;
  `);

  const tables = ['projects', 'contractors', 'expense_categories', 'cash_custody', 'bank_accounts', 'vouchers', 'disbursement_orders'];
  for (const table of tables) {
    await queryInterface.addColumn(table, 'company_id', {
      type: DataTypes.INTEGER,
      allowNull: true,
      references: { model: 'companies', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
    });
    await queryInterface.sequelize.query(`UPDATE ${table} SET company_id = (SELECT id FROM companies WHERE code = 'holding') WHERE company_id IS NULL;`);
    await queryInterface.changeColumn(table, 'company_id', { type: DataTypes.INTEGER, allowNull: false });
    await queryInterface.addIndex(table, ['company_id'], { name: `idx_${table}_company` });
  }

  await queryInterface.sequelize.query(`
    UPDATE projects p
    SET company_id = (SELECT id FROM companies WHERE code = 'advanced')
    WHERE p.cost_center_code IN ('111', '112');
  `);
  await queryInterface.sequelize.query(`
    ALTER TABLE cash_custody DROP CONSTRAINT IF EXISTS cash_custody_holder_user_id_key;
    CREATE UNIQUE INDEX IF NOT EXISTS uq_cash_custody_company_holder
      ON cash_custody (company_id, holder_user_id);
  `);
}

export async function down(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.sequelize.query('DROP INDEX IF EXISTS uq_cash_custody_company_holder;');
  for (const table of ['disbursement_orders', 'vouchers', 'bank_accounts', 'cash_custody', 'expense_categories', 'contractors', 'projects']) {
    await queryInterface.removeIndex(table, `idx_${table}_company`).catch(() => undefined);
    await queryInterface.removeColumn(table, 'company_id');
  }
  await queryInterface.dropTable('user_companies');
  await queryInterface.dropTable('companies');
}
