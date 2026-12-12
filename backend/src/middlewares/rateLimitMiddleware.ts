import { NextFunction, Request, Response } from 'express';
import { AppError } from '../errors/AppError';
import { ErrorCodes } from '../errors/errorCodes';

interface RateLimitEntry {
  count: number;
  resetAt: number;
}

export interface RateLimiterOptions {
  windowMs: number;
  maxAttempts: number;
  keyGenerator?: (req: Request) => string;
  message?: string;
}

/**
 * Creates a fixed-window in-memory rate limiter middleware.
 * Suitable for protecting authentication endpoints from brute-force attempts.
 */
export function createRateLimiter(options: RateLimiterOptions) {
  const store = new Map<string, RateLimitEntry>();
  const windowMs = Math.max(1000, options.windowMs);
  const maxAttempts = Math.max(1, options.maxAttempts);

  const cleanupInterval = setInterval(() => {
    const now = Date.now();
    for (const [key, entry] of store.entries()) {
      if (entry.resetAt <= now) {
        store.delete(key);
      }
    }
  }, Math.min(windowMs, 60_000));
  cleanupInterval.unref?.();

  const middleware = (req: Request, res: Response, next: NextFunction): void => {
    const now = Date.now();
    const key = options.keyGenerator
      ? options.keyGenerator(req)
      : req.ip || req.socket.remoteAddress || 'unknown';

    let entry = store.get(key);
    if (!entry || entry.resetAt <= now) {
      entry = { count: 0, resetAt: now + windowMs };
      store.set(key, entry);
    }

    entry.count += 1;
    const remaining = Math.max(0, maxAttempts - entry.count);
    const retryAfterSec = Math.max(1, Math.ceil((entry.resetAt - now) / 1000));

    res.setHeader('X-RateLimit-Limit', String(maxAttempts));
    res.setHeader('X-RateLimit-Remaining', String(remaining));
    res.setHeader('X-RateLimit-Reset', String(Math.ceil(entry.resetAt / 1000)));

    if (entry.count > maxAttempts) {
      res.setHeader('Retry-After', String(retryAfterSec));
      throw new AppError(
        429,
        ErrorCodes.RATE_LIMITED,
        options.message || 'تم تجاوز الحد المسموح لمحاولات تسجيل الدخول، يرجى المحاولة لاحقاً',
        { retryAfterSeconds: retryAfterSec },
      );
    }

    next();
  };

  middleware.reset = () => store.clear();
  return middleware;
}
