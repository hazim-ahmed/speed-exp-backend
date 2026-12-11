import { Router } from 'express';
import * as bankController from '../controllers/bankController';
import { authMiddleware } from '../middlewares/authMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { bankStatementQuerySchema, createBankAccountSchema } from '../validators/bankValidators';
import { idParamSchema } from '../validators/common';

const router = Router();
router.use(authMiddleware);

router.post('/', validate({ body: createBankAccountSchema }), bankController.createBankAccount);
router.get('/', bankController.listBankAccounts);
router.get(
  '/:id/statement',
  validate({ params: idParamSchema, query: bankStatementQuerySchema }),
  bankController.getBankStatement,
);

export default router;
