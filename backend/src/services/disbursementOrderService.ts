import { savePaymentProof } from './attachmentService';
import crypto from 'crypto';
import Decimal from 'decimal.js';
import { Op, QueryTypes, Transaction } from 'sequelize';
import { sequelize } from '../config/database';
import { redisCache } from '../config/redis';
import { AppError } from '../errors/AppError';
import { ErrorCodes } from '../errors/errorCodes';
import {
  AuditEvent,
  DisbursementOrder,
  DisbursementOrderPayment,
  ExpenseCategory,
  Project,
  User,
  Voucher,
} from '../models';
import { DisbursementOrderStatus } from '../models/DisbursementOrder';
import { formatMoney, toDecimal } from '../utils/decimal';
import { notifyRoles, notifyUsers } from './notificationService';
import { confirmVoucherInternal, createDraftVoucherInternal } from './voucherService';

export interface DisbursementOrderActor {
  id: number;
  role: string;
  canCreateDisbursementOrders: boolean;
  companyId?: number;
}

export interface CreateDisbursementOrderInput {
  beneficiaryName: string;
  beneficiaryPhone?: string | null;
  projectId?: number | null;
  expenseCategoryId?: number | null;
  orderDate: string;
  amount: string;
  purposeSummary: string;
  notes?: string | null;
}

export interface PayDisbursementOrderInput {
  proof?: Express.Multer.File;
  amount: string;
  paymentMethod: 'cash' | 'bank_transfer';
  voucherDate: string;
  bankAccountId?: number | null;
  bankReference?: string | null;
  notes?: string | null;
  idempotencyKey?: string | null;
}

const ORDER_INCLUDES = [
  { model: User, as: 'creator', attributes: ['id', 'full_name', 'role'] },
  { model: User, as: 'rejector', attributes: ['id', 'full_name', 'role'], required: false },
  { model: Project, as: 'project', attributes: ['id', 'cost_center_code', 'name'], required: false },
  { model: ExpenseCategory, as: 'expenseCategory', attributes: ['id', 'name'], required: false },
  {
    model: Voucher,
    as: 'paidVoucher',
    attributes: ['id', 'voucher_no', 'voucher_date', 'payment_method', 'amount', 'status'],
    required: false,
  },
  {
    model: DisbursementOrderPayment,
    as: 'payments',
    required: false,
    include: [
      {
        model: Voucher,
        as: 'voucher',
        attributes: ['id', 'voucher_no', 'voucher_date', 'payment_method', 'amount', 'status'],
        required: false,
      },
    ],
  },
];

function assertCanAccessOrderModule(actor: DisbursementOrderActor): void {
  if (
    actor.role === 'admin' ||
    actor.role === 'treasury' ||
    actor.role === 'board_member' ||
    actor.canCreateDisbursementOrders
  ) {
    return;
  }
  throw AppError.forbidden('ليس لديك صلاحية الوصول إلى أوامر الصرف');
}

function assertCanCreateOrder(actor: DisbursementOrderActor): void {
  if (actor.role === 'admin' || actor.role === 'treasury' || actor.canCreateDisbursementOrders) {
    return;
  }
  throw AppError.forbidden('ليس لديك صلاحية إنشاء أمر صرف');
}

async function generateDisbursementOrderNo(
  companyId: number,
  transaction: Transaction,
): Promise<string> {
  const rows = (await sequelize.query(
    `
    INSERT INTO voucher_sequences (company_id, prefix, year, last_seq)
    VALUES (:companyId, 'DSB', 0, 1001)
    ON CONFLICT (company_id, prefix, year)
    DO UPDATE SET last_seq = GREATEST(voucher_sequences.last_seq + 1, 1001)
    RETURNING last_seq;
    `,
    {
      replacements: { companyId },
      type: QueryTypes.SELECT,
      transaction,
    },
  )) as Array<{ last_seq: number }>;

  const serial = String(rows[0].last_seq).padStart(4, '0');
  return `DSB-${serial}`;
}

export async function getDisbursementOrderById(
  orderId: number,
  transaction?: Transaction,
  actor?: DisbursementOrderActor,
) {
  if (actor) {
    assertCanAccessOrderModule(actor);
  }
  const order = await DisbursementOrder.findByPk(orderId, {
    include: ORDER_INCLUDES,
    transaction,
  });
  if (!order) {
    throw AppError.notFound('أمر الصرف غير موجود');
  }
  if (actor?.companyId && order.company_id !== actor.companyId) {
    throw AppError.notFound('أمر الصرف غير موجود في الشركة الحالية');
  }
  if (
    actor &&
    actor.role !== 'admin' &&
    actor.role !== 'treasury' &&
    actor.role !== 'board_member' &&
    order.created_by_user_id !== actor.id
  ) {
    throw AppError.forbidden('لا يمكنك الوصول إلى أمر صرف لمستخدم آخر');
  }
  return order;
}

