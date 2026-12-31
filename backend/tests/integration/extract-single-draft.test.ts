import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { AppError } from '../../src/errors/AppError';
import {
  Contractor,
  ContractorExtract,
  ContractorProjectAccount,
  Project,
} from '../../src/models';
import {
  cancelExtract,
  createExtract,
  getExtractById,
  listExtracts,
  rejectExtract,
} from '../../src/services/extractService';
import {
  cancelDraftVoucher,
  confirmVoucher,
  createDraftVoucher,
  updateDraftVoucher,
} from '../../src/services/voucherService';
import { ensureTestDbReady, resetTestData, seedCustodyWithOpening, seedTestAdmin } from '../helpers/testDb';

const draftInput = (projectId: number, accountId: number, extractId: number, amount: string) => ({
  direction: 'disbursement' as const,
  purpose: 'contractor_payment' as const,
  paymentMethod: 'cash' as const,
  amount,
  voucherDate: '2026-12-30',
  partyName: 'مقاول الاختبار',
  lines: [{ amount, projectId, contractorAccountId: accountId, extractId }],
});

describe('single active draft voucher per contractor extract', () => {
  beforeAll(async () => ensureTestDbReady());
  beforeEach(async () => {
    fixtureNumber = 0;
    await resetTestData();
  });

  let fixtureNumber = 0;
  async function fixture(amount = '100.00') {
    fixtureNumber += 1;
    const suffix = `${fixtureNumber}-${Date.now()}`;
    const admin = await seedTestAdmin(`admin-${suffix}`);
    const project = await Project.create({ cost_center_code: `SINGLE-${suffix}`, name: 'Single draft project', status: 'active' });
    const contractor = await Contractor.create({ name: 'Contractor', phone: '0500000000' });
    const account = await ContractorProjectAccount.create({
      contractor_id: contractor.id,
      project_id: project.id,
      original_agreed_amount: '1000.00',
      agreed_on: '2026-01-01',
      work_description: 'Work',
    });
    const extract = await createExtract(
      admin.id,
      { contractorAccountId: account.id, amount, extractDate: '2026-12-30', workSummary: 'Work' },
      'admin',
      project.company_id!,
    );
    return { admin, project, account, extract };
  }

  function expectConflict(error: unknown, existingDraftVoucherId?: number) {
    expect(error).toBeInstanceOf(AppError);
    const appError = error as AppError;
    expect(appError.statusCode).toBe(409);
    expect(appError.code).toBe('CONFLICT');
    if (existingDraftVoucherId) {
      expect(appError.details).toMatchObject({ existingDraftVoucherId });
    }
  }

  it('allows one draft and rejects a second draft with the existing voucher id', async () => {
    const { admin, project, account, extract } = await fixture();
    const first = await createDraftVoucher(admin.id, draftInput(project.id, account.id, extract.id, '40.00'));
    await expect(createDraftVoucher(admin.id, draftInput(project.id, account.id, extract.id, '40.00'))).rejects.toSatisfy(
      (error: unknown) => {
        expectConflict(error, first.id);
        return true;
      },
    );
  });

  it('serializes concurrent draft creation so only one succeeds', async () => {
    const { admin, project, account, extract } = await fixture();
    const results = await Promise.allSettled(
      Array.from({ length: 3 }, () => createDraftVoucher(admin.id, draftInput(project.id, account.id, extract.id, '25.00'))),
    );
    expect(results.filter((result) => result.status === 'fulfilled')).toHaveLength(1);
    const rejected = results.filter((result) => result.status === 'rejected');
    expect(rejected).toHaveLength(2);
    rejected.forEach((result) => expectConflict(result.reason));
  });

  it('allows updating the same draft but rejects another draft linking to its extract', async () => {
    const first = await fixture();
    const draft = await createDraftVoucher(first.admin.id, draftInput(first.project.id, first.account.id, first.extract.id, '40.00'));
    const updated = await updateDraftVoucher(
      draft.id,
      first.admin.id,
      draftInput(first.project.id, first.account.id, first.extract.id, '30.00'),
    );
    expect(updated.id).toBe(draft.id);

    const otherExtract = await createExtract(
      first.admin.id,
      { contractorAccountId: first.account.id, amount: '50.00', extractDate: '2026-12-30', workSummary: 'Second work' },
      'admin',
      first.project.company_id!,
    );
    const otherDraft = await createDraftVoucher(
      first.admin.id,
      draftInput(first.project.id, first.account.id, otherExtract.id, '10.00'),
    );
    await expect(
      updateDraftVoucher(otherDraft.id, first.admin.id, draftInput(first.project.id, first.account.id, first.extract.id, '10.00')),
    ).rejects.toSatisfy((error: unknown) => {
      expectConflict(error, draft.id);
      return true;
    });
  });

  it('allows a new draft after cancellation', async () => {
    const { admin, project, account, extract } = await fixture();
    const draft = await createDraftVoucher(admin.id, draftInput(project.id, account.id, extract.id, '40.00'));
    await cancelDraftVoucher(draft.id, admin.id);
    const replacement = await createDraftVoucher(admin.id, draftInput(project.id, account.id, extract.id, '40.00'));
    expect(replacement.status).toBe('draft');
  });

  it('allows a new draft for the remaining amount after a partial confirmation', async () => {
    const { admin, project, account, extract } = await fixture('100.00');
    await seedCustodyWithOpening(admin.id, '200.00');
    const draft = await createDraftVoucher(admin.id, draftInput(project.id, account.id, extract.id, '40.00'));
    const confirmed = await confirmVoucher(draft.id, admin.id, undefined, 'admin', project.company_id);
    expect(confirmed.voucher.status).toBe('confirmed');
    const refreshed = await ContractorExtract.findByPk(extract.id);
    expect(refreshed?.status).toBe('partially_paid');
    expect(Number(refreshed?.amount) - Number(refreshed?.paid_amount)).toBeCloseTo(60);
    const next = await createDraftVoucher(admin.id, draftInput(project.id, account.id, extract.id, '60.00'));
    expect(next.status).toBe('draft');
  });

  it('hydrates pendingDraftVoucher and clears it after cancellation and confirmation', async () => {
    const { admin, project, account, extract } = await fixture('100.00');
    const draft = await createDraftVoucher(admin.id, draftInput(project.id, account.id, extract.id, '40.00'));
    const one = await getExtractById(extract.id, undefined, { id: admin.id, role: 'admin', companyId: project.company_id! });
    expect(JSON.stringify(one.toJSON())).toContain('pendingDraftVoucher');
    expect(one.toJSON().pendingDraftVoucher).toMatchObject({ id: draft.id, amount: '40.00' });
    const listed = await listExtracts({}, { id: admin.id, role: 'admin', companyId: project.company_id! });
    expect(listed.find((item) => item.id === extract.id)?.toJSON().pendingDraftVoucher).toMatchObject({ id: draft.id });
    await cancelDraftVoucher(draft.id, admin.id);
    expect((await getExtractById(extract.id)).toJSON().pendingDraftVoucher).toBeNull();

    await seedCustodyWithOpening(admin.id, '200.00');
    const confirmedDraft = await createDraftVoucher(admin.id, draftInput(project.id, account.id, extract.id, '40.00'));
    await confirmVoucher(confirmedDraft.id, admin.id, undefined, 'admin', project.company_id);
    expect((await getExtractById(extract.id)).toJSON().pendingDraftVoucher).toBeNull();
  });

  it('blocks rejecting and cancelling while a draft is active, then permits both after cancellation', async () => {
    const first = await fixture();
    const draft = await createDraftVoucher(first.admin.id, draftInput(first.project.id, first.account.id, first.extract.id, '40.00'));
    await expect(rejectExtract(first.extract.id, { id: first.admin.id, role: 'admin', companyId: first.project.company_id }, 'سبب الرفض'))
      .rejects.toSatisfy((error: unknown) => { expectConflict(error, draft.id); return true; });
    await expect(cancelExtract(first.extract.id, { id: first.admin.id, role: 'admin', companyId: first.project.company_id }, 'سبب الإلغاء'))
      .rejects.toSatisfy((error: unknown) => { expectConflict(error, draft.id); return true; });
    await cancelDraftVoucher(draft.id, first.admin.id);
    await expect(rejectExtract(first.extract.id, { id: first.admin.id, role: 'admin', companyId: first.project.company_id }, 'سبب الرفض')).resolves.toBeDefined();

    const second = await fixture('100.00');
    const secondDraft = await createDraftVoucher(second.admin.id, draftInput(second.project.id, second.account.id, second.extract.id, '40.00'));
    await cancelDraftVoucher(secondDraft.id, second.admin.id);
    await expect(cancelExtract(second.extract.id, { id: second.admin.id, role: 'admin', companyId: second.project.company_id }, 'سبب الإلغاء')).resolves.toBeDefined();
  });
});
