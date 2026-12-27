import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { CashMovement, Contractor, ContractorProjectAccount, Project, Voucher } from '../../src/models';
import { buildTestAgent, loginTestAdmin } from '../helpers/testApp';
import {
  ensureTestDbReady,
  resetTestData,
  seedCustodyWithOpening,
  seedTestAdmin,
} from '../helpers/testDb';

async function seedProjectAndAccount() {
  const project = await Project.create({
    cost_center_code: '801',
    name: 'مشروع اختبار التواريخ',
    budget_total: '100000.00',
    status: 'active',
  });
  const contractor = await Contractor.create({ name: 'مقاول اختبار' });
  const account = await ContractorProjectAccount.create({
    contractor_id: contractor.id,
    project_id: project.id,
    original_agreed_amount: '50000.00',
    agreed_on: '2026-01-01',
    work_description: 'أعمال اختبار',
  });
  return { project, account };
}

describe('Phase 8: Custody Backdated Disbursement Validation', () => {
  beforeAll(async () => {
    await ensureTestDbReady();
  });

  beforeEach(async () => {
    await resetTestData();
  });

  it('Case 1: rejects backdated disbursement covered only by later funding and leaves voucher editable as draft', async () => {
    const admin = await seedTestAdmin();
    const custody = await seedCustodyWithOpening(admin.id, '1000.00', '2026-01-01');
    const { project, account } = await seedProjectAndAccount();

    const agent = buildTestAgent();
    const token = await loginTestAdmin(agent);

    // Funding 2000 on day 10
    await CashMovement.create({
      custody_id: custody.id,
      voucher_id: null,
      movement_type: 'inflow',
      amount: '2000.00',
      effective_date: '2026-01-10',
      note: 'تمويل العهدة يوم 10',
    });

    // Draft disbursement 2500 dated day 5
    const disbCreate = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'disbursement',
        purpose: 'contractor_payment',
        extractOverrideReason: 'دفعة اختبار معتمدة من المدير دون مستخلص',
        paymentMethod: 'cash',
        voucherDate: '2026-01-05',
        amount: '2500.00',
        partyName: 'مورد',
        description: 'صرف بأثر رجعي',
        lines: [{ amount: '2500.00', projectId: project.id, contractorAccountId: account.id }],
      });
    expect(disbCreate.status).toBe(201);
    const voucherId = disbCreate.body.data.id;

    const disbConfirm = await agent
      .post(`/api/v1/vouchers/${voucherId}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send({});
    expect(disbConfirm.status).toBe(409);
    expect(disbConfirm.body.error.code).toBe('INSUFFICIENT_CUSTODY_BALANCE');
    expect(disbConfirm.body.error.message).toContain('2026-01-05');

    // Voucher stays draft and editable
    const voucher = await Voucher.findByPk(voucherId);
    expect(voucher?.status).toBe('draft');
    expect(voucher?.voucher_no).toBeNull();

    const editRes = await agent
      .put(`/api/v1/vouchers/${voucherId}`)
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'disbursement',
        purpose: 'contractor_payment',
        extractOverrideReason: 'دفعة اختبار معتمدة من المدير دون مستخلص',
        paymentMethod: 'cash',
        voucherDate: '2026-01-05',
        partyName: 'مورد',
        description: 'صرف بأثر رجعي معدل',
        amount: '900.00',
        lines: [{ amount: '900.00', projectId: project.id, contractorAccountId: account.id }],
      });
    expect(editRes.status).toBe(200);

    // 0 outflow rows and current balance stays 3000.00
    const outflows = await CashMovement.count({
      where: { custody_id: custody.id, movement_type: 'outflow' },
    });
    expect(outflows).toBe(0);

    const myCustody = await agent
      .get('/api/v1/custody/me')
      .set('Authorization', `Bearer ${token}`);
    expect(myCustody.status).toBe(200);
    expect(myCustody.body.data.currentBalance).toBe('3000.00');
  });

  it('Case 2 & 3: rejects backdated disbursement causing later deficit on day 8, and allows smaller one in chronological order', async () => {
    const admin = await seedTestAdmin();
    const custody = await seedCustodyWithOpening(admin.id, '1000.00', '2026-01-01');
    const { project, account } = await seedProjectAndAccount();

    const agent = buildTestAgent();
    const token = await loginTestAdmin(agent);

    // Confirmed 800 disbursement on day 8
    const day8Create = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'disbursement',
        purpose: 'contractor_payment',
        extractOverrideReason: 'دفعة اختبار معتمدة من المدير دون مستخلص',
        paymentMethod: 'cash',
        voucherDate: '2026-01-08',
        amount: '800.00',
        partyName: 'مورد يوم 8',
        lines: [{ amount: '800.00', projectId: project.id, contractorAccountId: account.id }],
      });
    expect(day8Create.status).toBe(201);
    const day8Confirm = await agent
      .post(`/api/v1/vouchers/${day8Create.body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send({});
    expect(day8Confirm.status).toBe(200);

    // Funding 2000 on day 10
    await CashMovement.create({
      custody_id: custody.id,
      voucher_id: null,
      movement_type: 'inflow',
      amount: '2000.00',
      effective_date: '2026-01-10',
      note: 'تمويل يوم 10',
    });

    // Case 2: 300 disbursement dated day 5 -> deficit 100.00 on day 8
    const day5FailCreate = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'disbursement',
        purpose: 'contractor_payment',
        extractOverrideReason: 'دفعة اختبار معتمدة من المدير دون مستخلص',
        paymentMethod: 'cash',
        voucherDate: '2026-01-05',
        amount: '300.00',
        partyName: 'مورد يوم 5',
        lines: [{ amount: '300.00', projectId: project.id, contractorAccountId: account.id }],
      });
    expect(day5FailCreate.status).toBe(201);
    const day5FailConfirm = await agent
      .post(`/api/v1/vouchers/${day5FailCreate.body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send({});
    expect(day5FailConfirm.status).toBe(409);
    expect(day5FailConfirm.body.error.code).toBe('INSUFFICIENT_CUSTODY_BALANCE');
    expect(day5FailConfirm.body.error.message).toContain('2026-01-08');
    expect(day5FailConfirm.body.error.message).toContain('100.00');

    // Case 3: 100 disbursement dated day 5 -> succeeds and appears in statement chronologically
    const day5OkCreate = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'disbursement',
        purpose: 'contractor_payment',
        extractOverrideReason: 'دفعة اختبار معتمدة من المدير دون مستخلص',
        paymentMethod: 'cash',
        voucherDate: '2026-01-05',
        amount: '100.00',
        partyName: 'مورد يوم 5 مقبول',
        lines: [{ amount: '100.00', projectId: project.id, contractorAccountId: account.id }],
      });
    expect(day5OkCreate.status).toBe(201);
    const day5OkConfirm = await agent
      .post(`/api/v1/vouchers/${day5OkCreate.body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send({});
    expect(day5OkConfirm.status).toBe(200);

    const statementRes = await agent
      .get(`/api/v1/custody/${custody.id}/statement`)
      .set('Authorization', `Bearer ${token}`);
    expect(statementRes.status).toBe(200);
    const movements = statementRes.body.data.movements as Array<{
      effectiveDate: string;
      runningBalance: string;
    }>;
    expect(movements.map((m) => m.effectiveDate)).toEqual([
      '2026-01-01',
      '2026-01-05',
      '2026-01-08',
      '2026-01-10',
    ]);
    for (const m of movements) {
      expect(Number(m.runningBalance)).toBeGreaterThanOrEqual(0);
    }
    expect(movements.map((m) => m.runningBalance)).toEqual([
      '1000.00',
      '900.00',
      '100.00',
      '2100.00',
    ]);
  });

  it('Case 4: rejects disbursement dated before custody.opened_on', async () => {
    const admin = await seedTestAdmin();
    await seedCustodyWithOpening(admin.id, '1000.00', '2026-01-01');
    const { project, account } = await seedProjectAndAccount();

    const agent = buildTestAgent();
    const token = await loginTestAdmin(agent);

    const beforeOpeningCreate = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'disbursement',
        purpose: 'contractor_payment',
        extractOverrideReason: 'دفعة اختبار معتمدة من المدير دون مستخلص',
        paymentMethod: 'cash',
        voucherDate: '2025-12-31',
        amount: '100.00',
        partyName: 'مورد قبل الافتتاح',
        lines: [{ amount: '100.00', projectId: project.id, contractorAccountId: account.id }],
      });
    expect(beforeOpeningCreate.status).toBe(201);

    const confirmRes = await agent
      .post(`/api/v1/vouchers/${beforeOpeningCreate.body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send({});
    expect(confirmRes.status).toBe(409);
    expect(confirmRes.body.error.code).toBe('INSUFFICIENT_CUSTODY_BALANCE');
    expect(confirmRes.body.error.message).toContain('2025-12-31');
    expect(confirmRes.body.error.message).toContain('2026-01-01');
  });
});
