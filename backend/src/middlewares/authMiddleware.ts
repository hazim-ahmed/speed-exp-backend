import { NextFunction, Request, Response } from 'express';
import jwt from 'jsonwebtoken';
import { config } from '../config/env';
import { AppError } from '../errors/AppError';
import { ErrorCodes } from '../errors/errorCodes';
import { User } from '../models';

export interface AuthUser {
  id: number;
  loginName: string;
  fullName: string;
  role: string;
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

  req.user = {
    id: user.id,
    loginName: user.login_name,
    fullName: user.full_name,
    role: user.role,
  };

  next();
}
