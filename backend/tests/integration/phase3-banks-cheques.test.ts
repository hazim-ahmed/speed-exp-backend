import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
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

describe('Phase 3: Banks, Transfers, Cheques & Attachments', () => {
  beforeAll(async () => {
    await ensureTestDbReady();
  });

  beforeEach(async () => {
    await resetTestData();
  });

  it('records bank-to-custody funding as two opposing linked movements', async () => {
    const admin = await seedTestAdmin();
    const custody = await seedCustodyWithOpening(admin.id, '1000.00');
    const bank = await BankAccount.create({
      bank_name: 'مصرف الراجحي',
      account_label: 'حساب التشغيل الرئيسي',
      account_last4: '4321',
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

    const agent = buildTestAgent();
    const token = await loginTestAdmin(agent);

    const draft = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'receipt',
        purpose: 'custody_funding',
        paymentMethod: 'bank_transfer',
        amount: '5000.00',
        voucherDate: '2026-01-05',
        partyName: 'تمويل العهدة من البنك',
        bankAccountId: bank.id,
        bankReference: 'TRF-FUND-01',
        bankExecutionDate: '2026-01-05',
        lines: [{ amount: '5000.00', description: 'تغذية العهدة' }],
      });
    expect(draft.status).toBe(201);

    const confirmRes = await agent
      .post(`/api/v1/vouchers/${draft.body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();
    expect(confirmRes.status).toBe(200);

    const custodyRes = await agent
      .get(`/api/v1/custody/${custody.id}/statement`)
      .set('Authorization', `Bearer ${token}`);
    expect(custodyRes.status).toBe(200);
    expect(custodyRes.body.data.closingBalance).toBe('6000.00');

    const bankRes = await agent
      .get(`/api/v1/bank-accounts/${bank.id}/statement`)
      .set('Authorization', `Bearer ${token}`);
    expect(bankRes.status).toBe(200);
    expect(bankRes.body.data.closingBalance).toBe('45000.00');

    const cashMovements = await CashMovement.count({ where: { voucher_id: draft.body.data.id } });
    const bankTxs = await BankTransaction.count({ where: { voucher_id: draft.body.data.id } });
    expect(cashMovements).toBe(1);
    expect(bankTxs).toBe(1);
  });

  it('requires proof attachment and distributes single bank transfer across two projects', async () => {
    await seedTestAdmin();
    const bank = await BankAccount.create({
      bank_name: 'البنك الأهلي',
      account_label: 'حساب المقاولين',
      account_last4: '9876',
      opened_on: '2026-01-01',
    });
    await BankTransaction.create({
      bank_account_id: bank.id,
      transaction_type: 'opening',
      direction: 'inflow',
      amount: '100000.00',
      effective_date: '2026-01-01',
      bank_reference: 'OPENING',
    });

    const p1 = await Project.create({ cost_center_code: '111', name: 'مشروع 111' });
    const p2 = await Project.create({ cost_center_code: '222', name: 'مشروع 222' });
    const contractor = await Contractor.create({ name: 'علي حميد' });
    const acc1 = await ContractorProjectAccount.create({
      contractor_id: contractor.id,
      project_id: p1.id,
      original_agreed_amount: '30000.00',
      agreed_on: '2026-01-01',
      work_description: 'أعمال مشروع 111',
    });
    const acc2 = await ContractorProjectAccount.create({
      contractor_id: contractor.id,
      project_id: p2.id,
      original_agreed_amount: '20000.00',
      agreed_on: '2026-01-01',
      work_description: 'أعمال مشروع 222',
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
        paymentMethod: 'bank_transfer',
        amount: '15000.00',
        voucherDate: '2026-01-10',
        partyName: 'علي حميد',
        bankAccountId: bank.id,
        bankReference: 'WT-2026-991',
        bankExecutionDate: '2026-01-10',
        lines: [
          { amount: '10000.00', projectId: p1.id, contractorAccountId: acc1.id },
          { amount: '5000.00', projectId: p2.id, contractorAccountId: acc2.id },
        ],
      });
    expect(draft.status).toBe(201);
    const voucherId = draft.body.data.id as number;

    // Must fail without proof attachment
    const confirmWithoutProof = await agent
      .post(`/api/v1/vouchers/${voucherId}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();
    expect(confirmWithoutProof.status).toBe(400);
    expect(confirmWithoutProof.body.error.code).toBe('BANK_PROOF_REQUIRED');

    // Upload transfer proof PDF
    const uploadRes = await agent
      .post('/api/v1/attachments')
      .set('Authorization', `Bearer ${token}`)
      .field('voucherId', String(voucherId))
      .field('attachmentType', 'transfer_proof')
      .attach('file', SAMPLE_PDF_BUFFER, {
        filename: 'transfer-proof.pdf',
        contentType: 'application/pdf',
      });
    expect(uploadRes.status).toBe(201);

    // Download proof via protected API
    const downloadRes = await agent
      .get(`/api/v1/attachments/${uploadRes.body.data.id}/download`)
      .set('Authorization', `Bearer ${token}`);
    expect(downloadRes.status).toBe(200);
    expect(downloadRes.headers['content-type']).toContain('application/pdf');

    // Confirm bank transfer
    const confirmRes = await agent
      .post(`/api/v1/vouchers/${voucherId}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();
    expect(confirmRes.status).toBe(200);

    // Only ONE bank transaction for the combined transfer
    const txCount = await BankTransaction.count({ where: { voucher_id: voucherId } });
    expect(txCount).toBe(1);

    // Contractor statements reflect exact split across both projects
    const s1 = await agent
      .get(`/api/v1/contractor-accounts/${acc1.id}/statement`)
      .set('Authorization', `Bearer ${token}`);
    const s2 = await agent
      .get(`/api/v1/contractor-accounts/${acc2.id}/statement`)
      .set('Authorization', `Bearer ${token}`);

    expect(s1.body.data.paidBankTransfer).toBe('10000.00');
    expect(s1.body.data.remainingFromAgreement).toBe('20000.00');
    expect(s2.body.data.paidBankTransfer).toBe('5000.00');
    expect(s2.body.data.remainingFromAgreement).toBe('15000.00');
  });

  it('handles cheque lifecycle, idempotent clearing, and bounce before clearing', async () => {
    await seedTestAdmin();
    const bank = await BankAccount.create({
      bank_name: 'بنك الرياض',
      account_label: 'حساب الشيكات',
      account_last4: '1122',
      opened_on: '2026-01-01',
    });
    await BankTransaction.create({
      bank_account_id: bank.id,
      transaction_type: 'opening',
      direction: 'inflow',
      amount: '80000.00',
      effective_date: '2026-01-01',
      bank_reference: 'OPENING',
    });

    const project = await Project.create({ cost_center_code: '111', name: 'مشروع 111' });
    const contractor = await Contractor.create({ name: 'علي حميد' });
    const account = await ContractorProjectAccount.create({
      contractor_id: contractor.id,
      project_id: project.id,
      original_agreed_amount: '30000.00',
      agreed_on: '2026-01-01',
      work_description: 'أعمال نجارة',
    });

    const agent = buildTestAgent();
    const token = await loginTestAdmin(agent);

    // Cheque 1: issued -> delivered -> cleared (with idempotent retry)
    const d1 = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'disbursement',
        purpose: 'contractor_payment',
        extractOverrideReason: 'دفعة اختبار معتمدة من المدير دون مستخلص',
        paymentMethod: 'cheque',
        amount: '10000.00',
        voucherDate: '2026-01-10',
        partyName: 'علي حميد',
        cheque: {
          bankAccountId: bank.id,
          chequeNo: 'CHQ-1001',
          issuedOn: '2026-01-10',
          dueOn: '2026-01-20',
        },
        lines: [{ amount: '10000.00', contractorAccountId: account.id }],
      });
    const c1 = await agent
      .post(`/api/v1/vouchers/${d1.body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();
    expect(c1.status).toBe(200);
    const cheque1Id = c1.body.data.cheque.id as number;

    // Deliver cheque 1 -> pendingCheques = 10000.00, availableToPay = 20000.00
    const del1 = await agent
      .post(`/api/v1/cheques/${cheque1Id}/deliver`)
      .set('Authorization', `Bearer ${token}`)
      .send({ eventDate: '2026-01-11', note: 'سُلم للمقاول' });
    expect(del1.status).toBe(200);
    expect(del1.body.data.current_status).toBe('delivered');

    let stmt = await agent
      .get(`/api/v1/contractor-accounts/${account.id}/statement`)
      .set('Authorization', `Bearer ${token}`);
    expect(stmt.body.data.pendingCheques).toBe('10000.00');
    expect(stmt.body.data.netPaid).toBe('0.00');
    expect(stmt.body.data.availableToPay).toBe('20000.00');

    // Clear cheque 1 twice -> idempotent!
    const clr1 = await agent
      .post(`/api/v1/cheques/${cheque1Id}/clear`)
      .set('Authorization', `Bearer ${token}`)
      .send({ eventDate: '2026-01-20', note: 'تم الصرف من البنك' });
    expect(clr1.status).toBe(200);
    expect(clr1.body.idempotent).toBe(false);

    const clr1Retry = await agent
      .post(`/api/v1/cheques/${cheque1Id}/clear`)
      .set('Authorization', `Bearer ${token}`)
      .send({ eventDate: '2026-01-20' });
    expect(clr1Retry.status).toBe(200);
    expect(clr1Retry.body.idempotent).toBe(true);

    const txCount1 = await BankTransaction.count({ where: { voucher_id: d1.body.data.id } });
    expect(txCount1).toBe(1);

    stmt = await agent
      .get(`/api/v1/contractor-accounts/${account.id}/statement`)
      .set('Authorization', `Bearer ${token}`);
    expect(stmt.body.data.pendingCheques).toBe('0.00');
    expect(stmt.body.data.paidChequesCleared).toBe('10000.00');
    expect(stmt.body.data.netPaid).toBe('10000.00');
    expect(stmt.body.data.availableToPay).toBe('20000.00');

    // Cheque 2: issued -> delivered -> bounced -> releases pending amount & prevents clearing
    const d2 = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'disbursement',
        purpose: 'contractor_payment',
        extractOverrideReason: 'دفعة اختبار معتمدة من المدير دون مستخلص',
        paymentMethod: 'cheque',
        amount: '8000.00',
        voucherDate: '2026-01-22',
        partyName: 'علي حميد',
        cheque: {
          bankAccountId: bank.id,
          chequeNo: 'CHQ-1002',
          issuedOn: '2026-01-22',
          dueOn: '2026-01-30',
        },
        lines: [{ amount: '8000.00', contractorAccountId: account.id }],
      });
    const c2 = await agent
      .post(`/api/v1/vouchers/${d2.body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();
    const cheque2Id = c2.body.data.cheque.id as number;

    await agent
      .post(`/api/v1/cheques/${cheque2Id}/deliver`)
      .set('Authorization', `Bearer ${token}`)
      .send({ eventDate: '2026-01-23' });

    stmt = await agent
      .get(`/api/v1/contractor-accounts/${account.id}/statement`)
      .set('Authorization', `Bearer ${token}`);
    expect(stmt.body.data.pendingCheques).toBe('8000.00');
    expect(stmt.body.data.availableToPay).toBe('12000.00');

    const bounceRes = await agent
      .post(`/api/v1/cheques/${cheque2Id}/bounce`)
      .set('Authorization', `Bearer ${token}`)
      .send({ eventDate: '2026-01-30', note: 'ارتداد قبل الصرف' });
    expect(bounceRes.status).toBe(200);
    expect(bounceRes.body.data.current_status).toBe('bounced');

    // Cannot clear after bounce
    const clearAfterBounce = await agent
      .post(`/api/v1/cheques/${cheque2Id}/clear`)
      .set('Authorization', `Bearer ${token}`)
      .send({ eventDate: '2026-01-31' });
    expect(clearAfterBounce.status).toBe(409);
    expect(clearAfterBounce.body.error.code).toBe('CHEQUE_ALREADY_TERMINAL');

    const txCount2 = await BankTransaction.count({ where: { voucher_id: d2.body.data.id } });
    expect(txCount2).toBe(0);

    stmt = await agent
      .get(`/api/v1/contractor-accounts/${account.id}/statement`)
      .set('Authorization', `Bearer ${token}`);
    expect(stmt.body.data.pendingCheques).toBe('0.00');
    expect(stmt.body.data.availableToPay).toBe('20000.00');
  });
});
