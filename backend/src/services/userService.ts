import bcrypt from 'bcryptjs';
import { Op, Transaction } from 'sequelize';
import { sequelize } from '../config/database';
import { redisCache } from '../config/redis';
import { AppError } from '../errors/AppError';
import { ErrorCodes } from '../errors/errorCodes';
import {
  AuditEvent,
  Company,
  CashCustody,
  CashMovement,
  Contractor,
  DeviceToken,
  Project,
  SupervisorProject,
  User,
  UserCompany,
  WebPushSubscription,
} from '../models';
import { UserRole } from '../models/User';
import { notifyUsers } from './notificationService';

export interface CreateUserInput {
  companyIds?: number[];
  companyId?: number;
  fullName: string;
  loginName: string;
  password: string;
  role: UserRole;
  supervisorCode?: string | null;
  contractorId?: number | null;
  isActive?: boolean;
  canCreateSupervisors?: boolean;
  canCreateDisbursementOrders?: boolean;
  assignedProjectIds?: number[];
  openCustody?: {
    custodyName: string;
    openingAmount?: string;
    openedOn: string;
  };
}

export interface UpdateUserInput {
  companyIds?: number[];
  fullName?: string;
  role?: UserRole;
  supervisorCode?: string | null;
  contractorId?: number | null;
  isActive?: boolean;
  canCreateSupervisors?: boolean;
  canCreateDisbursementOrders?: boolean;
  assignedProjectIds?: number[];
  password?: string;
}

export interface UserDto {
  companyIds: number[];
  id: number;
  fullName: string;
  loginName: string;
  role: string;
  supervisorCode: string | null;
  contractorId: number | null;
  isActive: boolean;
  canCreateSupervisors: boolean;
  canCreateDisbursementOrders: boolean;
  createdAt: Date;
  updatedAt: Date;
  cashCustody: {
    id: number;
    name: string;
    openedOn: string;
  } | null;
  assignedProjectIds: number[];
  assignedProjects: Array<{
    id: number;
    costCenterCode: string;
    name: string;
  }>;
  pushEnabled: boolean;
  fcmTokenCount: number;
  webPushCount: number;
}

type HydratedUser = User & {
  companyMemberships?: UserCompany[];
  cashCustody?: CashCustody | null;
  assignedProjects?: Project[];
};

const USER_INCLUDES = [
  { model: UserCompany, as: 'companyMemberships' },
  { model: CashCustody, as: 'cashCustody', attributes: ['id', 'name', 'opened_on'] },
  {
    model: Project,
    as: 'assignedProjects',
    attributes: ['id', 'cost_center_code', 'name'],
    through: { attributes: [] },
    required: false,
  },
];

function toUserDto(
  user: HydratedUser,
  pushStats?: { fcm: number; web: number },
): UserDto {
  const projects = (user.assignedProjects ?? []).map((p) => ({
    id: p.id,
    costCenterCode: p.cost_center_code,
    name: p.name,
  }));
  const fcmTokenCount = pushStats?.fcm ?? 0;
  const webPushCount = pushStats?.web ?? 0;
  return {
    companyIds: (user.companyMemberships ?? []).map((membership) => membership.company_id),
    id: user.id,
    fullName: user.full_name,
    loginName: user.login_name,
    role: user.role,
    supervisorCode: user.supervisor_code ?? null,
    contractorId: user.contractor_id ?? null,
    isActive: user.is_active,
    canCreateSupervisors: Boolean(user.can_create_supervisors),
    canCreateDisbursementOrders: Boolean(user.can_create_disbursement_orders),
    createdAt: user.created_at,
    updatedAt: user.updated_at,
    cashCustody: user.cashCustody
      ? {
          id: user.cashCustody.id,
          name: user.cashCustody.name,
          openedOn: user.cashCustody.opened_on,
        }
      : null,
    assignedProjectIds: projects.map((p) => p.id),
    assignedProjects: projects,
    pushEnabled: fcmTokenCount > 0 || webPushCount > 0,
    fcmTokenCount,
    webPushCount,
  };
}

