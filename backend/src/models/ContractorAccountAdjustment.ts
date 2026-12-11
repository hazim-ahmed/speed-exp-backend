import {
  CreationOptional,
  DataTypes,
  InferAttributes,
  InferCreationAttributes,
  Model,
  Sequelize,
} from 'sequelize';

export type AdjustmentType = 'increase' | 'decrease';

export class ContractorAccountAdjustment extends Model<
  InferAttributes<ContractorAccountAdjustment>,
  InferCreationAttributes<ContractorAccountAdjustment>
> {
  declare id: CreationOptional<number>;
  declare account_id: number;
  declare adjustment_type: AdjustmentType;
  declare amount: string;
  declare effective_date: string;
  declare reason: string;
  declare recorded_by: number;
  declare created_at: CreationOptional<Date>;
}

export function initContractorAccountAdjustmentModel(
  sequelize: Sequelize,
): typeof ContractorAccountAdjustment {
  ContractorAccountAdjustment.init(
    {
      id: { type: DataTypes.INTEGER, autoIncrement: true, primaryKey: true },
      account_id: { type: DataTypes.INTEGER, allowNull: false },
      adjustment_type: { type: DataTypes.STRING(20), allowNull: false },
      amount: { type: DataTypes.DECIMAL(14, 2), allowNull: false },
      effective_date: { type: DataTypes.DATEONLY, allowNull: false },
      reason: { type: DataTypes.TEXT, allowNull: false },
      recorded_by: { type: DataTypes.INTEGER, allowNull: false },
      created_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
    },
    {
      sequelize,
      tableName: 'contractor_account_adjustments',
      underscored: true,
      timestamps: true,
      createdAt: 'created_at',
      updatedAt: false,
    },
  );
  return ContractorAccountAdjustment;
}
