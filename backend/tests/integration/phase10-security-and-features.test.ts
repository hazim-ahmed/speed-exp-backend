import { BankAccount, Attachment } from '../../src/models';
import jwt from 'jsonwebtoken';
import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import { config } from '../../src/config/env';
import {
  AuditEvent,
  Contractor,
  ContractorOrder,
  ContractorProjectAccount,
  DatabaseBackup,
  DisbursementOrderPayment,
  ExpenseCategory,
  Project,
  User,
  Voucher,
} from '../../src/models';
import * as backupService from '../../src/services/backupService';
import { buildTestAgent, loginTestAdmin } from '../helpers/testApp';
import { ensureTestDbReady, resetTestData, seedCustodyWithOpening, seedTestAdmin } from '../helpers/testDb';

const SAMPLE_PDF_BUFFER = Buffer.from('%PDF-1.4\n1 0 obj\n<<>>\nendobj\ntrailer\n<<>>\n%%EOF\n');

describe('Phase 10: Security Hardening, Procurement Role, Disbursement Orders & Transactional Idempotency', () => {
  beforeAll(async () => {
    await ensureTestDbReady();
  });

  beforeEach(async () => {
    await resetTestData();
  });

  it('1. enforces token_version invalidation on legacy tokens, password change, and user permission/role updates', async () => {
    const agent = buildTestAgent();
    const admin = await seedTestAdmin();
    const adminToken = await loginTestAdmin(agent);

    // Legacy JWT without tokenVersion claim MUST be rejected with 401
    const legacyToken = jwt.sign(
      { sub: admin.id, loginName: admin.login_name, role: admin.role },
      config.jwt.secret,
      { expiresIn: '1h' },
    );
    const legacyRes = await agent
      .get('/api/v1/auth/me')
      .set('Authorization', `Bearer ${legacyToken}`);
    expect(legacyRes.status).toBe(401);

    // Change password invalidates current token immediately
    const changeRes = await agent
      .post('/api/v1/auth/change-password')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        currentPassword: 'AdminPassword123!',
        newPassword: 'NewAdminPassword456!',
      });
    expect(changeRes.status).toBe(200);

    const afterChangeRes = await agent
      .get('/api/v1/auth/me')
      .set('Authorization', `Bearer ${adminToken}`);
    expect(afterChangeRes.status).toBe(401);

    // Fresh login succeeds with bumped token_version
    const freshAdminToken = await loginTestAdmin(agent, 'admin', 'NewAdminPassword456!');

    // Create contractor user, then switch role to procurement -> clears contractor_id, invalidates token, writes AuditEvent
    const contractor = await Contractor.create({ name: 'مقاول اختبار', is_active: true });
    const createUserRes = await agent
      .post('/api/v1/users')
      .set('Authorization', `Bearer ${freshAdminToken}`)
      .send({
        fullName: 'حساب مقاول',
        loginName: 'cont1',
        password: 'Password123!',
        role: 'contractor',
        contractorId: contractor.id,
      });
    expect(createUserRes.status).toBe(201);
    const userId = createUserRes.body.data.id as number;

    const contToken = await loginTestAdmin(agent, 'cont1', 'Password123!');
    const updateRes = await agent
      .patch(`/api/v1/users/${userId}`)
      .set('Authorization', `Bearer ${freshAdminToken}`)
      .send({ role: 'procurement' });
    expect(updateRes.status).toBe(200);
    expect(updateRes.body.data.role).toBe('procurement');
    expect(updateRes.body.data.contractorId).toBeNull();

    // Old contractor token is immediately invalidated
    const oldContRes = await agent
      .get('/api/v1/auth/me')
      .set('Authorization', `Bearer ${contToken}`);
    expect(oldContRes.status).toBe(401);

    // AuditEvent logged safely without password
    const audit = await AuditEvent.findOne({
      where: { entity_type: 'user', entity_id: userId, action: 'updated' },
    });
    expect(audit).not.toBeNull();
    expect(audit!.actor_user_id).toBe(admin.id);
    expect(JSON.stringify(audit!.metadata)).not.toContain('Password123!');
  });

  it('2. supports procurement role across all orders, strict delivery item validation, and cancel audit', async () => {
    const agent = buildTestAgent();
    await seedTestAdmin();
    const adminToken = await loginTestAdmin(agent);

    const project = await Project.create({
      cost_center_code: 'P-100',
      name: 'مشروع المشتريات',
      status: 'active',
    });
    const contractor = await Contractor.create({ name: 'مقاول العظم', is_active: true });
    await ContractorProjectAccount.create({
      contractor_id: contractor.id,
      project_id: project.id,
      original_agreed_amount: '50000.00',
      agreed_on: '2026-01-01',
      work_description: 'أعمال عظم',
      status: 'active',
    });

    const procUserRes = await agent
      .post('/api/v1/users')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        fullName: 'مسؤول المشتريات',
        loginName: 'proc1',
        password: 'Password123!',
        role: 'procurement',
      });
    expect(procUserRes.status).toBe(201);
    const procToken = await loginTestAdmin(agent, 'proc1', 'Password123!');

    // Create order
    const orderRes = await agent
      .post('/api/v1/orders')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        projectId: project.id,
        contractorId: contractor.id,
        items: [{ itemName: 'إسمنت', quantity: '100', unit: 'كيس' }],
      });
    expect(orderRes.status).toBe(201);
    const orderId = orderRes.body.data.id as number;
    const itemId = orderRes.body.data.items[0].id as number;

    // Procurement lists all orders and marks unavailable -> provided
    const listRes = await agent
      .get('/api/v1/orders')
      .set('Authorization', `Bearer ${procToken}`);
    expect(listRes.status).toBe(200);
    expect(listRes.body.data).toHaveLength(1);

    const unavailRes = await agent
      .post(`/api/v1/orders/${orderId}/procurement`)
      .set('Authorization', `Bearer ${procToken}`)
      .send({ procurementStatus: 'unavailable', procurementNote: 'نفد من المستودع' });
    expect(unavailRes.status).toBe(200);
    expect(unavailRes.body.data.procurement_status).toBe('unavailable');

    const provRes = await agent
      .post(`/api/v1/orders/${orderId}/procurement`)
      .set('Authorization', `Bearer ${procToken}`)
      .send({ procurementStatus: 'provided', procurementNote: 'تم الشراء والتوريد' });
    expect(provRes.status).toBe(200);
    expect(provRes.body.data.procurement_status).toBe('provided');

    // Approve then test deliverOrder rejecting foreign & duplicate item IDs
    const approveRes = await agent
      .post(`/api/v1/orders/${orderId}/approve`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({});
    expect(approveRes.status).toBe(200);

    const badForeignDeliver = await agent
      .post(`/api/v1/orders/${orderId}/deliver`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ items: [{ id: 999999, receivedQuantity: '10' }] });
    expect(badForeignDeliver.status).toBe(400);

    const badDupDeliver = await agent
      .post(`/api/v1/orders/${orderId}/deliver`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        items: [
          { id: itemId, receivedQuantity: '50' },
          { id: itemId, receivedQuantity: '50' },
        ],
      });
    expect(badDupDeliver.status).toBe(400);

    const goodDeliver = await agent
      .post(`/api/v1/orders/${orderId}/deliver`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ items: [{ id: itemId, receivedQuantity: '95' }] });
    expect(goodDeliver.status).toBe(200);
    expect(goodDeliver.body.data.status).toBe('delivered');

    // Second order: cancel with reason and verify AuditEvent
    const order2Res = await agent
      .post('/api/v1/orders')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        projectId: project.id,
        contractorId: contractor.id,
        items: [{ itemName: 'رمل', quantity: '10', unit: 'متر' }],
      });
    const order2Id = order2Res.body.data.id as number;
    const cancelRes = await agent
      .post(`/api/v1/orders/${order2Id}/cancel`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ reason: 'تم الاستغناء عن المادة' });
    expect(cancelRes.status).toBe(200);

    const cancelAudit = await AuditEvent.findOne({
      where: { entity_type: 'contractor_order', entity_id: order2Id, action: 'cancelled' },
    });
    expect(cancelAudit).not.toBeNull();
    expect(cancelAudit!.reason).toBe('تم الاستغناء عن المادة');
    expect(cancelAudit!.metadata?.previousStatus).toBe('pending');
  });

  it('3. enforces disbursement order permissions, atomic payment, idempotency hash, and concurrent pay serialization', async () => {
    const agent = buildTestAgent();
    const admin = await seedTestAdmin();
    await seedCustodyWithOpening(admin.id, '5000.00', '2026-01-01');
    const adminToken = await loginTestAdmin(agent);

    // Create a procurement user WITHOUT disbursement order permission -> 403
    const userRes = await agent
      .post('/api/v1/users')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        fullName: 'موظف مصرح له لاحقاً',
        loginName: 'emp1',
        password: 'Password123!',
        role: 'procurement',
      });
    const empId = userRes.body.data.id as number;
    let empToken = await loginTestAdmin(agent, 'emp1', 'Password123!');

    const deniedRes = await agent
      .post('/api/v1/disbursement-orders')
      .set('Authorization', `Bearer ${empToken}`)
      .send({
        beneficiaryName: 'محمد السائق',
        orderDate: '2026-02-01',
        amount: '300.00',
        purposeSummary: 'أجرة نقل مواد',
      });
    expect(deniedRes.status).toBe(403);

    // Grant permission -> invalidates old token -> re-login -> can create order
    await agent
      .patch(`/api/v1/users/${empId}`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({ canCreateDisbursementOrders: true });
    empToken = await loginTestAdmin(agent, 'emp1', 'Password123!');

    const createdRes = await agent
      .post('/api/v1/disbursement-orders')
      .set('Authorization', `Bearer ${empToken}`)
      .send({
        beneficiaryName: 'محمد السائق',
        orderDate: '2026-02-01',
        amount: '300.00',
        purposeSummary: 'أجرة نقل مواد',
      });
    expect(createdRes.status).toBe(201);
    const dsbId = createdRes.body.data.id as number;

    // Paying without idempotencyKey -> 400
    const noKeyRes = await agent
      .post(`/api/v1/disbursement-orders/${dsbId}/pay`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        amount: '200.00',
        paymentMethod: 'cash',
        voucherDate: '2026-02-02',
      });
    expect(noKeyRes.status).toBe(400);

    // Pay 200 with key-1 -> succeeds
    const pay1 = await agent
      .post(`/api/v1/disbursement-orders/${dsbId}/pay`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        amount: '200.00',
        paymentMethod: 'cash',
        voucherDate: '2026-02-02',
        idempotencyKey: 'dsb-key-1',
      });
    expect(pay1.status).toBe(200);
    expect(pay1.body.data.paid_amount).toBe('200.00');
    expect(pay1.body.data.status).toBe('partially_paid');

    // Replay exact same key + payload -> 200, still 200.00 paid, only 1 payment row
    const pay1Replay = await agent
      .post(`/api/v1/disbursement-orders/${dsbId}/pay`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        amount: '200.00',
        paymentMethod: 'cash',
        voucherDate: '2026-02-02',
        idempotencyKey: 'dsb-key-1',
      });
    expect(pay1Replay.status).toBe(200);
    expect(pay1Replay.body.data.paid_amount).toBe('200.00');
    expect(await DisbursementOrderPayment.count({ where: { disbursement_order_id: dsbId } })).toBe(1);

    // Replay same key with DIFFERENT amount -> 409 Conflict
    const pay1Mismatch = await agent
      .post(`/api/v1/disbursement-orders/${dsbId}/pay`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        amount: '100.00',
        paymentMethod: 'cash',
        voucherDate: '2026-02-02',
        idempotencyKey: 'dsb-key-1',
      });
    expect(pay1Mismatch.status).toBe(409);

    // Two concurrent requests trying to pay the remaining 100.00 -> only ONE succeeds!
    const [c1, c2] = await Promise.all([
      agent
        .post(`/api/v1/disbursement-orders/${dsbId}/pay`)
        .set('Authorization', `Bearer ${adminToken}`)
        .send({
          amount: '100.00',
          paymentMethod: 'cash',
          voucherDate: '2026-02-03',
          idempotencyKey: 'dsb-key-race-a',
        }),
      agent
        .post(`/api/v1/disbursement-orders/${dsbId}/pay`)
        .set('Authorization', `Bearer ${adminToken}`)
        .send({
          amount: '100.00',
          paymentMethod: 'cash',
          voucherDate: '2026-02-03',
          idempotencyKey: 'dsb-key-race-b',
        }),
    ]);
    const statuses = [c1.status, c2.status].sort();
    expect(statuses).toEqual([200, 409]);
    expect(await DisbursementOrderPayment.count({ where: { disbursement_order_id: dsbId } })).toBe(2);
  });

  it('stores bank proof once with the payment and rolls back invalid files', async () => {
    const agent = buildTestAgent();
    await seedTestAdmin();
    const auth = 'Bearer ' + await loginTestAdmin(agent);
    const bank = await BankAccount.create({
      bank_name: 'Test', account_label: 'Test', account_last4: '4321', opened_on: '2026-01-01',
    });
    const order = await agent.post('/api/v1/disbursement-orders').set('Authorization', auth)
      .send({ beneficiaryName: 'Test', orderDate: '2026-02-01', amount: '300.00', purposeSummary: 'Transfer' })
      .expect(201);
    const pay = (content: string) => agent.post('/api/v1/disbursement-orders/' + order.body.data.id + '/pay')
      .set('Authorization', auth)
      .field({ amount: '100.00', paymentMethod: 'bank_transfer', voucherDate: '2026-02-02',
        bankAccountId: String(bank.id), bankReference: 'Ref-123', idempotencyKey: 'proof-key' })
      .attach('file', Buffer.from(content), 'proof.pdf');
    await pay('invalid').expect(400);
    expect(await DisbursementOrderPayment.count()).toBe(0);
    await pay('%PDF-1.4').expect(200);
    await pay('%PDF-1.4').expect(200);
    await pay('%PDF-1.5').expect(409);
    expect(await Attachment.count({ where: { attachment_type: 'transfer_proof' } })).toBe(1);
    expect(await DisbursementOrderPayment.count()).toBe(1);
  });

  it('4. serializes concurrent Idempotency-Key voucher & order creations inside a single transaction', async () => {
    const agent = buildTestAgent();
    await seedTestAdmin();
    const adminToken = await loginTestAdmin(agent);
    const cat = await ExpenseCategory.create({ name: 'وقود', is_active: true });

    const payload = {
      direction: 'disbursement',
      purpose: 'other',
      paymentMethod: 'cash',
      amount: '250.00',
      voucherDate: '2026-02-10',
      partyName: 'محطة وقود',
      lines: [{ amount: '250.00', expenseCategoryId: cat.id, description: 'بنزين' }],
    };

    const [r1, r2] = await Promise.all([
      agent
        .post('/api/v1/vouchers')
        .set('Authorization', `Bearer ${adminToken}`)
        .set('Idempotency-Key', 'offline-voucher-race-999')
        .send(payload),
      agent
        .post('/api/v1/vouchers')
        .set('Authorization', `Bearer ${adminToken}`)
        .set('Idempotency-Key', 'offline-voucher-race-999')
        .send(payload),
    ]);

    expect(r1.status).toBe(201);
    expect(r2.status).toBe(201);
    expect(r1.body.data.id).toBe(r2.body.data.id);
    expect(await Voucher.count()).toBe(1);

    // Same key with different payload -> 409
    const mismatch = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${adminToken}`)
      .set('Idempotency-Key', 'offline-voucher-race-999')
      .send({ ...payload, amount: '300.00', lines: [{ amount: '300.00', expenseCategoryId: cat.id }] });
    expect(mismatch.status).toBe(409);

    // Same for POST /orders
    const project = await Project.create({ cost_center_code: 'P-200', name: 'مشروع 2', status: 'active' });
    const contractor = await Contractor.create({ name: 'مقاول 2', is_active: true });
    const orderPayload = {
      projectId: project.id,
      contractorId: contractor.id,
      items: [{ itemName: 'حديد', quantity: '5', unit: 'طن' }],
    };
    const [o1, o2] = await Promise.all([
      agent
        .post('/api/v1/orders')
        .set('Authorization', `Bearer ${adminToken}`)
        .set('Idempotency-Key', 'offline-order-race-777')
        .send(orderPayload),
      agent
        .post('/api/v1/orders')
        .set('Authorization', `Bearer ${adminToken}`)
        .set('Idempotency-Key', 'offline-order-race-777')
        .send(orderPayload),
    ]);
    expect(o1.status).toBe(201);
    expect(o2.status).toBe(201);
    expect(o1.body.data.id).toBe(o2.body.data.id);
    expect(await ContractorOrder.count()).toBe(1);
  });

  it('5. blocks supervisor IDOR on admin voucher attachments and cheque event attachments (403 before 404)', async () => {
    const agent = buildTestAgent();
    await seedTestAdmin();
    const adminToken = await loginTestAdmin(agent);
    const cat = await ExpenseCategory.create({ name: 'مواد', is_active: true });

    const supRes = await agent
      .post('/api/v1/users')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        fullName: 'مشرف أ',
        loginName: 'sup_a',
        password: 'Password123!',
        role: 'supervisor',
      });
    expect(supRes.status).toBe(201);
    const supToken = await loginTestAdmin(agent, 'sup_a', 'Password123!');

    const adminVoucher = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        direction: 'disbursement',
        purpose: 'other',
        paymentMethod: 'cash',
        amount: '100.00',
        voucherDate: '2026-02-05',
        partyName: 'مورد',
        lines: [{ amount: '100.00', expenseCategoryId: cat.id }],
      });
    const adminVoucherId = adminVoucher.body.data.id as number;

    const uploadAdminAtt = await agent
      .post('/api/v1/attachments')
      .set('Authorization', `Bearer ${adminToken}`)
      .field('voucherId', String(adminVoucherId))
      .field('attachmentType', 'invoice')
      .attach('file', SAMPLE_PDF_BUFFER, { filename: 'inv.pdf', contentType: 'application/pdf' });
    expect(uploadAdminAtt.status).toBe(201);
    const attId = uploadAdminAtt.body.data.id as number;

    // Supervisor cannot download admin's voucher attachment -> 403
    const supDl = await agent
      .get(`/api/v1/attachments/${attId}/download`)
      .set('Authorization', `Bearer ${supToken}`);
    expect(supDl.status).toBe(403);

    // Supervisor cannot upload to admin's voucher -> 403
    const supUp = await agent
      .post('/api/v1/attachments')
      .set('Authorization', `Bearer ${supToken}`)
      .field('voucherId', String(adminVoucherId))
      .field('attachmentType', 'invoice')
      .attach('file', SAMPLE_PDF_BUFFER, { filename: 'hack.pdf', contentType: 'application/pdf' });
    expect(supUp.status).toBe(403);

    // Supervisor probing nonexistent chequeEventId gets 403 (not 404 existence oracle)
    const supChequeProbe = await agent
      .post('/api/v1/attachments')
      .set('Authorization', `Bearer ${supToken}`)
      .field('chequeEventId', '987654')
      .field('attachmentType', 'cheque_copy')
      .attach('file', SAMPLE_PDF_BUFFER, { filename: 'chq.pdf', contentType: 'application/pdf' });
    expect(supChequeProbe.status).toBe(403);
  });

  it('6. validates calendar dates, manual revenue correction bounds + audit, and backup integrity/corruption rejection', async () => {
    const agent = buildTestAgent();
    const admin = await seedTestAdmin();
    const adminToken = await loginTestAdmin(agent);
    const project = await Project.create({ cost_center_code: 'P-300', name: 'مشروع 3', status: 'active' });

    // Reject impossible calendar date 2026-02-31
    const badDateRes = await agent
      .post(`/api/v1/projects/${project.id}/revenues`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        clientName: 'عميل',
        amount: '1000.00',
        effectiveDate: '2026-02-31',
      });
    expect(badDateRes.status).toBe(400);

    // Create revenue 1000, reject negative correction of -1200 (exceeds original), allow -400
    const rev1 = await agent
      .post(`/api/v1/projects/${project.id}/revenues`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        clientName: 'عميل',
        amount: '1000.00',
        effectiveDate: '2026-02-15',
      });
    expect(rev1.status).toBe(201);
    const revId = rev1.body.data.id as number;

    const overCorr = await agent
      .post(`/api/v1/projects/${project.id}/revenues`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        clientName: 'عميل',
        amount: '-1200.00',
        effectiveDate: '2026-02-16',
        relatedEntryId: revId,
      });
    expect(overCorr.status).toBe(422);

    const okCorr = await agent
      .post(`/api/v1/projects/${project.id}/revenues`)
      .set('Authorization', `Bearer ${adminToken}`)
      .send({
        clientName: 'عميل',
        amount: '-400.00',
        effectiveDate: '2026-02-16',
        relatedEntryId: revId,
      });
    expect(okCorr.status).toBe(201);
    expect(
      await AuditEvent.count({ where: { entity_type: 'project_revenue', action: 'corrected' } }),
    ).toBe(1);

    // Backup snapshot (REPEATABLE READ + checksum) & corruption rejection
    const backup = await backupService.createDatabaseBackup({
      backupType: 'manual',
      createdByUserId: admin.id,
    });
    expect(backup.status).toBe('completed');

    const dl = await backupService.getDatabaseBackupDownload(backup.id, admin.id);
    const parsed = JSON.parse(dl.payloadJson) as {
      manifest: { migrationInventoryStatus: string; checksumSha256: string; appliedMigrationsCount: number };
    };
    expect(parsed.manifest.migrationInventoryStatus).toBe('ok');
    expect(parsed.manifest.appliedMigrationsCount).toBe(30);
    expect(parsed.manifest.checksumSha256).toHaveLength(64);

    // Corrupt backup JSON in DB -> download MUST fail with 500
    await DatabaseBackup.update(
      { payload_json: '{corrupt-json' },
      { where: { id: backup.id } },
    );
    await expect(backupService.getDatabaseBackupDownload(backup.id, admin.id)).rejects.toMatchObject({
      statusCode: 500,
    });
  });
});