async function syncSupervisorProjects(
  userId: number,
  projectIds: number[],
  transaction: Transaction,
): Promise<void> {
  const uniqueIds = Array.from(new Set(projectIds));
  if (uniqueIds.length > 0) {
    const found = await Project.findAll({
      where: { id: { [Op.in]: uniqueIds } },
      attributes: ['id'],
      transaction,
    });
    if (found.length !== uniqueIds.length) {
      throw AppError.notFound('أحد المشاريع المحددة غير موجود');
    }
  }

  const existingAssignments = await SupervisorProject.findAll({
    where: { supervisor_user_id: userId },
    attributes: ['project_id'],
    transaction,
  });
  const previousIds = new Set(existingAssignments.map((row) => row.project_id));
  const hasChanged =
    previousIds.size !== uniqueIds.length || uniqueIds.some((id) => !previousIds.has(id));

  await SupervisorProject.destroy({
    where: { supervisor_user_id: userId },
    transaction,
  });
  if (uniqueIds.length > 0) {
    await SupervisorProject.bulkCreate(
      uniqueIds.map((projectId) => ({
        supervisor_user_id: userId,
        project_id: projectId,
      })),
      { transaction },
    );
  }

  if (hasChanged) {
    await notifyUsers(
      [userId],
      {
        type: 'projects_assigned',
        title: 'تحديث المشاريع المخصصة',
        body:
          uniqueIds.length > 0
            ? `تم تحديث قائمة المشاريع المخصصة لحسابك (${uniqueIds.length} مشروع)`
            : 'تم تحديث قائمة المشاريع المخصصة لحسابك',
        entityType: 'project',
        entityId: null,
      },
      transaction,
    );
  }
}

async function assignNextSupervisorCode(transaction: Transaction): Promise<string> {
  const existing = await User.findAll({
    attributes: ['supervisor_code'],
    where: { supervisor_code: { [Op.ne]: null } },
    transaction,
  });

  const used = new Set(
    existing.map((u) => u.supervisor_code).filter((c): c is string => Boolean(c)),
  );

  for (let i = 1; i <= 99; i += 1) {
    const candidate = String(i).padStart(2, '0');
    if (!used.has(candidate)) {
      return candidate;
    }
  }

  throw AppError.conflict(
    ErrorCodes.CONFLICT,
    'تم استنفاد جميع رموز المشرفين المتاحة (01-99)',
  );
}

export async function ensureUserSupervisorCode(
  userId: number,
  transaction: Transaction,
): Promise<string> {
  const user = await User.findByPk(userId, { transaction });
  if (!user) {
    throw AppError.notFound('المستخدم غير موجود');
  }
  if (user.supervisor_code) {
    return user.supervisor_code;
  }

  const existing = await User.findAll({
    attributes: ['supervisor_code'],
    where: { supervisor_code: { [Op.ne]: null } },
    transaction,
  });
  const used = new Set(
    existing.map((u) => u.supervisor_code).filter((c): c is string => Boolean(c)),
  );

  let assigned: string | null = null;
  if (user.role === 'admin' && !used.has('00')) {
    assigned = '00';
  } else {
    for (let i = 1; i <= 99; i += 1) {
      const candidate = String(i).padStart(2, '0');
      if (!used.has(candidate)) {
        assigned = candidate;
        break;
      }
    }
  }

  if (!assigned) {
    throw AppError.conflict(
      ErrorCodes.CONFLICT,
      'تم استنفاد جميع رموز المشرفين المتاحة (01-99)',
    );
  }

  user.supervisor_code = assigned;
  await user.save({ transaction });
  return assigned;
}

async function ensureSupervisorCodeAvailable(
  code: string,
  transaction: Transaction,
  excludeUserId?: number,
): Promise<void> {
  const where: Record<string, unknown> = { supervisor_code: code };
  if (excludeUserId !== undefined) {
    where.id = { [Op.ne]: excludeUserId };
  }
  const duplicate = await User.findOne({ where, transaction });
  if (duplicate) {
    throw AppError.conflict(ErrorCodes.DUPLICATE_RECORD, 'رمز المشرف مستخدم مسبقًا');
  }
}

export async function listUsers(filters?: {
  companyId?: number;
  role?: UserRole;
  isActive?: boolean;
}): Promise<UserDto[]> {
  const where: Record<string, unknown> = {};
  if (filters?.companyId) {
    const memberships = await UserCompany.findAll({ where: { company_id: filters.companyId }, attributes: ['user_id'] });
    where.id = { [Op.in]: memberships.map((membership) => membership.user_id) };
  }
  if (filters?.role) {
    where.role = filters.role;
  }
  if (filters?.isActive !== undefined) {
    where.is_active = filters.isActive;
  }

  const users = await User.findAll({
    where,
    attributes: { exclude: ['password_hash'] },
    include: USER_INCLUDES,
    order: [['id', 'ASC']],
  });

  const userIds = users.map((u) => u.id);
  const statsMap = new Map<number, { fcm: number; web: number }>();
  if (userIds.length > 0) {
    const [fcmRows, webRows] = await Promise.all([
      DeviceToken.findAll({
        attributes: ['user_id'],
        where: { user_id: { [Op.in]: userIds } },
      }),
      WebPushSubscription.findAll({
        attributes: ['user_id'],
        where: { user_id: { [Op.in]: userIds } },
      }),
    ]);
    for (const row of fcmRows) {
      const cur = statsMap.get(row.user_id) ?? { fcm: 0, web: 0 };
      cur.fcm += 1;
      statsMap.set(row.user_id, cur);
    }
    for (const row of webRows) {
      const cur = statsMap.get(row.user_id) ?? { fcm: 0, web: 0 };
      cur.web += 1;
      statsMap.set(row.user_id, cur);
    }
  }

  return users.map((u) => toUserDto(u as HydratedUser, statsMap.get(u.id)));
}

