import { Op, Transaction } from 'sequelize';
import { sequelize } from '../config/database';
import { AppError } from '../errors/AppError';
import { ErrorCodes } from '../errors/errorCodes';
import {
  AuditEvent,
  Contractor,
  ContractorOrder,
  ContractorOrderItem,
  ContractorProjectAccount,
  Project,
  SupervisorProject,
  User,
} from '../models';
import { ProcurementStatus } from '../models/ContractorOrder';
import { notifyRoles, notifyUsers } from './notificationService';
import { assertSupervisorProjectAccess, getSupervisorProjectIds } from './supervisorScopeService';
import { runIdempotentTransaction } from '../utils/idempotency';

export interface OrderActor {
  id: number;
  role: string;
  contractorId: number | null;
  companyId?: number;
}

export interface OrderItemInput {
  itemName: string;
  quantity: string;
  unit?: string;
  notes?: string | null;
}

const ORDER_INCLUDES = [
  { model: Contractor, as: 'contractor', attributes: ['id', 'name', 'phone'] },
  { model: Project, as: 'project', attributes: ['id', 'cost_center_code', 'name', 'company_id'] },
  { model: User, as: 'creator', attributes: ['id', 'full_name', 'role'] },
  { model: User, as: 'reviewer', attributes: ['id', 'full_name', 'role'], required: false },
  { model: User, as: 'receiver', attributes: ['id', 'full_name', 'role'], required: false },
  { model: User, as: 'procurementUser', attributes: ['id', 'full_name', 'role'], required: false },
  {
    model: ContractorOrderItem,
    as: 'items',
  },
];

async function generateOrderNumber(transaction: Transaction): Promise<string> {
  const latest = await ContractorOrder.findOne({
    order: [['id', 'DESC']],
    attributes: ['id'],
    transaction,
    lock: Transaction.LOCK.UPDATE,
  });
  const nextSeq = (latest?.id ?? 0) + 1;
  return `ORD-${String(nextSeq).padStart(4, '0')}`;
}

async function getProjectCompanyId(
  projectId: number,
  transaction: Transaction,
): Promise<number | null> {
  const project = await Project.findByPk(projectId, {
    attributes: ['id', 'company_id'],
    transaction,
  });
  return project?.company_id ?? null;
}

async function getContractorNotifyUserIds(
  contractorId: number,
  createdByUserId: number,
  transaction: Transaction,
): Promise<number[]> {
  const users = await User.findAll({
    attributes: ['id'],
    where: {
      contractor_id: contractorId,
      is_active: true,
    },
    transaction,
  });
  return Array.from(new Set([createdByUserId, ...users.map((u) => u.id)]));
}

async function getProjectRoleUserIds(
  projectId: number,
  role: 'supervisor' | 'guard',
  transaction: Transaction,
): Promise<number[]> {
  const links = await SupervisorProject.findAll({
    attributes: ['supervisor_user_id'],
    where: { project_id: projectId },
    transaction,
  });
  if (links.length === 0) return [];
  const activeUsers = await User.findAll({
    attributes: ['id'],
    where: {
      id: { [Op.in]: links.map((l) => l.supervisor_user_id) },
      role,
      is_active: true,
    },
    transaction,
  });
  return activeUsers.map((u) => u.id);
}

async function getProjectSupervisorUserIds(
  projectId: number,
  transaction: Transaction,
): Promise<number[]> {
  return getProjectRoleUserIds(projectId, 'supervisor', transaction);
}

async function getProjectGuardUserIds(
  projectId: number,
  transaction: Transaction,
): Promise<number[]> {
  return getProjectRoleUserIds(projectId, 'guard', transaction);
}

export async function listMyContractorProjects(
  contractorId: number | null,
  companyId?: number,
) {
  if (!contractorId) {
    return [];
  }
  const accounts = await ContractorProjectAccount.findAll({
    where: { contractor_id: contractorId },
    include: [
      {
        model: Project,
        as: 'project',
        where: companyId ? { status: 'active', company_id: companyId } : { status: 'active' },
        required: true,
      },
    ],
  });

  const seen = new Set<number>();
  const projects: Project[] = [];
  for (const acc of accounts) {
    const p = (acc as ContractorProjectAccount & { project?: Project }).project;
    if (p && !seen.has(p.id)) {
      seen.add(p.id);
      projects.push(p);
    }
  }
  projects.sort((a, b) => a.cost_center_code.localeCompare(b.cost_center_code));
  return projects;
}

