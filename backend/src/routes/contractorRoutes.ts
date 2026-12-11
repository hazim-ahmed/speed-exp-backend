import { Router } from 'express';
import * as contractorController from '../controllers/contractorController';
import { authMiddleware } from '../middlewares/authMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { idParamSchema } from '../validators/common';
import { createContractorSchema, updateContractorSchema } from '../validators/contractorValidators';

const router = Router();
router.use(authMiddleware);

router.post('/', validate({ body: createContractorSchema }), contractorController.createContractor);
router.get('/', contractorController.listContractors);
router.get('/:id', validate({ params: idParamSchema }), contractorController.getContractor);
router.patch(
  '/:id',
  validate({ params: idParamSchema, body: updateContractorSchema }),
  contractorController.updateContractor,
);

export default router;
