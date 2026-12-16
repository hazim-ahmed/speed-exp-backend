import { Request, Response } from 'express';
import { UserRole } from '../models/User';
import * as userService from '../services/userService';

export async function listUsers(req: Request, res: Response): Promise<void> {
  const q = ((req as Request & { validatedQuery?: Record<string, unknown> }).validatedQuery ??
    req.query) as { role?: UserRole; isActive?: boolean };
  const users = await userService.listUsers({
    role: q.role,
    isActive: q.isActive,
  });
  res.json({ success: true, data: users });
}

export async function createUser(req: Request, res: Response): Promise<void> {
  const user = await userService.createUser(req.body);
  res.status(201).json({ success: true, data: user });
}

export async function updateUser(req: Request, res: Response): Promise<void> {
  const user = await userService.updateUser(Number(req.params.id), req.body);
  res.json({ success: true, data: user });
}