export async function getOrderById(
  orderId: number,
  transaction?: Transaction,
  actor?: OrderActor,
) {
  const order = await ContractorOrder.findByPk(orderId, {
    include: ORDER_INCLUDES,
    order: [[{ model: ContractorOrderItem, as: 'items' }, 'sort_order', 'ASC']],
    transaction,
  });
  if (!order) {
    throw AppError.notFound('الطلبية غير موجودة');
  }
  const hydrated = order as ContractorOrder & { project?: Project };
  if (actor?.companyId && hydrated.project && hydrated.project.company_id !== actor.companyId) {
    throw AppError.notFound('الطلبية غير موجودة');
  }
  if (actor?.role === 'contractor' && order.contractor_id !== actor.contractorId) {
    throw AppError.forbidden('لا يمكنك الوصول إلى طلبية مقاول آخر');
  }
  if (actor?.role === 'supervisor' || actor?.role === 'guard') {
    await assertSupervisorProjectAccess({ id: actor.id, role: actor.role }, order.project_id, transaction);
  }
  return order;
}

export async function listOrders(
  filters: {
    status?: string;
    procurementStatus?: string;
    projectId?: number;
    contractorId?: number;
  },
  actor: OrderActor,
) {
  const where: Record<string, unknown> = {};

  if (actor.role === 'contractor') {
    if (!actor.contractorId) return [];
    where.contractor_id = actor.contractorId;
  } else if (actor.role === 'supervisor' || actor.role === 'guard') {
    const assignedProjectIds = await getSupervisorProjectIds(actor.id);
    if (assignedProjectIds.length === 0) return [];
    if (filters.projectId) {
      if (!assignedProjectIds.includes(filters.projectId)) return [];
      where.project_id = filters.projectId;
    } else {
      where.project_id = { [Op.in]: assignedProjectIds };
    }
  } else {
    if (filters.projectId) where.project_id = filters.projectId;
    if (filters.contractorId) where.contractor_id = filters.contractorId;
  }

  if (filters.status) {
    where.status = filters.status;
  }
  if (filters.procurementStatus) {
    if (filters.procurementStatus === 'pending') {
      where.procurement_status = { [Op.is]: null };
    } else {
      where.procurement_status = filters.procurementStatus;
    }
  }

  const includes = actor.companyId
    ? ORDER_INCLUDES.map((inc) =>
        inc.as === 'project'
          ? { ...inc, where: { company_id: actor.companyId }, required: true }
          : inc,
      )
    : ORDER_INCLUDES;

  return ContractorOrder.findAll({
    where,
    include: includes,
    order: [
      ['created_at', 'DESC'],
      ['id', 'DESC'],
      [{ model: ContractorOrderItem, as: 'items' }, 'sort_order', 'ASC'],
    ],
  });
}

