import { afterEach, describe, expect, it, vi } from 'vitest';
import { Project, Voucher, Cheque, BankAccount, UserCompany } from '../../src/models';
import { assertBranchRecord } from '../../src/services/branchAccessService';
import { resolveForUser } from '../../src/services/companyService';

afterEach(() => vi.restoreAllMocks());
describe('Branch isolation', () => {
  it('rejects a project from the other branch', async () => {
    vi.spyOn(Project, 'findByPk').mockResolvedValue({ company_id: 2 } as Project);
    await expect(assertBranchRecord('projects', 111, 1)).rejects.toThrow();
    await expect(assertBranchRecord('projects', 111, 2)).resolves.toBeUndefined();
  });
  it('rejects a cheque when bank and voucher disagree', async () => {
    vi.spyOn(Cheque, 'findByPk').mockResolvedValue({ bank_account_id: 4, voucher_id: 5 } as Cheque);
    vi.spyOn(BankAccount, 'findByPk').mockResolvedValue({ company_id: 1 } as BankAccount);
    vi.spyOn(Voucher, 'findByPk').mockResolvedValue({ company_id: 2 } as Voucher);
    await expect(assertBranchRecord('cheques', 6, 1)).rejects.toThrow();
    await expect(assertBranchRecord('cheques', 6, 2)).rejects.toThrow();
  });
  it('allows switching only between active memberships', async () => {
    vi.spyOn(UserCompany, 'findAll').mockResolvedValue([
      { is_default: true, company: { id: 1, code: 'holding', name: 'القابضة' } },
      { is_default: false, company: { id: 2, code: 'advanced', name: 'المتقدمة' } },
    ] as unknown as UserCompany[]);
    await expect(resolveForUser(1, '1')).resolves.toBe(1);
    await expect(resolveForUser(1, '2')).resolves.toBe(2);
    await expect(resolveForUser(1, '3')).rejects.toThrow();
    await expect(resolveForUser(1, 'invalid')).rejects.toThrow();
  });
});
