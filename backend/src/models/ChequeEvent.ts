import {
  CreationOptional,
  DataTypes,
  InferAttributes,
  InferCreationAttributes,
  Model,
  Sequelize,
} from 'sequelize';
import { ChequeStatus } from './Cheque';

export class ChequeEvent extends Model<
  InferAttributes<ChequeEvent>,
  InferCreationAttributes<ChequeEvent>
> {
  declare id: CreationOptional<number>;
  declare cheque_id: number;
  declare status: ChequeStatus;
  declare event_date: string;
  declare recorded_at: CreationOptional<Date>;
  declare recorded_by: number;
  declare note: string | null;
}

export function initChequeEventModel(sequelize: Sequelize): typeof ChequeEvent {
  ChequeEvent.init(
    {
      id: { type: DataTypes.INTEGER, autoIncrement: true, primaryKey: true },
      cheque_id: { type: DataTypes.INTEGER, allowNull: false },
      status: { type: DataTypes.STRING(20), allowNull: false },
      event_date: { type: DataTypes.DATEONLY, allowNull: false },
      recorded_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
      recorded_by: { type: DataTypes.INTEGER, allowNull: false },
      note: { type: DataTypes.TEXT, allowNull: true },
    },
    {
      sequelize,
      tableName: 'cheque_events',
      underscored: true,
      timestamps: false,
    },
  );
  return ChequeEvent;
}
