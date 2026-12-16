import fs from 'fs/promises';
import os from 'os';
import path from 'path';
import { Request, Response } from 'express';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { config } from '../../src/config/env';
import { AppError } from '../../src/errors/AppError';
import { ErrorCodes } from '../../src/errors/errorCodes';
import { requireRole } from '../../src/middlewares/authMiddleware';
import { createRateLimiter } from '../../src/middlewares/rateLimitMiddleware';
import { Attachment, CashCustody, Voucher } from '../../src/models';
import { uploadAttachment } from '../../src/services/attachmentService';
import { getCustodyStatement } from '../../src/services/custodyService';
import { createContractorAccountSchema } from '../../src/validators/contractorValidators';

function createMockRes() {
  const headers: Record<string, string> = {};
  return {
    headers,
    setHeader(name: string, value: string) {
      headers[name] = value;
    },
  } as unknown as Response & { headers: Record<string, string> };
}

describe('Backend Hardening & Report Priorities Unit Tests', () => {
  afterEach(() => {
    vi.restoreAllMocks();
  });

  it('rate limiter enforces maxAttempts and sets rate limit headers', () => {
    const limiter = createRateLimiter({ windowMs: 60_000, maxAttempts: 2 });
    const req = { ip: '127.0.0.1', socket: { remoteAddress: '127.0.0.1' } } as Request;
    const next = vi.fn();

    const res1 = createMockRes();
    limiter(req, res1, next);
    expect(next).toHaveBeenCalledTimes(1);
    expect(res1.headers['X-RateLimit-Remaining']).toBe('1');

    const res2 = createMockRes();
    limiter(req, res2, next);
    expect(next).toHaveBeenCalledTimes(2);
    expect(res2.headers['X-RateLimit-Remaining']).toBe('0');

    const res3 = createMockRes();
    expect(() => limiter(req, res3, next)).toThrowError(AppError);
    try {
      limiter(req, res3, next);
    } catch (err) {
      const appErr = err as AppError;
      expect(appErr.statusCode).toBe(429);
      expect(appErr.code).toBe(ErrorCodes.RATE_LIMITED);
      expect(res3.headers['Retry-After']).toBeDefined();
    }

    limiter.reset();
  });

  it('requireRole allows authorized roles and rejects unauthorized ones', () => {
    const guard = requireRole('admin', 'accountant');
    const next = vi.fn();
    const res = createMockRes();

    guard(
      { user: { id: 1, loginName: 'a', fullName: 'A', role: 'accountant' } } as Request,
      res,
      next,
    );
    expect(next).toHaveBeenCalledTimes(1);

    expect(() =>
      guard(
        { user: { id: 2, loginName: 'v', fullName: 'V', role: 'viewer' } } as Request,
        res,
        next,
      ),
    ).toThrowError(AppError);

    try {
      guard(
        { user: { id: 2, loginName: 'v', fullName: 'V', role: 'viewer' } } as Request,
        res,
        next,
      );
    } catch (err) {
      expect((err as AppError).statusCode).toBe(403);
      expect((err as AppError).code).toBe(ErrorCodes.FORBIDDEN);
    }
  });

  it('uploadAttachment cleans up orphan disk file if DB persistence fails', async () => {
    const tempDir = await fs.mkdtemp(path.join(os.tmpdir(), 'speed-exp-attach-'));
    const originalDir = config.storage.dir;
    config.storage.dir = tempDir;

    try {
      vi.spyOn(Voucher, 'findByPk').mockResolvedValue({ id: 1 } as unknown as Voucher);
      vi.spyOn(Attachment, 'create').mockRejectedValue(new Error('DB write failed'));

      const pdfBuffer = Buffer.from('%PDF-1.4\n%test', 'ascii');
      await expect(
        uploadAttachment({
          file: {
            originalname: 'test.pdf',
            mimetype: 'application/pdf',
            size: pdfBuffer.length,
            buffer: pdfBuffer,
          } as Express.Multer.File,
          voucherId: 1,
          attachmentType: 'invoice',
          uploadedBy: 1,
        }),
      ).rejects.toThrow('DB write failed');

      const files = await fs.readdir(tempDir);
      expect(files).toHaveLength(0);
    } finally {
      config.storage.dir = originalDir;
      await fs.rm(tempDir, { recursive: true, force: true });
    }
  });

  it('contractor account validator accepts openingPaidAmount and rejects negative values', () => {
    const valid = createContractorAccountSchema.safeParse({
      contractorId: 1,
      projectId: 2,
      originalAgreedAmount: '50000.00',
      openingPaidAmount: '12500.00',
      openingPaidNote: 'دفعة سابقة قبل الترحيل',
      openingPaidAsOf: '2026-01-01',
      agreedOn: '2026-01-01',
      workDescription: 'أعمال عظم',
    });
    expect(valid.success).toBe(true);

    const invalid = createContractorAccountSchema.safeParse({
      contractorId: 1,
      projectId: 2,
      originalAgreedAmount: '50000.00',
      openingPaidAmount: '-100.00',
      agreedOn: '2026-01-01',
      workDescription: 'أعمال عظم',
    });
    expect(invalid.success).toBe(false);
  });

  it('requireRole enforces RBAC for admin, treasury, board_member, and supervisor', () => {
    const res = createMockRes();
    const mutationGuard = requireRole('admin', 'treasury');
    const voucherWriteGuard = requireRole('admin', 'treasury', 'supervisor');
    const readGuard = requireRole('admin', 'treasury', 'board_member');

    // admin & treasury allowed everywhere
    const nextAdmin = vi.fn();
    mutationGuard(
      { user: { id: 1, loginName: 'admin', fullName: 'Admin', role: 'admin' } } as Request,
      res,
      nextAdmin,
    );
    expect(nextAdmin).toHaveBeenCalledTimes(1);

    const nextTreasury = vi.fn();
    mutationGuard(
      { user: { id: 2, loginName: 'tr', fullName: 'Treasury', role: 'treasury' } } as Request,
      res,
      nextTreasury,
    );
    expect(nextTreasury).toHaveBeenCalledTimes(1);

    // board_member allowed on readGuard, blocked on mutationGuard & voucherWriteGuard
    const nextBoard = vi.fn();
    readGuard(
      { user: { id: 3, loginName: 'bm', fullName: 'Board', role: 'board_member' } } as Request,
      res,
      nextBoard,
    );
    expect(nextBoard).toHaveBeenCalledTimes(1);

    expect(() =>
      mutationGuard(
        { user: { id: 3, loginName: 'bm', fullName: 'Board', role: 'board_member' } } as Request,
        res,
        vi.fn(),
      ),
    ).toThrowError(AppError);
    expect(() =>
      voucherWriteGuard(
        { user: { id: 3, loginName: 'bm', fullName: 'Board', role: 'board_member' } } as Request,
        res,
        vi.fn(),
      ),
    ).toThrowError(AppError);

    // supervisor allowed on voucherWriteGuard, blocked on mutationGuard & readGuard
    const nextSup = vi.fn();
    voucherWriteGuard(
      { user: { id: 4, loginName: 'sup', fullName: 'Supervisor', role: 'supervisor' } } as Request,
      res,
      nextSup,
    );
    expect(nextSup).toHaveBeenCalledTimes(1);

    expect(() =>
      mutationGuard(
        { user: { id: 4, loginName: 'sup', fullName: 'Supervisor', role: 'supervisor' } } as Request,
        res,
        vi.fn(),
      ),
    ).toThrowError(AppError);
    expect(() =>
      readGuard(
        { user: { id: 4, loginName: 'sup', fullName: 'Supervisor', role: 'supervisor' } } as Request,
        res,
        vi.fn(),
      ),
    ).toThrowError(AppError);
  });

  it('getCustodyStatement blocks supervisor from viewing another user custody', async () => {
    vi.spyOn(CashCustody, 'findByPk').mockResolvedValue({
      id: 10,
      holder_user_id: 99,
    } as unknown as CashCustody);

    await expect(
      getCustodyStatement(10, {}, { id: 4, role: 'supervisor' }),
    ).rejects.toMatchObject({
      statusCode: 403,
      code: ErrorCodes.FORBIDDEN,
    });
  });
});
