import bcrypt from 'bcryptjs';
import jwt, { SignOptions } from 'jsonwebtoken';
import { config } from '../config/env';
import { AppError } from '../errors/AppError';
import { ErrorCodes } from '../errors/errorCodes';
import { CashCustody, User } from '../models';

export async function login(loginName: string, password: string) {
  const user = await User.findOne({ where: { login_name: loginName } });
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
    },
    config.jwt.secret,
    signOptions,
  );

  return {
    token,
    user: {
      id: user.id,
      fullName: user.full_name,
      loginName: user.login_name,
      role: user.role,
      supervisorCode: user.supervisor_code ?? null,
      canCreateSupervisors: Boolean(user.can_create_supervisors),
    },
  };
}

export async function getCurrentUserProfile(userId: number) {
  const user = await User.findByPk(userId, {
    attributes: [
      'id',
      'full_name',
      'login_name',
      'role',
      'supervisor_code',
      'can_create_supervisors',
      'is_active',
      'created_at',
    ],
    include: [{ model: CashCustody, as: 'cashCustody' }],
  });
  if (!user) {
    throw AppError.notFound('المستخدم غير موجود');
  }
  return {
    ...user.toJSON(),
    supervisorCode: user.supervisor_code ?? null,
    canCreateSupervisors: Boolean(user.can_create_supervisors),
  };
}

export async function changePassword(
  userId: number,
  currentPassword: string,
  newPassword: string,
): Promise<void> {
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
  await user.save();
}
