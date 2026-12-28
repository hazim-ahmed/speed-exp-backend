import Decimal from 'decimal.js';
import { Op, Transaction } from 'sequelize';
import { sequelize } from '../config/database';
import { AppError } from '../errors/AppError';
import { ErrorCodes } from '../errors/errorCodes';
import {
  Attachment,
  AuditEvent,
  BankAccount,
  BankTransaction,
  Cheque,
  ChequeEvent,
  ChequeStatus,
  ContractorProjectAccount,
  User,
  Voucher,
  VoucherLine,
} from '../models';
import { formatMoney, toDecimal } from '../utils/decimal';
import { computeContractorAccountStatement } from './contractorService';

async function getChequeCompanyId(
  cheque: Cheque,
  transaction: Transaction,
): Promise<number | null> {
  const bankAccount = await BankAccount.findByPk(cheque.bank_account_id, { transaction });
  return bankAccount?.company_id ?? null;
}

export async function getChequeById(
  chequeId: number,
  transaction?: Transaction,
  companyId?: number,
) {
  const cheque = await Cheque.findByPk(chequeId, {
    include: [
      { model: BankAccount, as: 'bankAccount' },
      {
        model: Voucher,
        as: 'voucher',
        include: [{ model: VoucherLine, as: 'lines' }],
      },
      {
        model: ChequeEvent,
        as: 'events',
        include: [
          { model: User, as: 'recordedBy', attributes: ['id', 'full_name', 'login_name'] },
          { model: Attachment, as: 'attachments' },
          { model: BankTransaction, as: 'bankTransaction' },
        ],
      },
    ],
    order: [[{ model: ChequeEvent, as: 'events' }, 'id', 'ASC']],
    transaction,
  });

  const hydrated = cheque as (Cheque & { bankAccount?: BankAccount; voucher?: Voucher }) | null;
  if (
    !hydrated ||
    (companyId &&
      (hydrated.bankAccount?.company_id !== companyId ||
        hydrated.voucher?.company_id !== companyId))
  ) {
    throw AppError.notFound('الشيك غير موجود');
  }
  return hydrated;
}

export async function listCheques(filters: {
  status?: ChequeStatus;
  bankAccountId?: number;
  fromDueDate?: string;
  toDueDate?: string;
  companyId?: number;
}) {
  const where: Record<string, unknown> = {};
  if (filters.status) where.current_status = filters.status;
  if (filters.bankAccountId) where.bank_account_id = filters.bankAccountId;
  if (filters.fromDueDate || filters.toDueDate) {
    const df: Record<symbol, string> = {};
    if (filters.fromDueDate) df[Op.gte] = filters.fromDueDate;
    if (filters.toDueDate) df[Op.lte] = filters.toDueDate;
    where.due_on = df;
  }

  return Cheque.findAll({
    where,
    include: [
      {
        model: BankAccount,
        as: 'bankAccount',
        where: filters.companyId ? { company_id: filters.companyId } : undefined,
        required: Boolean(filters.companyId),
      },
      { model: Voucher, as: 'voucher' },
      { model: ChequeEvent, as: 'events' },
    ],
    order: [
      ['due_on', 'ASC'],
      ['id', 'DESC'],
    ],
  });
}