export async function listDisbursementOrders(
  filters: {
    status?: DisbursementOrderStatus;
    projectId?: number;
    q?: string;
  },
  actor: DisbursementOrderActor,
) {
  assertCanAccessOrderModule(actor);
  const where: Record<string, unknown> = { company_id: actor.companyId ?? 1 };

  if (actor.role !== 'admin' && actor.role !== 'treasury' && actor.role !== 'board_member') {
    where.created_by_user_id = actor.id;
  }
  if (filters.status) {
    where.status = filters.status;
  }
  if (filters.projectId) {
    where.project_id = filters.projectId;
  }
  if (filters.q && filters.q.trim().length > 0) {
    const pattern = `%${filters.q.trim()}%`;
    where[Op.or as unknown as string] = [
      { order_no: { [Op.iLike]: pattern } },
      { beneficiary_name: { [Op.iLike]: pattern } },
      { purpose_summary: { [Op.iLike]: pattern } },
    ];
  }

  return DisbursementOrder.findAll({
    where,
    include: ORDER_INCLUDES,
    order: [
      ['order_date', 'DESC'],
      ['id', 'DESC'],
    ],
  });
}

export async function createDisbursementOrder(
  actor: DisbursementOrderActor,
  input: CreateDisbursementOrderInput,
) {
  assertCanCreateOrder(actor);

  return sequelize.transaction(async (transaction) => {
    const companyId = actor.companyId ?? 1;
    if (input.projectId) {
      const project = await Project.findByPk(input.projectId, { transaction });
      if (!project || (actor.companyId && project.company_id !== actor.companyId)) throw AppError.notFound('المشروع غير موجود في الشركة الحالية');
    }
    if (input.expenseCategoryId) {
      const cat = await ExpenseCategory.findByPk(input.expenseCategoryId, { transaction });
      if (!cat) throw AppError.notFound('بند المصروف غير موجود');
    }

    const orderNo = await generateDisbursementOrderNo(companyId, transaction);
    const order = await DisbursementOrder.create(
      {
        order_no: orderNo,
        company_id: companyId,
        created_by_user_id: actor.id,
        beneficiary_name: input.beneficiaryName.trim(),
        beneficiary_phone: input.beneficiaryPhone?.trim() || null,
        project_id: input.projectId ?? null,
        expense_category_id: input.expenseCategoryId ?? null,
        order_date: input.orderDate,
        amount: formatMoney(input.amount),
        paid_amount: '0.00',
        purpose_summary: input.purposeSummary.trim(),
        notes: input.notes?.trim() || null,
        status: 'issued',
      },
      { transaction },
    );

    await AuditEvent.create(
      {
        entity_type: 'disbursement_order',
        entity_id: order.id,
        action: 'created',
        company_id: order.company_id,
        actor_user_id: actor.id,
        metadata: {
          orderNo,
          beneficiaryName: order.beneficiary_name,
          amount: order.amount,
          projectId: order.project_id,
        },
      },
      { transaction },
    );

    const creator = await User.findByPk(actor.id, { attributes: ['id', 'full_name'], transaction });
    await notifyRoles(
      ['admin', 'treasury'],
      {
        type: 'disbursement_order_created',
        title: `أمر صرف جديد ${orderNo}`,
        body: `أنشأ ${creator?.full_name ?? 'مستخدم'} أمر صرف بمبلغ ${order.amount} للمستفيد ${order.beneficiary_name}`,
        entityType: 'disbursement_order',
        entityId: order.id,
        companyId: order.company_id,
      },
      { excludeUserId: actor.id, transaction },
    );

    return getDisbursementOrderById(order.id, transaction);
  });
}

function computePayRequestHash(input: PayDisbursementOrderInput): string {
  const canonical = JSON.stringify({
    proof: input.proof ? crypto.createHash('sha256').update(input.proof.buffer).digest('hex') : undefined,
    amount: formatMoney(input.amount),
    paymentMethod: input.paymentMethod,
    voucherDate: input.voucherDate,
    bankAccountId: input.paymentMethod === 'bank_transfer' ? (input.bankAccountId ?? null) : null,
    bankReference:
      input.paymentMethod === 'bank_transfer' ? (input.bankReference?.trim() || null) : null,
    notes: input.notes?.trim() || null,
  });
  return crypto.createHash('sha256').update(canonical, 'utf8').digest('hex');
}

