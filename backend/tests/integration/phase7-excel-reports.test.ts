import ExcelJS from 'exceljs';
import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import {
  BankAccount,
  BankTransaction,
  Contractor,
  ContractorProjectAccount,
  ExpenseCategory,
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

async function loadWorkbookFromResponse(
  agent: ReturnType<typeof buildTestAgent>,
  url: string,
  token: string,
) {
  const res = await agent
    .get(url)
    .set('Origin', 'http://localhost:8080')
    .set('Authorization', `Bearer ${token}`)
    .buffer(true)
    .parse((r, cb) => {
      const chunks: Buffer[] = [];
      r.on('data', (c: Buffer) => chunks.push(c));
      r.on('end', () => cb(null, Buffer.concat(chunks)));
    });
  expect(res.status).toBe(200);
  expect(res.headers['content-type']).toContain(
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  );
  expect(res.headers['access-control-expose-headers']).toContain('Content-Disposition');

  const wb = new ExcelJS.Workbook();
  const buf = res.body as Buffer;
  await wb.xlsx.load(buf as unknown as ArrayBuffer);
  return { res, wb };
}

describe('Phase 7: Excel (.xlsx) Reports — Project P&L & Expenses', () => {
  beforeAll(async () => {
    await ensureTestDbReady();
  });

  beforeEach(async () => {
    await resetTestData();
  });

  it('requires authentication (401) on Project P&L Excel and Expenses report endpoints', async () => {
    const agent = buildTestAgent();
    const r1 = await agent.get('/api/v1/reports/projects/1/pnl/excel');
    const r2 = await agent.get('/api/v1/reports/expenses');
    const r3 = await agent.get('/api/v1/reports/expenses/excel');
    expect(r1.status).toBe(401);
    expect(r2.status).toBe(401);
    expect(r3.status).toBe(401);
  });

  it('exports Project 111 P&L workbook with 3 RTL sheets, text codes, and exact numeric P&L (-5,000 loss)', async () => {
    const admin = await seedTestAdmin();
    await seedCustodyWithOpening(admin.id, '100000.00');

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
      work_description: 'أعمال لياسة وبلاط',
    });
    const cat = await ExpenseCategory.create({ name: 'مواد بناء' });

    const agent = buildTestAgent();
    const token = await loginTestAdmin(agent);

    // 30,000 revenue
    const rev = await agent
      .post(`/api/v1/projects/${project.id}/revenues`)
      .set('Authorization', `Bearer ${token}`)
      .send({
        clientName: 'عميل 111',
        amount: '30000.00',
        effectiveDate: '2026-01-10',
        referenceNo: 'INV-111',
        description: 'مستخلص أول',
      });
    expect(rev.status).toBe(201);

    // 20,000 executed contractor work
    const cw = await agent
      .post(`/api/v1/projects/${project.id}/costs`)
      .set('Authorization', `Bearer ${token}`)
      .send({
        costType: 'contractor_work',
        contractorAccountId: account.id,
        amount: '20000.00',
        effectiveDate: '2026-01-12',
        description: 'منفذ علي حميد',
      });
    expect(cw.status).toBe(201);

    // 15,000 direct expense
    const de = await agent
      .post(`/api/v1/projects/${project.id}/costs`)
      .set('Authorization', `Bearer ${token}`)
      .send({
        costType: 'direct_expense',
        expenseCategoryId: cat.id,
        amount: '15000.00',
        effectiveDate: '2026-01-15',
        description: 'توريد حديد وإسمنت',
      });
    expect(de.status).toBe(201);

    // 12,000 cash payment to Ali Hamid
    const payDraft = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'disbursement',
        purpose: 'contractor_payment',
        extractOverrideReason: 'دفعة اختبار معتمدة من المدير دون مستخلص',
        paymentMethod: 'cash',
        amount: '12000.00',
        voucherDate: '2026-01-16',
        partyName: 'علي حميد',
        lines: [{ amount: '12000.00', contractorAccountId: account.id }],
      });
    expect(payDraft.status).toBe(201);
    const payConf = await agent
      .post(`/api/v1/vouchers/${payDraft.body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();
    expect(payConf.status).toBe(200);

    const { res, wb } = await loadWorkbookFromResponse(
      agent,
      `/api/v1/reports/projects/${project.id}/pnl/excel?asOfDate=2026-01-31`,
      token,
    );
    expect(res.headers['content-disposition']).toContain('project-111-pnl-2026-01-31.xlsx');

    expect(wb.worksheets.map((ws) => ws.name)).toEqual([
      'ملخص المشروع',
      'الصرف والتكلفة حسب البند',
      'المقاولون',
      'تفاصيل الإيرادات والتكاليف',
    ]);
    for (const ws of wb.worksheets) {
      expect(ws.views[0]?.rightToLeft).toBe(true);
    }

    const summarySheet = wb.getWorksheet('ملخص المشروع')!;
    // Find costCenterCode row
    let foundCode = false;
    let revVal: unknown;
    let costVal: unknown;
    let resultVal: unknown;
    let resultLabel: unknown;
    summarySheet.eachRow((row) => {
      const label = row.getCell(1).value;
      const val = row.getCell(2).value;
      if (label === 'رقم مركز التكلفة') {
        expect(val).toBe('111');
        expect(row.getCell(2).numFmt).toBe('@');
        foundCode = true;
      } else if (label === 'صافي الإيرادات المثبتة') {
        revVal = val;
        expect(row.getCell(2).numFmt).toBe('#,##0.00');
      } else if (label === 'إجمالي التكاليف المثبتة') {
        costVal = val;
        expect(row.getCell(2).numFmt).toBe('#,##0.00');
      } else if (label === 'نتيجة المشروع (ربح / خسارة)') {
        resultVal = val;
        resultLabel = row.getCell(3).value;
        expect(row.getCell(2).numFmt).toBe('#,##0.00');
      }
    });
    expect(foundCode).toBe(true);
    expect(revVal).toBe(30000);
    expect(costVal).toBe(35000);
    expect(resultVal).toBe(-5000);
    expect(resultLabel).toBe('خسارة');

    const contractorsSheet = wb.getWorksheet('المقاولون')!;
    expect(contractorsSheet.getRow(2).getCell(1).value).toBe('علي حميد');
    expect(contractorsSheet.getRow(2).getCell(4).value).toBe(12000);
    expect(contractorsSheet.getRow(2).getCell(6).value).toBe(18000);
    expect(contractorsSheet.getRow(2).getCell(7).value).toBe(8000);
    const totalCell = contractorsSheet.getRow(3).getCell(4).value as ExcelJS.CellFormulaValue;
    expect(totalCell.formula).toBe('SUM(D2:D2)');

    const detailsSheet = wb.getWorksheet('تفاصيل الإيرادات والتكاليف')!;
    expect(detailsSheet.rowCount).toBe(4); // header + 1 rev + 2 costs
  });

  it('exports Expenses report with split-transfer single-project share, generalOnly filter, and empty state', async () => {
    const admin = await seedTestAdmin();
    await seedCustodyWithOpening(admin.id, '50000.00');

    const bank = await BankAccount.create({
      bank_name: 'مصرف الراجحي',
      account_label: 'الحساب الرئيسي',
      account_last4: '1234',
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

    const p111 = await Project.create({ cost_center_code: '111', name: 'مشروع 111' });
    const p222 = await Project.create({ cost_center_code: '222', name: 'مشروع 222' });
    const cat = await ExpenseCategory.create({ name: 'مواد ونقل' });

    const agent = buildTestAgent();
    const token = await loginTestAdmin(agent);

    // 1. Single bank transfer (15,000) split across Project 111 (6,000) & Project 222 (9,000)
    const splitDraft = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'disbursement',
        purpose: 'direct_expense',
        paymentMethod: 'bank_transfer',
        amount: '15000.00',
        voucherDate: '2026-02-10',
        partyName: 'مورد المواد',
        bankAccountId: bank.id,
        bankReference: 'TRF-SPLIT-01',
        bankExecutionDate: '2026-02-10',
        lines: [
          { amount: '6000.00', projectId: p111.id, expenseCategoryId: cat.id, description: 'حصة 111' },
          { amount: '9000.00', projectId: p222.id, expenseCategoryId: cat.id, description: 'حصة 222' },
        ],
      });
    expect(splitDraft.status).toBe(201);
    const uploadProof = await agent
      .post('/api/v1/attachments')
      .set('Authorization', `Bearer ${token}`)
      .field('voucherId', String(splitDraft.body.data.id))
      .field('attachmentType', 'transfer_proof')
      .attach('file', SAMPLE_PDF_BUFFER, { filename: 'proof.pdf', contentType: 'application/pdf' });
    expect(uploadProof.status).toBe(201);
    const splitConfirm = await agent
      .post(`/api/v1/vouchers/${splitDraft.body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();
    expect(splitConfirm.status).toBe(200);

    // 2. General office expense (no projectId)
    const genDraft = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'disbursement',
        purpose: 'other',
        paymentMethod: 'cash',
        amount: '1250.00',
        voucherDate: '2026-02-11',
        partyName: 'قرطاسية المكتب',
        description: 'مستلزمات مكتبية',
        lines: [{ amount: '1250.00', description: 'مستلزمات مكتبية' }],
      });
    expect(genDraft.status).toBe(201);
    await agent
      .post(`/api/v1/vouchers/${genDraft.body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();

    // 3. Custody funding (must NOT appear in expenses report)
    const fundDraft = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'receipt',
        purpose: 'custody_funding',
        paymentMethod: 'cash',
        amount: '5000.00',
        voucherDate: '2026-02-11',
        partyName: 'تمويل عهدة',
        lines: [{ amount: '5000.00' }],
      });
    expect(fundDraft.status).toBe(201);
    await agent
      .post(`/api/v1/vouchers/${fundDraft.body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();

    // Check Project 111 filter -> ONLY 6,000.00 share (not 15,000!)
    const p111Json = await agent
      .get(`/api/v1/reports/expenses?projectId=${p111.id}`)
      .set('Authorization', `Bearer ${token}`);
    expect(p111Json.status).toBe(200);
    expect(p111Json.body.data.summary.count).toBe(1);
    expect(p111Json.body.data.summary.totalAmount).toBe('6000.00');

    const { wb: p111Wb } = await loadWorkbookFromResponse(
      agent,
      `/api/v1/reports/expenses/excel?projectId=${p111.id}`,
      token,
    );
    const p111Sheet = p111Wb.getWorksheet('تقرير المصروفات')!;
    expect(p111Sheet.views[0]?.rightToLeft).toBe(true);
    // Data row is row 10 (title=1, summary1=2, summary2=3, metrics=4..7, blank=8, header=9, data=10, total=11)
    expect(p111Sheet.getRow(10).getCell(10).value).toBe(6000);
    expect(p111Sheet.getRow(10).getCell(10).numFmt).toBe('#,##0.00');
    expect(p111Sheet.getRow(10).getCell(3).numFmt).toBe('@');
    const sumCell = p111Sheet.getRow(11).getCell(10).value as ExcelJS.CellFormulaValue;
    expect(sumCell.formula).toBe('SUM(J10:J10)');
    expect(sumCell.result).toBe(6000);

    // Check generalOnly=true -> ONLY 1,250.00 general office expense
    const { wb: genWb } = await loadWorkbookFromResponse(
      agent,
      '/api/v1/reports/expenses/excel?generalOnly=true',
      token,
    );
    const genSheet = genWb.getWorksheet('تقرير المصروفات')!;
    expect(genSheet.getRow(10).getCell(5).value).toBe('مصاريف المكتب العامة');
    expect(genSheet.getRow(10).getCell(10).value).toBe(1250);
    const genSum = genSheet.getRow(11).getCell(10).value as ExcelJS.CellFormulaValue;
    expect(genSum.result).toBe(1250);

    // Check empty state
    const { wb: emptyWb } = await loadWorkbookFromResponse(
      agent,
      '/api/v1/reports/expenses/excel?fromDate=2025-01-01&toDate=2025-01-02',
      token,
    );
    const emptySheet = emptyWb.getWorksheet('تقرير المصروفات')!;
    expect(emptySheet.getRow(10).getCell(1).value).toBe('لا توجد مصروفات مطابقة للفلاتر المحددة');
  });

async function setupBaseline(adminId: number) {
  await seedCustodyWithOpening(adminId, '50000.00');
  const p111 = await Project.create({
    cost_center_code: '111',
    name: 'مشروع 111',
    status: 'active',
  });
  const p222 = await Project.create({
    cost_center_code: '222',
    name: 'مشروع 222',
    status: 'active',
  });
  const cat = await ExpenseCategory.create({
    code: 'EXP-01',
    name: 'مواد بناء',
    is_active: true,
  });
  const bankAcc = await BankAccount.create({
    bank_name: 'مصرف الراجحي',
    account_label: 'الحساب الرئيسي',
    account_last4: '3344',
    opening_balance: '100000.00',
    opened_on: '2026-01-01',
    is_active: true,
  });
  return { p111, p222, cat, bankAcc };
}

  it('computes netPaid (1400.00) and pendingChequesTotal (500.00) for Jan cash + refund + executed transfer + delivered cheque', async () => {
    const agent = buildTestAgent();
    const admin = await seedTestAdmin();
    const token = await loginTestAdmin(agent);
    const { p111, cat, bankAcc } = await setupBaseline(admin.id);

    // 1. Cash 1,000 in Jan
    const cashDraft = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'disbursement',
        purpose: 'direct_expense',
        paymentMethod: 'cash',
        amount: '1000.00',
        voucherDate: '2026-01-10',
        partyName: 'مورد نقدي',
        lines: [{ amount: '1000.00', projectId: p111.id, expenseCategoryId: cat.id, description: 'صرف نقدي' }],
      });
    expect(cashDraft.status).toBe(201);
    const cashConfirm = await agent
      .post(`/api/v1/vouchers/${cashDraft.body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();
    expect(cashConfirm.status).toBe(200);
    const cashLineId = cashConfirm.body.data.lines[0].id;

    // 2. Linked refund 200 in Jan
    const refundDraft = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'receipt',
        purpose: 'correction',
        paymentMethod: 'cash',
        amount: '200.00',
        voucherDate: '2026-01-12',
        partyName: 'مورد نقدي',
        relatedVoucherId: cashConfirm.body.data.id,
        lines: [{ amount: '200.00', relatedLineId: cashLineId, description: 'رد جزء من المصروف' }],
      });
    expect(refundDraft.status, JSON.stringify(refundDraft.body)).toBe(201);
    const refundConfirm = await agent
      .post(`/api/v1/vouchers/${refundDraft.body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();
    expect(refundConfirm.status).toBe(200);

    // 3. Executed bank transfer 600 in Jan
    const trDraft = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'disbursement',
        purpose: 'direct_expense',
        paymentMethod: 'bank_transfer',
        bankAccountId: bankAcc.id,
        amount: '600.00',
        voucherDate: '2026-01-14',
        bankExecutionDate: '2026-01-15',
        bankReference: 'TR-JAN-600',
        partyName: 'شركة تحويل',
        lines: [{ amount: '600.00', projectId: p111.id, expenseCategoryId: cat.id, description: 'تحويل منفذ' }],
      });
    expect(trDraft.status).toBe(201);
    await agent
      .post('/api/v1/attachments')
      .set('Authorization', `Bearer ${token}`)
      .field('voucherId', String(trDraft.body.data.id))
      .field('attachmentType', 'transfer_proof')
      .attach('file', SAMPLE_PDF_BUFFER, { filename: 'proof.pdf', contentType: 'application/pdf' });
    const trConfirm = await agent
      .post(`/api/v1/vouchers/${trDraft.body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();
    expect(trConfirm.status).toBe(200);

    // 4. Delivered cheque 500 in Jan
    const chqDraft = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'disbursement',
        purpose: 'direct_expense',
        paymentMethod: 'cheque',
        amount: '500.00',
        voucherDate: '2026-01-18',
        partyName: 'مستفيد شيك',
        cheque: {
          bankAccountId: bankAcc.id,
          chequeNo: 'CHQ-JAN-500',
          issuedOn: '2026-01-18',
          dueOn: '2026-02-05',
        },
        lines: [{ amount: '500.00', projectId: p111.id, expenseCategoryId: cat.id, description: 'شيك معلق' }],
      });
    expect(chqDraft.status).toBe(201);
    await agent
      .post('/api/v1/attachments')
      .set('Authorization', `Bearer ${token}`)
      .field('voucherId', String(chqDraft.body.data.id))
      .field('attachmentType', 'cheque_image')
      .attach('file', SAMPLE_PDF_BUFFER, { filename: 'cheque.pdf', contentType: 'application/pdf' });
    const chqConfirm = await agent
      .post(`/api/v1/vouchers/${chqDraft.body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send({
        cheque: {
          bankAccountId: bankAcc.id,
          chequeNo: 'CHQ-JAN-500',
          issuedOn: '2026-01-18',
          dueOn: '2026-02-05',
        },
      });
    expect(chqConfirm.status, JSON.stringify(chqConfirm.body)).toBe(200);
    const chequeId = chqConfirm.body.data.cheque.id;
    const deliverRes = await agent
      .post(`/api/v1/cheques/${chequeId}/deliver`)
      .set('Authorization', `Bearer ${token}`)
      .send({ eventDate: '2026-01-19' });
    expect(deliverRes.status).toBe(200);

    const janRes = await agent
      .get('/api/v1/reports/expenses?fromDate=2026-01-01&toDate=2026-01-31')
      .set('Authorization', `Bearer ${token}`);
    expect(janRes.status).toBe(200);
    expect(janRes.body.data.summary.grossPaid).toBe('1600.00');
    expect(janRes.body.data.summary.totalRefunds).toBe('200.00');
    expect(janRes.body.data.summary.netPaid).toBe('1400.00');
    expect(janRes.body.data.summary.pendingChequesTotal).toBe('500.00');
    expect(janRes.body.data.pendingCheques).toHaveLength(1);
    expect(janRes.body.data.rows.some((r: { amount: string }) => r.amount === '-200.00')).toBe(true);
  });

  it('tracks cheque clearing in Feb without mutating Jan netPaid, and excludes bounced cheques', async () => {
    const agent = buildTestAgent();
    const admin = await seedTestAdmin();
    const token = await loginTestAdmin(agent);
    const { p111, cat, bankAcc } = await setupBaseline(admin.id);

    // Cash 1000 + refund 200 + transfer 600 in Jan -> 1400 net
    const cashConfirm = await agent
      .post(`/api/v1/vouchers/${(await agent.post('/api/v1/vouchers').set('Authorization', `Bearer ${token}`).send({
        direction: 'disbursement',
        purpose: 'direct_expense',
        paymentMethod: 'cash',
        amount: '1000.00',
        voucherDate: '2026-01-10',
        partyName: 'مورد',
        lines: [{ amount: '1000.00', projectId: p111.id, expenseCategoryId: cat.id }],
      })).body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();
    await agent
      .post(`/api/v1/vouchers/${(await agent.post('/api/v1/vouchers').set('Authorization', `Bearer ${token}`).send({
        direction: 'receipt',
        purpose: 'correction',
        paymentMethod: 'cash',
        amount: '200.00',
        voucherDate: '2026-01-12',
        partyName: 'مورد',
        relatedVoucherId: cashConfirm.body.data.id,
        lines: [{ amount: '200.00', relatedLineId: cashConfirm.body.data.lines[0].id }],
      })).body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();
    const trDraft = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'disbursement',
        purpose: 'direct_expense',
        paymentMethod: 'bank_transfer',
        bankAccountId: bankAcc.id,
        amount: '600.00',
        voucherDate: '2026-01-14',
        bankExecutionDate: '2026-01-15',
        bankReference: 'TR-600',
        partyName: 'تحويل',
        lines: [{ amount: '600.00', projectId: p111.id, expenseCategoryId: cat.id }],
      });
    await agent
      .post('/api/v1/attachments')
      .set('Authorization', `Bearer ${token}`)
      .field('voucherId', String(trDraft.body.data.id))
      .field('attachmentType', 'transfer_proof')
      .attach('file', SAMPLE_PDF_BUFFER, { filename: 'proof.pdf', contentType: 'application/pdf' });
    await agent.post(`/api/v1/vouchers/${trDraft.body.data.id}/confirm`).set('Authorization', `Bearer ${token}`).send();

    // Cheque 500 delivered in Jan, cleared in Feb
    const chq1Draft = await agent.post('/api/v1/vouchers').set('Authorization', `Bearer ${token}`).send({
      direction: 'disbursement',
      purpose: 'direct_expense',
      paymentMethod: 'cheque',
      amount: '500.00',
      voucherDate: '2026-01-18',
      partyName: 'مستفيد 1',
      cheque: {
        bankAccountId: bankAcc.id,
        chequeNo: 'CHQ-CLR-500',
        issuedOn: '2026-01-18',
        dueOn: '2026-02-05',
      },
      lines: [{ amount: '500.00', projectId: p111.id, expenseCategoryId: cat.id }],
    });
    await agent
      .post('/api/v1/attachments')
      .set('Authorization', `Bearer ${token}`)
      .field('voucherId', String(chq1Draft.body.data.id))
      .field('attachmentType', 'cheque_image')
      .attach('file', SAMPLE_PDF_BUFFER, { filename: 'cheque1.pdf', contentType: 'application/pdf' });
    const chq1Confirm = await agent
      .post(`/api/v1/vouchers/${chq1Draft.body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send({
        bankAccountId: bankAcc.id,
        chequeNo: 'CHQ-CLR-500',
        issuedOn: '2026-01-18',
        dueOn: '2026-02-05',
      });
    const chq1Id = chq1Confirm.body.data.cheque.id;
    await agent.post(`/api/v1/cheques/${chq1Id}/deliver`).set('Authorization', `Bearer ${token}`).send({ eventDate: '2026-01-19' });
    await agent.post(`/api/v1/cheques/${chq1Id}/clear`).set('Authorization', `Bearer ${token}`).send({ eventDate: '2026-02-10' });

    // Bounced cheque 300 in Feb (must be excluded from paid)
    const chq2Draft = await agent.post('/api/v1/vouchers').set('Authorization', `Bearer ${token}`).send({
      direction: 'disbursement',
      purpose: 'direct_expense',
      paymentMethod: 'cheque',
      amount: '300.00',
      voucherDate: '2026-02-01',
      partyName: 'مستفيد 2',
      cheque: {
        bankAccountId: bankAcc.id,
        chequeNo: 'CHQ-BNC-300',
        issuedOn: '2026-02-01',
        dueOn: '2026-02-15',
      },
      lines: [{ amount: '300.00', projectId: p111.id, expenseCategoryId: cat.id }],
    });
    await agent
      .post('/api/v1/attachments')
      .set('Authorization', `Bearer ${token}`)
      .field('voucherId', String(chq2Draft.body.data.id))
      .field('attachmentType', 'cheque_image')
      .attach('file', SAMPLE_PDF_BUFFER, { filename: 'cheque2.pdf', contentType: 'application/pdf' });
    const chq2Confirm = await agent
      .post(`/api/v1/vouchers/${chq2Draft.body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send({
        bankAccountId: bankAcc.id,
        chequeNo: 'CHQ-BNC-300',
        issuedOn: '2026-02-01',
        dueOn: '2026-02-15',
      });
    const chq2Id = chq2Confirm.body.data.cheque.id;
    await agent.post(`/api/v1/cheques/${chq2Id}/deliver`).set('Authorization', `Bearer ${token}`).send({ eventDate: '2026-02-02' });
    await agent.post(`/api/v1/cheques/${chq2Id}/bounce`).set('Authorization', `Bearer ${token}`).send({ eventDate: '2026-02-12', notes: 'رصيد غير كاف' });

    // Jan still shows 1400.00 net and 500.00 pending
    const janRes = await agent
      .get('/api/v1/reports/expenses?fromDate=2026-01-01&toDate=2026-01-31')
      .set('Authorization', `Bearer ${token}`);
    expect(janRes.body.data.summary.netPaid).toBe('1400.00');
    expect(janRes.body.data.summary.pendingChequesTotal).toBe('500.00');

    // Feb shows 500.00 once, bounced cheque excluded
    const febRes = await agent
      .get('/api/v1/reports/expenses?fromDate=2026-02-01&toDate=2026-02-28')
      .set('Authorization', `Bearer ${token}`);
    expect(febRes.body.data.summary.netPaid).toBe('500.00');
    expect(febRes.body.data.summary.pendingChequesTotal).toBe('0.00');
    expect(febRes.body.data.rows).toHaveLength(1);
  });

  it('matches API & Excel for split bank transfer across Projects 111 & 222 and attributes refund to original project', async () => {
    const agent = buildTestAgent();
    const admin = await seedTestAdmin();
    const token = await loginTestAdmin(agent);
    const { p111, p222, cat, bankAcc } = await setupBaseline(admin.id);

    const splitDraft = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'disbursement',
        purpose: 'direct_expense',
        paymentMethod: 'bank_transfer',
        bankAccountId: bankAcc.id,
        amount: '1500.00',
        voucherDate: '2026-03-01',
        bankExecutionDate: '2026-03-02',
        bankReference: 'TR-SPLIT-1500',
        partyName: 'مورد مشترك',
        lines: [
          { amount: '600.00', projectId: p111.id, expenseCategoryId: cat.id, description: 'حصة 111' },
          { amount: '900.00', projectId: p222.id, expenseCategoryId: cat.id, description: 'حصة 222' },
        ],
      });
    await agent
      .post('/api/v1/attachments')
      .set('Authorization', `Bearer ${token}`)
      .field('voucherId', String(splitDraft.body.data.id))
      .field('attachmentType', 'transfer_proof')
      .attach('file', SAMPLE_PDF_BUFFER, { filename: 'proof.pdf', contentType: 'application/pdf' });
    const splitConfirm = await agent
      .post(`/api/v1/vouchers/${splitDraft.body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();
    expect(splitConfirm.status).toBe(200);
    const p111Line = splitConfirm.body.data.lines.find(
      (line: { project_id: number }) => line.project_id === p111.id,
    );
    expect(p111Line).toBeDefined();
    const p111LineId = p111Line.id;

    // Refund 100 against p111's line
    const refConfirm = await agent
      .post(`/api/v1/vouchers/${(await agent.post('/api/v1/vouchers').set('Authorization', `Bearer ${token}`).send({
        direction: 'receipt',
        purpose: 'correction',
        paymentMethod: 'cash',
        amount: '100.00',
        voucherDate: '2026-03-05',
        partyName: 'مورد مشترك',
        relatedVoucherId: splitConfirm.body.data.id,
        lines: [{ amount: '100.00', relatedLineId: p111LineId, description: 'رد حصة 111' }],
      })).body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();
    expect(refConfirm.status, JSON.stringify(refConfirm.body)).toBe(200);

    const p111Res = await agent
      .get(`/api/v1/reports/expenses?projectId=${p111.id}`)
      .set('Authorization', `Bearer ${token}`);
    expect(p111Res.body.data.summary.grossPaid).toBe('600.00');
    expect(p111Res.body.data.summary.totalRefunds).toBe('100.00');
    expect(p111Res.body.data.summary.netPaid).toBe('500.00');

    const p222Res = await agent
      .get(`/api/v1/reports/expenses?projectId=${p222.id}`)
      .set('Authorization', `Bearer ${token}`);
    expect(p222Res.body.data.summary.netPaid).toBe('900.00');

    const allRes = await agent
      .get('/api/v1/reports/expenses')
      .set('Authorization', `Bearer ${token}`);
    expect(allRes.body.data.summary.netPaid).toBe('1400.00');

    const { wb } = await loadWorkbookFromResponse(
      agent,
      `/api/v1/reports/expenses/excel?projectId=${p111.id}`,
      token,
    );
    const sheet = wb.getWorksheet('تقرير المصروفات')!;
    const totalFormula = sheet.getRow(12).getCell(10).value as ExcelJS.CellFormulaValue;
    expect(totalFormula.result).toBe(500);
  });
});
