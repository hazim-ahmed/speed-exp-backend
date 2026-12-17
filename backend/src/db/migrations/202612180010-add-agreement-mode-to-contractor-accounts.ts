import { DataTypes, QueryInterface } from 'sequelize';

export async function up(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.addColumn('contractor_project_accounts', 'agreement_mode', {
    type: DataTypes.STRING(20),
    allowNull: false,
    defaultValue: 'fixed',
  });

  await queryInterface.sequelize.query(`
    ALTER TABLE contractor_project_accounts
    ADD CONSTRAINT chk_cpa_agreement_mode CHECK (agreement_mode IN ('fixed', 'open'));
  `);
}

export async function down(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.sequelize.query(`
    ALTER TABLE contractor_project_accounts
    DROP CONSTRAINT IF EXISTS chk_cpa_agreement_mode;
  `);
  await queryInterface.removeColumn('contractor_project_accounts', 'agreement_mode');
}
