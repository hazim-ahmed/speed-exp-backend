import { beforeEach, describe, expect, it, vi } from 'vitest';

const mockState = vi.hoisted(() => ({
  voucher: null as Record<string, unknown> | null,
  extract: null as Record<string, unknown> | null,
  order: null as Record<string, unknown> | null,
  projectCompanyId: 1,
  counts: {
    cashMovement: 0,
    projectCostEntry: 0,
    projectRevenue: 0,
    bankTransaction: 0,
    cheque: 0,
    disbursementOrder: 0,
    disbursementOrderPayment: 0,
    relatedVoucher: 0,
    voucherLine: 0,
  },
}));

vi.mock('../../src/config/database', () => ({
  sequelize: {
    transaction: vi.fn(async (fn: (tx: object) => Promise<unknown>) => fn({})),
  },
}));

vi.mock('../../src/config/redis', () => ({
  redisCache: {
    invalidateAllAccounting: vi.fn(async () => undefined),
    invalidatePrefix: vi.fn(async () => undefined),
  },
}));

vi.mock('../../src/models', () => {
  const mkDestroy = () => vi.fn(async () => 1);
  return {
    Voucher: {
      findByPk: vi.fn(async () => mockState.voucher),
      count: vi.fn(async () => mockState.counts.relatedVoucher),
    },
    VoucherLine: {
      count: vi.fn(async () => mockState.counts.voucherLine),
      destroy: mkDestroy(),
    },
    Attachment: { destroy: mkDestroy() },
    CashMovement: { count: vi.fn(async () => mockState.counts.cashMovement) },
    ProjectCostEntry: {
      count: vi.fn(async () => mockState.counts.projectCostEntry),
      destroy: mkDestroy(),
    },
    ProjectRevenue: { count: vi.fn(async () => mockState.counts.projectRevenue) },
    BankTransaction: { count: vi.fn(async () => mockState.counts.bankTransaction) },
    Cheque: { count: vi.fn(async () => mockState.counts.cheque) },
    DisbursementOrder: { count: vi.fn(async () => mockState.counts.disbursementOrder) },
    DisbursementOrderPayment: { count: vi.fn(async () => mockState.counts.disbursementOrderPayment) },
    ContractorExtract: {
      findByPk: vi.fn(async () => mockState.extract),
    },
    ContractorProjectAccount: {
      findByPk: vi.fn(async () => ({
        project: { id: 10, company_id: mockState.projectCompanyId },
      })),
    },
    ContractorOrder: {
      findByPk: vi.fn(async () => mockState.order),
    },
    ContractorOrderItem: { destroy: mkDestroy() },
    Project: {
      findByPk: vi.fn(async () => ({ id: 10, company_id: mockState.projectCompanyId })),
    },
    AuditEvent: {
      create: vi.fn(async (payload: unknown) => payload),
    },
    BankAccount: {},
    ChequeEvent: {},
    Contractor: {},
    ExpenseCategory: {},
    SupervisorProject: {},
    User: {},
  };
});

import { AuditEvent, ContractorOrderItem, ProjectCostEntry, VoucherLine } from '../../src/models';
import { safeDeleteExtract } from '../../src/services/extractService';
import { safeDeleteOrder } from '../../src/services/orderService';
import { safeDeleteVoucher } from '../../src/services/voucherService';

