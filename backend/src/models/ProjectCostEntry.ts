import {
  CreationOptional,
  DataTypes,
  InferAttributes,
  InferCreationAttributes,
  Model,
  Sequelize,
} from 'sequelize';
import { EntryStatus } from './ProjectRevenue';

export type ProjectCostType = 'contractor_work' | 'direct_expense';

export class ProjectCostEntry extends Model<
  InferAttributes<ProjectCostEntry>,
  InferCreationAttributes<ProjectCostEntry>
> {
  declare id: CreationOptional<number>;
  declare project_id: number;
  declare contractor_account_id: number | null;
  declare expense_category_id: number | null;
  declare extract_id: CreationOptional<number | null>;
  declare cost_type: ProjectCostType;
  declare amount: string;
  declare effective_date: string;
  declare reference_no: string | null;
  declare description: string | null;
  declare status: CreationOptional<EntryStatus>;
  declare related_entry_id: number | null;
  declare created_by: number;
  declare created_at: CreationOptional<Date>;
}

export function initProjectCostEntryModel(sequelize: Sequelize): typeof ProjectCostEntry {
  ProjectCostEntry.init(
    {
      id: { type: DataTypes.INTEGER, autoIncrement: true, primaryKey: true },
      project_id: { type: DataTypes.INTEGER, allowNull: false },
      contractor_account_id: { type: DataTypes.INTEGER, allowNull: true },
      expense_category_id: { type: DataTypes.INTEGER, allowNull: true },
      extract_id: { type: DataTypes.INTEGER, allowNull: true },
      cost_type: { type: DataTypes.STRING(30), allowNull: false },
      amount: { type: DataTypes.DECIMAL(14, 2), allowNull: false },
      effective_date: { type: DataTypes.DATEONLY, allowNull: false },
      reference_no: { type: DataTypes.STRING(100), allowNull: true },
      description: { type: DataTypes.TEXT, allowNull: true },
      status: { type: DataTypes.STRING(30), allowNull: false, defaultValue: 'active' },
      related_entry_id: { type: DataTypes.INTEGER, allowNull: true },
      created_by: { type: DataTypes.INTEGER, allowNull: false },
      created_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
    },
    {
      sequelize,
      tableName: 'project_cost_entries',
      underscored: true,
      timestamps: true,
      createdAt: 'created_at',
      updatedAt: false,
    },
  );
  return ProjectCostEntry;
}