export async function deliverCheque(
  chequeId: number,
  actorUserId: number,
  input: { eventDate: string; note?: string | null },
) {
  return sequelize.transaction(async (transaction) => {
    const cheque = await Cheque.findByPk(chequeId, {
      transaction,
      lock: Transaction.LOCK.UPDATE,
    });
    if (!cheque) {
      throw AppError.notFound('الشيك غير موجود');
    }

    if (cheque.current_status === 'delivered') {
      const existing = await getChequeById(cheque.id, transaction);
      return { cheque: existing, idempotent: true };
    }

    if (cheque.current_status !== 'issued') {
      throw AppError.conflict(
        ErrorCodes.INVALID_CHEQUE_TRANSITION,
        `لا يمكن تسليم شيك في الحالة الحالية (${cheque.current_status})`,
      );
    }

    const voucher = await Voucher.findByPk(cheque.voucher_id, { transaction });
    if (!voucher) {
      throw AppError.notFound('السند المرتبط بالشيك غير موجود');
    }

    // Re-check contractor available amount before delivering cheque (which makes it pending)
    if (voucher.purpose === 'contractor_payment' && voucher.direction === 'disbursement') {
      const lines = await VoucherLine.findAll({
        where: { voucher_id: voucher.id },
        transaction,
      });
      const amountByAccount = new Map<number, Decimal>();
      for (const l of lines) {
        if (l.contractor_account_id) {
          const prev = amountByAccount.get(l.contractor_account_id) ?? new Decimal(0);
          amountByAccount.set(l.contractor_account_id, prev.plus(toDecimal(l.amount)));
        }
      }
      for (const [accountId, requestedAmt] of amountByAccount.entries()) {
        await ContractorProjectAccount.findByPk(accountId, {
          transaction,
          lock: Transaction.LOCK.UPDATE,
        });
        const statement = await computeContractorAccountStatement(accountId, { transaction });
        if (
          statement.agreementMode !== 'open' &&
          requestedAmt.greaterThan(toDecimal(statement.availableToPay))
        ) {
          throw AppError.unprocessable(
            ErrorCodes.EXCEEDS_CONTRACTOR_AVAILABLE_AMOUNT,
            'مبلغ الشيك يتجاوز المبلغ المتاح للدفع للمقاول',
            {
              contractorAccountId: accountId,
              requestedAmount: formatMoney(requestedAmt),
              availableToPay: statement.availableToPay,
            },
          );
        }
      }
    }

    await ChequeEvent.create(
      {
        cheque_id: cheque.id,
        status: 'delivered',
        event_date: input.eventDate,
        recorded_by: actorUserId,
        note: input.note ?? null,
      },
      { transaction },
    );

    cheque.current_status = 'delivered';
    await cheque.save({ transaction });

    await AuditEvent.create(
      {
        entity_type: 'cheque',
        entity_id: cheque.id,
        action: 'delivered',
        company_id: await getChequeCompanyId(cheque, transaction),
        actor_user_id: actorUserId,
        metadata: { eventDate: input.eventDate },
      },
      { transaction },
    );

    const hydrated = await getChequeById(cheque.id, transaction);
    return { cheque: hydrated, idempotent: false };
  });
}

export async function clearCheque(
  chequeId: number,
  actorUserId: number,
  input: { eventDate: string; note?: string | null },
) {
  return sequelize.transaction(async (transaction) => {
    const cheque = await Cheque.findByPk(chequeId, {
      transaction,
      lock: Transaction.LOCK.UPDATE,
    });
    if (!cheque) {
      throw AppError.notFound('الشيك غير موجود');
    }

    // Idempotent retry protection
    if (cheque.current_status === 'cleared') {
      const existing = await getChequeById(cheque.id, transaction);
      return { cheque: existing, idempotent: true };
    }

    if (cheque.current_status === 'bounced' || cheque.current_status === 'cancelled') {
      throw AppError.conflict(
        ErrorCodes.CHEQUE_ALREADY_TERMINAL,
        'لا يمكن صرف شيك تم إرجاعه أو إلغاؤه مسبقًا',
      );
    }

    if (cheque.current_status !== 'delivered') {
      throw AppError.badRequest(
        ErrorCodes.INVALID_CHEQUE_TRANSITION,
        'يجب تسجيل تسليم الشيك قبل صرفه وتسويته',
      );
    }

    const voucher = await Voucher.findByPk(cheque.voucher_id, { transaction });
    if (!voucher || voucher.status !== 'confirmed') {
      throw AppError.conflict(
        ErrorCodes.VOUCHER_NOT_CONFIRMED,
        'السند المرتبط بالشيك غير مؤكد',
      );
    }

    const clearedEvent = await ChequeEvent.create(
      {
        cheque_id: cheque.id,
        status: 'cleared',
        event_date: input.eventDate,
        recorded_by: actorUserId,
        note: input.note ?? null,
      },
      { transaction },
    );

    await BankTransaction.create(
      {
        bank_account_id: cheque.bank_account_id,
        voucher_id: voucher.id,
        cheque_event_id: clearedEvent.id,
        transaction_type: 'cheque_settlement',
        direction: voucher.direction === 'receipt' ? 'inflow' : 'outflow',
        amount: voucher.amount,
        effective_date: input.eventDate,
        bank_reference: cheque.cheque_no,
        note: input.note ?? `تسوية شيك رقم ${cheque.cheque_no} - سند ${voucher.voucher_no}`,
      },
      { transaction },
    );

    cheque.current_status = 'cleared';
    await cheque.save({ transaction });

    await AuditEvent.create(
      {
        entity_type: 'cheque',
        entity_id: cheque.id,
        action: 'cleared',
        company_id: await getChequeCompanyId(cheque, transaction),
        actor_user_id: actorUserId,
        metadata: { eventDate: input.eventDate, chequeNo: cheque.cheque_no },
      },
      { transaction },
    );

    const hydrated = await getChequeById(cheque.id, transaction);
    return { cheque: hydrated, idempotent: false };
  });
}