async function createOrderInternal(
  actor: OrderActor,
  input: {
    projectId: number;
    contractorId?: number;
    neededByDate?: string | null;
    notes?: string | null;
    items: OrderItemInput[];
  },
  transaction: Transaction,
) {
  const contractorId =
    actor.role === 'contractor' ? actor.contractorId : input.contractorId;
  if (!contractorId) {
    throw AppError.badRequest(ErrorCodes.VALIDATION_ERROR, 'يجب تحديد المقاول');
  }

    const [contractor, project] = await Promise.all([
      Contractor.findByPk(contractorId, { transaction }),
      Project.findByPk(input.projectId, { transaction }),
    ]);
    if (!contractor) {
      throw AppError.notFound('المقاول غير موجود');
    }
    if (!project || (actor.companyId && project.company_id !== actor.companyId)) {
      throw AppError.notFound('المشروع غير موجود');
    }

    if (actor.role === 'contractor') {
      const account = await ContractorProjectAccount.findOne({
        where: { contractor_id: contractorId, project_id: project.id },
        transaction,
      });
      if (!account) {
        throw AppError.forbidden('هذا المشروع غير مرتبط بحسابك كمقاول');
      }
    }

    const orderNo = await generateOrderNumber(transaction);
    const order = await ContractorOrder.create(
      {
        order_no: orderNo,
        contractor_id: contractorId,
        project_id: project.id,
        created_by_user_id: actor.id,
        status: 'pending',
        needed_by_date: input.neededByDate ?? null,
        notes: input.notes ?? null,
        was_modified: false,
      },
      { transaction },
    );

    await ContractorOrderItem.bulkCreate(
      input.items.map((item, idx) => ({
        order_id: order.id,
        item_name: item.itemName.trim(),
        quantity: item.quantity,
        unit: item.unit?.trim() || 'وحدة',
        notes: item.notes?.trim() || null,
        sort_order: idx,
      })),
      { transaction },
    );

    await AuditEvent.create(
      {
        company_id: await getProjectCompanyId(order.project_id, transaction),
        entity_type: 'contractor_order',
        entity_id: order.id,
        action: 'created',
        actor_user_id: actor.id,
        metadata: { orderNo, contractorId, projectId: project.id, itemsCount: input.items.length },
      },
      { transaction },
    );

    const supervisorIds = await getProjectSupervisorUserIds(project.id, transaction);
    const payload = {
      type: 'order_created',
      title: `طلبية جديدة من المقاول ${contractor.name}`,
      body: `أرسل المقاول ${contractor.name} طلبية رقم ${orderNo} لمشروع ${project.name} (${input.items.length} أصناف)`,
      companyId: project?.company_id ?? null,
      entityType: 'order',
      entityId: order.id,
    };

    if (supervisorIds.length > 0) {
      await notifyUsers(supervisorIds, payload, transaction);
    }
    await notifyRoles(['admin', 'treasury', 'procurement'], payload, {
      excludeUserId: actor.id,
      transaction,
    });

    return getOrderById(order.id, transaction);
}

export async function createOrder(
  actor: OrderActor,
  input: {
    projectId: number;
    contractorId?: number;
    neededByDate?: string | null;
    notes?: string | null;
    items: OrderItemInput[];
  },
) {
  return sequelize.transaction((transaction) => createOrderInternal(actor, input, transaction));
}

export async function createOrderIdempotent(
  actor: OrderActor,
  input: {
    projectId: number;
    contractorId?: number;
    neededByDate?: string | null;
    notes?: string | null;
    items: OrderItemInput[];
  },
  idempotencyKey?: string | null,
) {
  return runIdempotentTransaction({
    userId: actor.id,
    scope: 'order_create',
    companyId: actor.companyId,
    idempotencyKey,
    normalizedPayload: { ...input, companyId: actor.companyId ?? null },
    statusCode: 201,
    work: (transaction) => createOrderInternal(actor, input, transaction),
  });
}

