import {
  CreationOptional,
  DataTypes,
  InferAttributes,
  InferCreationAttributes,
  Model,
  Sequelize,
} from 'sequelize';

export type BackupType = 'manual' | 'scheduled';
export type BackupStatus = 'completed' | 'failed';

export class DatabaseBackup extends Model<
  InferAttributes<DatabaseBackup>,
  InferCreationAttributes<DatabaseBackup>
> {
  declare id: CreationOptional<number>;
  declare backup_type: CreationOptional<BackupType>;
  declare created_by_user_id: number | null;
  declare status: CreationOptional<BackupStatus>;
  declare size_bytes: CreationOptional<number>;
  declare row_counts: CreationOptional<Record<string, number>>;
  declare payload_json: string;
  declare created_at: CreationOptional<Date>;
}

export function initDatabaseBackupModel(sequelize: Sequelize): typeof DatabaseBackup {
  DatabaseBackup.init(
    {
      id: { type: DataTypes.INTEGER, autoIncrement: true, primaryKey: true },
      backup_type: {
        type: DataTypes.STRING(30),
        allowNull: false,
        defaultValue: 'manual',
      },
      created_by_user_id: { type: DataTypes.INTEGER, allowNull: true },
      status: {
        type: DataTypes.STRING(30),
        allowNull: false,
        defaultValue: 'completed',
      },
      size_bytes: {
        type: DataTypes.INTEGER,
        allowNull: false,
        defaultValue: 0,
      },
      row_counts: {
        type: DataTypes.JSONB,
        allowNull: false,
        defaultValue: {},
      },
      payload_json: {
        type: DataTypes.TEXT,
        allowNull: false,
      },
      created_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
    },
    {
      sequelize,
      tableName: 'database_backups',
      underscored: true,
      timestamps: false,
    },
  );
  return DatabaseBackup;
}
