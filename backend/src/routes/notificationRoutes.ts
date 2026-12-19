import { Router } from 'express';
import * as notificationController from '../controllers/notificationController';
import { authMiddleware } from '../middlewares/authMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { idParamSchema } from '../validators/common';

const router = Router();
router.use(authMiddleware);

router.get('/', notificationController.listNotifications);
router.post('/read-all', notificationController.markAllNotificationsRead);
router.post(
  '/:id/read',
  validate({ params: idParamSchema }),
  notificationController.markNotificationRead,
);

export default router;
