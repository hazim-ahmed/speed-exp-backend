import {
  CreationOptional,
  DataTypes,
  InferAttributes,
  InferCreationAttributes,
  Model,
  Sequelize,
} from 'sequelize';

export class BankAccount extends Model<
  InferAttributes<BankAccount>,
  InferCreationAttributes<BankAccount>
> {
  declare id: CreationOptional<number>;
  declare company_id: CreationOptional<number>;
  declare bank_name: string;
  declare account_label: string;
  declare account_last4: string;
  declare opened_on: string;
  declare is_active: CreationOptional<boolean>;
  declare created_at: CreationOptional<Date>;
  declare updated_at: CreationOptional<Date>;
}

export function initBankAccountModel(sequelize: Sequelize): typeof BankAccount {
  BankAccount.init(
    {
      id: { type: DataTypes.INTEGER, autoIncrement: true, primaryKey: true },
      company_id: { type: DataTypes.INTEGER, allowNull: false, defaultValue: 1 },
      bank_name: { type: DataTypes.STRING(150), allowNull: false },
      account_label: { type: DataTypes.STRING(150), allowNull: false },
      account_last4: { type: DataTypes.STRING(4), allowNull: false },
      opened_on: { type: DataTypes.DATEONLY, allowNull: false },
      is_active: { type: DataTypes.BOOLEAN, allowNull: false, defaultValue: true },
      created_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
      updated_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
    },
    {
      sequelize,
      tableName: 'bank_accounts',
      underscored: true,
      timestamps: true,
      createdAt: 'created_at',
      updatedAt: 'updated_at',
    },
  );
  return BankAccount;
}
