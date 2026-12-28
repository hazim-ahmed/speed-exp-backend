import {
  CreationOptional,
  DataTypes,
  InferAttributes,
  InferCreationAttributes,
  Model,
  Sequelize,
} from 'sequelize';

export class VoucherSequence extends Model<
  InferAttributes<VoucherSequence>,
  InferCreationAttributes<VoucherSequence>
> {
  declare company_id: CreationOptional<number>;
  declare prefix: string;
  declare year: number;
  declare last_seq: number;
}

export function initVoucherSequenceModel(sequelize: Sequelize): typeof VoucherSequence {
  VoucherSequence.init(
    {
      company_id: { type: DataTypes.INTEGER, primaryKey: true, defaultValue: 1 },
      prefix: { type: DataTypes.STRING(20), primaryKey: true },
      year: { type: DataTypes.INTEGER, primaryKey: true },
      last_seq: { type: DataTypes.INTEGER, allowNull: false, defaultValue: 0 },
    },
    {
      sequelize,
      tableName: 'voucher_sequences',
      underscored: true,
      timestamps: false,
    },
  );
  return VoucherSequence;
}