export async function updateOrder(
  orderId: number,
  actor: OrderActor,
  input: {
    neededByDate?: string | null;
    notes?: string | null;
    supervisorNote?: string | null;
    items?: OrderItemInput[];
  },
) {
  return sequelize.transaction(async (transaction) => {
    const order = await ContractorOrder.findByPk(orderId, {
      transaction,
      lock: Transaction.LOCK.UPDATE,
    });
    if (!order) throw AppError.notFound('الطلبية غير موجودة');

    if (actor.role === 'supervisor') {
      await assertSupervisorProjectAccess({ id: actor.id, role: actor.role }, order.project_id, transaction);
    }
    if (order.status !== 'pending') {
      throw AppError.conflict(ErrorCodes.CONFLICT, 'لا يمكن تعديل طلبية تمت مراجعتها مسبقًا');
    }

    if (input.neededByDate !== undefined) order.needed_by_date = input.neededByDate;
    if (input.notes !== undefined) order.notes = input.notes;
    if (input.supervisorNote !== undefined) order.supervisor_note = input.supervisorNote;
    if (input.items) {
      await ContractorOrderItem.destroy({ where: { order_id: order.id }, transaction });
      await ContractorOrderItem.bulkCreate(
        input.items.map((item, idx) => ({
          order_id: order.id,
          item_name: item.itemName.trim(),
          quantity: item.quantity,
          unit: item.unit?.trim() || 'وحدة',
          notes: item.notes?.trim() || null,
          sort_order: idx,
        })),
        { transaction },
      );
      order.was_modified = true;
    }
    order.reviewed_by_user_id = actor.id;
    await order.save({ transaction });

    const [contractor, project, reviewer] = await Promise.all([
      Contractor.findByPk(order.contractor_id, { attributes: ['id', 'name'], transaction }),
      Project.findByPk(order.project_id, { attributes: ['id', 'name', 'company_id'], transaction }),
      User.findByPk(actor.id, { attributes: ['id', 'full_name'], transaction }),
    ]);

    const contractorUserIds = await getContractorNotifyUserIds(
      order.contractor_id,
      order.created_by_user_id,
      transaction,
    );
    const reviewerName = reviewer?.full_name ?? 'المشرف';
    const notePart = order.supervisor_note ? ` • ملاحظة: ${order.supervisor_note}` : '';

    await notifyUsers(
      contractorUserIds.filter((id) => id !== actor.id),
      {
        type: 'order_modified',
        title: `تم تعديل الطلبية ${order.order_no}`,
        body: `قام ${reviewerName} بتعديل طلبيتك لمشروع ${project?.name ?? ''}${notePart}`,
        companyId: project?.company_id ?? null,
        entityType: 'order',
        entityId: order.id,
      },
      transaction,
    );

    await notifyRoles(
      ['admin', 'treasury'],
      {
        type: 'order_modified',
        title: `تعديل طلبية المقاول ${contractor?.name ?? ''}`.trim(),
        body: `عدّل ${reviewerName} طلبية رقم ${order.order_no} للمقاول ${contractor?.name ?? ''} • مشروع ${project?.name ?? ''}`,
        companyId: project?.company_id ?? null,
        entityType: 'order',
        entityId: order.id,
      },
      { excludeUserId: actor.id, transaction },
    );

    return getOrderById(order.id, transaction);
  });
}

