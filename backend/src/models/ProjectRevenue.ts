import {
  CreationOptional,
  DataTypes,
  InferAttributes,
  InferCreationAttributes,
  Model,
  Sequelize,
} from 'sequelize';

export type EntryStatus = 'active' | 'cancelled';

export class ProjectRevenue extends Model<
  InferAttributes<ProjectRevenue>,
  InferCreationAttributes<ProjectRevenue>
> {
  declare id: CreationOptional<number>;
  declare project_id: number;
  declare client_name: string;
  declare amount: string;
  declare effective_date: string;
  declare reference_no: string | null;
  declare description: string | null;
  declare status: CreationOptional<EntryStatus>;
  declare related_entry_id: number | null;
  declare created_by: number;
  declare created_at: CreationOptional<Date>;
}

export function initProjectRevenueModel(sequelize: Sequelize): typeof ProjectRevenue {
  ProjectRevenue.init(
    {
      id: { type: DataTypes.INTEGER, autoIncrement: true, primaryKey: true },
      project_id: { type: DataTypes.INTEGER, allowNull: false },
      client_name: { type: DataTypes.STRING(200), allowNull: false },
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
      tableName: 'project_revenues',
      underscored: true,
      timestamps: true,
      createdAt: 'created_at',
      updatedAt: false,
    },
  );
  return ProjectRevenue;
}
