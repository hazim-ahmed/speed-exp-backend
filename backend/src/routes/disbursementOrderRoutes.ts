import { singleAttachmentUpload } from '../middlewares/uploadMiddleware';
import { Router } from 'express';
import * as disbursementOrderController from '../controllers/disbursementOrderController';
import { authMiddleware, requireRole } from '../middlewares/authMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { idParamSchema } from '../validators/common';
import {
  cancelDisbursementOrderSchema,
  createDisbursementOrderSchema,
  listDisbursementOrdersQuerySchema,
  payDisbursementOrderSchema,
  rejectDisbursementOrderSchema,
} from '../validators/disbursementOrderValidators';

const router = Router();
router.use(authMiddleware);

router.get(
  '/',
  validate({ query: listDisbursementOrdersQuerySchema }),
  disbursementOrderController.listDisbursementOrders,
);

router.get(
  '/:id',
  validate({ params: idParamSchema }),
  disbursementOrderController.getDisbursementOrder,
);

router.post(
  '/',
  validate({ body: createDisbursementOrderSchema }),
  disbursementOrderController.createDisbursementOrder,
);

router.post(
  '/:id/pay',
  requireRole('admin', 'treasury'),
  singleAttachmentUpload(),
  validate({ params: idParamSchema, body: payDisbursementOrderSchema }),
  disbursementOrderController.payDisbursementOrder,
);

router.post(
  '/:id/reject',
  requireRole('admin', 'treasury'),
  validate({ params: idParamSchema, body: rejectDisbursementOrderSchema }),
  disbursementOrderController.rejectDisbursementOrder,
);

router.post(
  '/:id/cancel',
  validate({ params: idParamSchema, body: cancelDisbursementOrderSchema }),
  disbursementOrderController.cancelDisbursementOrder,
);

export default router;
