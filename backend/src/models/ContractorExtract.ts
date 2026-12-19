import Decimal from 'decimal.js';
import {
  CreationOptional,
  DataTypes,
  InferAttributes,
  InferCreationAttributes,
  Model,
  Sequelize,
} from 'sequelize';
import { config } from '../config/env';

export type ExtractStatus = 'issued' | 'partially_paid' | 'paid' | 'rejected' | 'cancelled';

export class ContractorExtract extends Model<
  InferAttributes<ContractorExtract>,
  InferCreationAttributes<ContractorExtract>
> {
  declare id: CreationOptional<number>;
  declare extract_no: string;
  declare contractor_account_id: number;
  declare supervisor_user_id: number;
  declare extract_date: string;
  declare amount: string;
  declare paid_amount: CreationOptional<string>;
  declare work_summary: string;
  declare notes: string | null;
  declare status: CreationOptional<ExtractStatus>;
  declare reject_reason: CreationOptional<string | null>;
  declare rejected_by: CreationOptional<number | null>;
  declare rejected_at: CreationOptional<Date | null>;
  declare created_at: CreationOptional<Date>;
  declare updated_at: CreationOptional<Date>;

  override toJSON(): Record<string, unknown> {
    const raw = super.toJSON() as Record<string, unknown>;
    const account = (raw.contractorAccount ??
      (this as unknown as { contractorAccount?: { agreement_mode?: string; agreementMode?: string } })
        .contractorAccount) as { agreement_mode?: string; agreementMode?: string } | null | undefined;
    const mode = account?.agreement_mode ?? account?.agreementMode;
    let needsReview = false;
    if (mode === 'open' && this.amount != null) {
      try {
        const threshold = config.openExtractReviewThreshold || '50000.00';
        needsReview = new Decimal(String(this.amount)).greaterThanOrEqualTo(new Decimal(threshold));
      } catch {
        needsReview = false;
      }
    }
    return {
      ...raw,
      needsReview,
      needs_review: needsReview,
    };
  }
}

export function initContractorExtractModel(
  sequelize: Sequelize,
): typeof ContractorExtract {
  ContractorExtract.init(
    {
      id: { type: DataTypes.INTEGER, autoIncrement: true, primaryKey: true },
      extract_no: { type: DataTypes.STRING(30), allowNull: false, unique: true },
      contractor_account_id: { type: DataTypes.INTEGER, allowNull: false },
      supervisor_user_id: { type: DataTypes.INTEGER, allowNull: false },
      extract_date: { type: DataTypes.DATEONLY, allowNull: false },
      amount: { type: DataTypes.DECIMAL(14, 2), allowNull: false },
      paid_amount: {
        type: DataTypes.DECIMAL(14, 2),
        allowNull: false,
        defaultValue: '0.00',
      },
      work_summary: { type: DataTypes.TEXT, allowNull: false },
      notes: { type: DataTypes.TEXT, allowNull: true },
      status: {
        type: DataTypes.STRING(30),
        allowNull: false,
        defaultValue: 'issued',
      },
      reject_reason: { type: DataTypes.TEXT, allowNull: true },
      rejected_by: { type: DataTypes.INTEGER, allowNull: true },
      rejected_at: { type: DataTypes.DATE, allowNull: true },
      created_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
      updated_at: { type: DataTypes.DATE, allowNull: false, defaultValue: DataTypes.NOW },
    },
    {
      sequelize,
      tableName: 'contractor_extracts',
      underscored: true,
      timestamps: true,
      createdAt: 'created_at',
      updatedAt: 'updated_at',
    },
  );
  return ContractorExtract;
}
