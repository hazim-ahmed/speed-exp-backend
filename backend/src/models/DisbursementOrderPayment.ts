import {
  CreationOptional,
  DataTypes,
  InferAttributes,
  InferCreationAttributes,
  Model,
  Sequelize,
} from 'sequelize';

export class DisbursementOrderPayment extends Model<
  InferAttributes<DisbursementOrderPayment>,
  InferCreationAttributes<DisbursementOrderPayment>
> {
  declare id: CreationOptional<number>;
  declare disbursement_order_id: number;
  declare voucher_id: number;
  declare amount: string;
  declare idempotency_key: CreationOptional<string | null>;
  declare request_hash: CreationOptional<string | null>;
  declare created_by_user_id: number;
  declare created_at: CreationOptional<Date>;
}

export function initDisbursementOrderPaymentModel(
  sequelize: Sequelize,
): typeof DisbursementOrderPayment {
  DisbursementOrderPayment.init(
    {
      id: { type: DataTypes.INTEGER, autoIncrement: true, primaryKey: true },
      disbursement_order_id: { type: DataTypes.INTEGER, allowNull: false },
      voucher_id: { type: DataTypes.INTEGER, allowNull: false, unique: true },
      amount: { type: DataTypes.DECIMAL(14, 2), allowNull: false },
      idempotency_key: { type: DataTypes.STRING(120), allowNull: true },
      request_hash: { type: DataTypes.STRING(64), allowNull: true },
      created_by_user_id: { type: DataTypes.INTEGER, allowNull: false },
      created_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
    },
    {
      sequelize,
      tableName: 'disbursement_order_payments',
      underscored: true,
      timestamps: false,
    },
  );
  return DisbursementOrderPayment;
}
