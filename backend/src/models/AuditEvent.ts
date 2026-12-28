import {
  CreationOptional,
  DataTypes,
  InferAttributes,
  InferCreationAttributes,
  Model,
  Sequelize,
} from 'sequelize';

export class AuditEvent extends Model<
  InferAttributes<AuditEvent>,
  InferCreationAttributes<AuditEvent>
> {
  declare id: CreationOptional<number>;
  declare company_id: CreationOptional<number | null>;
  declare entity_type: string;
  declare entity_id: number;
  declare action: string;
  declare actor_user_id: number;
  declare occurred_at: CreationOptional<Date>;
  declare reason: string | null;
  declare metadata: Record<string, unknown> | null;
}

export function initAuditEventModel(sequelize: Sequelize): typeof AuditEvent {
  AuditEvent.init(
    {
      id: { type: DataTypes.INTEGER, autoIncrement: true, primaryKey: true },
      company_id: { type: DataTypes.INTEGER, allowNull: true },
      entity_type: { type: DataTypes.STRING(50), allowNull: false },
      entity_id: { type: DataTypes.INTEGER, allowNull: false },
      action: { type: DataTypes.STRING(50), allowNull: false },
      actor_user_id: { type: DataTypes.INTEGER, allowNull: false },
      occurred_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
      reason: { type: DataTypes.TEXT, allowNull: true },
      metadata: { type: DataTypes.JSONB, allowNull: true },
    },
    {
      sequelize,
      tableName: 'audit_events',
      underscored: true,
      timestamps: false,
    },
  );
  return AuditEvent;
}
