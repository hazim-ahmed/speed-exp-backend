import {
  CreationOptional,
  DataTypes,
  InferAttributes,
  InferCreationAttributes,
  Model,
  Sequelize,
} from 'sequelize';

export type IdempotencyKeyState = 'completed';

export class IdempotencyKey extends Model<
  InferAttributes<IdempotencyKey>,
  InferCreationAttributes<IdempotencyKey>
> {
  declare id: CreationOptional<number>;
  declare company_id: CreationOptional<number>;
  declare user_id: number;
  declare scope: string;
  declare idempotency_key: string;
  declare request_hash: string;
  declare state: CreationOptional<IdempotencyKeyState>;
  declare response_status: number;
  declare response_body: Record<string, unknown>;
  declare created_at: CreationOptional<Date>;
}

export function initIdempotencyKeyModel(sequelize: Sequelize): typeof IdempotencyKey {
  IdempotencyKey.init(
    {
      id: { type: DataTypes.INTEGER, autoIncrement: true, primaryKey: true },
      company_id: { type: DataTypes.INTEGER, allowNull: false, defaultValue: 1 },
      user_id: { type: DataTypes.INTEGER, allowNull: false },
      scope: { type: DataTypes.STRING(50), allowNull: false },
      idempotency_key: { type: DataTypes.STRING(120), allowNull: false },
      request_hash: { type: DataTypes.STRING(64), allowNull: false },
      state: {
        type: DataTypes.STRING(20),
        allowNull: false,
        defaultValue: 'completed',
      },
      response_status: { type: DataTypes.INTEGER, allowNull: false },
      response_body: { type: DataTypes.JSONB, allowNull: false },
      created_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
    },
    {
      sequelize,
      tableName: 'idempotency_keys',
      underscored: true,
      timestamps: false,
    },
  );
  return IdempotencyKey;
}
