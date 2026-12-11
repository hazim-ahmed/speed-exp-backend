import {
  CreationOptional,
  DataTypes,
  InferAttributes,
  InferCreationAttributes,
  Model,
  Sequelize,
} from 'sequelize';

export type BankTransactionType =
  | 'opening'
  | 'bank_transfer'
  | 'cheque_settlement'
  | 'custody_funding'
  | 'custody_return';

export type BankTransactionDirection = 'inflow' | 'outflow';

export class BankTransaction extends Model<
  InferAttributes<BankTransaction>,
  InferCreationAttributes<BankTransaction>
> {
  declare id: CreationOptional<number>;
  declare bank_account_id: number;
  declare voucher_id: number | null;
  declare cheque_event_id: number | null;
  declare transaction_type: BankTransactionType;
  declare direction: BankTransactionDirection;
  declare amount: string;
  declare effective_date: string;
  declare bank_reference: string | null;
  declare note: string | null;
  declare created_at: CreationOptional<Date>;
}

export function initBankTransactionModel(sequelize: Sequelize): typeof BankTransaction {
  BankTransaction.init(
    {
      id: { type: DataTypes.INTEGER, autoIncrement: true, primaryKey: true },
      bank_account_id: { type: DataTypes.INTEGER, allowNull: false },
      voucher_id: { type: DataTypes.INTEGER, allowNull: true },
      cheque_event_id: { type: DataTypes.INTEGER, allowNull: true },
      transaction_type: { type: DataTypes.STRING(30), allowNull: false },
      direction: { type: DataTypes.STRING(20), allowNull: false },
      amount: { type: DataTypes.DECIMAL(14, 2), allowNull: false },
      effective_date: { type: DataTypes.DATEONLY, allowNull: false },
      bank_reference: { type: DataTypes.STRING(150), allowNull: true },
      note: { type: DataTypes.TEXT, allowNull: true },
      created_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
    },
    {
      sequelize,
      tableName: 'bank_transactions',
      underscored: true,
      timestamps: true,
      createdAt: 'created_at',
      updatedAt: false,
    },
  );
  return BankTransaction;
}
