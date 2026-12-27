import {
  CreationOptional,
  DataTypes,
  InferAttributes,
  InferCreationAttributes,
  Model,
  Sequelize,
} from 'sequelize';

export type OrderStatus = 'pending' | 'approved' | 'delivered' | 'rejected' | 'cancelled';
export type ProcurementStatus = 'available' | 'unavailable' | 'provided';

export class ContractorOrder extends Model<
  InferAttributes<ContractorOrder>,
  InferCreationAttributes<ContractorOrder>
> {
  declare id: CreationOptional<number>;
  declare order_no: string;
  declare contractor_id: number;
  declare project_id: number;
  declare created_by_user_id: number;
  declare status: CreationOptional<OrderStatus>;
  declare needed_by_date: CreationOptional<string | null>;
  declare notes: CreationOptional<string | null>;
  declare supervisor_note: CreationOptional<string | null>;
  declare reject_reason: CreationOptional<string | null>;
  declare reviewed_by_user_id: CreationOptional<number | null>;
  declare reviewed_at: CreationOptional<Date | null>;
  declare delivery_note: CreationOptional<string | null>;
  declare delivered_by_user_id: CreationOptional<number | null>;
  declare delivered_at: CreationOptional<Date | null>;
  declare procurement_status: CreationOptional<ProcurementStatus | null>;
  declare procurement_note: CreationOptional<string | null>;
  declare procurement_by_user_id: CreationOptional<number | null>;
  declare procurement_updated_at: CreationOptional<Date | null>;
  declare was_modified: CreationOptional<boolean>;
  declare created_at: CreationOptional<Date>;
  declare updated_at: CreationOptional<Date>;
}

export function initContractorOrderModel(sequelize: Sequelize): typeof ContractorOrder {
  ContractorOrder.init(
    {
      id: { type: DataTypes.INTEGER, autoIncrement: true, primaryKey: true },
      order_no: { type: DataTypes.STRING(40), allowNull: false, unique: true },
      contractor_id: { type: DataTypes.INTEGER, allowNull: false },
      project_id: { type: DataTypes.INTEGER, allowNull: false },
      created_by_user_id: { type: DataTypes.INTEGER, allowNull: false },
      status: { type: DataTypes.STRING(30), allowNull: false, defaultValue: 'pending' },
      needed_by_date: { type: DataTypes.DATEONLY, allowNull: true },
      notes: { type: DataTypes.TEXT, allowNull: true },
      supervisor_note: { type: DataTypes.TEXT, allowNull: true },
      reject_reason: { type: DataTypes.TEXT, allowNull: true },
      reviewed_by_user_id: { type: DataTypes.INTEGER, allowNull: true },
      reviewed_at: { type: DataTypes.DATE, allowNull: true },
      delivery_note: { type: DataTypes.TEXT, allowNull: true },
      delivered_by_user_id: { type: DataTypes.INTEGER, allowNull: true },
      delivered_at: { type: DataTypes.DATE, allowNull: true },
      procurement_status: { type: DataTypes.STRING(30), allowNull: true },
      procurement_note: { type: DataTypes.TEXT, allowNull: true },
      procurement_by_user_id: { type: DataTypes.INTEGER, allowNull: true },
      procurement_updated_at: { type: DataTypes.DATE, allowNull: true },
      was_modified: { type: DataTypes.BOOLEAN, allowNull: false, defaultValue: false },
      created_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
      updated_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
    },
    {
      sequelize,
      tableName: 'contractor_orders',
      underscored: true,
      timestamps: true,
      createdAt: 'created_at',
      updatedAt: 'updated_at',
    },
  );
  return ContractorOrder;
}
