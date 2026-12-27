import crypto from 'crypto';
import { Request } from 'express';
import { QueryTypes, Transaction } from 'sequelize';
import { sequelize } from '../config/database';
import { AppError } from '../errors/AppError';
import { ErrorCodes } from '../errors/errorCodes';
import { IdempotencyKey } from '../models';

export function canonicalizeJson(value: unknown): unknown {
  if (Array.isArray(value)) {
    return value.map(canonicalizeJson);
  }
  if (value !== null && typeof value === 'object') {
    const sorted: Record<string, unknown> = {};
    for (const key of Object.keys(value as Record<string, unknown>).sort()) {
      sorted[key] = canonicalizeJson((value as Record<string, unknown>)[key]);
    }
    return sorted;
  }
  return value;
}

export function hashCanonicalPayload(payload: unknown): string {
  return crypto
    .createHash('sha256')
    .update(JSON.stringify(canonicalizeJson(payload ?? {})), 'utf8')
    .digest('hex');
}

function lockKeyForIdempotency(userId: number, scope: string, key: string): number {
  const hash = crypto
    .createHash('sha256')
    .update(`bunyan:idem:${userId}:${scope}:${key}`, 'utf8')
    .digest();
  return hash.readInt32BE(0) & 0x7fffffff;
}

export function extractIdempotencyKey(req: Request): string | null {
  const raw = req.get('idempotency-key')?.trim();
  if (!raw) return null;
  if (raw.length < 4 || raw.length > 120) {
    throw AppError.badRequest(
      ErrorCodes.VALIDATION_ERROR,
      'قيمة ترويسة Idempotency-Key يجب أن تكون بين 4 و120 حرفًا',
    );
  }
  return raw;
}

/**
 * Executes a mutating business operation and persists its idempotency record
 * inside a SINGLE PostgreSQL transaction, serialized per (userId, scope, key)
 * via `pg_advisory_xact_lock`.
 *
 * Guarantees:
 * - Atomic commit/rollback of both business state and idempotency record.
 * - Zero stuck `in_progress` rows on process crash or client disconnect.
 * - Zero split-brain on response persistence failure.
 * - Concurrent duplicate requests serialize cleanly and receive the original
 *   committed response (or 409 Conflict if canonical normalized payloads differ).
 */
export async function runIdempotentTransaction<T>(options: {
  userId: number;
  scope: string;
  idempotencyKey?: string | null;
  normalizedPayload: unknown;
  statusCode?: number;
  work: (transaction: Transaction) => Promise<T>;
}): Promise<{ data: T; statusCode: number; replayed: boolean }> {
  const statusCode = options.statusCode ?? 201;
  const key = options.idempotencyKey?.trim() || null;

  return sequelize.transaction(async (transaction) => {
    if (!key) {
      const data = await options.work(transaction);
      return { data, statusCode, replayed: false };
    }

    const lockId = lockKeyForIdempotency(options.userId, options.scope, key);
    await sequelize.query('SELECT pg_advisory_xact_lock(73422, :lockId)', {
      replacements: { lockId },
      type: QueryTypes.SELECT,
      transaction,
    });

    const requestHash = hashCanonicalPayload(options.normalizedPayload);
    const existing = await IdempotencyKey.findOne({
      where: {
        user_id: options.userId,
        scope: options.scope,
        idempotency_key: key,
      },
      transaction,
    });

    if (existing) {
      if (existing.request_hash !== requestHash) {
        throw AppError.conflict(
          ErrorCodes.CONFLICT,
          'مفتاح منع التكرار (Idempotency-Key) مستخدم مسبقًا لطلب ببيانات مختلفة',
        );
      }
      const cachedBody = existing.response_body ?? {};
      const cachedData = ('data' in cachedBody ? cachedBody.data : cachedBody) as T;
      return {
        data: cachedData,
        statusCode: existing.response_status ?? statusCode,
        replayed: true,
      };
    }

    const data = await options.work(transaction);
    const snapshotBody = JSON.parse(
      JSON.stringify({ success: true, data }),
    ) as Record<string, unknown>;

    await IdempotencyKey.create(
      {
        user_id: options.userId,
        scope: options.scope,
        idempotency_key: key,
        request_hash: requestHash,
        state: 'completed',
        response_status: statusCode,
        response_body: snapshotBody,
      },
      { transaction },
    );

    return { data, statusCode, replayed: false };
  });
}
