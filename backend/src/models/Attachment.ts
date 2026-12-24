import {
  CreationOptional,
  DataTypes,
  InferAttributes,
  InferCreationAttributes,
  Model,
  Sequelize,
} from 'sequelize';

export class Attachment extends Model<
  InferAttributes<Attachment>,
  InferCreationAttributes<Attachment>
> {
  declare id: CreationOptional<number>;
  declare voucher_id: number | null;
  declare cheque_event_id: number | null;
  declare extract_id: CreationOptional<number | null>;
  declare attachment_type: string;
  declare original_name: string;
  declare storage_key: string;
  declare mime_type: string;
  declare size_bytes: number;
  declare file_data: CreationOptional<Buffer | null>;
  declare uploaded_by: number;
  declare uploaded_at: CreationOptional<Date>;
}

export function initAttachmentModel(sequelize: Sequelize): typeof Attachment {
  Attachment.init(
    {
      id: { type: DataTypes.INTEGER, autoIncrement: true, primaryKey: true },
      voucher_id: { type: DataTypes.INTEGER, allowNull: true },
      cheque_event_id: { type: DataTypes.INTEGER, allowNull: true },
      extract_id: { type: DataTypes.INTEGER, allowNull: true },
      attachment_type: { type: DataTypes.STRING(40), allowNull: false },
      original_name: { type: DataTypes.STRING(255), allowNull: false },
      storage_key: { type: DataTypes.STRING(255), allowNull: false, unique: true },
      mime_type: { type: DataTypes.STRING(100), allowNull: false },
      size_bytes: { type: DataTypes.INTEGER, allowNull: false },
      file_data: { type: DataTypes.BLOB, allowNull: true },
      uploaded_by: { type: DataTypes.INTEGER, allowNull: false },
      uploaded_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
    },
    {
      sequelize,
      tableName: 'attachments',
      underscored: true,
      timestamps: false,
      defaultScope: {
        attributes: { exclude: ['file_data'] },
      },
    },
  );
  return Attachment;
}