export async function approveOrder(
  orderId: number,
  actor: OrderActor,
  input: {
    supervisorNote?: string | null;
    items?: OrderItemInput[];
  },
) {
  return sequelize.transaction(async (transaction) => {
    const order = await ContractorOrder.findByPk(orderId, {
      transaction,
      lock: Transaction.LOCK.UPDATE,
    });
    if (!order) throw AppError.notFound('الطلبية غير موجودة');

    if (actor.role === 'supervisor') {
      await assertSupervisorProjectAccess({ id: actor.id, role: actor.role }, order.project_id, transaction);
    }
    if (order.status !== 'pending') {
      throw AppError.conflict(ErrorCodes.CONFLICT, 'تم البت في هذه الطلبية مسبقًا');
    }

    if (input.items) {
      await ContractorOrderItem.destroy({ where: { order_id: order.id }, transaction });
      await ContractorOrderItem.bulkCreate(
        input.items.map((item, idx) => ({
          order_id: order.id,
          item_name: item.itemName.trim(),
          quantity: item.quantity,
          unit: item.unit?.trim() || 'وحدة',
          notes: item.notes?.trim() || null,
          sort_order: idx,
        })),
        { transaction },
      );
      order.was_modified = true;
    }

    if (input.supervisorNote !== undefined) {
      order.supervisor_note = input.supervisorNote;
    }
    order.status = 'approved';
    order.reviewed_by_user_id = actor.id;
    order.reviewed_at = new Date();
    await order.save({ transaction });

    await AuditEvent.create(
      {
        company_id: await getProjectCompanyId(order.project_id, transaction),
        entity_type: 'contractor_order',
        entity_id: order.id,
        action: order.was_modified ? 'approved_with_modifications' : 'approved',
        actor_user_id: actor.id,
        metadata: { orderNo: order.order_no },
      },
      { transaction },
    );

    const [contractor, project, reviewer] = await Promise.all([
      Contractor.findByPk(order.contractor_id, { attributes: ['id', 'name'], transaction }),
      Project.findByPk(order.project_id, { attributes: ['id', 'name', 'company_id'], transaction }),
      User.findByPk(actor.id, { attributes: ['id', 'full_name'], transaction }),
    ]);

    const contractorUserIds = await getContractorNotifyUserIds(
      order.contractor_id,
      order.created_by_user_id,
      transaction,
    );
    const reviewerName = reviewer?.full_name ?? 'المشرف';
    const modText = order.was_modified ? ' (بعد التعديل)' : '';

    await notifyUsers(
      contractorUserIds.filter((id) => id !== actor.id),
      {
        type: 'order_approved',
        title: `تمت الموافقة على الطلبية ${order.order_no}${modText}`,
        body: `وافق ${reviewerName} على طلبيتك لمشروع ${project?.name ?? ''}${modText}`,
        companyId: project?.company_id ?? null,
        entityType: 'order',
        entityId: order.id,
      },
      transaction,
    );

    const guardIds = await getProjectGuardUserIds(order.project_id, transaction);
    if (guardIds.length > 0) {
      await notifyUsers(
        guardIds.filter((id) => id !== actor.id),
        {
          type: 'order_approved',
          title: `طلبية معتمدة للاستلام ${order.order_no}`,
          body: `طلبية للمقاول ${contractor?.name ?? ''} • مشروع ${project?.name ?? ''} جاهزة للاستلام في الموقع`,
          companyId: project?.company_id ?? null,
          entityType: 'order',
          entityId: order.id,
        },
        transaction,
      );
    }

    await notifyRoles(
      ['admin', 'treasury', 'procurement'],
      {
        type: 'order_approved',
        title: `موافقة على طلبية المقاول ${contractor?.name ?? ''}`.trim(),
        body: `وافق ${reviewerName} على طلبية رقم ${order.order_no} للمقاول ${contractor?.name ?? ''}${modText} • مشروع ${project?.name ?? ''}`,
        companyId: project?.company_id ?? null,
        entityType: 'order',
        entityId: order.id,
      },
      { excludeUserId: actor.id, transaction },
    );

    return getOrderById(order.id, transaction);
  });
}

