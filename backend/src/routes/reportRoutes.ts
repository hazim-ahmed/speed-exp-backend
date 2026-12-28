import { Router } from 'express';
import * as reportController from '../controllers/reportController';
import { authMiddleware, requireRole } from '../middlewares/authMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { idParamSchema } from '../validators/common';
import {
  expensesReportQuerySchema,
  projectCategoryParamsSchema,
  projectPnlQuerySchema,
} from '../validators/reportValidators';

const router = Router();
router.use(authMiddleware);

router.get(
  '/executive-overview',
  requireRole('admin', 'treasury', 'board_member'),
  validate({ query: projectPnlQuerySchema }),
  reportController.getExecutiveOverview,
);

router.get(
  '/projects/:id/pnl',
  requireRole('admin', 'treasury', 'board_member'),
  validate({ params: idParamSchema, query: projectPnlQuerySchema }),
  reportController.getProjectPnl,
);

router.get(
  '/projects/:id/pnl/excel',
  requireRole('admin', 'treasury', 'board_member'),
  validate({ params: idParamSchema, query: projectPnlQuerySchema }),
  reportController.downloadProjectPnlExcel,
);

router.get(
  '/projects/:id/categories/:categoryId',
  requireRole('admin', 'treasury', 'board_member'),
  validate({ params: projectCategoryParamsSchema, query: projectPnlQuerySchema }),
  reportController.getProjectCategoryBreakdownDetail,
);

router.get(
  '/expenses',
  requireRole('admin', 'treasury', 'board_member'),
  validate({ query: expensesReportQuerySchema }),
  reportController.getExpensesReport,
);

router.get(
  '/expenses/excel',
  requireRole('admin', 'treasury', 'board_member'),
  validate({ query: expensesReportQuerySchema }),
  reportController.downloadExpensesExcel,
);

export default router;
