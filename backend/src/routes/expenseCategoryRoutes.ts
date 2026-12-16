import { Router } from 'express';
import * as projectController from '../controllers/projectController';
import { authMiddleware, requireRole } from '../middlewares/authMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { idParamSchema } from '../validators/common';
import {
  createExpenseCategorySchema,
  updateExpenseCategorySchema,
} from '../validators/projectValidators';

const router = Router();
router.use(authMiddleware);

router.post(
  '/',
  requireRole('admin', 'treasury'),
  validate({ body: createExpenseCategorySchema }),
  projectController.createExpenseCategory,
);
router.get(
  '/',
  requireRole('admin', 'treasury', 'board_member', 'supervisor'),
  projectController.listExpenseCategories,
);
router.patch(
  '/:id',
  requireRole('admin', 'treasury'),
  validate({ params: idParamSchema, body: updateExpenseCategorySchema }),
  projectController.updateExpenseCategory,
);

export default router;
