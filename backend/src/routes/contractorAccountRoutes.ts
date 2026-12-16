import { Router } from 'express';
import * as contractorController from '../controllers/contractorController';
import { authMiddleware } from '../middlewares/authMiddleware';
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
  validate({ body: createContractorAccountSchema }),
  contractorController.createContractorAccount,
);
router.get(
  '/:id/statement',
  validate({ params: idParamSchema, query: contractorStatementQuerySchema }),
  contractorController.getContractorAccountStatement,
);
router.get(
  '/:id/pdf',
  validate({ params: idParamSchema, query: contractorStatementQuerySchema }),
  contractorController.printContractorAccountPdf,
);
router.post(
  '/:id/adjustments',
  validate({ params: idParamSchema, body: createAdjustmentSchema }),
  contractorController.addContractorAccountAdjustment,
);

export default router;
