import Decimal from 'decimal.js';
import { Op, Transaction } from 'sequelize';
import { sequelize } from '../config/database';
import { AppError } from '../errors/AppError';
import { ErrorCodes } from '../errors/errorCodes';
import { AuditEvent, CashCustody, CashMovement, User, UserCompany, Voucher } from '../models';
import { formatMoney, toDecimal } from '../utils/decimal';
import { notifyUsers } from './notificationService';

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
  companyId = 1,
): Promise<{ custody: CashCustody; balance: Decimal }> {
  let custody = await CashCustody.findOne({
    where: { holder_user_id: userId, company_id: companyId },
    transaction,
    lock: Transaction.LOCK.UPDATE,
  });
  if (!custody) {
    const user = await User.findByPk(userId, {
      attributes: ['id', 'full_name', 'role'],
      transaction,
    });
    if (user && (user.role === 'admin' || user.role === 'treasury' || user.role === 'supervisor')) {
      const todayIso = new Date().toISOString().slice(0, 10);
      const name =
        user.role === 'supervisor'
          ? `عهدة مصاريف المشرف - ${user.full_name}`
          : user.role === 'treasury'
            ? `عهدة الصندوق - ${user.full_name}`
            : 'العهدة النقدية الرئيسية';
      custody = await CashCustody.create(
        {
          holder_user_id: user.id,
          company_id: companyId,
          name,
          opened_on: todayIso,
        },
        { transaction },
      );
      await CashMovement.create(
        {
          custody_id: custody.id,
          voucher_id: null,
          movement_type: 'opening',
          amount: '0.00',
          effective_date: todayIso,
          note: 'الرصيد الافتتاحي للعهدة',
        },
        { transaction },
      );
    }
  }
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

/**
 * Validates that an outflow of `amount` on `effectiveDate` will not:
 * 1) precede `custody.opened_on`, or
 * 2) cause the chronological running balance to drop below 0 on `effectiveDate`
 *    or any subsequent date.
 *
 * Ordering rule (matches `getCustodyStatement`):
 * Movements are ordered by `effective_date ASC, id ASC`. A new movement on
 * `effectiveDate` is placed after all existing movements on `effectiveDate`
 * and before any movements with `effective_date > effectiveDate`.
 */
export async function assertCustodyOutflowAllowed(
  custody: CashCustody,
  amount: Decimal,
  effectiveDate: string,
  transaction: Transaction,
): Promise<void> {
  if (effectiveDate < custody.opened_on) {
    throw AppError.conflict(
      ErrorCodes.INSUFFICIENT_CUSTODY_BALANCE,
      `لا يمكن تأكيد صرف بتاريخ (${effectiveDate}) يسبق تاريخ افتتاح العهدة (${custody.opened_on})`,
      {
        effectiveDate,
        openedOn: custody.opened_on,
        requestedAmount: formatMoney(amount),
      },
    );
  }

  const movements = await CashMovement.findAll({
    where: { custody_id: custody.id },
    order: [
      ['effective_date', 'ASC'],
      ['id', 'ASC'],
    ],
    transaction,
  });

  const throwDeficit = (deficitDate: string, running: Decimal): never => {
    const deficit = formatMoney(running.abs());
    throw AppError.conflict(
      ErrorCodes.INSUFFICIENT_CUSTODY_BALANCE,
      `لا يمكن تأكيد الصرف لأن رصيد العهدة يصبح سالبًا بمقدار ${deficit} ريال بتاريخ ${deficitDate}`,
      {
        deficitDate,
        deficitAmount: deficit,
        requestedAmount: formatMoney(amount),
        effectiveDate,
      },
    );
  };

  let running = new Decimal(0);
  let outflowApplied = false;

  for (const m of movements) {
    if (!outflowApplied && m.effective_date > effectiveDate) {
      running = running.minus(amount);
      outflowApplied = true;
      if (running.lessThan(0)) {
        throwDeficit(effectiveDate, running);
      }
    }

    const amt = toDecimal(m.amount);
    if (m.movement_type === 'opening' || m.movement_type === 'inflow') {
      running = running.plus(amt);
    } else if (m.movement_type === 'outflow') {
      running = running.minus(amt);
    }

    if (outflowApplied && running.lessThan(0)) {
      throwDeficit(m.effective_date, running);
    }
  }

  if (!outflowApplied) {
    running = running.minus(amount);
    if (running.lessThan(0)) {
      throwDeficit(effectiveDate, running);
    }
  }
}

export async function createCustody(input: {
  holderUserId: number;
  companyId?: number;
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
      where: { holder_user_id: input.holderUserId, company_id: input.companyId ?? 1 },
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
        company_id: input.companyId ?? 1,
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

export async function transferBetweenCustodies(
  sourceUserId: number,
  input: {
    targetCustodyId: number;
    amount: string;
    effectiveDate: string;
    note?: string | null;
    companyId?: number;
  },
) {
  return sequelize.transaction(async (transaction) => {
    const { custody: sourceCustody } = await lockUserCustodyAndGetBalance(
      sourceUserId,
      transaction,
      input.companyId ?? 1,
    );

    const targetCustody = await CashCustody.findByPk(input.targetCustodyId, {
      transaction,
      lock: Transaction.LOCK.UPDATE,
    });
    if (!targetCustody || targetCustody.company_id !== (input.companyId ?? 1)) {
      throw AppError.notFound('العهدة المستلمة غير موجودة');
    }
    if (targetCustody.id === sourceCustody.id) {
      throw AppError.badRequest(
        ErrorCodes.VALIDATION_ERROR,
        'لا يمكن التحويل إلى نفس العهدة',
      );
    }

    const amt = toDecimal(input.amount);
    await assertCustodyOutflowAllowed(
      sourceCustody,
      amt,
      input.effectiveDate,
      transaction,
    );

    const targetHolder = await User.findByPk(targetCustody.holder_user_id, {
      attributes: ['id', 'full_name', 'role'],
      transaction,
    });
    const targetLabel = targetHolder?.full_name || targetCustody.name;
    const customNote = input.note?.trim();

    const outflow = await CashMovement.create(
      {
        custody_id: sourceCustody.id,
        voucher_id: null,
        movement_type: 'outflow',
        amount: formatMoney(amt),
        effective_date: input.effectiveDate,
        note: customNote
          ? `تغذية عهدة (${targetLabel}): ${customNote}`
          : `تغذية عهدة (${targetLabel})`,
      },
      { transaction },
    );

    const inflow = await CashMovement.create(
      {
        custody_id: targetCustody.id,
        voucher_id: null,
        movement_type: 'inflow',
        amount: formatMoney(amt),
        effective_date: input.effectiveDate,
        note: customNote
          ? `تغذية من الصندوق: ${customNote}`
          : 'تغذية من الصندوق',
      },
      { transaction },
    );

    await AuditEvent.create(
      {
        entity_type: 'cash_custody',
        entity_id: targetCustody.id,
        action: 'custody_transfer',
        company_id: targetCustody.company_id,
        actor_user_id: sourceUserId,
        reason: customNote ?? null,
        metadata: {
          sourceCustodyId: sourceCustody.id,
          targetCustodyId: targetCustody.id,
          amount: formatMoney(amt),
          effectiveDate: input.effectiveDate,
        },
      },
      { transaction },
    );

    await notifyUsers(
      [targetCustody.holder_user_id],
      {
        type: 'custody_funded',
        title: 'تمت تغذية العهدة النقدية',
        body: `تمت تغذية عهدتك النقدية بمبلغ ${formatMoney(amt)} ريال بتاريخ ${input.effectiveDate}`,
        entityType: 'custody',
        entityId: targetCustody.id,
        companyId: targetCustody.company_id,
      },
      transaction,
    );

    const sourceBalance = await computeCustodyBalance(sourceCustody.id, { transaction });
    const targetBalance = await computeCustodyBalance(targetCustody.id, { transaction });

    return {
      sourceCustodyId: sourceCustody.id,
      sourceBalance: formatMoney(sourceBalance),
      targetCustodyId: targetCustody.id,
      targetBalance: formatMoney(targetBalance),
      amount: formatMoney(amt),
      effectiveDate: input.effectiveDate,
      outflowId: outflow.id,
      inflowId: inflow.id,
    };
  });
}

async function ensureSupervisorCustodies(): Promise<void> {
  const supervisors = await User.findAll({
    where: { role: 'supervisor', is_active: true },
    attributes: ['id', 'full_name'],
  });
  if (supervisors.length === 0) return;

  const supervisorIds = supervisors.map((s) => s.id);
  const [memberships, existingCustodies] = await Promise.all([
    UserCompany.findAll({ where: { user_id: supervisorIds } }),
    CashCustody.findAll({
      where: { holder_user_id: supervisorIds },
      attributes: ['holder_user_id', 'company_id'],
    }),
  ]);
  const existingKeys = new Set(
    existingCustodies.map((c) => `${c.holder_user_id}:${c.company_id}`),
  );
  const missing = memberships.filter((m) => !existingKeys.has(`${m.user_id}:${m.company_id}`));
  if (missing.length === 0) return;

  const nameById = new Map(supervisors.map((s) => [s.id, s.full_name]));
  const todayIso = new Date().toISOString().slice(0, 10);
  for (const membership of missing) {
    try {
      await createCustody({
        holderUserId: membership.user_id,
        companyId: membership.company_id,
        name: `عهدة مصاريف المشرف - ${nameById.get(membership.user_id)}`,
        openedOn: todayIso,
        openingBalance: '0.00',
      });
    } catch {
      // Ignore race condition if custody was created concurrently.
    }
  }
}

export async function listCustodies(companyId = 1) {
  await ensureSupervisorCustodies();
  const custodies = await CashCustody.findAll({
    include: [
      {
        model: User,
        as: 'holder',
        attributes: ['id', 'full_name', 'login_name', 'role', 'supervisor_code'],
      },
    ],
    where: { company_id: companyId },
    order: [['id', 'ASC']],
  });

  const results = [];
  for (const custody of custodies) {
    const balance = await computeCustodyBalance(custody.id);
    const holder = (custody as CashCustody & {
      holder?: User & { supervisor_code?: string | null };
    }).holder;

    results.push({
      id: custody.id,
      name: custody.name,
      openedOn: custody.opened_on,
      holderUserId: custody.holder_user_id,
      currentBalance: formatMoney(balance),
      holder: holder
        ? {
            id: holder.id,
            fullName: holder.full_name,
            loginName: holder.login_name,
            role: holder.role,
            supervisorCode: holder.supervisor_code ?? null,
          }
        : null,
    });
  }

  return results;
}

export async function getMyCustody(userId: number, companyId = 1) {
  let custody = await CashCustody.findOne({
    where: { holder_user_id: userId, company_id: companyId },
    include: [{ model: User, as: 'holder', attributes: ['id', 'full_name', 'login_name'] }],
  });
  if (!custody) {
    const user = await User.findByPk(userId, {
      attributes: ['id', 'full_name', 'role'],
    });
    if (user && (user.role === 'admin' || user.role === 'treasury' || user.role === 'supervisor')) {
      const todayIso = new Date().toISOString().slice(0, 10);
      const name =
        user.role === 'supervisor'
          ? `عهدة مصاريف المشرف - ${user.full_name}`
          : user.role === 'treasury'
            ? `عهدة الصندوق - ${user.full_name}`
            : 'العهدة النقدية الرئيسية';
      try {
        await createCustody({
          holderUserId: user.id,
          companyId,
          name,
          openedOn: todayIso,
          openingBalance: '0.00',
        });
      } catch {
        // Ignore race condition if created concurrently.
      }
      custody = await CashCustody.findOne({
        where: { holder_user_id: userId, company_id: companyId },
        include: [{ model: User, as: 'holder', attributes: ['id', 'full_name', 'login_name'] }],
      });
    }
  }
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
  actor?: { id: number; role: string },
) {
  const custody = await CashCustody.findByPk(custodyId, {
    include: [{ model: User, as: 'holder', attributes: ['id', 'full_name', 'login_name', 'role'] }],
  });
  if (!custody) {
    throw new AppError(404, ErrorCodes.CUSTODY_NOT_FOUND, 'العهدة النقدية غير موجودة');
  }
  if (actor?.role === 'supervisor' && custody.holder_user_id !== actor.id) {
    throw AppError.forbidden('ليس لديك صلاحية لعرض كشف عهدة مستخدم آخر');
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
