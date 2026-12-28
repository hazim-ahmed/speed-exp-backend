import { Request, Response } from 'express';
import { config } from '../config/env';
import * as notificationService from '../services/notificationService';

export async function listNotifications(req: Request, res: Response): Promise<void> {
  const rawLimit = req.query.limit ? Number(req.query.limit) : 50;
  const limit = Number.isFinite(rawLimit) && rawLimit > 0 ? rawLimit : 50;
  const data = await notificationService.listUserNotifications(
    req.user!.id,
    limit,
    req.user!.companyId,
  );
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
  const data = await notificationService.markAllNotificationsRead(
    req.user!.id,
    req.user!.companyId,
  );
  res.json({ success: true, data });
}

export async function registerDeviceToken(req: Request, res: Response): Promise<void> {
  const { token, platform } = req.body as {
    token: string;
    platform?: 'android' | 'ios' | 'web';
  };
  await notificationService.registerDeviceToken(
    req.user!.id,
    token,
    platform ?? 'android',
  );
  res.status(204).send();
}

export async function unregisterDeviceToken(req: Request, res: Response): Promise<void> {
  const { token } = req.body as { token: string };
  await notificationService.unregisterDeviceToken(req.user!.id, token);
  res.status(204).send();
}

export async function getWebPushPublicKey(_req: Request, res: Response): Promise<void> {
  const publicKey = config.vapid.publicKey ?? null;
  const enabled = Boolean(config.vapid.publicKey && config.vapid.privateKey);
  res.json({
    success: true,
    data: {
      enabled,
      publicKey,
    },
  });
}

export async function subscribeWebPush(req: Request, res: Response): Promise<void> {
  const { endpoint, keys } = req.body as {
    endpoint: string;
    keys: { p256dh: string; auth: string };
  };
  await notificationService.registerWebPushSubscription(req.user!.id, {
    endpoint,
    p256dh: keys.p256dh,
    auth: keys.auth,
    userAgent: req.get('user-agent') ?? null,
  });
  res.status(204).send();
}

export async function unsubscribeWebPush(req: Request, res: Response): Promise<void> {
  const { endpoint } = req.body as { endpoint: string };
  await notificationService.unregisterWebPushSubscription(req.user!.id, endpoint);
  res.status(204).send();
}
