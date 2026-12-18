import { DataTypes, Model, Optional, Sequelize } from 'sequelize';

export interface SupervisorProjectAttributes {
  id: number;
  supervisor_user_id: number;
  project_id: number;
  created_at: Date;
}

export type SupervisorProjectCreationAttributes = Optional<
  SupervisorProjectAttributes,
  'id' | 'created_at'
>;

export class SupervisorProject
  extends Model<SupervisorProjectAttributes, SupervisorProjectCreationAttributes>
  implements SupervisorProjectAttributes
{
  declare id: number;
  declare supervisor_user_id: number;
  declare project_id: number;
  declare created_at: Date;
}

export function initSupervisorProjectModel(sequelize: Sequelize): typeof SupervisorProject {
  SupervisorProject.init(
    {
      id: {
        type: DataTypes.INTEGER,
        autoIncrement: true,
        primaryKey: true,
      },
      supervisor_user_id: {
        type: DataTypes.INTEGER,
        allowNull: false,
      },
      project_id: {
        type: DataTypes.INTEGER,
        allowNull: false,
      },
      created_at: {
        type: DataTypes.DATE,
        allowNull: false,
        defaultValue: DataTypes.NOW,
      },
    },
    {
      sequelize,
      tableName: 'supervisor_projects',
      timestamps: true,
      createdAt: 'created_at',
      updatedAt: false,
    },
  );
  return SupervisorProject;
}
