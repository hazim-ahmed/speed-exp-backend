import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { Contractor, ContractorProjectAccount, Project } from '../../src/models';
import { buildTestAgent, loginTestAdmin } from '../helpers/testApp';
import { ensureTestDbReady, resetTestData, seedTestAdmin } from '../helpers/testDb';

describe('Phase 5: Health, OpenAPI Spec & Contractor Adjustments', () => {
  beforeAll(async () => {
    await ensureTestDbReady();
  });

  beforeEach(async () => {
    await resetTestData();
  });

  it('serves health check and OpenAPI 3.0 specification', async () => {
    const agent = buildTestAgent();

    const health = await agent.get('/api/v1/health');
    expect(health.status).toBe(200);
    expect(health.body.data.status).toBe('ok');

    const openapi = await agent.get('/api/v1/openapi.json');
    expect(openapi.status).toBe(200);
    expect(openapi.body.openapi).toBe('3.0.3');
    expect(openapi.body.paths['/vouchers/{id}/pdf']).toBeDefined();
    expect(openapi.body.paths['/reports/projects/{id}/pnl']).toBeDefined();
  });

  it('calculates contractor agreement adjustments (increase & decrease) with audit trail', async () => {
    await seedTestAdmin();
    const project = await Project.create({ cost_center_code: '111', name: 'مشروع 111' });
    const contractor = await Contractor.create({ name: 'علي حميد' });
    const account = await ContractorProjectAccount.create({
      contractor_id: contractor.id,
      project_id: project.id,
      original_agreed_amount: '30000.00',
      agreed_on: '2026-01-01',
      work_description: 'أعمال لياسة',
    });

    const agent = buildTestAgent();
    const token = await loginTestAdmin(agent);

    const inc = await agent
      .post(`/api/v1/contractor-accounts/${account.id}/adjustments`)
      .set('Authorization', `Bearer ${token}`)
      .send({
        adjustmentType: 'increase',
        amount: '5000.00',
        effectiveDate: '2026-01-10',
        reason: 'أعمال إضافية للدور الثاني',
      });
    expect(inc.status).toBe(201);
    expect(inc.body.data.statement.currentAgreedAmount).toBe('35000.00');

    const dec = await agent
      .post(`/api/v1/contractor-accounts/${account.id}/adjustments`)
      .set('Authorization', `Bearer ${token}`)
      .send({
        adjustmentType: 'decrease',
        amount: '2000.00',
        effectiveDate: '2026-01-12',
        reason: 'تخفيض بند خارجي',
      });
    expect(dec.status).toBe(201);
    expect(dec.body.data.statement.currentAgreedAmount).toBe('33000.00');

    const contractorSummary = await agent
      .get(`/api/v1/contractors/${contractor.id}`)
      .set('Authorization', `Bearer ${token}`);
    expect(contractorSummary.status).toBe(200);
    expect(contractorSummary.body.data.summary.totalAgreedAmount).toBe('33000.00');
  });

  it('exposes Content-Disposition and allows cross-origin reads for Flutter Web downloads', async () => {
    await seedTestAdmin();
    const project = await Project.create({ cost_center_code: '222', name: 'مشروع 222' });
    const agent = buildTestAgent();
    const token = await loginTestAdmin(agent);

    const health = await agent
      .get('/api/v1/health')
      .set('Origin', 'http://localhost:8080');
    expect(health.status).toBe(200);
    expect(health.headers['access-control-allow-origin']).toBe('*');
    expect(health.headers['access-control-expose-headers']).toContain('Content-Disposition');
    expect(health.headers['cross-origin-resource-policy']).toBe('cross-origin');

    const draft = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'receipt',
        purpose: 'client_receipt',
        paymentMethod: 'cash',
        amount: '1000.00',
        voucherDate: '2026-01-15',
        partyName: 'عميل اختبار',
        lines: [{ amount: '1000.00', projectId: project.id }],
      });
    expect(draft.status).toBe(201);

    const upload = await agent
      .post('/api/v1/attachments')
      .set('Authorization', `Bearer ${token}`)
      .field('voucherId', String(draft.body.data.id))
      .field('attachmentType', 'receipt_proof')
      .attach('file', Buffer.from('%PDF-1.4\n%test\n'), {
        filename: 'proof.pdf',
        contentType: 'application/pdf',
      });
    expect(upload.status).toBe(201);

    const download = await agent
      .get(`/api/v1/attachments/${upload.body.data.id}/download`)
      .set('Origin', 'http://localhost:8080')
      .set('Authorization', `Bearer ${token}`);
    expect(download.status).toBe(200);
    expect(download.headers['access-control-allow-origin']).toBe('*');
    expect(download.headers['access-control-expose-headers']).toContain('Content-Disposition');
    expect(download.headers['content-disposition']).toContain('proof.pdf');
  });
});
