import { Request, Response } from 'express';
import * as authService from '../services/authService';

export async function login(req: Request, res: Response): Promise<void> {
  const result = await authService.login(req.body.loginName, req.body.password);
  res.json({ success: true, data: result });
}

export async function me(req: Request, res: Response): Promise<void> {
  const user = await authService.getCurrentUserProfile(req.user!.id, req.user!.companyId);
  res.json({ success: true, data: user });
}

export async function changePassword(req: Request, res: Response): Promise<void> {
  const result = await authService.changePassword(
    req.user!.id,
    req.body.currentPassword,
    req.body.newPassword,
    req.user!.companyId,
  );
  res.json({ success: true, message: 'تم تغيير كلمة المرور بنجاح', data: result });
}
