import { DataTypes, QueryInterface } from 'sequelize';

export async function up(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.addColumn('vouchers', 'extract_override_reason', {
    type: DataTypes.TEXT,
    allowNull: true,
  });

  await queryInterface.addColumn('contractor_extracts', 'reject_reason', {
    type: DataTypes.TEXT,
    allowNull: true,
  });

  await queryInterface.addColumn('contractor_extracts', 'rejected_by', {
    type: DataTypes.INTEGER,
    allowNull: true,
    references: { model: 'users', key: 'id' },
    onUpdate: 'CASCADE',
    onDelete: 'SET NULL',
  });

  await queryInterface.addColumn('contractor_extracts', 'rejected_at', {
    type: DataTypes.DATE,
    allowNull: true,
  });

  await queryInterface.sequelize.query(`
    ALTER TABLE contractor_extracts DROP CONSTRAINT IF EXISTS chk_ce_status;
    ALTER TABLE contractor_extracts ADD CONSTRAINT chk_ce_status
      CHECK (status IN ('issued', 'partially_paid', 'paid', 'rejected', 'cancelled'));
  `);
}

export async function down(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.sequelize.query(`
    UPDATE contractor_extracts SET status = 'cancelled' WHERE status = 'rejected';
    ALTER TABLE contractor_extracts DROP CONSTRAINT IF EXISTS chk_ce_status;
    ALTER TABLE contractor_extracts ADD CONSTRAINT chk_ce_status
      CHECK (status IN ('issued', 'partially_paid', 'paid', 'cancelled'));
  `);

  await queryInterface.removeColumn('contractor_extracts', 'rejected_at');
  await queryInterface.removeColumn('contractor_extracts', 'rejected_by');
  await queryInterface.removeColumn('contractor_extracts', 'reject_reason');
  await queryInterface.removeColumn('vouchers', 'extract_override_reason');
}
