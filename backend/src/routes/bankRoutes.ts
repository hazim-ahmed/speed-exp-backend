import { Router } from 'express';
import * as bankController from '../controllers/bankController';
import { authMiddleware, requireRole } from '../middlewares/authMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { bankStatementQuerySchema, createBankAccountSchema } from '../validators/bankValidators';
import { idParamSchema } from '../validators/common';

const router = Router();
router.use(authMiddleware);

router.post(
  '/',
  requireRole('admin', 'treasury'),
  validate({ body: createBankAccountSchema }),
  bankController.createBankAccount,
);
router.get('/', requireRole('admin', 'treasury', 'board_member'), bankController.listBankAccounts);
router.get(
  '/:id/statement',
  requireRole('admin', 'treasury', 'board_member'),
  validate({ params: idParamSchema, query: bankStatementQuerySchema }),
  bankController.getBankStatement,
);

export default router;
