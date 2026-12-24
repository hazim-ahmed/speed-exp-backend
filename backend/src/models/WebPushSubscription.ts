import {
  CreationOptional,
  DataTypes,
  InferAttributes,
  InferCreationAttributes,
  Model,
  Sequelize,
} from 'sequelize';

export class WebPushSubscription extends Model<
  InferAttributes<WebPushSubscription>,
  InferCreationAttributes<WebPushSubscription>
> {
  declare id: CreationOptional<number>;
  declare user_id: number;
  declare endpoint: string;
  declare p256dh: string;
  declare auth: string;
  declare user_agent: string | null;
  declare created_at: CreationOptional<Date>;
  declare updated_at: CreationOptional<Date>;
}

export function initWebPushSubscriptionModel(
  sequelize: Sequelize,
): typeof WebPushSubscription {
  WebPushSubscription.init(
    {
      id: { type: DataTypes.INTEGER, autoIncrement: true, primaryKey: true },
      user_id: { type: DataTypes.INTEGER, allowNull: false },
      endpoint: { type: DataTypes.TEXT, allowNull: false, unique: true },
      p256dh: { type: DataTypes.TEXT, allowNull: false },
      auth: { type: DataTypes.TEXT, allowNull: false },
      user_agent: { type: DataTypes.STRING(300), allowNull: true },
      created_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
      updated_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
    },
    {
      sequelize,
      tableName: 'web_push_subscriptions',
      underscored: true,
      timestamps: false,
    },
  );
  return WebPushSubscription;
}
