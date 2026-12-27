import { DataTypes, QueryInterface } from 'sequelize';

export async function up(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.createTable('idempotency_keys', {
    id: {
      type: DataTypes.INTEGER,
      autoIncrement: true,
      primaryKey: true,
    },
    user_id: {
      type: DataTypes.INTEGER,
      allowNull: false,
      references: { model: 'users', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'CASCADE',
    },
    scope: {
      type: DataTypes.STRING(50),
      allowNull: false,
    },
    idempotency_key: {
      type: DataTypes.STRING(120),
      allowNull: false,
    },
    request_hash: {
      type: DataTypes.STRING(64),
      allowNull: false,
    },
    state: {
      type: DataTypes.STRING(20),
      allowNull: false,
      defaultValue: 'completed',
    },
    response_status: {
      type: DataTypes.INTEGER,
      allowNull: false,
    },
    response_body: {
      type: DataTypes.JSONB,
      allowNull: false,
    },
    created_at: {
      type: DataTypes.DATE,
      allowNull: false,
      defaultValue: DataTypes.NOW,
    },
  });

  await queryInterface.addIndex(
    'idempotency_keys',
    ['user_id', 'scope', 'idempotency_key'],
    {
      name: 'uq_idempotency_keys_user_scope_key',
      unique: true,
    },
  );
}

export async function down(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.dropTable('idempotency_keys');
}
