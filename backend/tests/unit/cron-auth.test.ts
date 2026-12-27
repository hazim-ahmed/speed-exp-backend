import { Request } from 'express';
import { describe, expect, it } from 'vitest';
import { AppError } from '../../src/errors/AppError';
import { assertCronAuthorized, withCronLock } from '../../src/utils/cronAuth';

function mockReq(headers: Record<string, string> = {}): Request {
  const lower = Object.fromEntries(
    Object.entries(headers).map(([k, v]) => [k.toLowerCase(), v]),
  );
  return {
    ip: '127.0.0.1',
    get(name: string) {
      return lower[name.toLowerCase()];
    },
  } as unknown as Request;
}

describe('Cron authorization and execution lock (P0 hardening)', () => {
  it('fails closed with 503 when CRON_SECRET is not configured', () => {
    expect(() =>
      assertCronAuthorized(mockReq(), 'backup', 'unauthorized', ''),
    ).toThrowError(AppError);

    try {
      assertCronAuthorized(mockReq(), 'backup', 'unauthorized', '');
    } catch (err) {
      expect(err).toBeInstanceOf(AppError);
      expect((err as AppError).statusCode).toBe(503);
    }
  });

  it('rejects requests with missing or invalid secret with 401', () => {
    const secret = 'super-secret-cron-token-32-chars-min';
    expect(() =>
      assertCronAuthorized(mockReq(), 'alerts', 'unauthorized', secret),
    ).toThrowError(AppError);

    try {
      assertCronAuthorized(
        mockReq({ authorization: 'Bearer wrong-token' }),
        'alerts',
        'unauthorized',
        secret,
      );
    } catch (err) {
      expect(err).toBeInstanceOf(AppError);
      expect((err as AppError).statusCode).toBe(401);
    }
  });

  it('allows requests with matching Bearer or x-cron-secret header', () => {
    const secret = 'super-secret-cron-token-32-chars-min';
    expect(() =>
      assertCronAuthorized(
        mockReq({ authorization: `Bearer ${secret}` }),
        'backup',
        'unauthorized',
        secret,
      ),
    ).not.toThrow();

    expect(() =>
      assertCronAuthorized(
        mockReq({ 'x-cron-secret': secret }),
        'alerts',
        'unauthorized',
        secret,
      ),
    ).not.toThrow();
  });

  it('prevents overlapping runs of the same cron job and releases lock on completion', async () => {
    let releaseFirst!: () => void;
    const firstDone = new Promise<void>((resolve) => {
      releaseFirst = resolve;
    });

    const firstRun = withCronLock('test-job', async () => {
      await firstDone;
      return 'ok';
    });

    await expect(
      withCronLock('test-job', async () => 'second'),
    ).rejects.toMatchObject({ statusCode: 409 });

    releaseFirst();
    await expect(firstRun).resolves.toBe('ok');

    // Lock is released after completion
    await expect(
      withCronLock('test-job', async () => 'third'),
    ).resolves.toBe('third');
  });
});
