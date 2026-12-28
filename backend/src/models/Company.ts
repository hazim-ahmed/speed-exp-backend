import {
  CreationOptional,
  DataTypes,
  InferAttributes,
  InferCreationAttributes,
  Model,
  Sequelize,
} from 'sequelize';

export class Company extends Model<InferAttributes<Company>, InferCreationAttributes<Company>> {
  declare id: CreationOptional<number>;
  declare code: string;
  declare name: string;
  declare legal_name: CreationOptional<string | null>;
  declare cr_number: CreationOptional<string | null>;
  declare vat_number: CreationOptional<string | null>;
  declare address: CreationOptional<string | null>;
  declare phone: CreationOptional<string | null>;
  declare is_active: CreationOptional<boolean>;
  declare created_at: CreationOptional<Date>;
  declare updated_at: CreationOptional<Date>;
}

export function initCompanyModel(sequelize: Sequelize): typeof Company {
  Company.init(
    {
      id: { type: DataTypes.INTEGER, autoIncrement: true, primaryKey: true },
      code: { type: DataTypes.STRING(50), allowNull: false, unique: true },
      name: { type: DataTypes.STRING(200), allowNull: false },
      legal_name: { type: DataTypes.STRING(250), allowNull: true },
      cr_number: { type: DataTypes.STRING(100), allowNull: true },
      vat_number: { type: DataTypes.STRING(100), allowNull: true },
      address: { type: DataTypes.TEXT, allowNull: true },
      phone: { type: DataTypes.STRING(60), allowNull: true },
      is_active: { type: DataTypes.BOOLEAN, allowNull: false, defaultValue: true },
      created_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
      updated_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
    },
    { sequelize, tableName: 'companies', underscored: true, timestamps: true, createdAt: 'created_at', updatedAt: 'updated_at' },
  );
  return Company;
}
