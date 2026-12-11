import {
  CreationOptional,
  DataTypes,
  InferAttributes,
  InferCreationAttributes,
  Model,
  Sequelize,
} from 'sequelize';

export class CashCustody extends Model<
  InferAttributes<CashCustody>,
  InferCreationAttributes<CashCustody>
> {
  declare id: CreationOptional<number>;
  declare holder_user_id: number;
  declare name: string;
  declare opened_on: string;
  declare created_at: CreationOptional<Date>;
  declare updated_at: CreationOptional<Date>;
}

export function initCashCustodyModel(sequelize: Sequelize): typeof CashCustody {
  CashCustody.init(
    {
      id: { type: DataTypes.INTEGER, autoIncrement: true, primaryKey: true },
      holder_user_id: { type: DataTypes.INTEGER, allowNull: false, unique: true },
      name: { type: DataTypes.STRING(150), allowNull: false },
      opened_on: { type: DataTypes.DATEONLY, allowNull: false },
      created_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
      updated_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
    },
    {
      sequelize,
      tableName: 'cash_custody',
      underscored: true,
      timestamps: true,
      createdAt: 'created_at',
      updatedAt: 'updated_at',
    },
  );
  return CashCustody;
}
