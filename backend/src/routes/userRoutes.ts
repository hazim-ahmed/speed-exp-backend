import { Router } from 'express';
import * as userController from '../controllers/userController';
import { authMiddleware, requireRole } from '../middlewares/authMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { idParamSchema } from '../validators/common';
import {
  createUserSchema,
  listUsersQuerySchema,
  updateUserSchema,
} from '../validators/userValidators';

const router = Router();
router.use(authMiddleware);
router.use(requireRole('admin'));

router.get('/', validate({ query: listUsersQuerySchema }), userController.listUsers);
router.post('/', validate({ body: createUserSchema }), userController.createUser);
router.patch(
  '/:id',
  validate({ params: idParamSchema, body: updateUserSchema }),
  userController.updateUser,
);

export default router;
