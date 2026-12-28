import { Op, Transaction } from 'sequelize';
import { AppError } from '../errors/AppError';
import {
  DeviceToken,
  Notification,
  User,
  UserCompany,
  WebPushSubscription,
} from '../models';
import type { DevicePlatform } from '../models/DeviceToken';
import { UserRole } from '../models/User';
import { sendPushToUsers } from './pushService';

export interface NotificationPayload {
  type: string;
  title: string;
  body: string;
  entityType?: string | null;
  entityId?: number | null;
  companyId?: number | null;
}

export interface NotificationDto {
  id: number;
  userId: number;
  type: string;
  title: string;
  body: string;
  entityType: string | null;
  entityId: number | null;
  companyId: number | null;
  isRead: boolean;
  readAt: Date | null;
  createdAt: Date;
}

function toNotificationDto(notification: Notification): NotificationDto {
  const readAt = notification.read_at ?? null;
  return {
    id: notification.id,
    userId: notification.user_id,
    type: notification.type,
    title: notification.title,
    body: notification.body,
    entityType: notification.entity_type ?? null,
    entityId: notification.entity_id ?? null,
    companyId: notification.company_id ?? null,
    isRead: readAt !== null,
    readAt,
    createdAt: notification.created_at,
  };
}

export async function notifyUsers(
  userIds: number[],
  payload: NotificationPayload,
  transaction?: Transaction,
): Promise<void> {
  const uniqueIds = Array.from(
    new Set(userIds.filter((id) => Number.isInteger(id) && id > 0)),
  );
  if (uniqueIds.length === 0) {
    return;
  }

  await Notification.bulkCreate(
    uniqueIds.map((userId) => ({
      user_id: userId,
      type: payload.type,
      title: payload.title,
      body: payload.body,
      entity_type: payload.entityType ?? null,
      entity_id: payload.entityId ?? null,
      company_id: payload.companyId ?? null,
    })),
    { transaction },
  );

  if (transaction && typeof transaction.afterCommit === 'function') {
    transaction.afterCommit(() => {
      void sendPushToUsers(uniqueIds, payload);
    });
  } else {
    void sendPushToUsers(uniqueIds, payload);
  }
}

export async function notifyRoles(
  roles: UserRole[],
  payload: NotificationPayload,
  options?: { excludeUserId?: number; transaction?: Transaction; companyId?: number | null },
): Promise<void> {
  if (!roles.length) {
    return;
  }

  const companyId = options?.companyId ?? payload.companyId ?? null;
  const where: Record<string, unknown> = {
    role: { [Op.in]: roles },
    is_active: true,
  };
  if (companyId) {
    const memberships = await UserCompany.findAll({
      attributes: ['user_id'],
      where: { company_id: companyId },
      transaction: options?.transaction,
    });
    where.id = { [Op.in]: memberships.map((m) => m.user_id) };
  }

  const users = await User.findAll({
    attributes: ['id'],
    where,
    transaction: options?.transaction,
  });

  const targetIds = users
    .map((u) => u.id)
    .filter((id) => id !== options?.excludeUserId);

  await notifyUsers(targetIds, { ...payload, companyId }, options?.transaction);
}

function companyNotificationScope(companyId?: number | null) {
  return companyId ? { [Op.or]: [{ company_id: companyId }, { company_id: null }] } : {};
}

export async function listUserNotifications(
  userId: number,
  limit = 50,
  companyId?: number,
): Promise<{ unreadCount: number; items: NotificationDto[] }> {
  const safeLimit = Math.min(Math.max(1, Number.isFinite(limit) ? Math.trunc(limit) : 50), 100);

  const [unreadCount, rows] = await Promise.all([
    Notification.count({
      where: {
        user_id: userId,
        read_at: null,
        ...companyNotificationScope(companyId),
      },
    }),
    Notification.findAll({
      where: { user_id: userId, ...companyNotificationScope(companyId) },
      order: [
        ['created_at', 'DESC'],
        ['id', 'DESC'],
      ],
      limit: safeLimit,
    }),
  ]);

  return {
    unreadCount,
    items: rows.map(toNotificationDto),
  };
}

export async function markNotificationRead(
  userId: number,
  notificationId: number,
): Promise<NotificationDto> {
  const notification = await Notification.findOne({
    where: {
      id: notificationId,
      user_id: userId,
    },
  });

  if (!notification) {
    throw AppError.notFound('الإشعار غير موجود');
  }

  if (!notification.read_at) {
    notification.read_at = new Date();
    await notification.save();
  }

  return toNotificationDto(notification);
}

export async function markAllNotificationsRead(
  userId: number,
  companyId?: number,
): Promise<{ updated: number }> {
  const [updated] = await Notification.update(
    { read_at: new Date() },
    {
      where: {
        user_id: userId,
        read_at: null,
        ...companyNotificationScope(companyId),
      },
    },
  );

  return { updated };
}

export async function registerDeviceToken(
  userId: number,
  token: string,
  platform: DevicePlatform = 'android',
): Promise<void> {
  const trimmed = token.trim();
  if (!trimmed) return;

  const existing = await DeviceToken.findOne({ where: { token: trimmed } });
  const now = new Date();
  if (existing) {
    existing.user_id = userId;
    existing.platform = platform;
    existing.updated_at = now;
    await existing.save();
    return;
  }

  await DeviceToken.create({
    user_id: userId,
    token: trimmed,
    platform,
    created_at: now,
    updated_at: now,
  });
}

export async function unregisterDeviceToken(
  userId: number,
  token: string,
): Promise<void> {
  const trimmed = token.trim();
  if (!trimmed) return;

  await DeviceToken.destroy({
    where: {
      user_id: userId,
      token: trimmed,
    },
  });
}

export async function registerWebPushSubscription(
  userId: number,
  input: {
    endpoint: string;
    p256dh: string;
    auth: string;
    userAgent?: string | null;
  },
): Promise<void> {
  const endpoint = input.endpoint.trim();
  const p256dh = input.p256dh.trim();
  const auth = input.auth.trim();
  if (!endpoint || !p256dh || !auth) return;

  const existing = await WebPushSubscription.findOne({ where: { endpoint } });
  const now = new Date();
  if (existing) {
    existing.user_id = userId;
    existing.p256dh = p256dh;
    existing.auth = auth;
    existing.user_agent = input.userAgent?.slice(0, 300) ?? existing.user_agent;
    existing.updated_at = now;
    await existing.save();
    return;
  }

  await WebPushSubscription.create({
    user_id: userId,
    endpoint,
    p256dh,
    auth,
    user_agent: input.userAgent?.slice(0, 300) ?? null,
    created_at: now,
    updated_at: now,
  });
}

export async function unregisterWebPushSubscription(
  userId: number,
  endpoint: string,
): Promise<void> {
  const trimmed = endpoint.trim();
  if (!trimmed) return;
  await WebPushSubscription.destroy({
    where: {
      user_id: userId,
      endpoint: trimmed,
    },
  });
}
