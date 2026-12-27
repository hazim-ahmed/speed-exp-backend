import Decimal from 'decimal.js';
import { Op, Transaction } from 'sequelize';
import { sequelize } from '../config/database';
import { AppError } from '../errors/AppError';
import { Attachment, BankAccount, BankTransaction, ChequeEvent, Voucher } from '../models';
import { formatMoney, toDecimal } from '../utils/decimal';

export async function computeBankBalance(
  bankAccountId: number,
  options?: { transaction?: Transaction; upToDate?: string; strictlyBeforeDate?: string },
): Promise<Decimal> {
  const where: Record<string, unknown> = { bank_account_id: bankAccountId };
  if (options?.upToDate) {
    where.effective_date = { [Op.lte]: options.upToDate };
  } else if (options?.strictlyBeforeDate) {
    where.effective_date = { [Op.lt]: options.strictlyBeforeDate };
  }

  const txs = await BankTransaction.findAll({
    where,
    transaction: options?.transaction,
  });

  let balance = new Decimal(0);
  for (const tx of txs) {
    const amt = toDecimal(tx.amount);
    if (tx.direction === 'inflow') {
      balance = balance.plus(amt);
    } else {
      balance = balance.minus(amt);
    }
  }
  return balance;
}

export async function createBankAccount(
  input: {
    bankName: string;
    accountLabel: string;
    accountLast4: string;
    openedOn: string;
    openingBalance: string;
  },
  companyId = 1,
) {
  return sequelize.transaction(async (transaction) => {
    const account = await BankAccount.create(
      {
        bank_name: input.bankName,
        account_label: input.accountLabel,
        account_last4: input.accountLast4,
        opened_on: input.openedOn,
        is_active: true,
        company_id: companyId,
      },
      { transaction },
    );

    await BankTransaction.create(
      {
        bank_account_id: account.id,
        voucher_id: null,
        cheque_event_id: null,
        transaction_type: 'opening',
        direction: 'inflow',
        amount: input.openingBalance,
        effective_date: input.openedOn,
        bank_reference: 'OPENING',
        note: 'الرصيد البنكي الافتتاحي',
      },
      { transaction },
    );

    return {
      bankAccount: account,
      currentBalance: formatMoney(input.openingBalance),
    };
  });
}

export async function listBankAccounts(companyId?: number) {
  const accounts = await BankAccount.findAll({
    where: companyId ? { company_id: companyId } : undefined,
    order: [['id', 'ASC']],
  });
  const result = [];
  for (const account of accounts) {
    const balance = await computeBankBalance(account.id);
    result.push({
      ...account.toJSON(),
      currentBalance: formatMoney(balance),
    });
  }
  return result;
}

export async function getBankStatement(
  bankAccountId: number,
  filters: { fromDate?: string; toDate?: string },
  companyId?: number,
) {
  const account = await BankAccount.findByPk(bankAccountId);
  if (!account || (companyId && account.company_id !== companyId)) {
    throw AppError.notFound('الحساب البنكي غير موجود');
  }

  let priorOpening = new Decimal(0);
  if (filters.fromDate) {
    priorOpening = await computeBankBalance(account.id, {
      strictlyBeforeDate: filters.fromDate,
    });
  }

  const where: Record<string, unknown> = { bank_account_id: account.id };
  if (filters.fromDate || filters.toDate) {
    const df: Record<symbol, string> = {};
    if (filters.fromDate) df[Op.gte] = filters.fromDate;
    if (filters.toDate) df[Op.lte] = filters.toDate;
    where.effective_date = df;
  }

  const txs = await BankTransaction.findAll({
    where,
    include: [
      {
        model: Voucher,
        as: 'voucher',
        required: false,
        include: [{ model: Attachment, as: 'attachments', required: false }],
      },
      {
        model: ChequeEvent,
        as: 'chequeEvent',
        required: false,
        include: [{ model: Attachment, as: 'attachments', required: false }],
      },
    ],
    order: [
      ['effective_date', 'ASC'],
      ['id', 'ASC'],
    ],
  });

  let running = priorOpening;
  let totalInflows = new Decimal(0);
  let totalOutflows = new Decimal(0);
  let openingIncluded = new Decimal(0);

  const items = txs.map((tx) => {
    const amt = toDecimal(tx.amount);
    if (tx.transaction_type === 'opening') {
      openingIncluded = openingIncluded.plus(amt);
      running = running.plus(amt);
    } else if (tx.direction === 'inflow') {
      totalInflows = totalInflows.plus(amt);
      running = running.plus(amt);
    } else {
      totalOutflows = totalOutflows.plus(amt);
      running = running.minus(amt);
    }

    const hydrated = tx as BankTransaction & {
      voucher?: (Voucher & { attachments?: Attachment[] }) | null;
      chequeEvent?: (ChequeEvent & { attachments?: Attachment[] }) | null;
    };

    const attachments = [
      ...(hydrated.voucher?.attachments ?? []),
      ...(hydrated.chequeEvent?.attachments ?? []),
    ];

    return {
      id: tx.id,
      transactionType: tx.transaction_type,
      direction: tx.direction,
      amount: formatMoney(amt),
      effectiveDate: tx.effective_date,
      bankReference: tx.bank_reference,
      note: tx.note,
      runningBalance: formatMoney(running),
      voucher: hydrated.voucher
        ? {
            id: hydrated.voucher.id,
            voucherNo: hydrated.voucher.voucher_no,
            direction: hydrated.voucher.direction,
            purpose: hydrated.voucher.purpose,
            partyName: hydrated.voucher.party_name,
          }
        : null,
      chequeEvent: hydrated.chequeEvent
        ? {
            id: hydrated.chequeEvent.id,
            status: hydrated.chequeEvent.status,
            eventDate: hydrated.chequeEvent.event_date,
          }
        : null,
      attachments: attachments.map((a) => ({
        id: a.id,
        attachmentType: a.attachment_type,
        originalName: a.original_name,
        mimeType: a.mime_type,
      })),
    };
  });

  return {
    bankAccount: account,
    period: {
      fromDate: filters.fromDate ?? null,
      toDate: filters.toDate ?? null,
    },
    openingBalance: formatMoney(priorOpening.plus(openingIncluded)),
    totalInflows: formatMoney(totalInflows),
    totalOutflows: formatMoney(totalOutflows),
    closingBalance: formatMoney(running),
    transactions: items,
  };
}
