import { Request, Response } from 'express';
import { AppError } from '../errors/AppError';
import { UserRole } from '../models/User';
import * as userService from '../services/userService';

export async function listUsers(req: Request, res: Response): Promise<void> {
  const q = ((req as Request & { validatedQuery?: Record<string, unknown> }).validatedQuery ??
    req.query) as { role?: UserRole; isActive?: boolean };

  let roleFilter = q.role;
  if (req.user?.role === 'treasury') {
    if (!req.user.canCreateSupervisors) {
      throw AppError.forbidden(
        'صلاحية إنشاء وإدارة المشرفين مغلقة لهذا الحساب من قبل المحاسب العام',
      );
    }
    roleFilter = 'supervisor';
  }

  const users = await userService.listUsers({
    role: roleFilter,
    companyId: req.user!.companyId,
    isActive: q.isActive,
  });
  res.json({ success: true, data: users });
}

export async function createUser(req: Request, res: Response): Promise<void> {
  if (req.user?.role === 'treasury') {
    if (!req.user.canCreateSupervisors) {
      throw AppError.forbidden(
        'صلاحية إنشاء المشرفين مغلقة لهذا الحساب من قبل المحاسب العام',
      );
    }
    if (req.body.role !== 'supervisor') {
      throw AppError.forbidden('صلاحية الصندوق تقتصر على إنشاء مشرفي المشاريع فقط');
    }
    req.body.canCreateSupervisors = false;
    req.body.companyIds = [req.user.companyId];
  }

  const user = await userService.createUser({ ...req.body, companyId: req.user!.companyId });
  res.status(201).json({ success: true, data: user });
}

export async function updateUser(req: Request, res: Response): Promise<void> {
  const user = await userService.updateUser(
    Number(req.params.id),
    req.body,
    req.user!.id,
    req.user!.companyId,
  );
  res.json({ success: true, data: user });
}
