import {
  CreationOptional,
  DataTypes,
  InferAttributes,
  InferCreationAttributes,
  Model,
  Sequelize,
} from 'sequelize';

export type ChequeStatus = 'issued' | 'delivered' | 'cleared' | 'bounced' | 'cancelled';

export class Cheque extends Model<InferAttributes<Cheque>, InferCreationAttributes<Cheque>> {
  declare id: CreationOptional<number>;
  declare voucher_id: number;
  declare bank_account_id: number;
  declare cheque_no: string;
  declare issued_on: string;
  declare due_on: string;
  declare current_status: CreationOptional<ChequeStatus>;
  declare created_at: CreationOptional<Date>;
  declare updated_at: CreationOptional<Date>;
}

export function initChequeModel(sequelize: Sequelize): typeof Cheque {
  Cheque.init(
    {
      id: { type: DataTypes.INTEGER, autoIncrement: true, primaryKey: true },
      voucher_id: { type: DataTypes.INTEGER, allowNull: false, unique: true },
      bank_account_id: { type: DataTypes.INTEGER, allowNull: false },
      cheque_no: { type: DataTypes.STRING(100), allowNull: false },
      issued_on: { type: DataTypes.DATEONLY, allowNull: false },
      due_on: { type: DataTypes.DATEONLY, allowNull: false },
      current_status: { type: DataTypes.STRING(20), allowNull: false, defaultValue: 'issued' },
      created_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
      updated_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
    },
    {
      sequelize,
      tableName: 'cheques',
      underscored: true,
      timestamps: true,
      createdAt: 'created_at',
      updatedAt: 'updated_at',
    },
  );
  return Cheque;
}
