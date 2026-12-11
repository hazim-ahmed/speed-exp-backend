import {
  CreationOptional,
  DataTypes,
  InferAttributes,
  InferCreationAttributes,
  Model,
  Sequelize,
} from 'sequelize';

export type ContractorAccountStatus = 'active' | 'closed';

export class ContractorProjectAccount extends Model<
  InferAttributes<ContractorProjectAccount>,
  InferCreationAttributes<ContractorProjectAccount>
> {
  declare id: CreationOptional<number>;
  declare contractor_id: number;
  declare project_id: number;
  declare original_agreed_amount: string;
  declare agreed_on: string;
  declare work_description: string;
  declare agreement_reference: string | null;
  declare status: CreationOptional<ContractorAccountStatus>;
  declare created_at: CreationOptional<Date>;
  declare updated_at: CreationOptional<Date>;
}

export function initContractorProjectAccountModel(
  sequelize: Sequelize,
): typeof ContractorProjectAccount {
  ContractorProjectAccount.init(
    {
      id: { type: DataTypes.INTEGER, autoIncrement: true, primaryKey: true },
      contractor_id: { type: DataTypes.INTEGER, allowNull: false },
      project_id: { type: DataTypes.INTEGER, allowNull: false },
      original_agreed_amount: { type: DataTypes.DECIMAL(14, 2), allowNull: false },
      agreed_on: { type: DataTypes.DATEONLY, allowNull: false },
      work_description: { type: DataTypes.TEXT, allowNull: false },
      agreement_reference: { type: DataTypes.STRING(150), allowNull: true },
      status: { type: DataTypes.STRING(30), allowNull: false, defaultValue: 'active' },
      created_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
      updated_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
    },
    {
      sequelize,
      tableName: 'contractor_project_accounts',
      underscored: true,
      timestamps: true,
      createdAt: 'created_at',
      updatedAt: 'updated_at',
    },
  );
  return ContractorProjectAccount;
}
