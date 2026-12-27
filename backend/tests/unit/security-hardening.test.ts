import { Request } from 'express';
import { describe, expect, it } from 'vitest';
import { AppError } from '../../src/errors/AppError';
import { extractIdempotencyKey, hashCanonicalPayload } from '../../src/utils/idempotency';
import { dateOnlySchema } from '../../src/validators/common';

describe('Security hardening unit tests', () => {
  it('dateOnlySchema rejects impossible calendar dates and accepts valid leap dates', () => {
    expect(dateOnlySchema.safeParse('2026-02-31').success).toBe(false);
    expect(dateOnlySchema.safeParse('2026-04-31').success).toBe(false);
    expect(dateOnlySchema.safeParse('2025-02-29').success).toBe(false);
    expect(dateOnlySchema.safeParse('2026-13-01').success).toBe(false);

    expect(dateOnlySchema.safeParse('2024-02-29').success).toBe(true);
    expect(dateOnlySchema.safeParse('2026-12-26').success).toBe(true);
  });

  it('hashCanonicalPayload produces identical hashes regardless of nested key order', () => {
    const a = {
      amount: '100.00',
      lines: [
        { projectId: 1, amount: '100.00', description: 'test' },
      ],
      paymentMethod: 'cash',
    };
    const b = {
      paymentMethod: 'cash',
      amount: '100.00',
      lines: [
        { description: 'test', amount: '100.00', projectId: 1 },
      ],
    };
    const c = {
      ...b,
      amount: '200.00',
    };

    expect(hashCanonicalPayload(a)).toBe(hashCanonicalPayload(b));
    expect(hashCanonicalPayload(a)).not.toBe(hashCanonicalPayload(c));
  });

  it('extractIdempotencyKey accepts valid header, returns null when absent, and rejects short keys', () => {
    const makeReq = (val?: string) =>
      ({
        get: (h: string) => (h.toLowerCase() === 'idempotency-key' ? val : undefined),
      }) as unknown as Request;

    expect(extractIdempotencyKey(makeReq())).toBeNull();
    expect(extractIdempotencyKey(makeReq('offline-voucher-12345'))).toBe('offline-voucher-12345');
    expect(() => extractIdempotencyKey(makeReq('ab'))).toThrowError(AppError);
  });
});
