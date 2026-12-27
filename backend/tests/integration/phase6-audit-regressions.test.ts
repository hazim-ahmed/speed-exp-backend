import fs from 'fs/promises';
import path from 'path';
import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { config } from '../../src/config/env';
import {
  BankAccount,
  BankTransaction,
  CashMovement,
  Contractor,
  ContractorProjectAccount,
  Project,
} from '../../src/models';
import { buildTestAgent, loginTestAdmin } from '../helpers/testApp';
import {
  ensureTestDbReady,
  resetTestData,
  seedCustodyWithOpening,
  seedTestAdmin,
} from '../helpers/testDb';

const SAMPLE_PDF_BUFFER = Buffer.from('%PDF-1.4\n1 0 obj\n<<>>\nendobj\ntrailer\n<<>>\n%%EOF\n');

describe('Phase 6: Audit Regressions', () => {
  beforeAll(async () => {
    await ensureTestDbReady();
  });

  beforeEach(async () => {
    await resetTestData();
  });

  it('rejects multi-line correction targeting the same relatedLineId when sum exceeds original amount', async () => {
    const admin = await seedTestAdmin();
    await seedCustodyWithOpening(admin.id, '50000.00');

    const project = await Project.create({ cost_center_code: '111', name: 'مشروع 111' });
    const contractor = await Contractor.create({ name: 'علي حميد' });
    const account = await ContractorProjectAccount.create({
      contractor_id: contractor.id,
      project_id: project.id,
      original_agreed_amount: '30000.00',
      agreed_on: '2026-01-01',
      work_description: 'أعمال خرسانة',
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
        amount: '10000.00',
        voucherDate: '2026-01-10',
        partyName: 'علي حميد',
        lines: [{ amount: '10000.00', contractorAccountId: account.id }],
      });
    expect(draftRes.status).toBe(201);
    const voucherId = draftRes.body.data.id as number;
    const origLineId = draftRes.body.data.lines[0].id as number;

    const confirmRes = await agent
      .post(`/api/v1/vouchers/${voucherId}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();
    expect(confirmRes.status).toBe(200);

    const correctRes = await agent
      .post(`/api/v1/vouchers/${voucherId}/correct`)
      .set('Authorization', `Bearer ${token}`)
      .send({
        paymentMethod: 'cash',
        voucherDate: '2026-01-12',
        reason: 'محاولة استرجاع مكررة على نفس السطر',
        lines: [
          { relatedLineId: origLineId, amount: '6000.00', description: 'جزء أول' },
          { relatedLineId: origLineId, amount: '5000.00', description: 'جزء ثاني' },
        ],
      });
    expect(correctRes.status).toBe(422);
    expect(correctRes.body.error.code).toBe('EXCEEDS_REVERSIBLE_AMOUNT');
  });

  it('rejects mismatched (direction, purpose, paymentMethod) combinations with 400 VALIDATION_ERROR', async () => {
    await seedTestAdmin();
    const agent = buildTestAgent();
    const token = await loginTestAdmin(agent);

    const invalidCases = [
      {
        direction: 'receipt',
        purpose: 'contractor_payment',
        extractOverrideReason: 'دفعة اختبار معتمدة من المدير دون مستخلص',
        paymentMethod: 'cash',
      },
      {
        direction: 'disbursement',
        purpose: 'custody_funding',
        paymentMethod: 'bank_transfer',
      },
      {
        direction: 'receipt',
        purpose: 'custody_funding',
        paymentMethod: 'cheque',
      },
      {
        direction: 'disbursement',
        purpose: 'client_receipt',
        paymentMethod: 'cash',
      },
      {
        direction: 'receipt',
        purpose: 'custody_return',
        paymentMethod: 'bank_transfer',
      },
    ];

    for (const combo of invalidCases) {
      const res = await agent
        .post('/api/v1/vouchers')
        .set('Authorization', `Bearer ${token}`)
        .send({
          ...combo,
          amount: '1000.00',
          voucherDate: '2026-01-15',
          partyName: 'طرف اختبار',
          lines: [{ amount: '1000.00' }],
        });
      expect(res.status).toBe(400);
      expect(res.body.error.code).toBe('VALIDATION_ERROR');
    }
  });

  it('rejects money overflow (1000000000000.00) with 400 VALIDATION_ERROR instead of 500', async () => {
    await seedTestAdmin();
    const agent = buildTestAgent();
    const token = await loginTestAdmin(agent);

    const res = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'disbursement',
        purpose: 'other',
        paymentMethod: 'cash',
        amount: '1000000000000.00',
        voucherDate: '2026-01-15',
        partyName: 'اختبار حد المبلغ',
        lines: [{ amount: '1000000000000.00' }],
      });
    expect(res.status).toBe(400);
    expect(res.body.error.code).toBe('VALIDATION_ERROR');
  });

  it('rejects invalid asOfDate query param on contractor account statement with 400 VALIDATION_ERROR', async () => {
    await seedTestAdmin();
    const project = await Project.create({ cost_center_code: '111', name: 'مشروع 111' });
    const contractor = await Contractor.create({ name: 'علي حميد' });
    const account = await ContractorProjectAccount.create({
      contractor_id: contractor.id,
      project_id: project.id,
      original_agreed_amount: '10000.00',
      agreed_on: '2026-01-01',
      work_description: 'أعمال',
    });

    const agent = buildTestAgent();
    const token = await loginTestAdmin(agent);

    const res = await agent
      .get(`/api/v1/contractor-accounts/${account.id}/statement?asOfDate=invalid-date`)
      .set('Authorization', `Bearer ${token}`);
    expect(res.status).toBe(400);
    expect(res.body.error.code).toBe('VALIDATION_ERROR');
  });

  it('reconstructs historical cheque status on asOfDate for contractor statement and project P&L, and blocks correcting un-cleared/bounced cheque vouchers', async () => {
    await seedTestAdmin();
    const bank = await BankAccount.create({
      bank_name: 'بنك الرياض',
      account_label: 'حساب المشاريع',
      account_last4: '3344',
      opened_on: '2026-01-01',
    });
    await BankTransaction.create({
      bank_account_id: bank.id,
      transaction_type: 'opening',
      direction: 'inflow',
      amount: '50000.00',
      effective_date: '2026-01-01',
      bank_reference: 'OPENING',
    });

    const project = await Project.create({ cost_center_code: '111', name: 'مشروع 111' });
    const contractor = await Contractor.create({ name: 'علي حميد' });
    const account = await ContractorProjectAccount.create({
      contractor_id: contractor.id,
      project_id: project.id,
      original_agreed_amount: '20000.00',
      agreed_on: '2026-01-01',
      work_description: 'أعمال حدادة',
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
        paymentMethod: 'cheque',
        amount: '3000.00',
        voucherDate: '2026-02-10',
        partyName: 'علي حميد',
        cheque: {
          bankAccountId: bank.id,
          chequeNo: 'CHQ-HIST-01',
          issuedOn: '2026-02-10',
          dueOn: '2026-02-20',
        },
        lines: [{ amount: '3000.00', contractorAccountId: account.id }],
      });
    expect(draft.status).toBe(201);
    const voucherId = draft.body.data.id as number;
    const origLineId = draft.body.data.lines[0].id as number;

    const confirmed = await agent
      .post(`/api/v1/vouchers/${voucherId}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();
    expect(confirmed.status).toBe(200);
    const chequeId = confirmed.body.data.cheque.id as number;

    // Delivered on 2026-02-12
    const deliverRes = await agent
      .post(`/api/v1/cheques/${chequeId}/deliver`)
      .set('Authorization', `Bearer ${token}`)
      .send({ eventDate: '2026-02-12', note: 'تم التسليم' });
    expect(deliverRes.status).toBe(200);

    // Un-cleared (delivered) cheque voucher cannot be corrected
    const correctWhileDelivered = await agent
      .post(`/api/v1/vouchers/${voucherId}/correct`)
      .set('Authorization', `Bearer ${token}`)
      .send({
        paymentMethod: 'cash',
        voucherDate: '2026-02-15',
        reason: 'تصحيح قبل الصرف',
        lines: [{ relatedLineId: origLineId, amount: '1000.00' }],
      });
    expect(correctWhileDelivered.status).toBe(409);

    // Bounced on 2026-02-20
    const bounceRes = await agent
      .post(`/api/v1/cheques/${chequeId}/bounce`)
      .set('Authorization', `Bearer ${token}`)
      .send({ eventDate: '2026-02-20', note: 'مرتجع' });
    expect(bounceRes.status).toBe(200);

    // Bounced cheque voucher also cannot be corrected (409)
    const correctWhileBounced = await agent
      .post(`/api/v1/vouchers/${voucherId}/correct`)
      .set('Authorization', `Bearer ${token}`)
      .send({
        paymentMethod: 'cash',
        voucherDate: '2026-02-22',
        reason: 'تصحيح شيك مرتد',
        lines: [{ relatedLineId: origLineId, amount: '1000.00' }],
      });
    expect(correctWhileBounced.status).toBe(409);

    // Historical asOfDate = 2026-02-15 (between deliver 2026-02-12 and bounce 2026-02-20)
    const stmtMid = await agent
      .get(`/api/v1/contractor-accounts/${account.id}/statement?asOfDate=2026-02-15`)
      .set('Authorization', `Bearer ${token}`);
    expect(stmtMid.status).toBe(200);
    expect(stmtMid.body.data.pendingCheques).toBe('3000.00');

    const pnlMid = await agent
      .get(`/api/v1/reports/projects/${project.id}/pnl?asOfDate=2026-02-15`)
      .set('Authorization', `Bearer ${token}`);
    expect(pnlMid.status).toBe(200);
    expect(pnlMid.body.data.cashFlowSummary.totalPendingCheques).toBe('3000.00');
    expect(pnlMid.body.data.contractors[0].pendingCheques).toBe('3000.00');

    // Historical asOfDate = 2026-02-25 (after bounce 2026-02-20)
    const stmtAfter = await agent
      .get(`/api/v1/contractor-accounts/${account.id}/statement?asOfDate=2026-02-25`)
      .set('Authorization', `Bearer ${token}`);
    expect(stmtAfter.status).toBe(200);
    expect(stmtAfter.body.data.pendingCheques).toBe('0.00');

    const pnlAfter = await agent
      .get(`/api/v1/reports/projects/${project.id}/pnl?asOfDate=2026-02-25`)
      .set('Authorization', `Bearer ${token}`);
    expect(pnlAfter.status).toBe(200);
    expect(pnlAfter.body.data.cashFlowSummary.totalPendingCheques).toBe('0.00');
    expect(pnlAfter.body.data.contractors[0].pendingCheques).toBe('0.00');
  });

  it('rejects invalid multipart voucherId ("1.5", "abc") with 400 VALIDATION_ERROR and downloads attachments inside a dot-prefixed directory', async () => {
    await seedTestAdmin();
    const agent = buildTestAgent();
    const token = await loginTestAdmin(agent);

    const badDecimal = await agent
      .post('/api/v1/attachments')
      .set('Authorization', `Bearer ${token}`)
      .field('voucherId', '1.5')
      .field('attachmentType', 'other')
      .attach('file', SAMPLE_PDF_BUFFER, {
        filename: 'proof.pdf',
        contentType: 'application/pdf',
      });
    expect(badDecimal.status).toBe(400);
    expect(badDecimal.body.error.code).toBe('VALIDATION_ERROR');

    const badAlpha = await agent
      .post('/api/v1/attachments')
      .set('Authorization', `Bearer ${token}`)
      .field('voucherId', 'abc')
      .field('attachmentType', 'other')
      .attach('file', SAMPLE_PDF_BUFFER, {
        filename: 'proof.pdf',
        contentType: 'application/pdf',
      });
    expect(badAlpha.status).toBe(400);
    expect(badAlpha.body.error.code).toBe('VALIDATION_ERROR');

    // Create a draft voucher and upload/download attachment in a dot-prefixed storage directory
    const draft = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'disbursement',
        purpose: 'other',
        paymentMethod: 'cash',
        amount: '500.00',
        voucherDate: '2026-01-15',
        partyName: 'اختبار مرفق',
        lines: [{ amount: '500.00' }],
      });
    expect(draft.status).toBe(201);
    const voucherId = draft.body.data.id as number;

    const origStorageDir = config.storage.dir;
    const dotStorageDir = path.resolve(process.cwd(), '.dot-audit-storage');
    config.storage.dir = dotStorageDir;
    try {
      const uploadRes = await agent
        .post('/api/v1/attachments')
        .set('Authorization', `Bearer ${token}`)
        .field('voucherId', String(voucherId))
        .field('attachmentType', 'receipt_copy')
        .attach('file', SAMPLE_PDF_BUFFER, {
          filename: 'dotdir-proof.pdf',
          contentType: 'application/pdf',
        });
      expect(uploadRes.status).toBe(201);

      const downloadRes = await agent
        .get(`/api/v1/attachments/${uploadRes.body.data.id}/download`)
        .set('Authorization', `Bearer ${token}`);
      expect(downloadRes.status).toBe(200);
      expect(downloadRes.headers['content-type']).toContain('application/pdf');
      const downloadedBuf = Buffer.isBuffer(downloadRes.body)
        ? downloadRes.body
        : Buffer.from(downloadRes.text || '');
      expect(downloadedBuf.equals(SAMPLE_PDF_BUFFER)).toBe(true);
    } finally {
      config.storage.dir = origStorageDir;
      await fs.rm(dotStorageDir, { recursive: true, force: true });
    }
  });

  it('documents PATCH /expense-categories/{id}, PATCH /contractors/{id}, POST /vouchers/{id}/cancel-draft, and GET /cheques filter params in OpenAPI spec', async () => {
    const agent = buildTestAgent();
    const res = await agent.get('/api/v1/openapi.json');
    expect(res.status).toBe(200);

    const paths = res.body.paths;
    expect(paths['/expense-categories/{id}']?.patch).toBeDefined();
    expect(paths['/contractors/{id}']?.patch).toBeDefined();
    expect(paths['/vouchers/{id}/cancel-draft']?.post).toBeDefined();

    const chequesGetParams: Array<{ name: string; in: string }> =
      paths['/cheques']?.get?.parameters ?? [];
    const queryParamNames = chequesGetParams
      .filter((p) => p.in === 'query')
      .map((p) => p.name);
    expect(queryParamNames).toEqual(
      expect.arrayContaining(['status', 'bankAccountId', 'fromDueDate', 'toDueDate']),
    );
  });

  it('allows cash receipt custody_funding without bank details, increases custody balance, creates 1 cash inflow and 0 bank transactions, and excludes from project P&L', async () => {
    const admin = await seedTestAdmin();
    const custody = await seedCustodyWithOpening(admin.id, '10000.00');
    const project = await Project.create({ cost_center_code: '111', name: 'مشروع 111' });

    const agent = buildTestAgent();
    const token = await loginTestAdmin(agent);

    // Must still reject attaching a project to custody_funding
    const badLine = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'receipt',
        purpose: 'custody_funding',
        paymentMethod: 'cash',
        amount: '2500.00',
        voucherDate: '2026-01-15',
        partyName: 'تمويل نقدي',
        lines: [{ amount: '2500.00', projectId: project.id }],
      });
    expect(badLine.status).toBe(400);
    expect(badLine.body.error.code).toBe('INVALID_LINE_ASSOCIATION');

    const draft = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'receipt',
        purpose: 'custody_funding',
        paymentMethod: 'cash',
        amount: '2500.00',
        voucherDate: '2026-01-15',
        partyName: 'تمويل نقدي مباشر للعهدة',
        description: 'إيداع نقدي لزيادة رصيد العهدة',
        lines: [{ amount: '2500.00' }],
      });
    expect(draft.status).toBe(201);
    const voucherId = draft.body.data.id as number;

    const confirmed = await agent
      .post(`/api/v1/vouchers/${voucherId}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();
    expect(confirmed.status).toBe(200);
    expect(confirmed.body.data.status).toBe('confirmed');
    expect(confirmed.body.data.voucher_no).toMatch(/^\d{2}-\d{4}$/);

    const cashMovements = await CashMovement.findAll({ where: { voucher_id: voucherId } });
    expect(cashMovements).toHaveLength(1);
    expect(cashMovements[0].movement_type).toBe('inflow');
    expect(cashMovements[0].amount).toBe('2500.00');

    const bankTxs = await BankTransaction.findAll({ where: { voucher_id: voucherId } });
    expect(bankTxs).toHaveLength(0);

    const custodyStmt = await agent
      .get(`/api/v1/custody/${custody.id}/statement`)
      .set('Authorization', `Bearer ${token}`);
    expect(custodyStmt.status).toBe(200);
    expect(custodyStmt.body.data.closingBalance).toBe('12500.00');

    const journal = await agent
      .get('/api/v1/journals/daily?date=2026-01-15')
      .set('Authorization', `Bearer ${token}`);
    expect(journal.status).toBe(200);
    expect(journal.body.data.sections.cashMovements.some((e: { voucherId: number }) => e.voucherId === voucherId)).toBe(true);
    expect(journal.body.data.sections.bankTransfers.some((e: { voucherId: number }) => e.voucherId === voucherId)).toBe(false);

    const pnl = await agent
      .get(`/api/v1/reports/projects/${project.id}/pnl`)
      .set('Authorization', `Bearer ${token}`);
    expect(pnl.status).toBe(200);
    expect(pnl.body.data.profitAndLoss.netRecognizedRevenue).toBe('0.00');
    expect(pnl.body.data.cashFlowSummary.totalCollected).toBe('0.00');
  });
});
