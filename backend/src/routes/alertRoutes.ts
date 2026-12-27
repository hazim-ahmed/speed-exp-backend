import { Router } from 'express';
import * as alertController from '../controllers/alertController';
import { authMiddleware, requireRole } from '../middlewares/authMiddleware';
import { createRateLimiter } from '../middlewares/rateLimitMiddleware';

const router = Router();
const cronRateLimiter = createRateLimiter({ windowMs: 60_000, maxAttempts: 5 });

router.get('/cron', cronRateLimiter, alertController.runCronAlerts);

router.use(authMiddleware);
router.post('/run', requireRole('admin', 'treasury'), alertController.runManualAlerts);

export default router;
