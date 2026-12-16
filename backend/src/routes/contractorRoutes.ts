import { Router } from 'express';
import * as contractorController from '../controllers/contractorController';
import { authMiddleware, requireRole } from '../middlewares/authMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { idParamSchema } from '../validators/common';
import { createContractorSchema, updateContractorSchema } from '../validators/contractorValidators';

const router = Router();
router.use(authMiddleware);

router.post(
  '/',
  requireRole('admin', 'treasury'),
  validate({ body: createContractorSchema }),
  contractorController.createContractor,
);
router.get(
  '/',
  requireRole('admin', 'treasury', 'board_member', 'supervisor'),
  contractorController.listContractors,
);
router.get(
  '/:id',
  requireRole('admin', 'treasury', 'board_member', 'supervisor'),
  validate({ params: idParamSchema }),
  contractorController.getContractor,
);
router.patch(
  '/:id',
  requireRole('admin', 'treasury'),
  validate({ params: idParamSchema, body: updateContractorSchema }),
  contractorController.updateContractor,
);

export default router;
