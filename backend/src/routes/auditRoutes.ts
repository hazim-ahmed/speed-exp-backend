import { Router } from 'express';
import * as auditController from '../controllers/auditController';
import { authMiddleware, requireRole } from '../middlewares/authMiddleware';

const router = Router();
router.use(authMiddleware);
router.use(requireRole('admin', 'treasury', 'board_member'));

router.get('/', auditController.listAuditEvents);

export default router;
