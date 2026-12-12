import { Router } from 'express';
import * as authController from '../controllers/authController';
import { authMiddleware } from '../middlewares/authMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { changePasswordSchema, loginSchema } from '../validators/authValidators';

const router = Router();

router.post('/login', validate({ body: loginSchema }), authController.login);
router.get('/me', authMiddleware, authController.me);
router.post(
  '/change-password',
  authMiddleware,
  validate({ body: changePasswordSchema }),
  authController.changePassword,
);

export default router;
