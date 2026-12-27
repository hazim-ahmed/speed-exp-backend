import {
  CreationOptional,
  DataTypes,
  InferAttributes,
  InferCreationAttributes,
  Model,
  Sequelize,
} from 'sequelize';

export type VoucherDirection = 'receipt' | 'disbursement';
export type VoucherPurpose =
  | 'contractor_payment'
  | 'direct_expense'
  | 'client_receipt'
  | 'custody_funding'
  | 'custody_return'
  | 'correction'
  | 'other';
export type PaymentMethod = 'cash' | 'bank_transfer' | 'cheque';
export type VoucherStatus = 'draft' | 'confirmed' | 'cancelled';

export class Voucher extends Model<InferAttributes<Voucher>, InferCreationAttributes<Voucher>> {
  declare id: CreationOptional<number>;
  declare company_id: CreationOptional<number>;
  declare voucher_no: string | null;
  declare direction: VoucherDirection;
  declare purpose: VoucherPurpose;
  declare payment_method: PaymentMethod;
  declare amount: string;
  declare voucher_date: string;
  declare party_name: string;
  declare description: string | null;
  declare status: CreationOptional<VoucherStatus>;
  declare related_voucher_id: number | null;
  declare bank_account_id: number | null;
  declare bank_reference: string | null;
  declare bank_execution_date: string | null;
  declare draft_cheque_no: string | null;
  declare draft_cheque_issued_on: string | null;
  declare draft_cheque_due_on: string | null;
  declare extract_override_reason: CreationOptional<string | null>;
  declare created_by: number;
  declare created_at: CreationOptional<Date>;
  declare confirmed_by: number | null;
  declare confirmed_at: Date | null;
  declare updated_at: CreationOptional<Date>;
}

export function initVoucherModel(sequelize: Sequelize): typeof Voucher {
  Voucher.init(
    {
      id: { type: DataTypes.INTEGER, autoIncrement: true, primaryKey: true },
      company_id: { type: DataTypes.INTEGER, allowNull: false, defaultValue: 1 },
      voucher_no: { type: DataTypes.STRING(50), allowNull: true, unique: true },
      direction: { type: DataTypes.STRING(20), allowNull: false },
      purpose: { type: DataTypes.STRING(40), allowNull: false },
      payment_method: { type: DataTypes.STRING(30), allowNull: false },
      amount: { type: DataTypes.DECIMAL(14, 2), allowNull: false },
      voucher_date: { type: DataTypes.DATEONLY, allowNull: false },
      party_name: { type: DataTypes.STRING(200), allowNull: false },
      description: { type: DataTypes.TEXT, allowNull: true },
      status: { type: DataTypes.STRING(20), allowNull: false, defaultValue: 'draft' },
      related_voucher_id: { type: DataTypes.INTEGER, allowNull: true },
      bank_account_id: { type: DataTypes.INTEGER, allowNull: true },
      bank_reference: { type: DataTypes.STRING(150), allowNull: true },
      bank_execution_date: { type: DataTypes.DATEONLY, allowNull: true },
      draft_cheque_no: { type: DataTypes.STRING(100), allowNull: true },
      draft_cheque_issued_on: { type: DataTypes.DATEONLY, allowNull: true },
      draft_cheque_due_on: { type: DataTypes.DATEONLY, allowNull: true },
      extract_override_reason: { type: DataTypes.TEXT, allowNull: true },
      created_by: { type: DataTypes.INTEGER, allowNull: false },
      created_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
      confirmed_by: { type: DataTypes.INTEGER, allowNull: true },
      confirmed_at: { type: DataTypes.DATE, allowNull: true },
      updated_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
    },
    {
      sequelize,
      tableName: 'vouchers',
      underscored: true,
      timestamps: true,
      createdAt: 'created_at',
      updatedAt: 'updated_at',
    },
  );
  return Voucher;
}
