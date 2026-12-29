import bcrypt from 'bcryptjs';
import jwt, { SignOptions } from 'jsonwebtoken';
import { config } from '../config/env';
import { AppError } from '../errors/AppError';
import { ErrorCodes } from '../errors/errorCodes';
import { AuditEvent, CashCustody, Project, User } from '../models';

export async function login(loginName: string, password: string) {
  const user = await User.findOne({
    where: { login_name: loginName },
    include: [
      {
        model: Project,
        as: 'assignedProjects',
        attributes: ['id', 'cost_center_code', 'name'],
        through: { attributes: [] },
        required: false,
      },
    ],
  });
  if (!user) {
    throw new AppError(
      401,
      ErrorCodes.INVALID_CREDENTIALS,
      'اسم الدخول أو كلمة المرور غير صحيحة',
    );
  }
  if (!user.is_active) {
    throw new AppError(403, ErrorCodes.USER_INACTIVE, 'حساب المستخدم غير نشط');
  }

  const valid = await bcrypt.compare(password, user.password_hash);
  if (!valid) {
    throw new AppError(
      401,
      ErrorCodes.INVALID_CREDENTIALS,
      'اسم الدخول أو كلمة المرور غير صحيحة',
    );
  }

  const signOptions: SignOptions = {
    expiresIn: config.jwt.expiresIn as SignOptions['expiresIn'],
  };

  const token = jwt.sign(
    {
      sub: user.id,
      loginName: user.login_name,
      role: user.role,
      tokenVersion: user.token_version ?? 1,
    },
    config.jwt.secret,
    signOptions,
  );

  const assignedProjects = ((user as User & { assignedProjects?: Project[] }).assignedProjects ?? [])
    .map((p) => ({
      id: p.id,
      costCenterCode: p.cost_center_code,
      name: p.name,
    }));

  return {
    token,
    user: {
      id: user.id,
      fullName: user.full_name,
      loginName: user.login_name,
      role: user.role,
      supervisorCode: user.supervisor_code ?? null,
      contractorId: user.contractor_id ?? null,
      canCreateSupervisors: Boolean(user.can_create_supervisors),
      canCreateDisbursementOrders: Boolean(user.can_create_disbursement_orders),
      assignedProjectIds: assignedProjects.map((p) => p.id),
      assignedProjects,
    },
  };
}

export async function getCurrentUserProfile(userId: number, companyId?: number) {
  const user = await User.findByPk(userId, {
    attributes: [
      'id',
      'full_name',
      'login_name',
      'role',
      'supervisor_code',
      'contractor_id',
      'can_create_supervisors',
      'can_create_disbursement_orders',
      'is_active',
      'created_at',
    ],
    include: [
      {
        model: CashCustody,
        as: 'cashCustody',
        where: companyId ? { company_id: companyId } : undefined,
        required: false,
      },
      {
        model: Project,
        as: 'assignedProjects',
        attributes: ['id', 'cost_center_code', 'name', 'company_id'],
        where: companyId ? { company_id: companyId } : undefined,
        through: { attributes: [] },
        required: false,
      },
    ],
  });
  if (!user) {
    throw AppError.notFound('المستخدم غير موجود');
  }
  const assignedProjects = ((user as User & { assignedProjects?: Project[] }).assignedProjects ?? [])
    .map((p) => ({
      id: p.id,
      costCenterCode: p.cost_center_code,
      name: p.name,
    }));
  return {
    ...user.toJSON(),
    supervisorCode: user.supervisor_code ?? null,
    contractorId: user.contractor_id ?? null,
    canCreateSupervisors: Boolean(user.can_create_supervisors),
    canCreateDisbursementOrders: Boolean(user.can_create_disbursement_orders),
    assignedProjectIds: assignedProjects.map((p) => p.id),
    assignedProjects,
  };
}

export async function changePassword(
  userId: number,
  currentPassword: string,
  newPassword: string,
  companyId?: number,
): Promise<{ token: string }> {
  const user = await User.findByPk(userId);
  if (!user) {
    throw AppError.notFound('المستخدم غير موجود');
  }

  const valid = await bcrypt.compare(currentPassword, user.password_hash);
  if (!valid) {
    throw new AppError(
      400,
      ErrorCodes.INVALID_CREDENTIALS,
      'كلمة المرور الحالية غير صحيحة',
    );
  }

  user.password_hash = await bcrypt.hash(newPassword, 12);
  user.token_version = (user.token_version ?? 1) + 1;
  await user.save();

  await AuditEvent.create({
    company_id: companyId ?? null,
    entity_type: 'user',
    entity_id: user.id,
    action: 'password_changed',
    actor_user_id: user.id,
  });

  const signOptions: SignOptions = {
    expiresIn: config.jwt.expiresIn as SignOptions['expiresIn'],
  };

  const token = jwt.sign(
    {
      sub: user.id,
      loginName: user.login_name,
      role: user.role,
      tokenVersion: user.token_version ?? 1,
    },
    config.jwt.secret,
    signOptions,
  );

  return { token };
}