export async function payDisbursementOrder(
  orderId: number,
  actor: DisbursementOrderActor,
  input: PayDisbursementOrderInput,
) {
  if (actor.role !== 'admin' && actor.role !== 'treasury') {
    throw AppError.forbidden('الصرف متاح للإدارة والصندوق فقط');
  }

  const normalizedIdemKey = input.idempotencyKey?.trim() || null;
  if (!normalizedIdemKey) {
    throw AppError.badRequest(
      ErrorCodes.VALIDATION_ERROR,
      'مفتاح منع التكرار (idempotencyKey) مطلوب لتأكيد الصرف',
    );
  }
  const requestHash = computePayRequestHash(input);

  const { order: updatedOrder, wasIdempotent } = await sequelize.transaction(async (transaction) => {
    const order = await DisbursementOrder.findByPk(orderId, {
      transaction,
      lock: Transaction.LOCK.UPDATE,
    });
    if (!order || (actor.companyId && order.company_id !== actor.companyId)) {
      throw AppError.notFound('أمر الصرف غير موجود');
    }

    const existingPayment = await DisbursementOrderPayment.findOne({
      where: {
        disbursement_order_id: order.id,
        idempotency_key: normalizedIdemKey,
      },
      include: [
        {
          model: Voucher,
          as: 'voucher',
          attributes: ['id', 'voucher_no', 'voucher_date', 'payment_method', 'amount', 'status'],
          required: false,
        },
      ],
      transaction,
    });
    if (existingPayment) {
      if (existingPayment.request_hash && existingPayment.request_hash !== requestHash) {
        throw AppError.conflict(
          ErrorCodes.CONFLICT,
          'مفتاح منع التكرار مستخدم مسبقًا لعملية صرف ببيانات مختلفة',
        );
      }
      const hydrated = await getDisbursementOrderById(order.id, transaction);
      return { order: hydrated, payment: existingPayment, wasIdempotent: true };
    }

    if (order.status !== 'issued' && order.status !== 'partially_paid') {
      throw AppError.conflict(ErrorCodes.CONFLICT, 'لا يمكن صرف أمر صرف مرفوض أو ملغى أو مكتمل');
    }

    const remaining = toDecimal(order.amount).minus(toDecimal(order.paid_amount));
    const payAmount = toDecimal(input.amount);
    if (payAmount.greaterThan(remaining)) {
      throw AppError.unprocessable(
        ErrorCodes.VALIDATION_ERROR,
        `مبلغ الصرف (${formatMoney(payAmount)}) يتجاوز المتبقي من أمر الصرف (${formatMoney(remaining)})`,
      );
    }

    const formattedPayAmount = formatMoney(payAmount);

    const draftVoucher = await createDraftVoucherInternal(
      actor.id,
      {
        direction: 'disbursement',
        purpose: order.project_id ? 'direct_expense' : 'other',
        paymentMethod: input.paymentMethod,
        voucherDate: input.voucherDate,
        amount: formattedPayAmount,
        partyName: order.beneficiary_name,
        description: `صرف أمر الصرف ${order.order_no}: ${order.purpose_summary}`,
        bankAccountId:
          input.paymentMethod === 'bank_transfer' ? (input.bankAccountId ?? null) : null,
        bankReference:
          input.paymentMethod === 'bank_transfer' ? (input.bankReference ?? null) : null,
        bankExecutionDate: input.paymentMethod === 'bank_transfer' ? input.voucherDate : null,
        lines: [
          {
            projectId: order.project_id ?? null,
            expenseCategoryId: order.expense_category_id ?? null,
            amount: formattedPayAmount,
            description: input.notes?.trim() || order.purpose_summary,
          },
        ],
        companyId: order.company_id,
      },
      transaction,
    );

    if (input.proof) {
      if (input.paymentMethod !== 'bank_transfer') {
        throw AppError.badRequest(ErrorCodes.VALIDATION_ERROR, 'إثبات التحويل مخصص للدفع البنكي');
      }
      await savePaymentProof(input.proof, draftVoucher.id, actor.id, transaction);
    }
    const confirmed = await confirmVoucherInternal(
      draftVoucher.id,
      actor.id,
      {
        bankAccountId:
          input.paymentMethod === 'bank_transfer' ? (input.bankAccountId ?? undefined) : undefined,
        bankReference:
          input.paymentMethod === 'bank_transfer' ? (input.bankReference ?? undefined) : undefined,
        bankExecutionDate: input.paymentMethod === 'bank_transfer' ? input.voucherDate : undefined,
      },
      transaction,
      actor.role,
      order.company_id,
    );

    await DisbursementOrderPayment.create(
      {
        disbursement_order_id: order.id,
        voucher_id: confirmed.voucher.id,
        amount: formattedPayAmount,
        idempotency_key: normalizedIdemKey,
        request_hash: requestHash,
        created_by_user_id: actor.id,
      },
      { transaction },
    );

    const newPaid = toDecimal(order.paid_amount).plus(payAmount);
    const total = toDecimal(order.amount);
    order.paid_amount = formatMoney(newPaid);
    order.status = newPaid.greaterThanOrEqualTo(total) ? 'paid' : 'partially_paid';
    order.paid_voucher_id = confirmed.voucher.id;
    await order.save({ transaction });

    await AuditEvent.create(
      {
        entity_type: 'disbursement_order',
        entity_id: order.id,
        action: 'paid',
        company_id: order.company_id,
        actor_user_id: actor.id,
        metadata: {
          orderNo: order.order_no,
          paidAmount: formattedPayAmount,
          voucherId: confirmed.voucher.id,
          voucherNo: confirmed.voucher.voucher_no,
          idempotencyKey: normalizedIdemKey,
        },
      },
      { transaction },
    );

    if (order.created_by_user_id !== actor.id) {
      await notifyUsers(
        [order.created_by_user_id],
        {
          type: 'disbursement_order_paid',
          title: `تم صرف أمر الصرف ${order.order_no}`,
          body: `تم صرف مبلغ ${formattedPayAmount} للمستفيد ${order.beneficiary_name}`,
          entityType: 'disbursement_order',
          entityId: order.id,
          companyId: order.company_id,
        },
        transaction,
      );
    }

    const hydrated = await getDisbursementOrderById(order.id, transaction);
    return { order: hydrated, wasIdempotent: false };
  });

  if (!wasIdempotent) {
    await redisCache.invalidateAllAccounting();
  }
  return updatedOrder;
}

