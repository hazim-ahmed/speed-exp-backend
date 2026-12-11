import { Router } from 'express';
import * as reportController from '../controllers/reportController';
import { authMiddleware } from '../middlewares/authMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { idParamSchema } from '../validators/common';
import { projectPnlQuerySchema } from '../validators/reportValidators';

const router = Router();
router.use(authMiddleware);

router.get(
  '/projects/:id/pnl',
  validate({ params: idParamSchema, query: projectPnlQuerySchema }),
  reportController.getProjectPnl,
);

export default router;
