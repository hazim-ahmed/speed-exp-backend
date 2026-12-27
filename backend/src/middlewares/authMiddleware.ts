import { NextFunction, Request, Response } from 'express';
import jwt from 'jsonwebtoken';
import { config } from '../config/env';
import { AppError } from '../errors/AppError';
import { ErrorCodes } from '../errors/errorCodes';
import { User } from '../models';
import { assertBranchRecord } from '../services/branchAccessService';
import { resolveForUser } from '../services/companyService';

export interface AuthUser {
  id: number;
  loginName: string;
  fullName: string;
  role: string;
  supervisorCode: string | null;
  contractorId: number | null;
  canCreateSupervisors: boolean;
  canCreateDisbursementOrders: boolean;
  companyId: number;
}

declare global {
  // eslint-disable-next-line @typescript-eslint/no-namespace
  namespace Express {
    interface Request {
      user?: AuthUser;
    }
  }
}

interface JwtPayload {
  sub: number;
  loginName: string;
  role: string;
  tokenVersion?: number;
}

export async function authMiddleware(
  req: Request,
  _res: Response,
  next: NextFunction,
): Promise<void> {
  const authHeader = req.headers.authorization;
  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    throw AppError.unauthorized('رمز المصادقة مفقود أو غير صالح');
  }

  const token = authHeader.slice(7).trim();
  if (!token) {
    throw AppError.unauthorized('رمز المصادقة مفقود');
  }

  let decoded: JwtPayload;
  try {
    decoded = jwt.verify(token, config.jwt.secret) as unknown as JwtPayload;
  } catch {
    throw AppError.unauthorized('انتهت صلاحية الجلسة أو أن رمز الدخول غير صالح');
  }

  const user = await User.findByPk(decoded.sub);
  if (!user) {
    throw AppError.unauthorized('المستخدم غير موجود');
  }
  if (!user.is_active) {
    throw new AppError(403, ErrorCodes.USER_INACTIVE, 'حساب المستخدم غير نشط');
  }
  if (
    typeof decoded.tokenVersion !== 'number' ||
    decoded.tokenVersion !== (user.token_version ?? 1)
  ) {
    throw AppError.unauthorized(
      'انتهت صلاحية الجلسة بسبب تغيير كلمة المرور أو الصلاحيات. يرجى تسجيل الدخول مرة أخرى.',
    );
  }

  req.user = {
    id: user.id,
    loginName: user.login_name,
    fullName: user.full_name,
    role: user.role,
    supervisorCode: user.supervisor_code ?? null,
    contractorId: user.contractor_id ?? null,
    canCreateSupervisors: Boolean(user.can_create_supervisors),
    canCreateDisbursementOrders: Boolean(user.can_create_disbursement_orders),
    companyId: await resolveForUser(user.id, req.headers['x-company-id']),
  };

  const path = req.originalUrl.split('?')[0];
  const match = path.match(/\/(projects|contractors|contractor-accounts|expense-categories|custody|bank-accounts|vouchers|disbursement-orders|extracts|orders|cheques|attachments|users)\/(\d+)(?:\/|$)/);
  if (match) await assertBranchRecord(match[1], Number(match[2]), req.user.companyId);
  next();
}

/**
 * Restricts route access to users whose role is in `allowedRoles`.
 * Must be mounted after `authMiddleware`.
 */
export function requireRole(...allowedRoles: string[]) {
  return (req: Request, _res: Response, next: NextFunction): void => {
    if (!req.user) {
      throw AppError.unauthorized('المصادقة مطلوبة');
    }
    if (!allowedRoles.includes(req.user.role)) {
      throw AppError.forbidden('ليس لديك صلاحية لتنفيذ هذا الإجراء');
    }
    next();
  };
}
