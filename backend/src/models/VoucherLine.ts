import {
  CreationOptional,
  DataTypes,
  InferAttributes,
  InferCreationAttributes,
  Model,
  Sequelize,
} from 'sequelize';

export class VoucherLine extends Model<
  InferAttributes<VoucherLine>,
  InferCreationAttributes<VoucherLine>
> {
  declare id: CreationOptional<number>;
  declare voucher_id: number;
  declare amount: string;
  declare project_id: number | null;
  declare contractor_account_id: number | null;
  declare expense_category_id: number | null;
  declare revenue_entry_id: number | null;
  declare cost_entry_id: number | null;
  declare extract_id: CreationOptional<number | null>;
  declare related_line_id: number | null;
  declare description: string | null;
}

export function initVoucherLineModel(sequelize: Sequelize): typeof VoucherLine {
  VoucherLine.init(
    {
      id: { type: DataTypes.INTEGER, autoIncrement: true, primaryKey: true },
      voucher_id: { type: DataTypes.INTEGER, allowNull: false },
      amount: { type: DataTypes.DECIMAL(14, 2), allowNull: false },
      project_id: { type: DataTypes.INTEGER, allowNull: true },
      contractor_account_id: { type: DataTypes.INTEGER, allowNull: true },
      expense_category_id: { type: DataTypes.INTEGER, allowNull: true },
      revenue_entry_id: { type: DataTypes.INTEGER, allowNull: true },
      cost_entry_id: { type: DataTypes.INTEGER, allowNull: true },
      extract_id: { type: DataTypes.INTEGER, allowNull: true },
      related_line_id: { type: DataTypes.INTEGER, allowNull: true },
      description: { type: DataTypes.TEXT, allowNull: true },
    },
    {
      sequelize,
      tableName: 'voucher_lines',
      underscored: true,
      timestamps: false,
    },
  );
  return VoucherLine;
}
