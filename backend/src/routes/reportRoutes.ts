import { Router } from 'express';
import * as reportController from '../controllers/reportController';
import { authMiddleware } from '../middlewares/authMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { idParamSchema } from '../validators/common';
import {
  expensesReportQuerySchema,
  projectPnlQuerySchema,
} from '../validators/reportValidators';

const router = Router();
router.use(authMiddleware);

router.get(
  '/projects/:id/pnl',
  validate({ params: idParamSchema, query: projectPnlQuerySchema }),
  reportController.getProjectPnl,
);

router.get(
  '/projects/:id/pnl/excel',
  validate({ params: idParamSchema, query: projectPnlQuerySchema }),
  reportController.downloadProjectPnlExcel,
);

router.get(
  '/expenses',
  validate({ query: expensesReportQuerySchema }),
  reportController.getExpensesReport,
);

router.get(
  '/expenses/excel',
  validate({ query: expensesReportQuerySchema }),
  reportController.downloadExpensesExcel,
);

export default router;