export async function deliverOrder(
  orderId: number,
  actor: OrderActor,
  input: {
    deliveryNote?: string | null;
    items?: Array<{ id: number; receivedQuantity: string }>;
  },
) {
  return sequelize.transaction(async (transaction) => {
    const order = await ContractorOrder.findByPk(orderId, {
      transaction,
      lock: Transaction.LOCK.UPDATE,
    });
    if (!order) throw AppError.notFound('الطلبية غير موجودة');

    if (actor.role === 'supervisor' || actor.role === 'guard') {
      await assertSupervisorProjectAccess({ id: actor.id, role: actor.role }, order.project_id, transaction);
    }
    if (order.status !== 'approved') {
      throw AppError.conflict(
        ErrorCodes.CONFLICT,
        'يمكن تأكيد استلام الطلبيات الموافق عليها فقط',
      );
    }

    const items = await ContractorOrderItem.findAll({
      where: { order_id: order.id },
      transaction,
      lock: Transaction.LOCK.UPDATE,
    });
    const orderItemIds = new Set(items.map((item) => item.id));
    const receivedMap = new Map<number, string>();
    for (const inputItem of input.items ?? []) {
      if (!orderItemIds.has(inputItem.id)) {
        throw AppError.badRequest(
          ErrorCodes.VALIDATION_ERROR,
          `الصنف رقم #${inputItem.id} لا ينتمي إلى هذه الطلبية`,
        );
      }
      if (receivedMap.has(inputItem.id)) {
        throw AppError.badRequest(
          ErrorCodes.VALIDATION_ERROR,
          `تكرار الصنف رقم #${inputItem.id} في بيانات الاستلام`,
        );
      }
      receivedMap.set(inputItem.id, inputItem.receivedQuantity);
    }

    const receivedSummary: Array<{ id: number; requested: string; received: string }> = [];
    for (const item of items) {
      item.received_quantity = receivedMap.get(item.id) ?? item.quantity;
      await item.save({ transaction });
      receivedSummary.push({
        id: item.id,
        requested: item.quantity,
        received: item.received_quantity,
      });
    }

    order.status = 'delivered';
    order.delivery_note = input.deliveryNote?.trim() || null;
    order.delivered_by_user_id = actor.id;
    order.delivered_at = new Date();
    await order.save({ transaction });

    await AuditEvent.create(
      {
        company_id: await getProjectCompanyId(order.project_id, transaction),
        entity_type: 'contractor_order',
        entity_id: order.id,
        action: 'delivered',
        actor_user_id: actor.id,
        metadata: { orderNo: order.order_no, items: receivedSummary },
      },
      { transaction },
    );

    const [contractor, project, receiver, supervisorIds] = await Promise.all([
      Contractor.findByPk(order.contractor_id, { attributes: ['id', 'name'], transaction }),
      Project.findByPk(order.project_id, { attributes: ['id', 'name', 'company_id'], transaction }),
      User.findByPk(actor.id, { attributes: ['id', 'full_name'], transaction }),
      getProjectSupervisorUserIds(order.project_id, transaction),
    ]);

    const contractorUserIds = await getContractorNotifyUserIds(
      order.contractor_id,
      order.created_by_user_id,
      transaction,
    );
    const receiverName = receiver?.full_name ?? 'حارس المشروع';
    const notePart = order.delivery_note ? ` • ملاحظة: ${order.delivery_note}` : '';
    const directTargets = Array.from(
      new Set([...supervisorIds, ...contractorUserIds]),
    ).filter((id) => id !== actor.id);

    if (directTargets.length > 0) {
      await notifyUsers(
        directTargets,
        {
          type: 'order_delivered',
          title: `تم استلام الطلبية ${order.order_no} في الموقع`,
          body: `استلم ${receiverName} مواد طلبية المقاول ${contractor?.name ?? ''} لمشروع ${project?.name ?? ''}${notePart}`,
          companyId: project?.company_id ?? null,
          entityType: 'order',
          entityId: order.id,
        },
        transaction,
      );
    }

    await notifyRoles(
      ['admin', 'treasury'],
      {
        type: 'order_delivered',
        title: `استلام طلبية المقاول ${contractor?.name ?? ''}`.trim(),
        body: `استلم ${receiverName} مواد الطلبية رقم ${order.order_no} للمقاول ${contractor?.name ?? ''} • مشروع ${project?.name ?? ''}${notePart}`,
        companyId: project?.company_id ?? null,
        entityType: 'order',
        entityId: order.id,
      },
      { excludeUserId: actor.id, transaction },
    );

    return getOrderById(order.id, transaction);
  });
}

export async function rejectOrder(
  orderId: number,
  actor: OrderActor,
  reason: string,
) {
  return sequelize.transaction(async (transaction) => {
    const order = await ContractorOrder.findByPk(orderId, {
      transaction,
      lock: Transaction.LOCK.UPDATE,
    });
    if (!order) throw AppError.notFound('الطلبية غير موجودة');

    if (actor.role === 'supervisor') {
      await assertSupervisorProjectAccess({ id: actor.id, role: actor.role }, order.project_id, transaction);
    }
    if (order.status !== 'pending') {
      throw AppError.conflict(ErrorCodes.CONFLICT, 'تم البت في هذه الطلبية مسبقًا');
    }

    const trimmedReason = reason.trim();
    order.status = 'rejected';
    order.reject_reason = trimmedReason;
    order.reviewed_by_user_id = actor.id;
    order.reviewed_at = new Date();
    await order.save({ transaction });

    await AuditEvent.create(
      {
        company_id: await getProjectCompanyId(order.project_id, transaction),
        entity_type: 'contractor_order',
        entity_id: order.id,
        action: 'rejected',
        actor_user_id: actor.id,
        reason: trimmedReason,
        metadata: { orderNo: order.order_no },
      },
      { transaction },
    );

    const [contractor, project, reviewer] = await Promise.all([
      Contractor.findByPk(order.contractor_id, { attributes: ['id', 'name'], transaction }),
      Project.findByPk(order.project_id, { attributes: ['id', 'name', 'company_id'], transaction }),
      User.findByPk(actor.id, { attributes: ['id', 'full_name'], transaction }),
    ]);

    const contractorUserIds = await getContractorNotifyUserIds(
      order.contractor_id,
      order.created_by_user_id,
      transaction,
    );
    const reviewerName = reviewer?.full_name ?? 'المشرف';

    await notifyUsers(
      contractorUserIds.filter((id) => id !== actor.id),
      {
        type: 'order_rejected',
        title: `تم رفض الطلبية ${order.order_no}`,
        body: `رفض ${reviewerName} طلبيتك لمشروع ${project?.name ?? ''}: ${trimmedReason}`,
        companyId: project?.company_id ?? null,
        entityType: 'order',
        entityId: order.id,
      },
      transaction,
    );

    await notifyRoles(
      ['admin', 'treasury'],
      {
        type: 'order_rejected',
        title: `رفض طلبية المقاول ${contractor?.name ?? ''}`.trim(),
        body: `رفض ${reviewerName} طلبية رقم ${order.order_no} للمقاول ${contractor?.name ?? ''}: ${trimmedReason}`,
        companyId: project?.company_id ?? null,
        entityType: 'order',
        entityId: order.id,
      },
      { excludeUserId: actor.id, transaction },
    );

    return getOrderById(order.id, transaction);
  });
}

