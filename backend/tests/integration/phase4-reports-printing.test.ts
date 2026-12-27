import { beforeAll, beforeEach, describe, expect, it } from 'vitest';
import {
  BankAccount,
  BankTransaction,
  Contractor,
  ContractorProjectAccount,
  ExpenseCategory,
  Project,
  ProjectCostEntry,
} from '../../src/models';
import { buildTestAgent, loginTestAdmin } from '../helpers/testApp';
import {
  ensureTestDbReady,
  resetTestData,
  seedCustodyWithOpening,
  seedTestAdmin,
} from '../helpers/testDb';

describe('Phase 4: Project P&L, Daily Journal & Chromium Arabic PDF Printing', () => {
  beforeAll(async () => {
    await ensureTestDbReady();
  });

  beforeEach(async () => {
    await resetTestData();
  });

  it('matches the exact Project 111 Ali Hamid P&L and contractor example and prevents double-counting paid direct costs', async () => {
    const admin = await seedTestAdmin();
    await seedCustodyWithOpening(admin.id, '100000.00');
    const bank = await BankAccount.create({
      bank_name: 'مصرف الإنماء',
      account_label: 'الحساب العام',
      account_last4: '5555',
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
      work_description: 'أعمال المشروع 111',
    });
    const materialsCat = await ExpenseCategory.create({ name: 'مواد ونقل' });

    const agent = buildTestAgent();
    const token = await loginTestAdmin(agent);

    // 1. Internal custody funding (must NOT affect project P&L)
    const fundDraft = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'receipt',
        purpose: 'custody_funding',
        paymentMethod: 'bank_transfer',
        amount: '5000.00',
        voucherDate: '2026-01-02',
        partyName: 'تمويل عهدة',
        bankAccountId: bank.id,
        bankReference: 'FUND-111',
        bankExecutionDate: '2026-01-02',
        lines: [{ amount: '5000.00' }],
      });
    await agent
      .post(`/api/v1/vouchers/${fundDraft.body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();

    // 2. Pay Ali Hamid 12,000 SAR cash
    const payDraft = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'disbursement',
        purpose: 'contractor_payment',
        extractOverrideReason: 'دفعة اختبار معتمدة من المدير دون مستخلص',
        paymentMethod: 'cash',
        amount: '12000.00',
        voucherDate: '2026-01-05',
        partyName: 'علي حميد',
        description: 'دفعة أولى للمقاول علي حميد',
        lines: [{ amount: '12000.00', contractorAccountId: account.id }],
      });
    await agent
      .post(`/api/v1/vouchers/${payDraft.body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();

    // 3. Record Ali Hamid executed work = 20,000 SAR
    const execWorkRes = await agent
      .post(`/api/v1/projects/${project.id}/costs`)
      .set('Authorization', `Bearer ${token}`)
      .send({
        costType: 'contractor_work',
        contractorAccountId: account.id,
        amount: '20000.00',
        effectiveDate: '2026-01-10',
        referenceNo: 'CERT-01',
        description: 'مستخلص أعمال منفذة',
      });
    expect(execWorkRes.status).toBe(201);

    // 4. Record existing direct cost 15,000 SAR and then pay it via linked disbursement (must count ONCE)
    const directCostRes = await agent
      .post(`/api/v1/projects/${project.id}/costs`)
      .set('Authorization', `Bearer ${token}`)
      .send({
        costType: 'direct_expense',
        expenseCategoryId: materialsCat.id,
        amount: '15000.00',
        effectiveDate: '2026-01-12',
        referenceNo: 'INV-MAT-01',
        description: 'مواد ونقل',
      });
    expect(directCostRes.status).toBe(201);
    const directCostId = directCostRes.body.data.id as number;

    const payDirectDraft = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'disbursement',
        purpose: 'direct_expense',
        paymentMethod: 'cash',
        amount: '15000.00',
        voucherDate: '2026-01-13',
        partyName: 'مؤسسة المواد',
        description: 'سداد فاتورة مواد ونقل',
        lines: [
          {
            amount: '15000.00',
            projectId: project.id,
            expenseCategoryId: materialsCat.id,
            costEntryId: directCostId,
          },
        ],
      });
    const payDirectConfirm = await agent
      .post(`/api/v1/vouchers/${payDirectDraft.body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();
    expect(payDirectConfirm.status).toBe(200);

    // Confirm no duplicate cost entry was created
    const directCostCount = await ProjectCostEntry.count({
      where: { project_id: project.id, cost_type: 'direct_expense' },
    });
    expect(directCostCount).toBe(1);

    // 5. Recognize client revenue 30,000 SAR and collect 22,000 SAR linked to it
    const revRes = await agent
      .post(`/api/v1/projects/${project.id}/revenues`)
      .set('Authorization', `Bearer ${token}`)
      .send({
        clientName: 'شركة المالك العقارية',
        amount: '30000.00',
        effectiveDate: '2026-01-14',
        referenceNo: 'BILL-01',
        description: 'مستخلص عميل رقم 1',
      });
    expect(revRes.status).toBe(201);

    const collectDraft = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'receipt',
        purpose: 'client_receipt',
        paymentMethod: 'cash',
        amount: '22000.00',
        voucherDate: '2026-01-15',
        partyName: 'شركة المالك العقارية',
        description: 'تحصيل دفعة من العميل',
        lines: [
          {
            amount: '22000.00',
            projectId: project.id,
            revenueEntryId: revRes.body.data.id,
          },
        ],
      });
    await agent
      .post(`/api/v1/vouchers/${collectDraft.body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();

    // Verify Project P&L Report
    const pnlRes = await agent
      .get(`/api/v1/reports/projects/${project.id}/pnl?asOfDate=2026-01-31`)
      .set('Authorization', `Bearer ${token}`);
    expect(pnlRes.status).toBe(200);

    const report = pnlRes.body.data;
    expect(report.project.costCenterCode).toBe('111');
    expect(report.profitAndLoss.netRecognizedRevenue).toBe('30000.00');
    expect(report.profitAndLoss.contractorWorkCost).toBe('20000.00');
    expect(report.profitAndLoss.directExpenseCost).toBe('15000.00');
    expect(report.profitAndLoss.totalRecognizedCosts).toBe('35000.00');
    expect(report.profitAndLoss.projectResult).toBe('-5000.00');
    expect(report.profitAndLoss.resultType).toBe('loss');

    expect(report.cashFlowSummary.totalCollected).toBe('22000.00');
    expect(report.cashFlowSummary.remainingToCollect).toBe('8000.00');
    expect(report.cashFlowSummary.totalContractorsPaid).toBe('12000.00');
    expect(report.cashFlowSummary.totalDirectExpensesPaid).toBe('15000.00');
    expect(report.cashFlowSummary.totalPaid).toBe('27000.00');

    expect(report.contractors).toHaveLength(1);
    expect(report.contractors[0].contractorName).toBe('علي حميد');
    expect(report.contractors[0].currentAgreedAmount).toBe('30000.00');
    expect(report.contractors[0].netPaid).toBe('12000.00');
    expect(report.contractors[0].executedWorkAmount).toBe('20000.00');
    expect(report.contractors[0].remainingFromAgreement).toBe('18000.00');
    expect(report.contractors[0].dueForExecutedWork).toBe('8000.00');
  });

  it('shows cheque settlement in daily journal on its actual date and renders Arabic PDF for confirmed cash voucher', async () => {
    const admin = await seedTestAdmin();
    await seedCustodyWithOpening(admin.id, '50000.00', '2026-01-01');
    const bank = await BankAccount.create({
      bank_name: 'بنك البلاد',
      account_label: 'حساب المشاريع',
      account_last4: '7788',
      opened_on: '2026-01-01',
    });
    const project = await Project.create({ cost_center_code: '111', name: 'مشروع 111' });
    const contractor = await Contractor.create({ name: 'علي حميد' });
    const account = await ContractorProjectAccount.create({
      contractor_id: contractor.id,
      project_id: project.id,
      original_agreed_amount: '30000.00',
      agreed_on: '2026-01-01',
      work_description: 'أعمال دهان',
    });

    const agent = buildTestAgent();
    const token = await loginTestAdmin(agent);

    // 1. Draft cash voucher -> PDF must fail before confirm
    const cashDraft = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'disbursement',
        purpose: 'contractor_payment',
        extractOverrideReason: 'دفعة اختبار معتمدة من المدير دون مستخلص',
        paymentMethod: 'cash',
        amount: '4500.50',
        voucherDate: '2026-02-01',
        partyName: 'علي حميد',
        description: 'دفعة نقدية عن أعمال الدهان',
        lines: [{ amount: '4500.50', contractorAccountId: account.id }],
      });

    const pdfBeforeConfirm = await agent
      .get(`/api/v1/vouchers/${cashDraft.body.data.id}/pdf`)
      .set('Authorization', `Bearer ${token}`);
    expect(pdfBeforeConfirm.status).toBe(409);
    expect(pdfBeforeConfirm.body.error.code).toBe('VOUCHER_NOT_CONFIRMED');

    const cashConfirmed = await agent
      .post(`/api/v1/vouchers/${cashDraft.body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();
    expect(cashConfirmed.status).toBe(200);
    const officialVoucherNo = cashConfirmed.body.data.voucher_no as string;

    // Generate PDF via Chromium and verify re-printing keeps same voucher_no
    const pdf1 = await agent
      .get(`/api/v1/vouchers/${cashDraft.body.data.id}/pdf`)
      .set('Authorization', `Bearer ${token}`);
    expect(pdf1.status).toBe(200);
    expect(pdf1.headers['content-type']).toContain('application/pdf');
    expect(pdf1.headers['content-disposition']).toContain(officialVoucherNo);
    const bodyBuf = Buffer.isBuffer(pdf1.body) ? pdf1.body : Buffer.from(pdf1.text || '');
    expect(bodyBuf.subarray(0, 5).toString('ascii')).toBe('%PDF-');

    const pdf2 = await agent
      .get(`/api/v1/vouchers/${cashDraft.body.data.id}/pdf`)
      .set('Authorization', `Bearer ${token}`);
    expect(pdf2.status).toBe(200);
    expect(pdf2.headers['content-disposition']).toContain(officialVoucherNo);

    // 2. Cheque issued 2026-02-01, delivered 2026-02-02, cleared 2026-02-10
    const chqDraft = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'disbursement',
        purpose: 'contractor_payment',
        extractOverrideReason: 'دفعة اختبار معتمدة من المدير دون مستخلص',
        paymentMethod: 'cheque',
        amount: '6000.00',
        voucherDate: '2026-02-01',
        partyName: 'علي حميد',
        cheque: {
          bankAccountId: bank.id,
          chequeNo: 'CHQ-2026-77',
          issuedOn: '2026-02-01',
          dueOn: '2026-02-10',
        },
        lines: [{ amount: '6000.00', contractorAccountId: account.id }],
      });
    const chqConfirmed = await agent
      .post(`/api/v1/vouchers/${chqDraft.body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();
    const chequeId = chqConfirmed.body.data.cheque.id as number;
    const chqVoucherNo = chqConfirmed.body.data.voucher_no as string;

    await agent
      .post(`/api/v1/cheques/${chequeId}/deliver`)
      .set('Authorization', `Bearer ${token}`)
      .send({ eventDate: '2026-02-02' });
    await agent
      .post(`/api/v1/cheques/${chequeId}/clear`)
      .set('Authorization', `Bearer ${token}`)
      .send({ eventDate: '2026-02-10' });

    // Daily journal on 2026-02-01: shows cash opening/outflow/closing and issued cheque
    const j1 = await agent
      .get('/api/v1/journals/daily?date=2026-02-01')
      .set('Authorization', `Bearer ${token}`);
    expect(j1.status).toBe(200);
    expect(j1.body.data.cashCustodySummary.openingBalance).toBe('50000.00');
    expect(j1.body.data.cashCustodySummary.cashDisbursementsTotal).toBe('4500.50');
    expect(j1.body.data.cashCustodySummary.closingBalance).toBe('45499.50');
    expect(j1.body.data.sections.cashMovements).toHaveLength(1);
    expect(j1.body.data.sections.cheques).toHaveLength(1);
    expect(j1.body.data.sections.chequeSettlements).toHaveLength(0);

    // Daily journal on 2026-02-10: shows cheque settlement linked to original voucher
    const j2 = await agent
      .get('/api/v1/journals/daily?date=2026-02-10')
      .set('Authorization', `Bearer ${token}`);
    expect(j2.status).toBe(200);
    expect(j2.body.data.sections.chequeSettlements).toHaveLength(1);
    expect(j2.body.data.sections.chequeSettlements[0].chequeNo).toBe('CHQ-2026-77');
    expect(j2.body.data.sections.chequeSettlements[0].originalVoucher.voucherNo).toBe(chqVoucherNo);
  });

  it('renders cash voucher PDFs in A5 landscape (210mm x 148mm) on 1 page normally and paginates cleanly for long multi-line vouchers', async () => {
    const admin = await seedTestAdmin();
    await seedCustodyWithOpening(admin.id, '100000.00');
    const project = await Project.create({ cost_center_code: '111', name: 'مشروع 111' });
    const cat = await ExpenseCategory.create({ name: 'مواد بناء' });

    const agent = buildTestAgent();
    const token = await loginTestAdmin(agent);

    const extractMediaBoxes = (buf: Buffer) => {
      const latin1 = buf.toString('latin1');
      const matches = Array.from(
        latin1.matchAll(/\/MediaBox\s*\[\s*([\d.]+)\s+([\d.]+)\s+([\d.]+)\s+([\d.]+)\s*\]/g),
      );
      return matches.map((m) => ({
        width: Number(m[3]) - Number(m[1]),
        height: Number(m[4]) - Number(m[2]),
      }));
    };

    const fetchPdfBuffer = async (voucherId: number) => {
      const res = await agent
        .get(`/api/v1/vouchers/${voucherId}/pdf`)
        .set('Authorization', `Bearer ${token}`)
        .buffer(true)
        .parse((r, cb) => {
          const chunks: Buffer[] = [];
          r.on('data', (c: Buffer) => chunks.push(c));
          r.on('end', () => cb(null, Buffer.concat(chunks)));
        });
      expect(res.status).toBe(200);
      const buf = res.body as Buffer;
      expect(buf.subarray(0, 5).toString('ascii')).toBe('%PDF-');
      return buf;
    };

    // 1. Normal 1-line cash receipt voucher -> 1 A5 landscape page (~595 x 420 pt)
    const normalDraft = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'receipt',
        purpose: 'client_receipt',
        paymentMethod: 'cash',
        amount: '5000.00',
        voucherDate: '2026-03-01',
        partyName: 'عميل مشروع 111',
        description: 'دفعة نقدية أولى من العميل',
        lines: [{ amount: '5000.00', projectId: project.id, description: 'دفعة نقدية' }],
      });
    expect(normalDraft.status).toBe(201);
    const normalConfirm = await agent
      .post(`/api/v1/vouchers/${normalDraft.body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();
    expect(normalConfirm.status).toBe(200);

    const normalPdf = await fetchPdfBuffer(normalDraft.body.data.id as number);
    const normalBoxes = extractMediaBoxes(normalPdf);
    expect(normalBoxes.length).toBe(1);
    expect(normalBoxes[0].width).toBeGreaterThan(590);
    expect(normalBoxes[0].width).toBeLessThan(600);
    expect(normalBoxes[0].height).toBeGreaterThan(415);
    expect(normalBoxes[0].height).toBeLessThan(425);
    expect(normalBoxes[0].width).toBeGreaterThan(normalBoxes[0].height);

    // 2. Long description + 12-line cash disbursement -> multi-page A5 landscape PDF
    const longLines = Array.from({ length: 12 }, (_, idx) => ({
      amount: '100.00',
      projectId: project.id,
      expenseCategoryId: cat.id,
      description: `بند تفصيلي رقم ${idx + 1} - توريد مواد بناء وأعمال موقعية للمشروع 111`,
    }));
    const longDraft = await agent
      .post('/api/v1/vouchers')
      .set('Authorization', `Bearer ${token}`)
      .send({
        direction: 'disbursement',
        purpose: 'direct_expense',
        paymentMethod: 'cash',
        amount: '1200.00',
        voucherDate: '2026-03-02',
        partyName: 'مؤسسة التوريدات المتعددة',
        description:
          'سند صرف متعدد السطور لتغطية مشتريات مواد البناء والنقل والتركيب ومستلزمات الموقع خلال المرحلة الأولى من تنفيذ المشروع السكني.',
        lines: longLines,
      });
    expect(longDraft.status).toBe(201);
    const longConfirm = await agent
      .post(`/api/v1/vouchers/${longDraft.body.data.id}/confirm`)
      .set('Authorization', `Bearer ${token}`)
      .send();
    expect(longConfirm.status).toBe(200);

    const longPdf = await fetchPdfBuffer(longDraft.body.data.id as number);
    const longBoxes = extractMediaBoxes(longPdf);
    expect(longBoxes.length).toBeGreaterThanOrEqual(2);
    for (const box of longBoxes) {
      expect(box.width).toBeGreaterThan(590);
      expect(box.width).toBeLessThan(600);
      expect(box.height).toBeGreaterThan(415);
      expect(box.height).toBeLessThan(425);
    }
  });
});
