import { Request, Response } from 'express';
import * as notificationService from '../services/notificationService';

export async function listNotifications(req: Request, res: Response): Promise<void> {
  const rawLimit = req.query.limit ? Number(req.query.limit) : 50;
  const limit = Number.isFinite(rawLimit) && rawLimit > 0 ? rawLimit : 50;
  const data = await notificationService.listUserNotifications(req.user!.id, limit);
  res.json({ success: true, data });
}

export async function markNotificationRead(req: Request, res: Response): Promise<void> {
  const data = await notificationService.markNotificationRead(
    req.user!.id,
    Number(req.params.id),
  );
  res.json({ success: true, data });
}

export async function markAllNotificationsRead(req: Request, res: Response): Promise<void> {
  const data = await notificationService.markAllNotificationsRead(req.user!.id);
  res.json({ success: true, data });
}