export async function cancelOrder(
  orderId: number,
  actor: OrderActor,
  reason?: string | null,
) {
  return sequelize.transaction(async (transaction) => {
    const order = await ContractorOrder.findByPk(orderId, {
      transaction,
      lock: Transaction.LOCK.UPDATE,
    });
    if (!order) throw AppError.notFound('الطلبية غير موجودة');

    if (actor.role === 'contractor' && order.contractor_id !== actor.contractorId) {
      throw AppError.forbidden('لا يمكنك إلغاء طلبية مقاول آخر');
    }
    if (order.status !== 'pending') {
      throw AppError.conflict(ErrorCodes.CONFLICT, 'لا يمكن إلغاء طلبية تمت مراجعتها مسبقًا');
    }

    const previousStatus = order.status;
    const trimmedReason = reason?.trim() || null;
    order.status = 'cancelled';
    if (trimmedReason) {
      order.reject_reason = trimmedReason;
    }
    await order.save({ transaction });

    await AuditEvent.create(
      {
        company_id: await getProjectCompanyId(order.project_id, transaction),
        entity_type: 'contractor_order',
        entity_id: order.id,
        action: 'cancelled',
        actor_user_id: actor.id,
        reason: trimmedReason,
        metadata: {
          orderNo: order.order_no,
          previousStatus,
          nextStatus: 'cancelled',
          contractorId: order.contractor_id,
          createdByUserId: order.created_by_user_id,
        },
      },
      { transaction },
    );

    return getOrderById(order.id, transaction);
  });
}

const PROCUREMENT_LABELS: Record<ProcurementStatus, string> = {
  available: 'متوفر',
  unavailable: 'غير متوفر',
  provided: 'تم التوفير',
};

