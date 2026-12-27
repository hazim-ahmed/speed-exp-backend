import { Router } from 'express';
import * as backupController from '../controllers/backupController';
import { authMiddleware, requireRole } from '../middlewares/authMiddleware';
import { createRateLimiter } from '../middlewares/rateLimitMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { idParamSchema } from '../validators/common';

const router = Router();
const cronRateLimiter = createRateLimiter({ windowMs: 60_000, maxAttempts: 5 });

// Vercel Cron endpoint (secured by mandatory CRON_SECRET)
router.get('/cron', cronRateLimiter, backupController.runCronBackup);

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
