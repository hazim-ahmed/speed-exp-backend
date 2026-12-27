import { DataTypes, QueryInterface } from 'sequelize';

export async function up(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.addColumn('contractor_orders', 'procurement_status', {
    type: DataTypes.STRING(30),
    allowNull: true,
  });
  await queryInterface.addColumn('contractor_orders', 'procurement_note', {
    type: DataTypes.TEXT,
    allowNull: true,
  });
  await queryInterface.addColumn('contractor_orders', 'procurement_by_user_id', {
    type: DataTypes.INTEGER,
    allowNull: true,
    references: { model: 'users', key: 'id' },
    onUpdate: 'CASCADE',
    onDelete: 'SET NULL',
  });
  await queryInterface.addColumn('contractor_orders', 'procurement_updated_at', {
    type: DataTypes.DATE,
    allowNull: true,
  });
}

export async function down(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.removeColumn('contractor_orders', 'procurement_updated_at');
  await queryInterface.removeColumn('contractor_orders', 'procurement_by_user_id');
  await queryInterface.removeColumn('contractor_orders', 'procurement_note');
  await queryInterface.removeColumn('contractor_orders', 'procurement_status');
}
