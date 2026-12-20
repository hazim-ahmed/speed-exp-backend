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
router.post(
  '/:id/read',
  validate({ params: idParamSchema }),
  notificationController.markNotificationRead,
);

export default router;
