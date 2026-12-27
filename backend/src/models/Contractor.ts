import {
  CreationOptional,
  DataTypes,
  InferAttributes,
  InferCreationAttributes,
  Model,
  Sequelize,
} from 'sequelize';

export class Contractor extends Model<InferAttributes<Contractor>, InferCreationAttributes<Contractor>> {
  declare id: CreationOptional<number>;
  declare company_id: CreationOptional<number>;
  declare name: string;
  declare phone: string | null;
  declare reference_no: string | null;
  declare is_active: CreationOptional<boolean>;
  declare created_at: CreationOptional<Date>;
  declare updated_at: CreationOptional<Date>;
}

export function initContractorModel(sequelize: Sequelize): typeof Contractor {
  Contractor.init(
    {
      id: { type: DataTypes.INTEGER, autoIncrement: true, primaryKey: true },
      company_id: { type: DataTypes.INTEGER, allowNull: false, defaultValue: 1 },
      name: { type: DataTypes.STRING(200), allowNull: false },
      phone: { type: DataTypes.STRING(50), allowNull: true },
      reference_no: { type: DataTypes.STRING(100), allowNull: true, unique: true },
      is_active: { type: DataTypes.BOOLEAN, allowNull: false, defaultValue: true },
      created_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
      updated_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
    },
    {
      sequelize,
      tableName: 'contractors',
      underscored: true,
      timestamps: true,
      createdAt: 'created_at',
      updatedAt: 'updated_at',
    },
  );
  return Contractor;
}