export async function createUser(input: CreateUserInput): Promise<UserDto> {
  return sequelize.transaction(async (transaction) => {
    const loginName = input.loginName.trim();
    const existingLogin = await User.findOne({
      where: { login_name: loginName },
      transaction,
    });
    if (existingLogin) {
      throw AppError.conflict(ErrorCodes.DUPLICATE_RECORD, 'اسم الدخول مستخدم مسبقًا');
    }

    let supervisorCode: string | null = null;
    if (input.supervisorCode !== undefined && input.supervisorCode !== null) {
      await ensureSupervisorCodeAvailable(input.supervisorCode, transaction);
      supervisorCode = input.supervisorCode;
    } else if (
      input.supervisorCode === undefined &&
      (input.role === 'supervisor' || input.role === 'treasury')
    ) {
      supervisorCode = await assignNextSupervisorCode(transaction);
    }

    let contractorId: number | null = null;
    if (input.role === 'contractor') {
      if (!input.contractorId) {
        throw AppError.badRequest(
          ErrorCodes.VALIDATION_ERROR,
          'يجب ربط حساب المقاول بسجل مقاول',
        );
      }
      const contractor = await Contractor.findByPk(input.contractorId, { transaction });
      if (!contractor) {
        throw AppError.notFound('المقاول المحدد غير موجود');
      }
      contractorId = contractor.id;
    }

    const passwordHash = await bcrypt.hash(input.password, 12);

    const user = await User.create(
      {
        full_name: input.fullName.trim(),
        login_name: loginName,
        password_hash: passwordHash,
        role: input.role,
        supervisor_code: supervisorCode,
        contractor_id: contractorId,
        is_active: input.isActive ?? true,
        can_create_supervisors:
          input.role === 'treasury' ? Boolean(input.canCreateSupervisors) : false,
        can_create_disbursement_orders: Boolean(input.canCreateDisbursementOrders),
      },
      { transaction },
    );

    const requestedCompanies = [...new Set(input.companyIds ?? [input.companyId ?? 1])];
    const companies = await Company.findAll({ where: { is_active: true, id: requestedCompanies }, attributes: ['id', 'code'], transaction });
    if (!companies.length || companies.length !== requestedCompanies.length) throw AppError.forbidden('الفروع المحددة غير صالحة');
    if (companies.length > 0) {
      await UserCompany.bulkCreate(
        companies.map((company) => ({ user_id: user.id, company_id: company.id, is_default: company.id === requestedCompanies[0] })),
        { transaction, ignoreDuplicates: true },
      );
    }

    const shouldAutoOpenCustody =
      !input.openCustody && (input.role === 'supervisor' || input.role === 'treasury');

    if (input.openCustody || shouldAutoOpenCustody) {
      const todayIso = new Date().toISOString().slice(0, 10);
      const custodyName =
        input.openCustody?.custodyName?.trim() ||
        (input.role === 'treasury'
          ? `عهدة الصندوق - ${input.fullName.trim()}`
          : `عهدة مصاريف المشرف - ${input.fullName.trim()}`);
      const openedOn = input.openCustody?.openedOn || todayIso;
      const openingAmount = input.openCustody?.openingAmount ?? '0.00';

      const custody = await CashCustody.create(
        {
          holder_user_id: user.id,
          company_id: input.companyId ?? 1,
          name: custodyName,
          opened_on: openedOn,
        },
        { transaction },
      );

      await CashMovement.create(
        {
          custody_id: custody.id,
          voucher_id: null,
          movement_type: 'opening',
          amount: openingAmount,
          effective_date: openedOn,
          note: 'الرصيد الافتتاحي للعهدة',
        },
        { transaction },
      );
    }

    if (
      (input.role === 'supervisor' || input.role === 'guard') &&
      input.assignedProjectIds !== undefined
    ) {
      await syncSupervisorProjects(user.id, input.assignedProjectIds, transaction);
    }

    const reloaded = await User.findByPk(user.id, {
      attributes: { exclude: ['password_hash'] },
      include: USER_INCLUDES,
      transaction,
    });

    await redisCache.invalidatePrefix('projects:');
    return toUserDto(reloaded as HydratedUser);
  });
}

