import { Router } from 'express';
import * as alertController from '../controllers/alertController';
import { authMiddleware, requireRole } from '../middlewares/authMiddleware';

const router = Router();

router.get('/cron', alertController.runCronAlerts);

router.use(authMiddleware);
router.post('/run', requireRole('admin', 'treasury'), alertController.runManualAlerts);

export default router;
