import { Router } from 'express';
import * as contractorController from '../controllers/contractorController';
import { authMiddleware, requireRole } from '../middlewares/authMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { idParamSchema } from '../validators/common';
import {
  contractorStatementQuerySchema,
  createAdjustmentSchema,
  createContractorAccountSchema,
} from '../validators/contractorValidators';

const router = Router();
router.use(authMiddleware);

router.post(
  '/',
  requireRole('admin', 'treasury'),
  validate({ body: createContractorAccountSchema }),
  contractorController.createContractorAccount,
);
router.get(
  '/:id/statement',
  requireRole('admin', 'treasury', 'board_member', 'supervisor'),
  validate({ params: idParamSchema, query: contractorStatementQuerySchema }),
  contractorController.getContractorAccountStatement,
);
router.get(
  '/:id/pdf',
  requireRole('admin', 'treasury', 'board_member', 'supervisor'),
  validate({ params: idParamSchema, query: contractorStatementQuerySchema }),
  contractorController.printContractorAccountPdf,
);
router.get(
  '/:id/html',
  requireRole('admin', 'treasury', 'board_member', 'supervisor'),
  validate({ params: idParamSchema, query: contractorStatementQuerySchema }),
  contractorController.printContractorAccountHtml,
);
router.post(
  '/:id/adjustments',
  requireRole('admin', 'treasury'),
  validate({ params: idParamSchema, body: createAdjustmentSchema }),
  contractorController.addContractorAccountAdjustment,
);

export default router;