export async function updateUser(
  userId: number,
  input: UpdateUserInput,
  actorUserId?: number,
): Promise<UserDto> {
  return sequelize.transaction(async (transaction) => {
    const user = await User.findByPk(userId, { transaction });
    if (!user) {
      throw AppError.notFound('المستخدم غير موجود');
    }

    const beforeSnapshot = {
      role: user.role,
      isActive: user.is_active,
      contractorId: user.contractor_id ?? null,
      canCreateSupervisors: Boolean(user.can_create_supervisors),
      canCreateDisbursementOrders: Boolean(user.can_create_disbursement_orders),
    };

    let shouldBumpTokenVersion = false;
    if (input.companyIds !== undefined) {
      const ids = [...new Set(input.companyIds)];
      const count = await Company.count({ where: { id: ids, is_active: true }, transaction });
      if (!ids.length || count !== ids.length) throw AppError.forbidden('الفروع المحددة غير صالحة');
      await UserCompany.destroy({ where: { user_id: user.id }, transaction });
      await UserCompany.bulkCreate(ids.map((companyId, index) => ({ user_id: user.id, company_id: companyId, is_default: index === 0 })), { transaction });
      shouldBumpTokenVersion = true;
    }

    if (input.supervisorCode !== undefined) {
      if (input.supervisorCode !== null) {
        await ensureSupervisorCodeAvailable(input.supervisorCode, transaction, userId);
      }
      user.supervisor_code = input.supervisorCode;
    }

    if (input.fullName !== undefined) {
      user.full_name = input.fullName.trim();
    }

    if (input.role !== undefined && input.role !== user.role) {
      shouldBumpTokenVersion = true;
      user.role = input.role;
      if (input.role !== 'treasury') {
        user.can_create_supervisors = false;
      }
      if (input.role !== 'contractor') {
        user.contractor_id = null;
      }
      if (
        input.supervisorCode === undefined &&
        !user.supervisor_code &&
        (input.role === 'supervisor' || input.role === 'treasury')
      ) {
        user.supervisor_code = await assignNextSupervisorCode(transaction);
      }
    }

    if (user.role === 'contractor') {
      const nextContractorId =
        input.contractorId !== undefined ? input.contractorId : user.contractor_id;
      if (!nextContractorId) {
        throw AppError.badRequest(
          ErrorCodes.VALIDATION_ERROR,
          'يجب اختيار المقاول المرتبط بهذا الحساب',
        );
      }
      const contractor = await Contractor.findByPk(nextContractorId, { transaction });
      if (!contractor) {
        throw AppError.notFound('المقاول المحدد غير موجود');
      }
      user.contractor_id = contractor.id;
    } else if (input.contractorId !== undefined) {
      user.contractor_id = null;
    }

    if (input.isActive !== undefined && input.isActive !== user.is_active) {
      user.is_active = input.isActive;
      shouldBumpTokenVersion = true;
    }

    if (input.canCreateSupervisors !== undefined) {
      const nextVal = user.role === 'treasury' ? Boolean(input.canCreateSupervisors) : false;
      if (nextVal !== Boolean(user.can_create_supervisors)) {
        shouldBumpTokenVersion = true;
      }
      user.can_create_supervisors = nextVal;
    }

    if (input.canCreateDisbursementOrders !== undefined) {
      const nextVal = Boolean(input.canCreateDisbursementOrders);
      if (nextVal !== Boolean(user.can_create_disbursement_orders)) {
        shouldBumpTokenVersion = true;
      }
      user.can_create_disbursement_orders = nextVal;
    }

    if (input.password !== undefined) {
      user.password_hash = await bcrypt.hash(input.password, 12);
      shouldBumpTokenVersion = true;
    }

    if (shouldBumpTokenVersion) {
      user.token_version = (user.token_version ?? 1) + 1;
    }

    await user.save({ transaction });

    await AuditEvent.create(
      {
        entity_type: 'user',
        entity_id: user.id,
        action: 'updated',
        actor_user_id: actorUserId ?? user.id,
        metadata: {
          before: beforeSnapshot,
          after: {
            role: user.role,
            isActive: user.is_active,
            contractorId: user.contractor_id ?? null,
            canCreateSupervisors: Boolean(user.can_create_supervisors),
            canCreateDisbursementOrders: Boolean(user.can_create_disbursement_orders),
          },
          passwordChanged: input.password !== undefined,
          sessionsInvalidated: shouldBumpTokenVersion,
        },
      },
      { transaction },
    );

    if (user.role !== 'supervisor' && user.role !== 'guard') {
      await SupervisorProject.destroy({
        where: { supervisor_user_id: user.id },
        transaction,
      });
    } else if (input.assignedProjectIds !== undefined) {
      await syncSupervisorProjects(user.id, input.assignedProjectIds, transaction);
    }

    const reloaded = await User.findByPk(user.id, {
      attributes: { exclude: ['password_hash'] },
      include: USER_INCLUDES,
      transaction,
    });

    await redisCache.invalidatePrefix('projects:');
    return toUserDto(reloaded as HydratedUser);
  });
}
