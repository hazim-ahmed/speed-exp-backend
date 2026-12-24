import { App, cert, getApps, initializeApp, ServiceAccount } from 'firebase-admin/app';
import { getMessaging, Messaging } from 'firebase-admin/messaging';
import webpush from 'web-push';
import { Op } from 'sequelize';
import { config } from '../config/env';
import { logger } from '../config/logger';
import { DeviceToken, WebPushSubscription } from '../models';
import type { NotificationPayload } from './notificationService';

let firebaseApp: App | null = null;
let firebaseInitAttempted = false;
let vapidConfigured = false;

function ensureVapidConfigured(): boolean {
  if (vapidConfigured) return true;
  if (!config.vapid.publicKey || !config.vapid.privateKey) {
    return false;
  }
  try {
    webpush.setVapidDetails(
      config.vapid.subject,
      config.vapid.publicKey,
      config.vapid.privateKey,
    );
    vapidConfigured = true;
    return true;
  } catch (err) {
    logger.error({ err }, 'Failed to configure Web Push VAPID');
    return false;
  }
}

function getMessagingClient(): Messaging | null {
  if (firebaseApp) {
    return getMessaging(firebaseApp);
  }
  if (firebaseInitAttempted) {
    return null;
  }
  firebaseInitAttempted = true;

  const raw = config.firebaseServiceAccountJson?.trim();
  if (!raw) {
    return null;
  }

  try {
    const parsed = JSON.parse(raw) as ServiceAccount;
    const existingApps = getApps();
    firebaseApp =
      existingApps.length > 0
        ? existingApps[0]
        : initializeApp({
            credential: cert(parsed),
          });
    return getMessaging(firebaseApp);
  } catch (err) {
    logger.error({ err }, 'Failed to initialize Firebase Admin SDK');
    return null;
  }
}

export async function sendPushToUsers(
  userIds: number[],
  payload: NotificationPayload,
): Promise<void> {
  if (userIds.length === 0) return;

  await Promise.allSettled([
    sendFcmToUsers(userIds, payload),
    sendWebPushToUsers(userIds, payload),
  ]);
}

async function sendWebPushToUsers(
  userIds: number[],
  payload: NotificationPayload,
): Promise<void> {
  if (!ensureVapidConfigured()) return;

  try {
    const subs = await WebPushSubscription.findAll({
      where: {
        user_id: { [Op.in]: userIds },
      },
    });
    if (subs.length === 0) return;

    const webPayload = JSON.stringify({
      title: payload.title,
      body: payload.body,
      type: payload.type,
      entityType: payload.entityType ?? null,
      entityId: payload.entityId ?? null,
    });

    const expiredIds: number[] = [];
    await Promise.all(
      subs.map(async (sub) => {
        try {
          await webpush.sendNotification(
            {
              endpoint: sub.endpoint,
              keys: {
                p256dh: sub.p256dh,
                auth: sub.auth,
              },
            },
            webPayload,
          );
        } catch (err: unknown) {
          const statusCode =
            typeof err === 'object' && err !== null && 'statusCode' in err
              ? Number((err as { statusCode?: number }).statusCode)
              : undefined;
          if (statusCode === 404 || statusCode === 410) {
            expiredIds.push(sub.id);
          } else {
            logger.warn({ err, subId: sub.id }, 'Web Push send failed');
          }
        }
      }),
    );

    if (expiredIds.length > 0) {
      await WebPushSubscription.destroy({
        where: { id: { [Op.in]: expiredIds } },
      }).catch(() => undefined);
    }
  } catch (err) {
    logger.warn({ err }, 'Web Push notification delivery failed');
  }
}

async function sendFcmToUsers(
  userIds: number[],
  payload: NotificationPayload,
): Promise<void> {
  const messaging = getMessagingClient();
  if (!messaging) return;

  try {
    const records = await DeviceToken.findAll({
      attributes: ['token'],
      where: {
        user_id: { [Op.in]: userIds },
      },
    });

    const tokens = Array.from(new Set(records.map((r) => r.token).filter(Boolean)));
    if (tokens.length === 0) return;

    const data: Record<string, string> = {
      type: payload.type,
    };
    if (payload.entityType) {
      data.entityType = payload.entityType;
    }
    if (payload.entityId != null) {
      data.entityId = String(payload.entityId);
    }

    // FCM sendEachForMulticast accepts up to 500 tokens per batch.
    for (let i = 0; i < tokens.length; i += 500) {
      const batch = tokens.slice(i, i + 500);
      const response = await messaging.sendEachForMulticast({
        tokens: batch,
        notification: {
          title: payload.title,
          body: payload.body,
        },
        data,
        android: {
          priority: 'high',
          notification: {
            channelId: 'speed_exp_notifications',
            sound: 'default',
            priority: 'high',
          },
        },
      });

      const invalidTokens: string[] = [];
      response.responses.forEach((res, idx) => {
        if (!res.success && res.error) {
          const code = res.error.code;
          if (
            code === 'messaging/registration-token-not-registered' ||
            code === 'messaging/invalid-registration-token'
          ) {
            invalidTokens.push(batch[idx]);
          }
        }
      });

      if (invalidTokens.length > 0) {
        await DeviceToken.destroy({
          where: { token: { [Op.in]: invalidTokens } },
        }).catch(() => undefined);
      }
    }
  } catch (err) {
    logger.warn({ err }, 'Push notification delivery failed');
  }
}
