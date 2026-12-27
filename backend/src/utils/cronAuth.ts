import crypto from 'crypto';
import { Request } from 'express';
import { QueryTypes } from 'sequelize';
import { sequelize } from '../config/database';
import { config } from '../config/env';
import { logger } from '../config/logger';
import { AppError } from '../errors/AppError';
import { ErrorCodes } from '../errors/errorCodes';

const activeCronJobs = new Set<string>();

function cronLockIdForJob(jobName: string): number {
  const hash = crypto.createHash('sha256').update(`bunyan:cron:${jobName}`).digest();
  // Positive signed 32-bit integer for pg_try_advisory_lock(int, int)
  return hash.readInt32BE(0) & 0x7fffffff;
}

function safeEqualSecret(candidate: string, expected: string): boolean {
  if (!candidate || !expected) return false;
  const candidateBuf = Buffer.from(candidate, 'utf8');
  const expectedBuf = Buffer.from(expected, 'utf8');
  if (candidateBuf.length !== expectedBuf.length) {
    return false;
  }
  return crypto.timingSafeEqual(candidateBuf, expectedBuf);
}

/**
 * Fail-closed authorization guard for public cron endpoints.
 * Requires CRON_SECRET to be configured in all environments and compares
 * Authorization Bearer or x-cron-secret headers in constant time.
 */
export function assertCronAuthorized(
  req: Request,
  jobName: string,
  unauthorizedMessage: string,
  secretOverride?: string,
): void {
  const secret = (secretOverride ?? config.cronSecret ?? process.env.CRON_SECRET ?? '').trim();
  if (!secret) {
    logger.warn({ jobName, ip: req.ip }, 'Rejected cron invocation: CRON_SECRET is not configured');
    throw new AppError(
      503,
      ErrorCodes.SERVICE_UNAVAILABLE ?? 'CRON_NOT_CONFIGURED',
      'واجهة المهام المجدولة غير مفعّلة لعدم ضبط CRON_SECRET',
    );
  }

  const authHeader = req.get('authorization') ?? '';
  const xCronSecret = (req.get('x-cron-secret') ?? '').trim();
  const bearer = authHeader.startsWith('Bearer ') ? authHeader.slice(7).trim() : '';

  const isAuthorized =
    safeEqualSecret(bearer, secret) || safeEqualSecret(xCronSecret, secret);

  if (!isAuthorized) {
    logger.warn({ jobName, ip: req.ip }, 'Rejected unauthorized cron invocation');
    throw AppError.unauthorized(unauthorizedMessage);
  }
}

/**
 * Mutual exclusion lock across both the local process and distributed
 * PostgreSQL instances (via session-pinned pg_try_advisory_xact_lock) so
 * overlapping cron triggers cannot run concurrently and locks are guaranteed
 * to be released on the exact same DB connection (even on crash/disconnect).
 */
export async function withCronLock<T>(
  jobName: string,
  task: () => Promise<T>,
): Promise<T> {
  if (activeCronJobs.has(jobName)) {
    throw AppError.conflict(
      ErrorCodes.CONFLICT,
      'المهمة المجدولة قيد التشغيل بالفعل، يرجى المحاولة لاحقًا',
    );
  }
  activeCronJobs.add(jobName);

  const lockId = cronLockIdForJob(jobName);

  try {
    let lockTx: Awaited<ReturnType<typeof sequelize.transaction>> | null = null;
    try {
      lockTx = await sequelize.transaction();
      const rows = await sequelize.query<{ locked: boolean }>(
        'SELECT pg_try_advisory_xact_lock(73421, :lockId) AS locked',
        {
          replacements: { lockId },
          type: QueryTypes.SELECT,
          transaction: lockTx,
        },
      );
      if (!rows[0]?.locked) {
        await lockTx.rollback().catch(() => {});
        lockTx = null;
        throw AppError.conflict(
          ErrorCodes.CONFLICT,
          'المهمة المجدولة قيد التشغيل بالفعل على نسخة أخرى، يرجى المحاولة لاحقًا',
        );
      }
    } catch (err) {
      if (lockTx) {
        await lockTx.rollback().catch(() => {});
        lockTx = null;
      }
      if (err instanceof AppError) throw err;
      if (config.nodeEnv !== 'test') {
        logger.error({ jobName, err }, 'Failed to acquire distributed cron advisory lock');
        throw new AppError(
          503,
          ErrorCodes.SERVICE_UNAVAILABLE,
          'تعذر تأمين قفل التشغيل الموزع للمهمة المجدولة',
        );
      }
      // Only allow local-only lock fallback in unit tests without a live DB
      logger.warn({ jobName }, 'Using local cron lock fallback in test environment');
    }

    try {
      const result = await task();
      if (lockTx) {
        await lockTx.commit();
        lockTx = null;
      }
      return result;
    } catch (taskErr) {
      if (lockTx) {
        await lockTx.rollback().catch(() => {});
        lockTx = null;
      }
      throw taskErr;
    }
  } finally {
    activeCronJobs.delete(jobName);
  }
}
