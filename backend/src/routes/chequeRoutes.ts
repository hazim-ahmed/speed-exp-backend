import { Router } from 'express';
import * as chequeController from '../controllers/chequeController';
import { authMiddleware, requireRole } from '../middlewares/authMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { chequeEventInputSchema, listChequesQuerySchema } from '../validators/chequeValidators';
import { idParamSchema } from '../validators/common';

const router = Router();
router.use(authMiddleware);

router.get(
  '/',
  requireRole('admin', 'treasury', 'board_member'),
  validate({ query: listChequesQuerySchema }),
  chequeController.listCheques,
);
router.get(
  '/:id',
  requireRole('admin', 'treasury', 'board_member'),
  validate({ params: idParamSchema }),
  chequeController.getCheque,
);
router.post(
  '/:id/deliver',
  requireRole('admin', 'treasury'),
  validate({ params: idParamSchema, body: chequeEventInputSchema }),
  chequeController.deliverCheque,
);
router.post(
  '/:id/clear',
  requireRole('admin', 'treasury'),
  validate({ params: idParamSchema, body: chequeEventInputSchema }),
  chequeController.clearCheque,
);
router.post(
  '/:id/bounce',
  requireRole('admin', 'treasury'),
  validate({ params: idParamSchema, body: chequeEventInputSchema }),
  chequeController.bounceCheque,
);
router.post(
  '/:id/cancel',
  requireRole('admin', 'treasury'),
  validate({ params: idParamSchema, body: chequeEventInputSchema }),
  chequeController.cancelCheque,
);

export default router;
