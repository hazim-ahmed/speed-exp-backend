import { Router } from 'express';
import * as custodyController from '../controllers/custodyController';
import { authMiddleware } from '../middlewares/authMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { idParamSchema } from '../validators/common';
import { createCustodySchema, custodyStatementQuerySchema } from '../validators/custodyValidators';

const router = Router();
router.use(authMiddleware);

router.post('/', validate({ body: createCustodySchema }), custodyController.createCustody);
router.get('/me', custodyController.getMyCustody);
router.get(
  '/:id/statement',
  validate({ params: idParamSchema, query: custodyStatementQuerySchema }),
  custodyController.getCustodyStatement,
);

export default router;
