import fs from 'fs/promises';
import os from 'os';
import path from 'path';
import { Request, Response } from 'express';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { Transaction } from 'sequelize';
import { sequelize } from '../../src/config/database';
import { config } from '../../src/config/env';
import { AppError } from '../../src/errors/AppError';
import { ErrorCodes } from '../../src/errors/errorCodes';
import { requireRole } from '../../src/middlewares/authMiddleware';
import { createRateLimiter } from '../../src/middlewares/rateLimitMiddleware';
import {
  Attachment,
  AuditEvent,
  CashCustody,
  ContractorExtract,
  ContractorProjectAccount,
  ExpenseCategory,
  initModels,
  Notification,
  Project,
  ProjectCostEntry,
  SupervisorProject,
  User,
  Voucher,
  VoucherLine,
} from '../../src/models';
import { getAttachmentForDownload, uploadAttachment } from '../../src/services/attachmentService';
import { getCustodyStatement } from '../../src/services/custodyService';
import { rejectExtract } from '../../src/services/extractService';
import {
  listUserNotifications,
  markAllNotificationsRead,
  markNotificationRead,
  notifyUsers,
} from '../../src/services/notificationService';
import {
  DEFAULT_EXPENSE_CATEGORY_NAMES,
  DEFAULT_FALLBACK_EXPENSE_CATEGORY_NAME,
  listExpenseCategories,
} from '../../src/services/projectService';
import { ensureUserSupervisorCode } from '../../src/services/userService';
import {
  confirmVoucher,
  createDraftVoucher,
  resolveContractorExtractOverrideReason,
} from '../../src/services/voucherService';
import { uploadAttachmentSchema } from '../../src/validators/attachmentValidators';
import { createContractorAccountSchema } from '../../src/validators/contractorValidators';
import { rejectExtractSchema } from '../../src/validators/extractValidators';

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
      expenseCategoryId: 3,
      originalAgreedAmount: '50000.00',
      openingPaidAmount: '12500.00',
      openingPaidNote: 'دفعة سابقة قبل الترحيل',
      openingPaidAsOf: '2026-01-01',
      agreedOn: '2026-01-01',
      workDescription: 'أعمال عظم',
    });
    expect(valid.success).toBe(true);

    const missingCategory = createContractorAccountSchema.safeParse({
      contractorId: 1,
      projectId: 2,
      originalAgreedAmount: '50000.00',
      agreedOn: '2026-01-01',
      workDescription: 'أعمال عظم',
    });
    expect(missingCategory.success).toBe(false);

    const invalid = createContractorAccountSchema.safeParse({
      contractorId: 1,
      projectId: 2,
      expenseCategoryId: 3,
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

  it('enforces mandatory extract on contractor_payment vouchers with admin override reason', async () => {
    const mockTx = {} as Transaction;
    vi.spyOn(sequelize, 'transaction').mockImplementation(async (cb: unknown) => {
      return (cb as (t: Transaction) => Promise<unknown>)(mockTx);
    });

    // 1) Treasury rejected without extract
    vi.spyOn(User, 'findByPk').mockResolvedValue({
      id: 2,
      role: 'treasury',
    } as unknown as User);

    await expect(
      createDraftVoucher(2, {
        direction: 'disbursement',
        purpose: 'contractor_payment',
        paymentMethod: 'cash',
        amount: '5000.00',
        voucherDate: '2026-12-19',
        partyName: 'مقاول 1',
        lines: [{ amount: '5000.00', contractorAccountId: 10, extractId: null }],
      }),
    ).rejects.toMatchObject({
      statusCode: 422,
      code: ErrorCodes.VALIDATION_ERROR,
      message: 'لا يمكن صرف دفعة مقاول إلا بموجب مستخلص معتمد من المشرف',
    });

    // 2) Admin rejected without reason
    vi.spyOn(User, 'findByPk').mockResolvedValue({
      id: 1,
      role: 'admin',
    } as unknown as User);

    await expect(
      createDraftVoucher(1, {
        direction: 'disbursement',
        purpose: 'contractor_payment',
        paymentMethod: 'cash',
        amount: '5000.00',
        voucherDate: '2026-12-19',
        partyName: 'مقاول 1',
        extractOverrideReason: '  ',
        lines: [{ amount: '5000.00', contractorAccountId: 10, extractId: null }],
      }),
    ).rejects.toMatchObject({
      statusCode: 422,
      code: ErrorCodes.VALIDATION_ERROR,
      message: 'يتطلب الصرف بدون مستخلص إدخال سبب استثناء واضح من المحاسب العام',
    });

    // 3) Admin accepted with clear override reason
    vi.spyOn(ContractorProjectAccount, 'findByPk').mockResolvedValue({
      id: 10,
      project_id: 3,
      expense_category_id: null,
    } as unknown as ContractorProjectAccount);
    vi.spyOn(Project, 'findByPk').mockResolvedValue({ id: 3 } as unknown as Project);
    const createSpy = vi.spyOn(Voucher, 'create').mockResolvedValue({
      id: 77,
    } as unknown as Voucher);
    vi.spyOn(VoucherLine, 'bulkCreate').mockResolvedValue([]);
    vi.spyOn(AuditEvent, 'create').mockResolvedValue({} as unknown as AuditEvent);
    vi.spyOn(Voucher, 'findByPk').mockResolvedValue({
      id: 77,
      extract_override_reason: 'دفعة استثنائية معتمدة من المحاسب العام',
    } as unknown as Voucher);

    const created = await createDraftVoucher(1, {
      direction: 'disbursement',
      purpose: 'contractor_payment',
      paymentMethod: 'cash',
      amount: '5000.00',
      voucherDate: '2026-12-19',
      partyName: 'مقاول 1',
      extractOverrideReason: '  دفعة استثنائية معتمدة من المحاسب العام  ',
      lines: [{ amount: '5000.00', contractorAccountId: 10, extractId: null }],
    });

    expect(createSpy).toHaveBeenCalledWith(
      expect.objectContaining({
        extract_override_reason: 'دفعة استثنائية معتمدة من المحاسب العام',
      }),
      expect.anything(),
    );
    expect(created.extract_override_reason).toBe('دفعة استثنائية معتمدة من المحاسب العام');

    // 4) Correction vouchers remain exempt
    await expect(
      resolveContractorExtractOverrideReason(
        2,
        'correction',
        [{ extractId: null }],
        null,
        mockTx,
      ),
    ).resolves.toBeNull();

    // 5) Treasury confirming an unlinked draft without extract_override_reason is rejected
    vi.spyOn(Voucher, 'findByPk').mockResolvedValue({
      id: 88,
      status: 'draft',
      direction: 'disbursement',
      purpose: 'contractor_payment',
      payment_method: 'cash',
      amount: '5000.00',
      extract_override_reason: null,
    } as unknown as Voucher);
    vi.spyOn(VoucherLine, 'findAll').mockResolvedValue([
      { id: 1, amount: '5000.00', contractor_account_id: 10, project_id: 3, extract_id: null },
    ] as unknown as VoucherLine[]);
    vi.spyOn(User, 'findByPk').mockResolvedValue({
      id: 2,
      role: 'treasury',
    } as unknown as User);

    await expect(confirmVoucher(88, 2, undefined, 'treasury')).rejects.toMatchObject({
      statusCode: 422,
      code: ErrorCodes.VALIDATION_ERROR,
    });
  });

  it('computes needsReview on ContractorExtract JSON serialization for open agreements >= threshold', () => {
    initModels(sequelize);
    const openLarge = ContractorExtract.build({
      id: 1,
      extract_no: 'M-01-1001',
      contractor_account_id: 5,
      supervisor_user_id: 3,
      extract_date: '2026-12-19',
      amount: '50000.00',
      paid_amount: '0.00',
      work_summary: 'أعمال مفتوحة كبيرة',
      notes: null,
      status: 'issued',
    });
    (openLarge as unknown as { contractorAccount: unknown }).contractorAccount = {
      agreement_mode: 'open',
    };
    expect(openLarge.toJSON()).toMatchObject({
      needsReview: true,
      needs_review: true,
    });

    const openSmall = ContractorExtract.build({
      id: 2,
      extract_no: 'M-01-1002',
      contractor_account_id: 5,
      supervisor_user_id: 3,
      extract_date: '2026-12-19',
      amount: '49999.99',
      paid_amount: '0.00',
      work_summary: 'أعمال مفتوحة صغيرة',
      notes: null,
      status: 'issued',
    });
    (openSmall as unknown as { contractorAccount: unknown }).contractorAccount = {
      agreement_mode: 'open',
    };
    expect(openSmall.toJSON()).toMatchObject({
      needsReview: false,
      needs_review: false,
    });

    const fixedLarge = ContractorExtract.build({
      id: 3,
      extract_no: 'M-01-1003',
      contractor_account_id: 6,
      supervisor_user_id: 3,
      extract_date: '2026-12-19',
      amount: '95000.00',
      paid_amount: '0.00',
      work_summary: 'عقد مقطوع',
      notes: null,
      status: 'issued',
    });
    (fixedLarge as unknown as { contractorAccount: unknown }).contractorAccount = {
      agreement_mode: 'fixed',
    };
    expect(fixedLarge.toJSON()).toMatchObject({
      needsReview: false,
      needs_review: false,
    });
  });

  it('rejectExtract transitions issued unpaid extract to rejected, audits, and notifies supervisor', async () => {
    expect(rejectExtractSchema.safeParse({ reason: 'أ' }).success).toBe(false);
    expect(rejectExtractSchema.safeParse({ reason: 'نقص في القياسات' }).success).toBe(true);

    const mockTx = {} as Transaction;
    vi.spyOn(sequelize, 'transaction').mockImplementation(async (cb: unknown) => {
      return (cb as (t: Transaction) => Promise<unknown>)(mockTx);
    });

    const saveFn = vi.fn().mockResolvedValue(undefined);
    const mockExtract = {
      id: 15,
      extract_no: 'M-01-1005',
      supervisor_user_id: 9,
      status: 'issued',
      paid_amount: '0.00',
      reject_reason: null,
      rejected_by: null,
      rejected_at: null,
      save: saveFn,
    } as unknown as ContractorExtract;

    const findSpy = vi
      .spyOn(ContractorExtract, 'findByPk')
      .mockResolvedValueOnce(mockExtract)
      .mockResolvedValueOnce(mockExtract);
    vi.spyOn(ProjectCostEntry, 'findAll').mockResolvedValue([]);
    vi.spyOn(VoucherLine, 'findOne').mockResolvedValue(null);
    vi.spyOn(VoucherLine, 'findAll').mockResolvedValue([]);
    vi.spyOn(ContractorProjectAccount, 'findByPk').mockResolvedValue(null);
    const auditSpy = vi.spyOn(AuditEvent, 'create').mockResolvedValue({} as unknown as AuditEvent);
    const notifSpy = vi.spyOn(Notification, 'bulkCreate').mockResolvedValue([]);

    const result = await rejectExtract(15, { id: 2, role: 'treasury' }, '  يرجى إرفاق محضر الاستلام  ');
    expect(findSpy).toHaveBeenCalledTimes(2);
    expect(saveFn).toHaveBeenCalledTimes(1);
    expect(result.status).toBe('rejected');
    expect(result.reject_reason).toBe('يرجى إرفاق محضر الاستلام');
    expect(result.rejected_by).toBe(2);
    expect(auditSpy).toHaveBeenCalledWith(
      expect.objectContaining({
        entity_type: 'contractor_extract',
        entity_id: 15,
        action: 'rejected',
        reason: 'يرجى إرفاق محضر الاستلام',
      }),
      expect.anything(),
    );
    expect(notifSpy).toHaveBeenCalledWith(
      [
        expect.objectContaining({
          user_id: 9,
          type: 'extract_rejected',
          entity_type: 'extract',
          entity_id: 15,
        }),
      ],
      expect.anything(),
    );
  });

  it('supports extractId on attachment validator & enforces supervisor ownership/project scope', async () => {
    expect(
      uploadAttachmentSchema.safeParse({
        extractId: '12',
        attachmentType: 'extract_document',
      }).success,
    ).toBe(true);
    expect(uploadAttachmentSchema.safeParse({ attachmentType: 'other' }).success).toBe(false);

    vi.spyOn(Attachment, 'findByPk').mockResolvedValue({
      id: 50,
      extract_id: 12,
      storage_key: 'test.pdf',
    } as unknown as Attachment);
    vi.spyOn(ContractorExtract, 'findByPk').mockResolvedValue({
      id: 12,
      supervisor_user_id: 99,
      contractorAccount: { id: 4, project_id: 7 },
    } as unknown as ContractorExtract);
    vi.spyOn(SupervisorProject, 'findOne').mockResolvedValue(null);

    await expect(
      getAttachmentForDownload(50, { id: 4, role: 'supervisor' }),
    ).rejects.toMatchObject({
      statusCode: 403,
      code: ErrorCodes.FORBIDDEN,
    });
  });

  it('ensureUserSupervisorCode assigns collision-free 2-digit codes and persists them', async () => {
    const mockTx = {} as Transaction;
    const saveAdmin = vi.fn().mockResolvedValue(undefined);
    vi.spyOn(User, 'findByPk').mockResolvedValueOnce({
      id: 100,
      role: 'admin',
      supervisor_code: null,
      save: saveAdmin,
    } as unknown as User);
    vi.spyOn(User, 'findAll').mockResolvedValueOnce([
      { supervisor_code: '01' },
    ] as unknown as User[]);

    const adminCode = await ensureUserSupervisorCode(100, mockTx);
    expect(adminCode).toBe('00');
    expect(saveAdmin).toHaveBeenCalledTimes(1);

    const saveTreasury = vi.fn().mockResolvedValue(undefined);
    vi.spyOn(User, 'findByPk').mockResolvedValueOnce({
      id: 201,
      role: 'treasury',
      supervisor_code: null,
      save: saveTreasury,
    } as unknown as User);
    vi.spyOn(User, 'findAll').mockResolvedValueOnce([
      { supervisor_code: '00' },
      { supervisor_code: '01' },
    ] as unknown as User[]);

    const treasuryCode = await ensureUserSupervisorCode(201, mockTx);
    expect(treasuryCode).toBe('02');
    expect(saveTreasury).toHaveBeenCalledTimes(1);
  });

  it('notificationService deduplicates recipients and formats feed/read responses', async () => {
    const bulkSpy = vi.spyOn(Notification, 'bulkCreate').mockResolvedValue([]);
    await notifyUsers([], { type: 'extract_issued', title: 't', body: 'b' });
    expect(bulkSpy).not.toHaveBeenCalled();

    await notifyUsers([3, 3, 5], {
      type: 'extract_issued',
      title: 'مستخلص مقاول جديد',
      body: 'تفاصيل',
      entityType: 'extract',
      entityId: 22,
    });
    expect(bulkSpy).toHaveBeenCalledTimes(1);
    expect(bulkSpy.mock.calls[0][0]).toHaveLength(2);

    const now = new Date('2026-12-19T09:00:00.000Z');
    vi.spyOn(Notification, 'count').mockResolvedValue(1);
    vi.spyOn(Notification, 'findAll').mockResolvedValue([
      {
        id: 1,
        user_id: 3,
        type: 'extract_issued',
        title: 'مستخلص مقاول جديد',
        body: 'تفاصيل',
        entity_type: 'extract',
        entity_id: 22,
        read_at: null,
        created_at: now,
      } as unknown as Notification,
    ]);

    const feed = await listUserNotifications(3);
    expect(feed).toEqual({
      unreadCount: 1,
      items: [
        {
          id: 1,
          userId: 3,
          companyId: null,
          type: 'extract_issued',
          title: 'مستخلص مقاول جديد',
          body: 'تفاصيل',
          entityType: 'extract',
          entityId: 22,
          isRead: false,
          readAt: null,
          createdAt: now,
        },
      ],
    });

    const saveNotif = vi.fn().mockResolvedValue(undefined);
    vi.spyOn(Notification, 'findOne').mockResolvedValue({
      id: 1,
      user_id: 3,
      type: 'extract_issued',
      title: 'مستخلص مقاول جديد',
      body: 'تفاصيل',
      entity_type: 'extract',
      entity_id: 22,
      read_at: null,
      created_at: now,
      save: saveNotif,
    } as unknown as Notification);

    const marked = await markNotificationRead(3, 1);
    expect(saveNotif).toHaveBeenCalledTimes(1);
    expect(marked.isRead).toBe(true);
    expect(marked.readAt).toBeInstanceOf(Date);

    vi.spyOn(Notification, 'update').mockResolvedValue([4]);
    const allMarked = await markAllNotificationsRead(3);
    expect(allMarked).toEqual({ updated: 4 });
  });

  it('listExpenseCategories auto-seeds default active categories when table is empty', async () => {
    const seededRows = DEFAULT_EXPENSE_CATEGORY_NAMES.map((name, idx) => ({
      id: idx + 1,
      name,
      is_active: true,
    })) as unknown as ExpenseCategory[];

    const findAllSpy = vi
      .spyOn(ExpenseCategory, 'findAll')
      .mockResolvedValueOnce([])
      .mockResolvedValueOnce(seededRows);
    vi.spyOn(ExpenseCategory, 'count').mockResolvedValue(0);
    const bulkSpy = vi.spyOn(ExpenseCategory, 'bulkCreate').mockResolvedValue(seededRows);

    const result = await listExpenseCategories();
    expect(findAllSpy).toHaveBeenCalledTimes(2);
    expect(bulkSpy).toHaveBeenCalledWith(
      DEFAULT_EXPENSE_CATEGORY_NAMES.map((name) => ({ name, is_active: true })),
      { ignoreDuplicates: true },
    );
    expect(result).toHaveLength(DEFAULT_EXPENSE_CATEGORY_NAMES.length);
  });

  it('createDraftVoucher auto-resolves fallback expense category for supervisor direct_expense when omitted', async () => {
    const mockTx = {} as Transaction;
    vi.spyOn(sequelize, 'transaction').mockImplementation(async (cb: unknown) => {
      return (cb as (t: Transaction) => Promise<unknown>)(mockTx);
    });

    vi.spyOn(User, 'findByPk').mockResolvedValue({
      id: 7,
      role: 'supervisor',
    } as unknown as User);
    vi.spyOn(SupervisorProject, 'findOne').mockResolvedValue({
      user_id: 7,
      project_id: 11,
    } as unknown as SupervisorProject);
    vi.spyOn(Project, 'findByPk').mockResolvedValue({
      id: 11,
      cost_center_code: '111',
      name: 'مشروع 111',
    } as unknown as Project);
    vi.spyOn(ExpenseCategory, 'findOne').mockResolvedValue({
      id: 5,
      name: DEFAULT_FALLBACK_EXPENSE_CATEGORY_NAME,
      is_active: true,
    } as unknown as ExpenseCategory);
    vi.spyOn(Voucher, 'create').mockResolvedValue({ id: 99 } as unknown as Voucher);
    const bulkLinesSpy = vi.spyOn(VoucherLine, 'bulkCreate').mockResolvedValue([]);
    vi.spyOn(AuditEvent, 'create').mockResolvedValue({} as unknown as AuditEvent);
    vi.spyOn(Voucher, 'findByPk').mockResolvedValue({
      id: 99,
      purpose: 'direct_expense',
    } as unknown as Voucher);

    await createDraftVoucher(7, {
      direction: 'disbursement',
      purpose: 'direct_expense',
      paymentMethod: 'cash',
      amount: '350.00',
      voucherDate: '2026-12-20',
      partyName: 'مشتريات موقع',
      lines: [{ amount: '350.00', projectId: 11, expenseCategoryId: null, costEntryId: null }],
    });

    expect(bulkLinesSpy).toHaveBeenCalledWith(
      [
        expect.objectContaining({
          voucher_id: 99,
          project_id: 11,
          expense_category_id: 5,
          amount: '350.00',
        }),
      ],
      expect.anything(),
    );
  });
});
