import { Router } from 'express';
import { config } from '../config/env';
import * as authController from '../controllers/authController';
import { authMiddleware } from '../middlewares/authMiddleware';
import { createRateLimiter } from '../middlewares/rateLimitMiddleware';
import { validate } from '../middlewares/validateMiddleware';
import { changePasswordSchema, loginSchema } from '../validators/authValidators';

const router = Router();

export const loginRateLimiter = createRateLimiter({
  windowMs: config.authRateLimit.windowMs,
  maxAttempts: config.authRateLimit.maxAttempts,
  keyGenerator: (req) => {
    const ip = req.ip || req.socket.remoteAddress || 'unknown';
    const loginName =
      typeof req.body?.loginName === 'string' ? req.body.loginName.trim().toLowerCase() : '';
    return loginName ? `${ip}:${loginName}` : ip;
  },
});

router.post('/login', loginRateLimiter, validate({ body: loginSchema }), authController.login);
router.get('/me', authMiddleware, authController.me);
router.post(
  '/change-password',
  authMiddleware,
  validate({ body: changePasswordSchema }),
  authController.changePassword,
);

export default router;
