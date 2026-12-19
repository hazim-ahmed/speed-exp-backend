import { DataTypes, QueryInterface } from 'sequelize';

export async function up(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.addColumn('attachments', 'extract_id', {
    type: DataTypes.INTEGER,
    allowNull: true,
    references: { model: 'contractor_extracts', key: 'id' },
    onUpdate: 'CASCADE',
    onDelete: 'CASCADE',
  });

  await queryInterface.addIndex('attachments', ['extract_id'], {
    name: 'idx_attachments_extract',
  });

  await queryInterface.sequelize.query(`
    ALTER TABLE attachments DROP CONSTRAINT IF EXISTS chk_attachments_parent;
    ALTER TABLE attachments ADD CONSTRAINT chk_attachments_parent
      CHECK (voucher_id IS NOT NULL OR cheque_event_id IS NOT NULL OR extract_id IS NOT NULL);
  `);
}

export async function down(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.sequelize.query(`
    DELETE FROM attachments WHERE voucher_id IS NULL AND cheque_event_id IS NULL;
    ALTER TABLE attachments DROP CONSTRAINT IF EXISTS chk_attachments_parent;
    ALTER TABLE attachments ADD CONSTRAINT chk_attachments_parent
      CHECK (voucher_id IS NOT NULL OR cheque_event_id IS NOT NULL);
  `);

  await queryInterface.removeIndex('attachments', 'idx_attachments_extract');
  await queryInterface.removeColumn('attachments', 'extract_id');
}
