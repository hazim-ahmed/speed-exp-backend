import { Router } from 'express';
import * as projectController from '../controllers/projectController';
import { authMiddleware } from '../middlewares/authMiddleware';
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
  validate({ body: createExpenseCategorySchema }),
  projectController.createExpenseCategory,
);
router.get('/', projectController.listExpenseCategories);
router.patch(
  '/:id',
  validate({ params: idParamSchema, body: updateExpenseCategorySchema }),
  projectController.updateExpenseCategory,
);

export default router;
