import { DataTypes, QueryInterface } from 'sequelize';

export async function up(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.addColumn('contractor_orders', 'delivery_note', {
    type: DataTypes.TEXT,
    allowNull: true,
  });
  await queryInterface.addColumn('contractor_orders', 'delivered_by_user_id', {
    type: DataTypes.INTEGER,
    allowNull: true,
    references: { model: 'users', key: 'id' },
    onUpdate: 'CASCADE',
    onDelete: 'SET NULL',
  });
  await queryInterface.addColumn('contractor_orders', 'delivered_at', {
    type: DataTypes.DATE,
    allowNull: true,
  });
  await queryInterface.addColumn('contractor_order_items', 'received_quantity', {
    type: DataTypes.DECIMAL(14, 2),
    allowNull: true,
  });
}

export async function down(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.removeColumn('contractor_order_items', 'received_quantity');
  await queryInterface.removeColumn('contractor_orders', 'delivered_at');
  await queryInterface.removeColumn('contractor_orders', 'delivered_by_user_id');
  await queryInterface.removeColumn('contractor_orders', 'delivery_note');
}
