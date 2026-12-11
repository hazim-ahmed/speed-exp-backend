import { Request, Response } from 'express';
import * as authService from '../services/authService';

export async function login(req: Request, res: Response): Promise<void> {
  const result = await authService.login(req.body.loginName, req.body.password);
  res.json({ success: true, data: result });
}

export async function me(req: Request, res: Response): Promise<void> {
  const user = await authService.getCurrentUserProfile(req.user!.id);
  res.json({ success: true, data: user });
}
