import Decimal from 'decimal.js';
import { Op, Transaction } from 'sequelize';
import { sequelize } from '../config/database';
import { AppError } from '../errors/AppError';
import { ErrorCodes } from '../errors/errorCodes';
import { CashCustody, CashMovement, User, Voucher } from '../models';
import { formatMoney, toDecimal } from '../utils/decimal';

export async function computeCustodyBalance(
  custodyId: number,
  options?: { transaction?: Transaction; upToDate?: string; strictlyBeforeDate?: string },
): Promise<Decimal> {
  const where: Record<string, unknown> = { custody_id: custodyId };
  if (options?.upToDate) {
    where.effective_date = { [Op.lte]: options.upToDate };
  } else if (options?.strictlyBeforeDate) {
    where.effective_date = { [Op.lt]: options.strictlyBeforeDate };
  }

  const movements = await CashMovement.findAll({
    where,
    transaction: options?.transaction,
  });

  let balance = new Decimal(0);
  for (const m of movements) {
    const amt = toDecimal(m.amount);
    if (m.movement_type === 'opening' || m.movement_type === 'inflow') {
      balance = balance.plus(amt);
    } else if (m.movement_type === 'outflow') {
      balance = balance.minus(amt);
    }
  }
  return balance;
}

export async function lockAndGetCustodyBalance(
  custodyId: number,
  transaction: Transaction,
): Promise<{ custody: CashCustody; balance: Decimal }> {
  const custody = await CashCustody.findByPk(custodyId, {
    transaction,
    lock: Transaction.LOCK.UPDATE,
  });
  if (!custody) {
    throw new AppError(404, ErrorCodes.CUSTODY_NOT_FOUND, 'العهدة النقدية غير موجودة');
  }
  const balance = await computeCustodyBalance(custody.id, { transaction });
  return { custody, balance };
}

export async function lockUserCustodyAndGetBalance(
  userId: number,
  transaction: Transaction,
): Promise<{ custody: CashCustody; balance: Decimal }> {
  const custody = await CashCustody.findOne({
    where: { holder_user_id: userId },
    transaction,
    lock: Transaction.LOCK.UPDATE,
  });
  if (!custody) {
    throw new AppError(
      404,
      ErrorCodes.CUSTODY_NOT_FOUND,
      'لا توجد عهدة نقدية مسجلة باسم المستخدم المسؤول',
    );
  }
  const balance = await computeCustodyBalance(custody.id, { transaction });
  return { custody, balance };
}

export async function createCustody(input: {
  holderUserId: number;
  name: string;
  openedOn: string;
  openingBalance: string;
}) {
  return sequelize.transaction(async (transaction) => {
    const user = await User.findByPk(input.holderUserId, { transaction });
    if (!user) {
      throw AppError.notFound('المستخدم غير موجود');
    }

    const existing = await CashCustody.findOne({
      where: { holder_user_id: input.holderUserId },
      transaction,
    });
    if (existing) {
      throw AppError.conflict(
        ErrorCodes.DUPLICATE_RECORD,
        'توجد عهدة نقدية مسجلة مسبقًا لهذا المستخدم',
      );
    }

    const custody = await CashCustody.create(
      {
        holder_user_id: input.holderUserId,
        name: input.name,
        opened_on: input.openedOn,
      },
      { transaction },
    );

    await CashMovement.create(
      {
        custody_id: custody.id,
        voucher_id: null,
        movement_type: 'opening',
        amount: input.openingBalance,
        effective_date: input.openedOn,
        note: 'الرصيد الافتتاحي للعهدة',
      },
      { transaction },
    );

    return {
      custody,
      currentBalance: formatMoney(input.openingBalance),
    };
  });
}

export async function getMyCustody(userId: number) {
  const custody = await CashCustody.findOne({
    where: { holder_user_id: userId },
    include: [{ model: User, as: 'holder', attributes: ['id', 'full_name', 'login_name'] }],
  });
  if (!custody) {
    throw new AppError(
      404,
      ErrorCodes.CUSTODY_NOT_FOUND,
      'لا توجد عهدة نقدية مسجلة باسم المستخدم المسؤول',
    );
  }
  const balance = await computeCustodyBalance(custody.id);
  return {
    custody,
    currentBalance: formatMoney(balance),
  };
}

export async function getCustodyStatement(
  custodyId: number,
  filters: { fromDate?: string; toDate?: string },
) {
  const custody = await CashCustody.findByPk(custodyId, {
    include: [{ model: User, as: 'holder', attributes: ['id', 'full_name', 'login_name'] }],
  });
  if (!custody) {
    throw new AppError(404, ErrorCodes.CUSTODY_NOT_FOUND, 'العهدة النقدية غير موجودة');
  }

  let openingBalance = new Decimal(0);
  if (filters.fromDate) {
    openingBalance = await computeCustodyBalance(custody.id, {
      strictlyBeforeDate: filters.fromDate,
    });
  }

  const where: Record<string, unknown> = { custody_id: custody.id };
  if (filters.fromDate || filters.toDate) {
    const dateFilter: Record<symbol, string> = {};
    if (filters.fromDate) dateFilter[Op.gte] = filters.fromDate;
    if (filters.toDate) dateFilter[Op.lte] = filters.toDate;
    where.effective_date = dateFilter;
  }

  const movements = await CashMovement.findAll({
    where,
    include: [
      {
        model: Voucher,
        as: 'voucher',
        attributes: ['id', 'voucher_no', 'direction', 'purpose', 'party_name', 'description'],
        required: false,
      },
    ],
    order: [
      ['effective_date', 'ASC'],
      ['id', 'ASC'],
    ],
  });

  let running = openingBalance;
  let totalInflows = new Decimal(0);
  let totalOutflows = new Decimal(0);
  let openingIncluded = new Decimal(0);

  const items = movements.map((m) => {
    const amt = toDecimal(m.amount);
    if (m.movement_type === 'opening') {
      openingIncluded = openingIncluded.plus(amt);
      running = running.plus(amt);
    } else if (m.movement_type === 'inflow') {
      totalInflows = totalInflows.plus(amt);
      running = running.plus(amt);
    } else if (m.movement_type === 'outflow') {
      totalOutflows = totalOutflows.plus(amt);
      running = running.minus(amt);
    }

    const voucher = (m as CashMovement & { voucher?: Voucher | null }).voucher ?? null;
    return {
      id: m.id,
      movementType: m.movement_type,
      effectiveDate: m.effective_date,
      amount: formatMoney(amt),
      runningBalance: formatMoney(running),
      note: m.note,
      voucher: voucher
        ? {
            id: voucher.id,
            voucherNo: voucher.voucher_no,
            direction: voucher.direction,
            purpose: voucher.purpose,
            partyName: voucher.party_name,
          }
        : null,
    };
  });

  return {
    custody,
    period: {
      fromDate: filters.fromDate ?? null,
      toDate: filters.toDate ?? null,
    },
    openingBalance: formatMoney(openingBalance.plus(openingIncluded)),
    totalInflows: formatMoney(totalInflows),
    totalOutflows: formatMoney(totalOutflows),
    closingBalance: formatMoney(running),
    movements: items,
  };
}
