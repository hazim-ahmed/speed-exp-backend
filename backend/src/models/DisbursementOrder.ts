import {
  CreationOptional,
  DataTypes,
  InferAttributes,
  InferCreationAttributes,
  Model,
  Sequelize,
} from 'sequelize';

export type DisbursementOrderStatus =
  | 'issued'
  | 'partially_paid'
  | 'paid'
  | 'rejected'
  | 'cancelled';

export class DisbursementOrder extends Model<
  InferAttributes<DisbursementOrder>,
  InferCreationAttributes<DisbursementOrder>
> {
  declare id: CreationOptional<number>;
  declare company_id: CreationOptional<number>;
  declare order_no: string;
  declare created_by_user_id: number;
  declare beneficiary_name: string;
  declare beneficiary_phone: CreationOptional<string | null>;
  declare project_id: CreationOptional<number | null>;
  declare expense_category_id: CreationOptional<number | null>;
  declare order_date: string;
  declare amount: string;
  declare paid_amount: CreationOptional<string>;
  declare purpose_summary: string;
  declare notes: CreationOptional<string | null>;
  declare status: CreationOptional<DisbursementOrderStatus>;
  declare reject_reason: CreationOptional<string | null>;
  declare rejected_by: CreationOptional<number | null>;
  declare rejected_at: CreationOptional<Date | null>;
  declare paid_voucher_id: CreationOptional<number | null>;
  declare created_at: CreationOptional<Date>;
  declare updated_at: CreationOptional<Date>;
}

export function initDisbursementOrderModel(
  sequelize: Sequelize,
): typeof DisbursementOrder {
  DisbursementOrder.init(
    {
      id: { type: DataTypes.INTEGER, autoIncrement: true, primaryKey: true },
      company_id: { type: DataTypes.INTEGER, allowNull: false, defaultValue: 1 },
      order_no: { type: DataTypes.STRING(30), allowNull: false, unique: true },
      created_by_user_id: { type: DataTypes.INTEGER, allowNull: false },
      beneficiary_name: { type: DataTypes.STRING(200), allowNull: false },
      beneficiary_phone: { type: DataTypes.STRING(50), allowNull: true },
      project_id: { type: DataTypes.INTEGER, allowNull: true },
      expense_category_id: { type: DataTypes.INTEGER, allowNull: true },
      order_date: { type: DataTypes.DATEONLY, allowNull: false },
      amount: { type: DataTypes.DECIMAL(14, 2), allowNull: false },
      paid_amount: {
        type: DataTypes.DECIMAL(14, 2),
        allowNull: false,
        defaultValue: '0.00',
      },
      purpose_summary: { type: DataTypes.TEXT, allowNull: false },
      notes: { type: DataTypes.TEXT, allowNull: true },
      status: {
        type: DataTypes.STRING(30),
        allowNull: false,
        defaultValue: 'issued',
      },
      reject_reason: { type: DataTypes.TEXT, allowNull: true },
      rejected_by: { type: DataTypes.INTEGER, allowNull: true },
      rejected_at: { type: DataTypes.DATE, allowNull: true },
      paid_voucher_id: { type: DataTypes.INTEGER, allowNull: true },
      created_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
      updated_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
    },
    {
      sequelize,
      tableName: 'disbursement_orders',
      underscored: true,
      timestamps: true,
      createdAt: 'created_at',
      updatedAt: 'updated_at',
    },
  );
  return DisbursementOrder;
}