export async function rejectDisbursementOrder(
  orderId: number,
  actor: DisbursementOrderActor,
  reason: string,
) {
  if (actor.role !== 'admin' && actor.role !== 'treasury') {
    throw AppError.forbidden('رفض أمر الصرف متاح للإدارة والصندوق فقط');
  }

  return sequelize.transaction(async (transaction) => {
    const order = await DisbursementOrder.findByPk(orderId, {
      transaction,
      lock: Transaction.LOCK.UPDATE,
    });
    if (!order || (actor.companyId && order.company_id !== actor.companyId)) {
      throw AppError.notFound('أمر الصرف غير موجود');
    }
    if (order.status !== 'issued' || new Decimal(order.paid_amount).greaterThan(0)) {
      throw AppError.conflict(ErrorCodes.CONFLICT, 'لا يمكن رفض أمر صرف تم الصرف عليه أو البت فيه مسبقًا');
    }

    order.status = 'rejected';
    order.reject_reason = reason.trim();
    order.rejected_by = actor.id;
    order.rejected_at = new Date();
    await order.save({ transaction });

    await AuditEvent.create(
      {
        entity_type: 'disbursement_order',
        entity_id: order.id,
        action: 'rejected',
        company_id: order.company_id,
        actor_user_id: actor.id,
        reason: order.reject_reason,
        metadata: { orderNo: order.order_no },
      },
      { transaction },
    );

    if (order.created_by_user_id !== actor.id) {
      await notifyUsers(
        [order.created_by_user_id],
        {
          type: 'disbursement_order_rejected',
          title: `تم رفض أمر الصرف ${order.order_no}`,
          body: `تم رفض أمر الصرف للمستفيد ${order.beneficiary_name}: ${order.reject_reason}`,
          entityType: 'disbursement_order',
          entityId: order.id,
          companyId: order.company_id,
        },
        transaction,
      );
    }

    return getDisbursementOrderById(order.id, transaction);
  });
}

export async function cancelDisbursementOrder(
  orderId: number,
  actor: DisbursementOrderActor,
  reason?: string | null,
) {
  assertCanAccessOrderModule(actor);

  return sequelize.transaction(async (transaction) => {
    const order = await DisbursementOrder.findByPk(orderId, {
      transaction,
      lock: Transaction.LOCK.UPDATE,
    });
    if (!order || (actor.companyId && order.company_id !== actor.companyId)) {
      throw AppError.notFound('أمر الصرف غير موجود');
    }
    if (
      actor.role !== 'admin' &&
      actor.role !== 'treasury' &&
      order.created_by_user_id !== actor.id
    ) {
      throw AppError.forbidden('لا يمكنك إلغاء أمر صرف لمستخدم آخر');
    }
    if (order.status !== 'issued' || new Decimal(order.paid_amount).greaterThan(0)) {
      throw AppError.conflict(ErrorCodes.CONFLICT, 'لا يمكن إلغاء أمر صرف تم الصرف عليه أو البت فيه مسبقًا');
    }

    order.status = 'cancelled';
    if (reason?.trim()) {
      order.reject_reason = reason.trim();
    }
    await order.save({ transaction });

    await AuditEvent.create(
      {
        entity_type: 'disbursement_order',
        entity_id: order.id,
        action: 'cancelled',
        company_id: order.company_id,
        actor_user_id: actor.id,
        reason: reason?.trim() || null,
        metadata: { orderNo: order.order_no },
      },
      { transaction },
    );

    return getDisbursementOrderById(order.id, transaction);
  });
}
