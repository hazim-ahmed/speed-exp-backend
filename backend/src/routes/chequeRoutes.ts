import { Router } from 'express';
import * as chequeController from '../controllers/chequeController';
import { authMiddleware } from '../middlewares/authMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { chequeEventInputSchema, listChequesQuerySchema } from '../validators/chequeValidators';
import { idParamSchema } from '../validators/common';

const router = Router();
router.use(authMiddleware);

router.get('/', validate({ query: listChequesQuerySchema }), chequeController.listCheques);
router.get('/:id', validate({ params: idParamSchema }), chequeController.getCheque);
router.post(
  '/:id/deliver',
  validate({ params: idParamSchema, body: chequeEventInputSchema }),
  chequeController.deliverCheque,
);
router.post(
  '/:id/clear',
  validate({ params: idParamSchema, body: chequeEventInputSchema }),
  chequeController.clearCheque,
);
router.post(
  '/:id/bounce',
  validate({ params: idParamSchema, body: chequeEventInputSchema }),
  chequeController.bounceCheque,
);
router.post(
  '/:id/cancel',
  validate({ params: idParamSchema, body: chequeEventInputSchema }),
  chequeController.cancelCheque,
);

export default router;
