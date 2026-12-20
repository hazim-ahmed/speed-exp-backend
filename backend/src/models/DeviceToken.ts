import {
  CreationOptional,
  DataTypes,
  InferAttributes,
  InferCreationAttributes,
  Model,
  Sequelize,
} from 'sequelize';

export type DevicePlatform = 'android' | 'ios' | 'web';

export class DeviceToken extends Model<
  InferAttributes<DeviceToken>,
  InferCreationAttributes<DeviceToken>
> {
  declare id: CreationOptional<number>;
  declare user_id: number;
  declare token: string;
  declare platform: CreationOptional<DevicePlatform>;
  declare created_at: CreationOptional<Date>;
  declare updated_at: CreationOptional<Date>;
}

export function initDeviceTokenModel(sequelize: Sequelize): typeof DeviceToken {
  DeviceToken.init(
    {
      id: { type: DataTypes.INTEGER, autoIncrement: true, primaryKey: true },
      user_id: { type: DataTypes.INTEGER, allowNull: false },
      token: { type: DataTypes.STRING(512), allowNull: false, unique: true },
      platform: {
        type: DataTypes.STRING(20),
        allowNull: false,
        defaultValue: 'android',
      },
      created_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
      updated_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
    },
    {
      sequelize,
      tableName: 'device_tokens',
      underscored: true,
      timestamps: false,
    },
  );
  return DeviceToken;
}
