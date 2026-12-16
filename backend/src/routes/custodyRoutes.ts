import { Router } from 'express';
import * as custodyController from '../controllers/custodyController';
import { authMiddleware, requireRole } from '../middlewares/authMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { idParamSchema } from '../validators/common';
import { createCustodySchema, custodyStatementQuerySchema } from '../validators/custodyValidators';

const router = Router();
router.use(authMiddleware);

router.post(
  '/',
  requireRole('admin', 'treasury'),
  validate({ body: createCustodySchema }),
  custodyController.createCustody,
);
router.get(
  '/',
  requireRole('admin', 'treasury', 'board_member'),
  custodyController.listCustodies,
);
router.get(
  '/me',
  requireRole('admin', 'treasury', 'board_member', 'supervisor'),
  custodyController.getMyCustody,
);
router.get(
  '/:id/statement',
  requireRole('admin', 'treasury', 'board_member', 'supervisor'),
  validate({ params: idParamSchema, query: custodyStatementQuerySchema }),
  custodyController.getCustodyStatement,
);

export default router;
