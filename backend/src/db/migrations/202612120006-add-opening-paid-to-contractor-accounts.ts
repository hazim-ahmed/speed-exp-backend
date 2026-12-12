import { DataTypes, QueryInterface } from 'sequelize';

export async function up(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.addColumn('contractor_project_accounts', 'opening_paid_amount', {
    type: DataTypes.DECIMAL(14, 2),
    allowNull: false,
    defaultValue: '0.00',
  });
  await queryInterface.addColumn('contractor_project_accounts', 'opening_paid_note', {
    type: DataTypes.TEXT,
    allowNull: true,
  });
  await queryInterface.addColumn('contractor_project_accounts', 'opening_paid_as_of', {
    type: DataTypes.DATEONLY,
    allowNull: true,
  });
}

export async function down(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.removeColumn('contractor_project_accounts', 'opening_paid_as_of');
  await queryInterface.removeColumn('contractor_project_accounts', 'opening_paid_note');
  await queryInterface.removeColumn('contractor_project_accounts', 'opening_paid_amount');
}
