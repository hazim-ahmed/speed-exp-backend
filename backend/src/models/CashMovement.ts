import {
  CreationOptional,
  DataTypes,
  InferAttributes,
  InferCreationAttributes,
  Model,
  Sequelize,
} from 'sequelize';

export type CashMovementType = 'opening' | 'inflow' | 'outflow';

export class CashMovement extends Model<
  InferAttributes<CashMovement>,
  InferCreationAttributes<CashMovement>
> {
  declare id: CreationOptional<number>;
  declare custody_id: number;
  declare voucher_id: number | null;
  declare movement_type: CashMovementType;
  declare amount: string;
  declare effective_date: string;
  declare note: string | null;
  declare created_at: CreationOptional<Date>;
}

export function initCashMovementModel(sequelize: Sequelize): typeof CashMovement {
  CashMovement.init(
    {
      id: { type: DataTypes.INTEGER, autoIncrement: true, primaryKey: true },
      custody_id: { type: DataTypes.INTEGER, allowNull: false },
      voucher_id: { type: DataTypes.INTEGER, allowNull: true },
      movement_type: { type: DataTypes.STRING(20), allowNull: false },
      amount: { type: DataTypes.DECIMAL(14, 2), allowNull: false },
      effective_date: { type: DataTypes.DATEONLY, allowNull: false },
      note: { type: DataTypes.TEXT, allowNull: true },
      created_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
    },
    {
      sequelize,
      tableName: 'cash_movements',
      underscored: true,
      timestamps: true,
      createdAt: 'created_at',
      updatedAt: false,
    },
  );
  return CashMovement;
}
