import { DataTypes, QueryInterface } from 'sequelize';

export async function up(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.addColumn('contractor_project_accounts', 'expense_category_id', {
    type: DataTypes.INTEGER,
    allowNull: true,
    references: { model: 'expense_categories', key: 'id' },
    onUpdate: 'CASCADE',
    onDelete: 'RESTRICT',
  });

  await queryInterface.removeConstraint(
    'contractor_project_accounts',
    'uq_contractor_project_account',
  );

  await queryInterface.sequelize.query(`
    CREATE UNIQUE INDEX uq_cpa_contractor_project_category
      ON contractor_project_accounts (contractor_id, project_id, expense_category_id)
      WHERE expense_category_id IS NOT NULL;
  `);

  await queryInterface.sequelize.query(`
    CREATE UNIQUE INDEX uq_cpa_contractor_project_no_category
      ON contractor_project_accounts (contractor_id, project_id)
      WHERE expense_category_id IS NULL;
  `);

  await queryInterface.addIndex('contractor_project_accounts', ['expense_category_id'], {
    name: 'idx_cpa_expense_category',
  });
}

export async function down(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.removeIndex('contractor_project_accounts', 'idx_cpa_expense_category');
  await queryInterface.sequelize.query(
    'DROP INDEX IF EXISTS uq_cpa_contractor_project_no_category;',
  );
  await queryInterface.sequelize.query(
    'DROP INDEX IF EXISTS uq_cpa_contractor_project_category;',
  );
  await queryInterface.addConstraint('contractor_project_accounts', {
    fields: ['contractor_id', 'project_id'],
    type: 'unique',
    name: 'uq_contractor_project_account',
  });
  await queryInterface.removeColumn('contractor_project_accounts', 'expense_category_id');
}
