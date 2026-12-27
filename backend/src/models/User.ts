import {
  CreationOptional,
  DataTypes,
  InferAttributes,
  InferCreationAttributes,
  Model,
  Sequelize,
} from 'sequelize';

export const USER_ROLES = [
  'admin',
  'treasury',
  'supervisor',
  'board_member',
  'contractor',
  'guard',
  'procurement',
] as const;
export type UserRole = (typeof USER_ROLES)[number];

export class User extends Model<InferAttributes<User>, InferCreationAttributes<User>> {
  declare id: CreationOptional<number>;
  declare full_name: string;
  declare login_name: string;
  declare password_hash: string;
  declare role: CreationOptional<string>;
  declare supervisor_code: CreationOptional<string | null>;
  declare contractor_id: CreationOptional<number | null>;
  declare can_create_supervisors: CreationOptional<boolean>;
  declare can_create_disbursement_orders: CreationOptional<boolean>;
  declare token_version: CreationOptional<number>;
  declare is_active: CreationOptional<boolean>;
  declare created_at: CreationOptional<Date>;
  declare updated_at: CreationOptional<Date>;
}

export function initUserModel(sequelize: Sequelize): typeof User {
  User.init(
    {
      id: { type: DataTypes.INTEGER, autoIncrement: true, primaryKey: true },
      full_name: { type: DataTypes.STRING(200), allowNull: false },
      login_name: { type: DataTypes.STRING(100), allowNull: false, unique: true },
      password_hash: { type: DataTypes.STRING(255), allowNull: false },
      role: { type: DataTypes.STRING(50), allowNull: false, defaultValue: 'admin' },
      supervisor_code: { type: DataTypes.STRING(2), allowNull: true },
      contractor_id: { type: DataTypes.INTEGER, allowNull: true },
      can_create_supervisors: { type: DataTypes.BOOLEAN, allowNull: false, defaultValue: false },
      can_create_disbursement_orders: {
        type: DataTypes.BOOLEAN,
        allowNull: false,
        defaultValue: false,
      },
      token_version: {
        type: DataTypes.INTEGER,
        allowNull: false,
        defaultValue: 1,
      },
      is_active: { type: DataTypes.BOOLEAN, allowNull: false, defaultValue: true },
      created_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
      updated_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
    },
    {
      sequelize,
      tableName: 'users',
      underscored: true,
      timestamps: true,
      createdAt: 'created_at',
      updatedAt: 'updated_at',
    },
  );
  return User;
}