describe('admin safe-delete across companies', () => {
  beforeEach(() => {
    vi.clearAllMocks();
    mockState.projectCompanyId = 1;
    mockState.counts = {
      cashMovement: 0,
      projectCostEntry: 0,
      projectRevenue: 0,
      bankTransaction: 0,
      cheque: 0,
      disbursementOrder: 0,
      disbursementOrderPayment: 0,
      relatedVoucher: 0,
      voucherLine: 0,
    };
  });

  it('deletes a draft voucher with no links and records an audit event', async () => {
    const destroy = vi.fn(async () => undefined);
    mockState.voucher = {
      id: 11,
      voucher_no: 'V-0011',
      status: 'draft',
      company_id: 2,
      destroy,
    };

    const res = await safeDeleteVoucher(11, 1, 'خطأ إدخال', 2);

    expect(res).toEqual({ id: 11, voucherNo: 'V-0011', deleted: true });
    expect(VoucherLine.destroy).toHaveBeenCalledTimes(1);
    expect(destroy).toHaveBeenCalledTimes(1);
    expect(AuditEvent.create).toHaveBeenCalledWith(
      expect.objectContaining({
        entity_type: 'voucher',
        entity_id: 11,
        action: 'deleted',
        company_id: 2,
      }),
      expect.any(Object),
    );
  });

  it('blocks deleting a confirmed voucher or a voucher from another company', async () => {
    mockState.voucher = {
      id: 12,
      voucher_no: 'V-0012',
      status: 'confirmed',
      company_id: 1,
      destroy: vi.fn(),
    };
    await expect(safeDeleteVoucher(12, 1, null, 1)).rejects.toThrow('لا يمكن حذف السند');

    mockState.voucher = {
      id: 13,
      voucher_no: 'V-0013',
      status: 'draft',
      company_id: 2,
      destroy: vi.fn(),
    };
    await expect(safeDeleteVoucher(13, 1, null, 1)).rejects.toThrow('السند غير موجود');
  });

  it('blocks deleting a draft voucher that has linked financial records', async () => {
    mockState.voucher = {
      id: 14,
      voucher_no: 'V-0014',
      status: 'draft',
      company_id: 1,
      destroy: vi.fn(),
    };
    mockState.counts.cashMovement = 1;

    await expect(safeDeleteVoucher(14, 1, null, 1)).rejects.toThrow('لارتباطه بحركات مالية');
  });

  it('deletes an unpaid extract with no voucher lines and blocks paid or linked extracts', async () => {
    const destroy = vi.fn(async () => undefined);
    mockState.extract = {
      id: 21,
      extract_no: 'EXT-0021',
      status: 'issued',
      paid_amount: '0.00',
      contractor_account_id: 5,
      destroy,
    };

    const res = await safeDeleteExtract(21, { id: 1, role: 'admin', companyId: 1 }, 'تصفية');
    expect(res).toEqual({ id: 21, extractNo: 'EXT-0021', deleted: true });
    expect(ProjectCostEntry.destroy).toHaveBeenCalledTimes(1);
    expect(destroy).toHaveBeenCalledTimes(1);

    mockState.extract = {
      id: 22,
      extract_no: 'EXT-0022',
      status: 'issued',
      paid_amount: '500.00',
      contractor_account_id: 5,
      destroy: vi.fn(),
    };
    await expect(
      safeDeleteExtract(22, { id: 1, role: 'admin', companyId: 1 }),
    ).rejects.toThrow('تم صرف جزء منه');

    mockState.extract = {
      id: 23,
      extract_no: 'EXT-0023',
      status: 'issued',
      paid_amount: '0.00',
      contractor_account_id: 5,
      destroy: vi.fn(),
    };
    mockState.counts.voucherLine = 1;
    await expect(
      safeDeleteExtract(23, { id: 1, role: 'admin', companyId: 1 }),
    ).rejects.toThrow('مرتبط بسندات صرف');
  });

  it('deletes a non-delivered order and blocks deleting a delivered order', async () => {
    const destroy = vi.fn(async () => undefined);
    mockState.order = {
      id: 31,
      order_no: 'ORD-0031',
      status: 'pending',
      project_id: 10,
      contractor_id: 3,
      created_by_user_id: 4,
      destroy,
    };
    mockState.projectCompanyId = 2;

    const res = await safeDeleteOrder(31, {
      id: 1,
      role: 'admin',
      contractorId: null,
      companyId: 2,
    });
    expect(res).toEqual({ id: 31, orderNo: 'ORD-0031', deleted: true });
    expect(ContractorOrderItem.destroy).toHaveBeenCalledTimes(1);
    expect(destroy).toHaveBeenCalledTimes(1);

    mockState.order = {
      id: 32,
      order_no: 'ORD-0032',
      status: 'delivered',
      project_id: 10,
      contractor_id: 3,
      created_by_user_id: 4,
      destroy: vi.fn(),
    };
    await expect(
      safeDeleteOrder(32, { id: 1, role: 'admin', contractorId: null, companyId: 2 }),
    ).rejects.toThrow('تم تسليمها في الموقع');
  });
});
