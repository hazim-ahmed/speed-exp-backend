import { Router } from 'express';
import * as backupController from '../controllers/backupController';
import { authMiddleware, requireRole } from '../middlewares/authMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { idParamSchema } from '../validators/common';

const router = Router();

// Vercel Cron endpoint (secured by CRON_SECRET)
router.get('/cron', backupController.runCronBackup);

router.use(authMiddleware);
router.use(requireRole('admin'));

router.get('/', backupController.listBackups);
router.post('/run', backupController.runManualBackup);
router.get(
  '/:id/download',
  validate({ params: idParamSchema }),
  backupController.downloadBackup,
);

export default router;
