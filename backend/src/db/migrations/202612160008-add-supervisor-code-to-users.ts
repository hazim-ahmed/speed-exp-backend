import { DataTypes, QueryInterface } from 'sequelize';

export async function up(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.addColumn('users', 'supervisor_code', {
    type: DataTypes.STRING(2),
    allowNull: true,
  });

  await queryInterface.sequelize.query(`
    CREATE UNIQUE INDEX uq_users_supervisor_code
      ON users (supervisor_code)
      WHERE supervisor_code IS NOT NULL;
  `);
}

export async function down(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.sequelize.query('DROP INDEX IF EXISTS uq_users_supervisor_code;');
  await queryInterface.removeColumn('users', 'supervisor_code');
}
