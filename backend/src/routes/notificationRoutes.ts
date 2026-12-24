import { Router } from 'express';
import { z } from 'zod';
import * as notificationController from '../controllers/notificationController';
import { authMiddleware } from '../middlewares/authMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { idParamSchema } from '../validators/common';

const registerDeviceSchema = z.object({
  token: z.string().trim().min(10).max(512),
  platform: z.enum(['android', 'ios', 'web']).optional().default('android'),
});

const unregisterDeviceSchema = z.object({
  token: z.string().trim().min(10).max(512),
});

const webPushSubscribeSchema = z.object({
  endpoint: z.string().trim().url().max(2048),
  keys: z.object({
    p256dh: z.string().trim().min(10).max(512),
    auth: z.string().trim().min(6).max(256),
  }),
});

const webPushUnsubscribeSchema = z.object({
  endpoint: z.string().trim().url().max(2048),
});

const router = Router();
router.use(authMiddleware);

router.get('/', notificationController.listNotifications);
router.post('/read-all', notificationController.markAllNotificationsRead);
router.post(
  '/devices',
  validate({ body: registerDeviceSchema }),
  notificationController.registerDeviceToken,
);
router.post(
  '/devices/remove',
  validate({ body: unregisterDeviceSchema }),
  notificationController.unregisterDeviceToken,
);
router.get('/web-push/public-key', notificationController.getWebPushPublicKey);
router.post(
  '/web-push/subscribe',
  validate({ body: webPushSubscribeSchema }),
  notificationController.subscribeWebPush,
);
router.post(
  '/web-push/unsubscribe',
  validate({ body: webPushUnsubscribeSchema }),
  notificationController.unsubscribeWebPush,
);
router.post(
  '/:id/read',
  validate({ params: idParamSchema }),
  notificationController.markNotificationRead,
);

export default router;