export async function bounceCheque(
  chequeId: number,
  actorUserId: number,
  input: { eventDate: string; note?: string | null },
) {
  return sequelize.transaction(async (transaction) => {
    const cheque = await Cheque.findByPk(chequeId, {
      transaction,
      lock: Transaction.LOCK.UPDATE,
    });
    if (!cheque) {
      throw AppError.notFound('الشيك غير موجود');
    }

    if (cheque.current_status === 'bounced') {
      const existing = await getChequeById(cheque.id, transaction);
      return { cheque: existing, idempotent: true };
    }

    if (cheque.current_status === 'cleared' || cheque.current_status === 'cancelled') {
      throw AppError.conflict(
        ErrorCodes.CHEQUE_ALREADY_TERMINAL,
        'لا يمكن تسجيل ارتداد شيك بعد صرفه أو إلغائه',
      );
    }

    if (cheque.current_status !== 'delivered') {
      throw AppError.badRequest(
        ErrorCodes.INVALID_CHEQUE_TRANSITION,
        'يسجّل الارتداد لشيك مسلّم قبل صرفه',
      );
    }

    await ChequeEvent.create(
      {
        cheque_id: cheque.id,
        status: 'bounced',
        event_date: input.eventDate,
        recorded_by: actorUserId,
        note: input.note ?? null,
      },
      { transaction },
    );

    cheque.current_status = 'bounced';
    await cheque.save({ transaction });

    await AuditEvent.create(
      {
        entity_type: 'cheque',
        entity_id: cheque.id,
        action: 'bounced',
        company_id: await getChequeCompanyId(cheque, transaction),
        actor_user_id: actorUserId,
        reason: input.note ?? null,
        metadata: { eventDate: input.eventDate },
      },
      { transaction },
    );

    const hydrated = await getChequeById(cheque.id, transaction);
    return { cheque: hydrated, idempotent: false };
  });
}

export async function cancelCheque(
  chequeId: number,
  actorUserId: number,
  input: { eventDate: string; note?: string | null },
) {
  return sequelize.transaction(async (transaction) => {
    const cheque = await Cheque.findByPk(chequeId, {
      transaction,
      lock: Transaction.LOCK.UPDATE,
    });
    if (!cheque) {
      throw AppError.notFound('الشيك غير موجود');
    }

    if (cheque.current_status === 'cancelled') {
      const existing = await getChequeById(cheque.id, transaction);
      return { cheque: existing, idempotent: true };
    }

    if (cheque.current_status === 'cleared' || cheque.current_status === 'bounced') {
      throw AppError.conflict(
        ErrorCodes.CHEQUE_ALREADY_TERMINAL,
        'لا يمكن إلغاء شيك تم صرفه أو ارتداده مسبقًا',
      );
    }

    await ChequeEvent.create(
      {
        cheque_id: cheque.id,
        status: 'cancelled',
        event_date: input.eventDate,
        recorded_by: actorUserId,
        note: input.note ?? null,
      },
      { transaction },
    );

    cheque.current_status = 'cancelled';
    await cheque.save({ transaction });

    await AuditEvent.create(
      {
        entity_type: 'cheque',
        entity_id: cheque.id,
        action: 'cancelled',
        company_id: await getChequeCompanyId(cheque, transaction),
        actor_user_id: actorUserId,
        reason: input.note ?? null,
        metadata: { eventDate: input.eventDate },
      },
      { transaction },
    );

    const hydrated = await getChequeById(cheque.id, transaction);
    return { cheque: hydrated, idempotent: false };
  });
}
