import { Router } from 'express';
import * as voucherController from '../controllers/voucherController';
import { authMiddleware, requireRole } from '../middlewares/authMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { idParamSchema } from '../validators/common';
import {
  cancelDraftSchema,
  confirmVoucherSchema,
  correctVoucherSchema,
  createVoucherSchema,
  listVouchersQuerySchema,
  updateVoucherSchema,
} from '../validators/voucherValidators';

const router = Router();
router.use(authMiddleware);

router.post(
  '/',
  requireRole('admin', 'treasury', 'supervisor'),
  validate({ body: createVoucherSchema }),
  voucherController.createDraftVoucher,
);
router.get(
  '/',
  requireRole('admin', 'treasury', 'board_member', 'supervisor'),
  validate({ query: listVouchersQuerySchema }),
  voucherController.listVouchers,
);
router.get(
  '/:id',
  requireRole('admin', 'treasury', 'board_member', 'supervisor'),
  validate({ params: idParamSchema }),
  voucherController.getVoucher,
);
router.put(
  '/:id',
  requireRole('admin', 'treasury', 'supervisor'),
  validate({ params: idParamSchema, body: updateVoucherSchema }),
  voucherController.updateDraftVoucher,
);
router.post(
  '/:id/cancel-draft',
  requireRole('admin', 'treasury', 'supervisor'),
  validate({ params: idParamSchema, body: cancelDraftSchema }),
  voucherController.cancelDraftVoucher,
);
router.delete(
  '/:id',
  requireRole('admin'),
  validate({ params: idParamSchema, body: cancelDraftSchema }),
  voucherController.deleteVoucher,
);
router.post(
  '/:id/confirm',
  requireRole('admin', 'treasury', 'supervisor'),
  validate({ params: idParamSchema, body: confirmVoucherSchema }),
  voucherController.confirmVoucher,
);
router.post(
  '/:id/correct',
  requireRole('admin', 'treasury'),
  validate({ params: idParamSchema, body: correctVoucherSchema }),
  voucherController.correctVoucher,
);
router.get(
  '/:id/pdf',
  requireRole('admin', 'treasury', 'board_member', 'supervisor'),
  validate({ params: idParamSchema }),
  voucherController.printCashVoucherPdf,
);
router.get(
  '/:id/html',
  requireRole('admin', 'treasury', 'board_member', 'supervisor'),
  validate({ params: idParamSchema }),
  voucherController.printCashVoucherHtml,
);

export default router;
