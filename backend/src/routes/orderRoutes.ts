import { Router } from 'express';
import * as orderController from '../controllers/orderController';
import { authMiddleware, requireRole } from '../middlewares/authMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { idParamSchema } from '../validators/common';
import {
  approveOrderSchema,
  createOrderSchema,
  listOrdersQuerySchema,
  rejectOrderSchema,
  updateOrderSchema,
} from '../validators/orderValidators';

const router = Router();
router.use(authMiddleware);

router.get(
  '/my-projects',
  requireRole('contractor'),
  orderController.listMyProjects,
);

router.get(
  '/',
  requireRole('admin', 'treasury', 'supervisor', 'board_member', 'contractor'),
  validate({ query: listOrdersQuerySchema }),
  orderController.listOrders,
);

router.get(
  '/:id',
  requireRole('admin', 'treasury', 'supervisor', 'board_member', 'contractor'),
  validate({ params: idParamSchema }),
  orderController.getOrder,
);

router.post(
  '/',
  requireRole('contractor', 'admin', 'treasury'),
  validate({ body: createOrderSchema }),
  orderController.createOrder,
);

router.patch(
  '/:id',
  requireRole('supervisor', 'admin', 'treasury'),
  validate({ params: idParamSchema, body: updateOrderSchema }),
  orderController.updateOrder,
);

router.post(
  '/:id/approve',
  requireRole('supervisor', 'admin', 'treasury'),
  validate({ params: idParamSchema, body: approveOrderSchema }),
  orderController.approveOrder,
);

router.post(
  '/:id/reject',
  requireRole('supervisor', 'admin', 'treasury'),
  validate({ params: idParamSchema, body: rejectOrderSchema }),
  orderController.rejectOrder,
);

router.post(
  '/:id/cancel',
  requireRole('contractor', 'admin', 'treasury'),
  validate({ params: idParamSchema }),
  orderController.cancelOrder,
);

export default router;
