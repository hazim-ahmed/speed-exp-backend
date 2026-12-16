import { Router } from 'express';
import * as projectController from '../controllers/projectController';
import * as reportController from '../controllers/reportController';
import { authMiddleware, requireRole } from '../middlewares/authMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { idParamSchema } from '../validators/common';
import {
  createProjectSchema,
  listProjectsQuerySchema,
  updateProjectSchema,
} from '../validators/projectValidators';
import { createCostEntrySchema, createRevenueSchema } from '../validators/reportValidators';

const router = Router();
router.use(authMiddleware);

router.post(
  '/',
  requireRole('admin', 'treasury'),
  validate({ body: createProjectSchema }),
  projectController.createProject,
);
router.get(
  '/',
  requireRole('admin', 'treasury', 'board_member', 'supervisor'),
  validate({ query: listProjectsQuerySchema }),
  projectController.listProjects,
);
router.get(
  '/:id',
  requireRole('admin', 'treasury', 'board_member', 'supervisor'),
  validate({ params: idParamSchema }),
  projectController.getProject,
);
router.patch(
  '/:id',
  requireRole('admin', 'treasury'),
  validate({ params: idParamSchema, body: updateProjectSchema }),
  projectController.updateProject,
);

router.post(
  '/:id/revenues',
  requireRole('admin', 'treasury'),
  validate({ params: idParamSchema, body: createRevenueSchema }),
  reportController.createProjectRevenue,
);
router.get(
  '/:id/revenues',
  requireRole('admin', 'treasury', 'board_member'),
  validate({ params: idParamSchema }),
  reportController.listProjectRevenues,
);

router.post(
  '/:id/costs',
  requireRole('admin', 'treasury'),
  validate({ params: idParamSchema, body: createCostEntrySchema }),
  reportController.createProjectCostEntry,
);
router.get(
  '/:id/costs',
  requireRole('admin', 'treasury', 'board_member'),
  validate({ params: idParamSchema }),
  reportController.listProjectCostEntries,
);

export default router;
