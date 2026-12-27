import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { CashMovement, Contractor, ContractorProjectAccount, Project } from '../../src/models';
import { buildTestAgent, loginTestAdmin } from '../helpers/testApp';
import {
  ensureTestDbReady,
  resetTestData,
  seedCustodyWithOpening,
  seedTestAdmin,
} from '../helpers/testDb';

describe('Phase 2: Auth, Contractors, Custody Locking & Vouchers', () => {
  beforeAll(async () => {
    await ensureTestDbReady();
  });

  beforeEach(async () => {
    await resetTestData();
  });

  it('rejects unauthenticated requests and authenticates admin user', async () => {
    await seedTestAdmin();
    const agent = buildTestAgent();

    const unauth = await agent.get('/api/v1/projects');
    expect(unauth.status).toBe(401);
    expect(unauth.body.error.code).toBe('UNAUTHORIZED');

    const token = await loginTestAdmin(agent);
    const meRes = await agent.get('/api/v1/auth/me').set('Authorization', `Bearer ${token}`);
    expect(meRes.status).toBe(200);
    expect(meRes.body.data.login_name).toBe('admin');
  });

  it('rejects cash disbursement when custody balance is insufficient', async () => {
    const admin = await seedTestAdmin();
    await seedCustodyWithOpening(admin.id, '500.00');

    const project = await Project.create({
      cost_center_code: '111',
      name: 'مشروع 111',
      status: 'active',
    });
    const contractor = await Contractor.create({ name: 'علي حميد' });
    const account = await ContractorProjectAccount.create({
      contractor_id: contractor.id,
      project_id: project.id,
      original_agreed_amount: '30000.00',
      agreed_on: '2026-01-01',
      work_description: 'أعمال عظم',
    });

    const agent = buildTestAgent();
    const token = await loginTestAdmin(agent);

    const draftRes = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'disbursement',
        purpose: 'contractor_payment',
        extractOverrideReason: 'دفعة اختبار معتمدة من المدير دون مستخلص',
        paymentMethod: 'cash',
        amount: '800.00',
        voucherDate: '2026-01-10',
        partyName: 'علي حميد',
        description: 'دفعة نقدية',
        lines: [
          {
            amount: '800.00',
            projectId: project.id,
            contractorAccountId: account.id,
          },
        ],
      });
    expect(draftRes.status).toBe(201);

    const confirmRes = await agent
      .post(`/api/v1/vouchers/${draftRes.body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();

    expect(confirmRes.status).toBe(409);
    expect(confirmRes.body.error.code).toBe('INSUFFICIENT_CUSTODY_BALANCE');
  });

  it('serializes concurrent cash disbursements using custody row lock', async () => {
    const admin = await seedTestAdmin();
    await seedCustodyWithOpening(admin.id, '1000.00');

    const project = await Project.create({
      cost_center_code: '111',
      name: 'مشروع 111',
      status: 'active',
    });
    const contractor = await Contractor.create({ name: 'علي حميد' });
    const account = await ContractorProjectAccount.create({
      contractor_id: contractor.id,
      project_id: project.id,
      original_agreed_amount: '30000.00',
      agreed_on: '2026-01-01',
      work_description: 'أعمال تشطيب',
    });

    const agent = buildTestAgent();
    const token = await loginTestAdmin(agent);

    const makeDraft = () =>
      agent
        .post('/api/v1/vouchers')
        .set('Authorization', `Bearer ${token}`)
        .send({
          direction: 'disbursement',
          purpose: 'contractor_payment',
          extractOverrideReason: 'دفعة اختبار معتمدة من المدير دون مستخلص',
          paymentMethod: 'cash',
          amount: '700.00',
          voucherDate: '2026-01-12',
          partyName: 'علي حميد',
          lines: [{ amount: '700.00', contractorAccountId: account.id }],
        });

    const [d1, d2] = await Promise.all([makeDraft(), makeDraft()]);
    expect(d1.status).toBe(201);
    expect(d2.status).toBe(201);

    const [c1, c2] = await Promise.all([
      agent
        .post(`/api/v1/vouchers/${d1.body.data.id}/confirm`)
        .set('Authorization', `Bearer ${token}`)
        .send(),
      agent
        .post(`/api/v1/vouchers/${d2.body.data.id}/confirm`)
        .set('Authorization', `Bearer ${token}`)
        .send(),
    ]);

    const statuses = [c1.status, c2.status].sort();
    expect(statuses).toEqual([200, 409]);

    const failed = c1.status === 409 ? c1 : c2;
    expect(failed.body.error.code).toBe('INSUFFICIENT_CUSTODY_BALANCE');

    const custodyRes = await agent
      .get('/api/v1/custody/me')
      .set('Authorization', `Bearer ${token}`);
    expect(custodyRes.status).toBe(200);
    expect(custodyRes.body.data.currentBalance).toBe('300.00');
  });

  it('makes voucher re-confirmation idempotent and supports linked contractor refund corrections', async () => {
    const admin = await seedTestAdmin();
    await seedCustodyWithOpening(admin.id, '50000.00');

    const project = await Project.create({
      cost_center_code: '111',
      name: 'مشروع 111',
      status: 'active',
    });
    const contractor = await Contractor.create({ name: 'علي حميد' });
    const account = await ContractorProjectAccount.create({
      contractor_id: contractor.id,
      project_id: project.id,
      original_agreed_amount: '30000.00',
      agreed_on: '2026-01-01',
      work_description: 'أعمال كهرباء',
    });

    const agent = buildTestAgent();
    const token = await loginTestAdmin(agent);

    const draft = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'disbursement',
        purpose: 'contractor_payment',
        extractOverrideReason: 'دفعة اختبار معتمدة من المدير دون مستخلص',
        paymentMethod: 'cash',
        amount: '12000.00',
        voucherDate: '2026-01-15',
        partyName: 'علي حميد',
        lines: [{ amount: '12000.00', contractorAccountId: account.id }],
      });
    const voucherId = draft.body.data.id as number;
    const lineId = draft.body.data.lines[0].id as number;

    const firstConfirm = await agent
      .post(`/api/v1/vouchers/${voucherId}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();
    expect(firstConfirm.status).toBe(200);
    expect(firstConfirm.body.idempotent).toBe(false);
    const voucherNo = firstConfirm.body.data.voucher_no;
    expect(voucherNo).toMatch(/^\d{2}-\d{4}$/);

    // Retry confirmation
    const retryConfirm = await agent
      .post(`/api/v1/vouchers/${voucherId}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();
    expect(retryConfirm.status).toBe(200);
    expect(retryConfirm.body.idempotent).toBe(true);
    expect(retryConfirm.body.data.voucher_no).toBe(voucherNo);

    const movementCount = await CashMovement.count({ where: { voucher_id: voucherId } });
    expect(movementCount).toBe(1);

    // Refund 2000.00 linked to original payment line
    const correctRes = await agent
      .post(`/api/v1/vouchers/${voucherId}/correct`)
      .set('Authorization', `Bearer ${token}`)
      .send({
        paymentMethod: 'cash',
        voucherDate: '2026-01-18',
        reason: 'استرجاع مبلغ زائد عن الدفعة',
        lines: [{ relatedLineId: lineId, amount: '2000.00' }],
      });
    expect(correctRes.status).toBe(201);
    expect(correctRes.body.data.confirmed).toBe(true);

    const stmtRes = await agent
      .get(`/api/v1/contractor-accounts/${account.id}/statement`)
      .set('Authorization', `Bearer ${token}`);
    expect(stmtRes.status).toBe(200);
    expect(stmtRes.body.data.paidCash).toBe('12000.00');
    expect(stmtRes.body.data.refundedAmount).toBe('2000.00');
    expect(stmtRes.body.data.netPaid).toBe('10000.00');
    expect(stmtRes.body.data.remainingFromAgreement).toBe('20000.00');
  });
});
