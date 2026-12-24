import {
  CreationOptional,
  DataTypes,
  InferAttributes,
  InferCreationAttributes,
  Model,
  Sequelize,
} from 'sequelize';

export class ContractorOrderItem extends Model<
  InferAttributes<ContractorOrderItem>,
  InferCreationAttributes<ContractorOrderItem>
> {
  declare id: CreationOptional<number>;
  declare order_id: number;
  declare item_name: string;
  declare quantity: string;
  declare received_quantity: CreationOptional<string | null>;
  declare unit: CreationOptional<string>;
  declare notes: CreationOptional<string | null>;
  declare sort_order: CreationOptional<number>;
}

export function initContractorOrderItemModel(sequelize: Sequelize): typeof ContractorOrderItem {
  ContractorOrderItem.init(
    {
      id: { type: DataTypes.INTEGER, autoIncrement: true, primaryKey: true },
      order_id: { type: DataTypes.INTEGER, allowNull: false },
      item_name: { type: DataTypes.STRING(255), allowNull: false },
      quantity: { type: DataTypes.DECIMAL(14, 2), allowNull: false },
      received_quantity: { type: DataTypes.DECIMAL(14, 2), allowNull: true },
      unit: { type: DataTypes.STRING(50), allowNull: false, defaultValue: 'وحدة' },
      notes: { type: DataTypes.STRING(500), allowNull: true },
      sort_order: { type: DataTypes.INTEGER, allowNull: false, defaultValue: 0 },
    },
    {
      sequelize,
      tableName: 'contractor_order_items',
      underscored: true,
      timestamps: false,
    },
  );
  return ContractorOrderItem;
}
