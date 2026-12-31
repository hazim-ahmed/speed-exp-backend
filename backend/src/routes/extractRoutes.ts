import { Router } from 'express';
import * as extractController from '../controllers/extractController';
import { authMiddleware, requireRole } from '../middlewares/authMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { idParamSchema } from '../validators/common';
import {
  cancelExtractSchema,
  createExtractSchema,
  listExtractsQuerySchema,
  rejectExtractSchema,
} from '../validators/extractValidators';

const router = Router();
router.use(authMiddleware);

router.post(
  '/',
  requireRole('admin', 'treasury', 'supervisor'),
  validate({ body: createExtractSchema }),
  extractController.createExtract,
);

router.get(
  '/',
  requireRole('admin', 'treasury', 'supervisor', 'board_member'),
  validate({ query: listExtractsQuerySchema }),
  extractController.listExtracts,
);

router.get(
  '/:id',
  requireRole('admin', 'treasury', 'supervisor', 'board_member'),
  validate({ params: idParamSchema }),
  extractController.getExtract,
);

router.get(
  '/:id/pdf',
  requireRole('admin', 'treasury', 'supervisor', 'board_member'),
  validate({ params: idParamSchema }),
  extractController.printExtractPdf,
);

router.get(
  '/:id/html',
  requireRole('admin', 'treasury', 'supervisor', 'board_member'),
  validate({ params: idParamSchema }),
  extractController.printExtractHtml,
);

router.post(
  '/:id/cancel',
  requireRole('admin', 'treasury', 'supervisor'),
  validate({ params: idParamSchema, body: cancelExtractSchema }),
  extractController.cancelExtract,
);

router.delete(
  '/:id',
  requireRole('admin'),
  validate({ params: idParamSchema, body: cancelExtractSchema }),
  extractController.deleteExtract,
);

router.post(
  '/:id/reject',
  requireRole('admin', 'treasury'),
  validate({ params: idParamSchema, body: rejectExtractSchema }),
  extractController.rejectExtract,
);

export default router;
