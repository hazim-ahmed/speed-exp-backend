import { Router } from 'express';
import * as projectController from '../controllers/projectController';
import * as reportController from '../controllers/reportController';
import { authMiddleware } from '../middlewares/authMiddleware';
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

router.post('/', validate({ body: createProjectSchema }), projectController.createProject);
router.get('/', validate({ query: listProjectsQuerySchema }), projectController.listProjects);
router.get('/:id', validate({ params: idParamSchema }), projectController.getProject);
router.patch(
  '/:id',
  validate({ params: idParamSchema, body: updateProjectSchema }),
  projectController.updateProject,
);

router.post(
  '/:id/revenues',
  validate({ params: idParamSchema, body: createRevenueSchema }),
  reportController.createProjectRevenue,
);
router.get('/:id/revenues', validate({ params: idParamSchema }), reportController.listProjectRevenues);

router.post(
  '/:id/costs',
  validate({ params: idParamSchema, body: createCostEntrySchema }),
  reportController.createProjectCostEntry,
);
router.get('/:id/costs', validate({ params: idParamSchema }), reportController.listProjectCostEntries);

export default router;
