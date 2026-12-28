import Decimal from 'decimal.js';
import { Op } from 'sequelize';
import {
  BankAccount,
  CashCustody,
  CashMovement,
  Cheque,
  ChequeEvent,
  ContractorProjectAccount,
  Project,
  Voucher,
  VoucherDirection,
  VoucherLine,
  PaymentMethod,
} from '../models';
import { formatMoney, toDecimal } from '../utils/decimal';
import { computeCustodyBalance } from './custodyService';

export interface DailyJournalFilters {
  date?: string;
  fromDate?: string;
  toDate?: string;
  projectId?: number;
  contractorId?: number;
  bankAccountId?: number;
  paymentMethod?: PaymentMethod;
  direction?: VoucherDirection;
}

export async function getDailyJournal(
  userId: number,
  filters: DailyJournalFilters,
  companyId?: number,
) {
  const fromDate = filters.date || filters.fromDate || new Date().toISOString().slice(0, 10);
  const toDate = filters.date || filters.toDate || fromDate;

  // Cash custody summary for the date window
  const custodyScope: Record<string, unknown> = companyId ? { company_id: companyId } : {};
  const personalCustody = await CashCustody.findOne({
    where: { ...custodyScope, holder_user_id: userId },
  });
  const custodies = personalCustody
    ? [personalCustody]
    : await CashCustody.findAll({ where: custodyScope });

  let openingCashBalance = new Decimal(0);
  let cashReceiptsTotal = new Decimal(0);
  let cashDisbursementsTotal = new Decimal(0);
  let closingCashBalance = new Decimal(0);

  if (custodies.length > 0) {
    const custodyIds = custodies.map((c) => c.id);
    const openingBalances = await Promise.all(
      custodyIds.map((custodyId) =>
        computeCustodyBalance(custodyId, { strictlyBeforeDate: fromDate }),
      ),
    );
    for (const bal of openingBalances) {
      openingCashBalance = openingCashBalance.plus(bal);
    }

    const periodMovements = await CashMovement.findAll({
      where: {
        custody_id: { [Op.in]: custodyIds },
        effective_date: { [Op.between]: [fromDate, toDate] },
      },
    });
    let openingInPeriod = new Decimal(0);
    for (const m of periodMovements) {
      const amt = toDecimal(m.amount);
      if (m.movement_type === 'opening') openingInPeriod = openingInPeriod.plus(amt);
      if (m.movement_type === 'inflow') cashReceiptsTotal = cashReceiptsTotal.plus(amt);
      if (m.movement_type === 'outflow') cashDisbursementsTotal = cashDisbursementsTotal.plus(amt);
    }
    openingCashBalance = openingCashBalance.plus(openingInPeriod);
    closingCashBalance = openingCashBalance.plus(cashReceiptsTotal).minus(cashDisbursementsTotal);
  }

  // Confirmed vouchers in period
  const voucherWhere: Record<string, unknown> = {
    status: 'confirmed',
    voucher_date: { [Op.between]: [fromDate, toDate] },
  };
  if (companyId) voucherWhere.company_id = companyId;
  if (filters.bankAccountId) voucherWhere.bank_account_id = filters.bankAccountId;
  if (filters.paymentMethod) voucherWhere.payment_method = filters.paymentMethod;
  if (filters.direction) voucherWhere.direction = filters.direction;

  const lineWhere: Record<string, unknown> = {};
  let requireLines = false;
  if (filters.projectId) {
    lineWhere.project_id = filters.projectId;
    requireLines = true;
  }

  const contractorInclude = filters.contractorId
    ? {
        model: ContractorProjectAccount,
        as: 'contractorAccount',
        where: { contractor_id: filters.contractorId },
        required: true,
      }
    : {
        model: ContractorProjectAccount,
        as: 'contractorAccount',
        required: false,
      };
  if (filters.contractorId) requireLines = true;

  const vouchers = await Voucher.findAll({
    where: voucherWhere,
    include: [
      {
        model: VoucherLine,
        as: 'lines',
        where: Object.keys(lineWhere).length ? lineWhere : undefined,
        required: requireLines,
        include: [
          { model: Project, as: 'project' },
          contractorInclude,
        ],
      },
      { model: BankAccount, as: 'bankAccount', required: false },
      { model: Cheque, as: 'cheque', required: false },
    ],
    order: [
      ['voucher_date', 'ASC'],
      ['id', 'ASC'],
    ],
  });

  const cashEntries: unknown[] = [];
  const bankTransferEntries: unknown[] = [];
  const chequeVoucherEntries: unknown[] = [];

  for (const v of vouchers) {
    const entry = {
      voucherId: v.id,
      voucherNo: v.voucher_no,
      voucherDate: v.voucher_date,
      createdAt: v.created_at,
      direction: v.direction,
      purpose: v.purpose,
      paymentMethod: v.payment_method,
      amount: formatMoney(v.amount),
      partyName: v.party_name,
      description: v.description,
      bankReference: v.bank_reference,
      relatedVoucherId: v.related_voucher_id,
      lines: ((v as Voucher & { lines?: VoucherLine[] }).lines ?? []).map((l) => ({
        id: l.id,
        amount: formatMoney(l.amount),
        projectId: l.project_id,
        contractorAccountId: l.contractor_account_id,
        description: l.description,
      })),
    };

    if (v.purpose === 'custody_funding' || v.purpose === 'custody_return') {
      cashEntries.push(entry);
      if (v.payment_method === 'bank_transfer') {
        bankTransferEntries.push(entry);
      }
    } else if (v.payment_method === 'cash') {
      cashEntries.push(entry);
    } else if (v.payment_method === 'bank_transfer') {
      bankTransferEntries.push(entry);
    } else if (v.payment_method === 'cheque') {
      chequeVoucherEntries.push({
        ...entry,
        cheque: (v as Voucher & { cheque?: Cheque | null }).cheque ?? null,
      });
    }
  }

  // Cheque settlements (cleared events) appearing on their actual event_date
  let chequeSettlements: unknown[] = [];
  if (!filters.paymentMethod || filters.paymentMethod === 'cheque') {
    const settlementEvents = await ChequeEvent.findAll({
      where: {
        status: 'cleared',
        event_date: { [Op.between]: [fromDate, toDate] },
      },
      include: [
        {
          model: Cheque,
          as: 'cheque',
          required: true,
          where: filters.bankAccountId ? { bank_account_id: filters.bankAccountId } : undefined,
          include: [
            {
              model: BankAccount,
              as: 'bankAccount',
              required: Boolean(companyId),
              where: companyId ? { company_id: companyId } : undefined,
            },
            {
              model: Voucher,
              as: 'voucher',
              required: true,
              where: {
                ...(filters.direction ? { direction: filters.direction } : {}),
                ...(companyId ? { company_id: companyId } : {}),
              },
              include: [
                {
                  model: VoucherLine,
                  as: 'lines',
                  where: Object.keys(lineWhere).length ? lineWhere : undefined,
                  required: requireLines,
                  include: [contractorInclude],
                },
              ],
            },
          ],
        },
      ],
      order: [
        ['event_date', 'ASC'],
        ['id', 'ASC'],
      ],
    });

    chequeSettlements = settlementEvents.map((ev) => {
      const hydrated = ev as ChequeEvent & {
        cheque: Cheque & {
          bankAccount?: BankAccount;
          voucher: Voucher & { lines?: VoucherLine[] };
        };
      };
      const chq = hydrated.cheque;
      const origVoucher = chq.voucher;
      return {
        entryType: 'cheque_settlement',
        chequeEventId: ev.id,
        chequeId: chq.id,
        chequeNo: chq.cheque_no,
        settlementDate: ev.event_date,
        amount: formatMoney(origVoucher.amount),
        direction: origVoucher.direction,
        partyName: origVoucher.party_name,
        bankAccount: chq.bankAccount
          ? {
              id: chq.bankAccount.id,
              bankName: chq.bankAccount.bank_name,
              accountLabel: chq.bankAccount.account_label,
              accountLast4: chq.bankAccount.account_last4,
            }
          : null,
        originalVoucher: {
          id: origVoucher.id,
          voucherNo: origVoucher.voucher_no,
          voucherDate: origVoucher.voucher_date,
          purpose: origVoucher.purpose,
        },
      };
    });
  }

  return {
    period: { fromDate, toDate },
    cashCustodySummary: {
      openingBalance: formatMoney(openingCashBalance),
      cashReceiptsTotal: formatMoney(cashReceiptsTotal),
      cashDisbursementsTotal: formatMoney(cashDisbursementsTotal),
      closingBalance: formatMoney(closingCashBalance),
    },
    sections: {
      cashMovements: cashEntries,
      bankTransfers: bankTransferEntries,
      cheques: chequeVoucherEntries,
      chequeSettlements,
    },
  };
}
