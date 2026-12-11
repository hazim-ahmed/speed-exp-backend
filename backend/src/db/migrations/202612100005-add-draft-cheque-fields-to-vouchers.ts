import { DataTypes, QueryInterface } from 'sequelize';

export async function up(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.addColumn('vouchers', 'draft_cheque_no', {
    type: DataTypes.STRING(100),
    allowNull: true,
  });
  await queryInterface.addColumn('vouchers', 'draft_cheque_issued_on', {
    type: DataTypes.DATEONLY,
    allowNull: true,
  });
  await queryInterface.addColumn('vouchers', 'draft_cheque_due_on', {
    type: DataTypes.DATEONLY,
    allowNull: true,
  });
}

export async function down(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.removeColumn('vouchers', 'draft_cheque_due_on');
  await queryInterface.removeColumn('vouchers', 'draft_cheque_issued_on');
  await queryInterface.removeColumn('vouchers', 'draft_cheque_no');
}