export async function updateOrderProcurement(
  orderId: number,
  actor: OrderActor,
  input: {
    procurementStatus: ProcurementStatus;
    procurementNote?: string | null;
  },
) {
  return sequelize.transaction(async (transaction) => {
    const order = await ContractorOrder.findByPk(orderId, {
      transaction,
      lock: Transaction.LOCK.UPDATE,
    });
    if (!order) throw AppError.notFound('الطلبية غير موجودة');

    if (order.status === 'rejected' || order.status === 'cancelled') {
      throw AppError.conflict(
        ErrorCodes.CONFLICT,
        'لا يمكن تحديث حالة التوفر لطلبية مرفوضة أو ملغاة',
      );
    }
    if (order.status === 'delivered') {
      throw AppError.conflict(
        ErrorCodes.CONFLICT,
        'الطلبية تم استلامها بالفعل في الموقع',
      );
    }

    const trimmedNote = input.procurementNote?.trim() || null;
    order.procurement_status = input.procurementStatus;
    order.procurement_note = trimmedNote;
    order.procurement_by_user_id = actor.id;
    order.procurement_updated_at = new Date();
    await order.save({ transaction });

    await AuditEvent.create(
      {
        company_id: await getProjectCompanyId(order.project_id, transaction),
        entity_type: 'contractor_order',
        entity_id: order.id,
        action: `procurement_${input.procurementStatus}`,
        actor_user_id: actor.id,
        reason: trimmedNote,
        metadata: {
          orderNo: order.order_no,
          procurementStatus: input.procurementStatus,
        },
      },
      { transaction },
    );

    const [contractor, project, actorUser, supervisorIds, guardIds] = await Promise.all([
      Contractor.findByPk(order.contractor_id, { attributes: ['id', 'name'], transaction }),
      Project.findByPk(order.project_id, { attributes: ['id', 'name', 'company_id'], transaction }),
      User.findByPk(actor.id, { attributes: ['id', 'full_name'], transaction }),
      getProjectSupervisorUserIds(order.project_id, transaction),
      input.procurementStatus === 'provided'
        ? getProjectGuardUserIds(order.project_id, transaction)
        : Promise.resolve([] as number[]),
    ]);

    const contractorUserIds = await getContractorNotifyUserIds(
      order.contractor_id,
      order.created_by_user_id,
      transaction,
    );

    const statusLabel = PROCUREMENT_LABELS[input.procurementStatus];
    const actorName = actorUser?.full_name ?? 'مسؤول المشتريات';
    const notePart = trimmedNote ? ` • ملاحظة: ${trimmedNote}` : '';
    const title = `تحديث المشتريات للطلبية ${order.order_no}: ${statusLabel}`;
    const body = `حدّد ${actorName} حالة طلبية المقاول ${contractor?.name ?? ''} لمشروع ${project?.name ?? ''} إلى "${statusLabel}"${notePart}`;

    const directTargets = Array.from(
      new Set([...supervisorIds, ...contractorUserIds, ...guardIds]),
    ).filter((id) => id !== actor.id);

    if (directTargets.length > 0) {
      await notifyUsers(
        directTargets,
        {
          type: `order_procurement_${input.procurementStatus}`,
          title,
          body,
          companyId: project?.company_id ?? null,
          entityType: 'order',
          entityId: order.id,
        },
        transaction,
      );
    }

    await notifyRoles(
      ['admin', 'treasury'],
      {
        type: `order_procurement_${input.procurementStatus}`,
        title,
        body,
        companyId: project?.company_id ?? null,
        entityType: 'order',
        entityId: order.id,
      },
      { excludeUserId: actor.id, transaction },
    );

    return getOrderById(order.id, transaction);
  });
}

export async function safeDeleteOrder(
  orderId: number,
  actor: OrderActor,
  reason?: string | null,
) {
  return sequelize.transaction(async (transaction) => {
    const order = await ContractorOrder.findByPk(orderId, {
      transaction,
      lock: Transaction.LOCK.UPDATE,
    });
    if (!order) {
      throw AppError.notFound('الطلبية غير موجودة');
    }

    const companyId = await getProjectCompanyId(order.project_id, transaction);
    if (actor.companyId && companyId !== actor.companyId) {
      throw AppError.notFound('الطلبية غير موجودة');
    }

    if (order.status === 'delivered') {
      throw AppError.conflict(
        ErrorCodes.CONFLICT,
        'لا يمكن حذف طلبية تم تسليمها في الموقع',
      );
    }

    await ContractorOrderItem.destroy({ where: { order_id: order.id }, transaction });
    await order.destroy({ transaction });

    await AuditEvent.create(
      {
        company_id: companyId,
        entity_type: 'contractor_order',
        entity_id: orderId,
        action: 'deleted',
        actor_user_id: actor.id,
        reason: reason?.trim() || null,
        metadata: {
          orderNo: order.order_no,
          previousStatus: order.status,
          contractorId: order.contractor_id,
          createdByUserId: order.created_by_user_id,
        },
      },
      { transaction },
    );

    return {
      id: orderId,
      orderNo: order.order_no,
      deleted: true,
    };
  });
}
