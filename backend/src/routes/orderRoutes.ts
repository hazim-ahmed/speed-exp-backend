import { Router } from 'express';
import * as orderController from '../controllers/orderController';
import { authMiddleware, requireRole } from '../middlewares/authMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { idParamSchema } from '../validators/common';
import {
  approveOrderSchema,
  cancelOrderSchema,
  createOrderSchema,
  deliverOrderSchema,
  listOrdersQuerySchema,
  procurementOrderSchema,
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
  requireRole('admin', 'treasury', 'supervisor', 'board_member', 'contractor', 'guard', 'procurement'),
  validate({ query: listOrdersQuerySchema }),
  orderController.listOrders,
);

router.get(
  '/:id',
  requireRole('admin', 'treasury', 'supervisor', 'board_member', 'contractor', 'guard', 'procurement'),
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
  '/:id/deliver',
  requireRole('guard', 'admin', 'treasury', 'supervisor'),
  validate({ params: idParamSchema, body: deliverOrderSchema }),
  orderController.deliverOrder,
);

router.post(
  '/:id/procurement',
  requireRole('procurement', 'admin', 'treasury'),
  validate({ params: idParamSchema, body: procurementOrderSchema }),
  orderController.updateProcurement,
);

router.post(
  '/:id/cancel',
  requireRole('contractor', 'admin', 'treasury'),
  validate({ params: idParamSchema, body: cancelOrderSchema }),
  orderController.cancelOrder,
);

router.delete(
  '/:id',
  requireRole('admin'),
  validate({ params: idParamSchema, body: cancelOrderSchema.optional() }),
  orderController.deleteOrder,
);

export default router;
