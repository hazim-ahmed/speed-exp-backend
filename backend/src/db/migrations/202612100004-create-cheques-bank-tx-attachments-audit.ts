import { DataTypes, QueryInterface } from 'sequelize';

export async function up(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.createTable('cheques', {
    id: {
      type: DataTypes.INTEGER,
      autoIncrement: true,
      primaryKey: true,
    },
    voucher_id: {
      type: DataTypes.INTEGER,
      allowNull: false,
      unique: true,
      references: { model: 'vouchers', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
    },
    bank_account_id: {
      type: DataTypes.INTEGER,
      allowNull: false,
      references: { model: 'bank_accounts', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
    },
    cheque_no: {
      type: DataTypes.STRING(100),
      allowNull: false,
    },
    issued_on: {
      type: DataTypes.DATEONLY,
      allowNull: false,
    },
    due_on: {
      type: DataTypes.DATEONLY,
      allowNull: false,
    },
    current_status: {
      type: DataTypes.STRING(20),
      allowNull: false,
      defaultValue: 'issued',
    },
    created_at: {
      type: DataTypes.DATE,
      allowNull: false,
      defaultValue: DataTypes.NOW,
    },
    updated_at: {
      type: DataTypes.DATE,
      allowNull: false,
      defaultValue: DataTypes.NOW,
    },
  });

  await queryInterface.addConstraint('cheques', {
    fields: ['bank_account_id', 'cheque_no'],
    type: 'unique',
    name: 'uq_cheques_bank_account_cheque_no',
  });

  await queryInterface.sequelize.query(`
    ALTER TABLE cheques
    ADD CONSTRAINT chk_cheques_status
    CHECK (current_status IN ('issued', 'delivered', 'cleared', 'bounced', 'cancelled'));
  `);

  await queryInterface.createTable('cheque_events', {
    id: {
      type: DataTypes.INTEGER,
      autoIncrement: true,
      primaryKey: true,
    },
    cheque_id: {
      type: DataTypes.INTEGER,
      allowNull: false,
      references: { model: 'cheques', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
    },
    status: {
      type: DataTypes.STRING(20),
      allowNull: false,
    },
    event_date: {
      type: DataTypes.DATEONLY,
      allowNull: false,
    },
    recorded_at: {
      type: DataTypes.DATE,
      allowNull: false,
      defaultValue: DataTypes.NOW,
    },
    recorded_by: {
      type: DataTypes.INTEGER,
      allowNull: false,
      references: { model: 'users', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
    },
    note: {
      type: DataTypes.TEXT,
      allowNull: true,
    },
  });

  await queryInterface.sequelize.query(`
    ALTER TABLE cheque_events
    ADD CONSTRAINT chk_cheque_events_status
    CHECK (status IN ('issued', 'delivered', 'cleared', 'bounced', 'cancelled'));
  `);

  await queryInterface.sequelize.query(`
    CREATE UNIQUE INDEX uq_cheque_events_issued ON cheque_events (cheque_id) WHERE status = 'issued';
    CREATE UNIQUE INDEX uq_cheque_events_delivered ON cheque_events (cheque_id) WHERE status = 'delivered';
    CREATE UNIQUE INDEX uq_cheque_events_terminal ON cheque_events (cheque_id) WHERE status IN ('cleared', 'bounced', 'cancelled');
  `);

  await queryInterface.createTable('bank_transactions', {
    id: {
      type: DataTypes.INTEGER,
      autoIncrement: true,
      primaryKey: true,
    },
    bank_account_id: {
      type: DataTypes.INTEGER,
      allowNull: false,
      references: { model: 'bank_accounts', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
    },
    voucher_id: {
      type: DataTypes.INTEGER,
      allowNull: true,
      references: { model: 'vouchers', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
    },
    cheque_event_id: {
      type: DataTypes.INTEGER,
      allowNull: true,
      references: { model: 'cheque_events', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
    },
    transaction_type: {
      type: DataTypes.STRING(30),
      allowNull: false,
    },
    direction: {
      type: DataTypes.STRING(20),
      allowNull: false,
    },
    amount: {
      type: DataTypes.DECIMAL(14, 2),
      allowNull: false,
    },
    effective_date: {
      type: DataTypes.DATEONLY,
      allowNull: false,
    },
    bank_reference: {
      type: DataTypes.STRING(150),
      allowNull: true,
    },
    note: {
      type: DataTypes.TEXT,
      allowNull: true,
    },
    created_at: {
      type: DataTypes.DATE,
      allowNull: false,
      defaultValue: DataTypes.NOW,
    },
  });

  await queryInterface.sequelize.query(`
    ALTER TABLE bank_transactions
    ADD CONSTRAINT chk_bank_tx_type CHECK (transaction_type IN (
      'opening', 'bank_transfer', 'cheque_settlement', 'custody_funding', 'custody_return'
    )),
    ADD CONSTRAINT chk_bank_tx_direction CHECK (direction IN ('inflow', 'outflow')),
    ADD CONSTRAINT chk_bank_tx_amount_non_negative CHECK (amount >= 0);
  `);

  await queryInterface.sequelize.query(`
    CREATE UNIQUE INDEX uq_bank_tx_voucher_direct
    ON bank_transactions (voucher_id)
    WHERE voucher_id IS NOT NULL AND cheque_event_id IS NULL;

    CREATE UNIQUE INDEX uq_bank_tx_cheque_event
    ON bank_transactions (cheque_event_id)
    WHERE cheque_event_id IS NOT NULL;

    CREATE UNIQUE INDEX uq_bank_tx_opening
    ON bank_transactions (bank_account_id)
    WHERE transaction_type = 'opening';
  `);

  await queryInterface.addIndex('bank_transactions', ['bank_account_id', 'effective_date'], {
    name: 'idx_bank_tx_account_date',
  });

  await queryInterface.createTable('attachments', {
    id: {
      type: DataTypes.INTEGER,
      autoIncrement: true,
      primaryKey: true,
    },
    voucher_id: {
      type: DataTypes.INTEGER,
      allowNull: true,
      references: { model: 'vouchers', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
    },
    cheque_event_id: {
      type: DataTypes.INTEGER,
      allowNull: true,
      references: { model: 'cheque_events', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
    },
    attachment_type: {
      type: DataTypes.STRING(40),
      allowNull: false,
    },
    original_name: {
      type: DataTypes.STRING(255),
      allowNull: false,
    },
    storage_key: {
      type: DataTypes.STRING(255),
      allowNull: false,
      unique: true,
    },
    mime_type: {
      type: DataTypes.STRING(100),
      allowNull: false,
    },
    size_bytes: {
      type: DataTypes.INTEGER,
      allowNull: false,
    },
    uploaded_by: {
      type: DataTypes.INTEGER,
      allowNull: false,
      references: { model: 'users', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
    },
    uploaded_at: {
      type: DataTypes.DATE,
      allowNull: false,
      defaultValue: DataTypes.NOW,
    },
  });

  await queryInterface.sequelize.query(`
    ALTER TABLE attachments
    ADD CONSTRAINT chk_attachments_parent CHECK (voucher_id IS NOT NULL OR cheque_event_id IS NOT NULL),
    ADD CONSTRAINT chk_attachments_size CHECK (size_bytes > 0);
  `);

  await queryInterface.createTable('audit_events', {
    id: {
      type: DataTypes.INTEGER,
      autoIncrement: true,
      primaryKey: true,
    },
    entity_type: {
      type: DataTypes.STRING(50),
      allowNull: false,
    },
    entity_id: {
      type: DataTypes.INTEGER,
      allowNull: false,
    },
    action: {
      type: DataTypes.STRING(50),
      allowNull: false,
    },
    actor_user_id: {
      type: DataTypes.INTEGER,
      allowNull: false,
      references: { model: 'users', key: 'id' },
      onUpdate: 'CASCADE',
      onDelete: 'RESTRICT',
    },
    occurred_at: {
      type: DataTypes.DATE,
      allowNull: false,
      defaultValue: DataTypes.NOW,
    },
    reason: {
      type: DataTypes.TEXT,
      allowNull: true,
    },
    metadata: {
      type: DataTypes.JSONB,
      allowNull: true,
    },
  });

  await queryInterface.addIndex('audit_events', ['entity_type', 'entity_id'], {
    name: 'idx_audit_events_entity',
  });
}

export async function down(queryInterface: QueryInterface): Promise<void> {
  await queryInterface.dropTable('audit_events');
  await queryInterface.dropTable('attachments');
  await queryInterface.dropTable('bank_transactions');
  await queryInterface.dropTable('cheque_events');
  await queryInterface.dropTable('cheques');
}
