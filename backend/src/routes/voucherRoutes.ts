import { Router } from 'express';
import * as voucherController from '../controllers/voucherController';
import { authMiddleware } from '../middlewares/authMiddleware';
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

router.post('/', validate({ body: createVoucherSchema }), voucherController.createDraftVoucher);
router.get('/', validate({ query: listVouchersQuerySchema }), voucherController.listVouchers);
router.get('/:id', validate({ params: idParamSchema }), voucherController.getVoucher);
router.put(
  '/:id',
  validate({ params: idParamSchema, body: updateVoucherSchema }),
  voucherController.updateDraftVoucher,
);
router.post(
  '/:id/cancel-draft',
  validate({ params: idParamSchema, body: cancelDraftSchema }),
  voucherController.cancelDraftVoucher,
);
router.post(
  '/:id/confirm',
  validate({ params: idParamSchema, body: confirmVoucherSchema }),
  voucherController.confirmVoucher,
);
router.post(
  '/:id/correct',
  validate({ params: idParamSchema, body: correctVoucherSchema }),
  voucherController.correctVoucher,
);
router.get('/:id/pdf', validate({ params: idParamSchema }), voucherController.printCashVoucherPdf);

export default router;
