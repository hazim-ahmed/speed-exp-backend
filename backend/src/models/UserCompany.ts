import { DataTypes, InferAttributes, InferCreationAttributes, Model, Sequelize } from 'sequelize';

export class UserCompany extends Model<InferAttributes<UserCompany>, InferCreationAttributes<UserCompany>> {
  declare user_id: number;
  declare company_id: number;
  declare is_default: boolean;
}

export function initUserCompanyModel(sequelize: Sequelize): typeof UserCompany {
  UserCompany.init(
    {
      user_id: { type: DataTypes.INTEGER, allowNull: false, primaryKey: true },
      company_id: { type: DataTypes.INTEGER, allowNull: false, primaryKey: true },
      is_default: { type: DataTypes.BOOLEAN, allowNull: false, defaultValue: false },
    },
    { sequelize, tableName: 'user_companies', underscored: true, timestamps: false },
  );
  return UserCompany;
}
