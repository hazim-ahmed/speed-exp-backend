import ExcelJS from 'exceljs';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import {
  AuditEvent,
  CashCustody,
  CashMovement,
  Company,
  ContractorOrder,
  Notification,
  SupervisorProject,
  UserCompany,
  Voucher,
} from '../../src/models';
import { buildTestAgent, loginTestAdmin } from '../helpers/testApp';
import { ensureTestDbReady, resetTestData, seedCustodyWithOpening, seedTestAdmin } from '../helpers/testDb';

type Agent = ReturnType<typeof buildTestAgent>;
type Method = 'get' | 'post' | 'patch';

const PASSWORD = 'Password123!';

function companyClient(agent: Agent, token: string, companyId: number) {
  const call = (method: Method, url: string) =>
    agent[method](`/api/v1${url}`)
      .set('Authorization', `Bearer ${token}`)
      .set('X-Company-Id', String(companyId));
  return {
    get: (url: string) => call('get', url),
    post: (url: string) => call('post', url),
    patch: (url: string) => call('patch', url),
  };
}

type Client = ReturnType<typeof companyClient>;

async function created(client: Client, url: string, body: object) {
  const res = await client.post(url).send(body);
  expect(res.status, `${url} ${JSON.stringify(res.body)}`).toBe(201);
  return res.body.data;
}

async function ok(client: Client, url: string, body: object = {}) {
  const res = await client.post(url).send(body);
  expect(res.status, `${url} ${JSON.stringify(res.body)}`).toBe(200);
  return res.body.data;
}

async function fetchData(client: Client, url: string) {
  const res = await client.get(url);
  expect(res.status, `${url} ${JSON.stringify(res.body)}`).toBe(200);
  return res.body.data;
}

async function confirmedVoucher(client: Client, body: object) {
  const draft = await created(client, '/vouchers', body);
  return ok(client, `/vouchers/${draft.id}/confirm`);
}

async function custodyBalance(custodyId: number): Promise<number> {
  const movements = await CashMovement.findAll({ where: { custody_id: custodyId } });
  const cents = movements.reduce((total, m) => {
    const value = Math.round(Number(m.amount) * 100);
    return m.movement_type === 'outflow' ? total - value : total + value;
  }, 0);
  return cents / 100;
}

async function buildWorld() {
  const agent = buildTestAgent();
  const admin = await seedTestAdmin();
  const holding = (await Company.findOne({ where: { code: 'holding' } }))!;
  const advanced = (await Company.findOne({ where: { code: 'advanced' } }))!;
  await UserCompany.create({ user_id: admin.id, company_id: advanced.id, is_default: false });

  const holdingCustody = await seedCustodyWithOpening(admin.id, '500000.00');
  const advancedCustody = await CashCustody.create({
    holder_user_id: admin.id,
    company_id: advanced.id,
    name: 'عهدة المتقدمة',
    opened_on: '2026-01-01',
  });
  await CashMovement.create({
    custody_id: advancedCustody.id,
    voucher_id: null,
    movement_type: 'opening',
    amount: '300000.00',
    effective_date: '2026-01-01',
    note: 'رصيد افتتاحي',
  });

  const token = await loginTestAdmin(agent);
  const h = companyClient(agent, token, holding.id);
  const a = companyClient(agent, token, advanced.id);

  const category = await created(h, '/expense-categories', { name: 'الخرسانة' });
  const contractor = await created(h, '/contractors', { name: 'مؤسسة البنيان للخرسانة' });
  const project105 = await created(h, '/projects', { costCenterCode: '105', name: 'مشروع 105' });
  const project111 = await created(a, '/projects', { costCenterCode: '111', name: 'مشروع 111' });

  const accountBase = {
    contractorId: contractor.id as number,
    expenseCategoryId: category.id as number,
    agreedOn: '2026-01-10',
    workDescription: 'توريد وصب الخرسانة',
  };
  const account105 = await created(h, '/contractor-accounts', {
    ...accountBase,
    projectId: project105.id,
    originalAgreedAmount: '90000.00',
    openingPaidAmount: '7000.00',
  });
  const account111 = await created(a, '/contractor-accounts', {
    ...accountBase,
    projectId: project111.id,
    originalAgreedAmount: '200000.00',
    openingPaidAmount: '10000.00',
  });

  const bankBody = {
    bankName: 'مصرف الراجحي',
    accountLabel: 'التشغيلي',
    openedOn: '2026-01-01',
    openingBalance: '1000000.00',
  };
  const bankH = (await created(h, '/bank-accounts', { ...bankBody, accountLast4: '1050' })).bankAccount;
  const bankA = (await created(a, '/bank-accounts', { ...bankBody, accountLast4: '1110' })).bankAccount;

  return {
    agent,
    admin,
    holding,
    advanced,
    holdingCustody,
    advancedCustody,
    h,
    a,
    category,
    contractor,
    project105,
    project111,
    account105,
    account111,
    bankH,
    bankA,
    accountBase,
  };
}

type World = Awaited<ReturnType<typeof buildWorld>>;

async function deliveredCheque(
  client: Client,
  input: {
    accountId: number;
    bankAccountId: number;
    amount: string;
    chequeNo: string;
    extractId?: number;
  },
) {
  const voucher = await confirmedVoucher(client, {
    direction: 'disbursement',
    purpose: 'contractor_payment',
    paymentMethod: 'cheque',
    amount: input.amount,
    voucherDate: '2026-03-05',
    partyName: 'مؤسسة البنيان للخرسانة',
    cheque: {
      bankAccountId: input.bankAccountId,
      chequeNo: input.chequeNo,
      issuedOn: '2026-03-05',
      dueOn: '2026-04-05',
    },
    ...(input.extractId ? {} : { extractOverrideReason: 'دفعة على الحساب' }),
    lines: [
      {
        amount: input.amount,
        contractorAccountId: input.accountId,
        extractId: input.extractId ?? null,
      },
    ],
  });
  await ok(client, `/cheques/${voucher.cheque.id}/deliver`, { eventDate: '2026-03-06' });
  return voucher;
}

describe('Phase 11: shared contractors, category costing and multi-company isolation', () => {
  let originalProfiles: Array<{ id: number; name: string; legal_name: string | null }> = [];

  beforeAll(async () => {
    await ensureTestDbReady();
    originalProfiles = (await Company.findAll()).map((c) => ({
      id: c.id,
      name: c.name,
      legal_name: c.legal_name ?? null,
    }));
  });

  beforeEach(async () => {
    await resetTestData();
  });

  // Companies survive resetTestData, so the renamed profile must be put back for other suites.
  afterAll(async () => {
    for (const { id, ...profile } of originalProfiles) {
      await Company.update(profile, { where: { id } });
    }
  });

  it('1. shares one contractor and category across companies without leaking accounts or balances', async () => {
    const w: World = await buildWorld();

    for (const [client, projectId] of [
      [w.h, w.project105.id],
      [w.a, w.project111.id],
    ] as Array<[Client, number]>) {
      const res = await client.post('/contractor-accounts').send({
        contractorId: w.contractor.id,
        projectId,
        originalAgreedAmount: '1000.00',
        agreedOn: '2026-01-10',
        workDescription: 'بدون بند',
      });
      expect(res.status).toBe(400);
      expect(res.body.error.code).toBe('VALIDATION_ERROR');

      // Both companies see the same group-wide catalogs.
      const contractors = await fetchData(client, '/contractors');
      expect(contractors.map((c: { id: number }) => c.id)).toEqual([w.contractor.id]);
      const categories = await fetchData(client, '/expense-categories');
      expect(
        categories.filter((c: { name: string }) => c.name === 'الخرسانة'),
      ).toHaveLength(1);
    }

    const crossCompany = await w.h.post('/contractor-accounts').send({
      ...w.accountBase,
      projectId: w.project111.id,
      originalAgreedAmount: '1000.00',
    });
    expect(crossCompany.status).toBe(404);

    const inHolding = await fetchData(w.h, `/contractors/${w.contractor.id}`);
    expect(inHolding.projectAccounts).toHaveLength(1);
    expect(inHolding.projectAccounts[0]).toMatchObject({
      accountId: w.account105.id,
      projectId: w.project105.id,
      companyId: w.holding.id,
      netPaid: '7000.00',
    });
    expect(inHolding.summary).toMatchObject({
      totalAgreedAmount: '90000.00',
      totalNetPaid: '7000.00',
      totalRemainingFromAgreement: '83000.00',
    });

    const inAdvanced = await fetchData(w.a, `/contractors/${w.contractor.id}`);
    expect(inAdvanced.projectAccounts).toHaveLength(1);
    expect(inAdvanced.projectAccounts[0]).toMatchObject({
      accountId: w.account111.id,
      projectId: w.project111.id,
      companyId: w.advanced.id,
      netPaid: '10000.00',
    });
    expect(inAdvanced.summary).toMatchObject({
      totalAgreedAmount: '200000.00',
      totalNetPaid: '10000.00',
      totalRemainingFromAgreement: '190000.00',
    });

    for (const url of [
      `/contractor-accounts/${w.account111.id}/statement`,
      `/reports/projects/${w.project111.id}/pnl`,
      `/reports/projects/${w.project111.id}/categories/${w.category.id}`,
      `/reports/projects/${w.project111.id}/pnl/excel`,
    ]) {
      expect((await w.h.get(url)).status, url).toBe(404);
    }
  });

  it('2. reconciles spend and recognized cost per category for project 111 to the halala', async () => {
    const w = await buildWorld();
    const { a, h } = w;

    const extractBody = {
      contractorAccountId: w.account111.id,
      extractDate: '2026-02-01',
      workSummary: 'صب القواعد',
    };
    const pnlUrl = `/reports/projects/${w.project111.id}/pnl`;
    const recognized = async () => (await fetchData(a, pnlUrl)).profitAndLoss.totalRecognizedCosts;

    const extract1 = await created(a, '/extracts', { ...extractBody, amount: '120000.00' });
    expect(await recognized()).toBe('120000.00');

    // Prevent accidental double-counting: standalone manual contractor_work cost is rejected when account uses extracts
    const dupManualCost = await a.post(`/projects/${w.project111.id}/costs`).send({
      costType: 'contractor_work',
      contractorAccountId: w.account111.id,
      expenseCategoryId: w.category.id,
      amount: '120000.00',
      effectiveDate: '2026-02-02',
      description: 'تكرار يدوي بالخطأ',
    });
    expect(dupManualCost.status).toBe(409);
    expect(await recognized()).toBe('120000.00');

    const extract2 = await created(a, '/extracts', { ...extractBody, amount: '40000.00' });
    expect(await recognized()).toBe('160000.00');
    await ok(a, `/extracts/${extract2.id}/cancel`, { reason: 'كمية خاطئة' });
    expect(await recognized()).toBe('120000.00');

    const extract3 = await created(a, '/extracts', { ...extractBody, amount: '30000.00' });
    await ok(a, `/extracts/${extract3.id}/reject`, { reason: 'غير مطابق' });
    expect(await recognized()).toBe('120000.00');

    await confirmedVoucher(a, {
      direction: 'disbursement',
      purpose: 'contractor_payment',
      paymentMethod: 'cash',
      amount: '50000.00',
      voucherDate: '2026-03-01',
      partyName: 'مؤسسة البنيان للخرسانة',
      lines: [
        { amount: '50000.00', contractorAccountId: w.account111.id, extractId: extract1.id },
      ],
    });
    await deliveredCheque(a, {
      accountId: w.account111.id,
      bankAccountId: w.bankA.id,
      amount: '20000.00',
      chequeNo: 'A-1',
      extractId: extract1.id,
    });

    const direct = await confirmedVoucher(a, {
      direction: 'disbursement',
      purpose: 'direct_expense',
      paymentMethod: 'cash',
      amount: '35000.00',
      voucherDate: '2026-03-10',
      partyName: 'مورد الخرسانة الجاهزة',
      lines: [
        { amount: '35000.00', projectId: w.project111.id, expenseCategoryId: w.category.id },
      ],
    });

    const holdingBefore = await custodyBalance(w.holdingCustody.id);
    const advancedBefore = await custodyBalance(w.advancedCustody.id);
    const correctionBody = {
      voucherDate: '2026-03-11',
      reason: 'استرجاع فرق توريد',
      lines: [{ relatedLineId: direct.lines[0].id, amount: '5000.00' }],
    };
    expect((await h.post(`/vouchers/${direct.id}/correct`).send(correctionBody)).status).toBe(404);
    const correction = await created(a, `/vouchers/${direct.id}/correct`, correctionBody);
    expect(correction.confirmed).toBe(true);
    expect(correction.correctionVoucher).toMatchObject({
      company_id: w.advanced.id,
      direction: 'receipt',
      purpose: 'correction',
      status: 'confirmed',
    });
    expect(await custodyBalance(w.advancedCustody.id)).toBe(advancedBefore + 5000);
    expect(await custodyBalance(w.holdingCustody.id)).toBe(holdingBefore);
    const refund = await CashMovement.findOne({
      where: { voucher_id: correction.correctionVoucher.id },
    });
    expect(refund).toMatchObject({
      custody_id: w.advancedCustody.id,
      movement_type: 'inflow',
      amount: '5000.00',
    });

    const afterCorrection = (await fetchData(a, pnlUrl)).categoryBreakdown[0];
    expect(afterCorrection.directPaidAmount).toBe('30000.00');
    expect(afterCorrection.recognizedCost).toBe('150000.00');

    const order = await created(a, '/disbursement-orders', {
      beneficiaryName: 'مورد المضخة',
      projectId: w.project111.id,
      expenseCategoryId: w.category.id,
      orderDate: '2026-03-12',
      amount: '15000.00',
      purposeSummary: 'إيجار مضخة الخرسانة',
    });
    const paid = await a
      .post(`/disbursement-orders/${order.id}/pay`)
      .set('Idempotency-Key', 'phase11-order-pay')
      .send({ amount: '5000.00', paymentMethod: 'cash', voucherDate: '2026-03-13' });
    expect(paid.status, JSON.stringify(paid.body)).toBe(200);
    expect(paid.body.data.status).toBe('partially_paid');

    const report = await fetchData(a, pnlUrl);
    expect(report.categoryBreakdown).toHaveLength(1);
    const expected = {
      expenseCategoryId: w.category.id,
      expenseCategoryName: 'الخرسانة',
      contractedAmount: '200000.00',
      contractorsPaidAmount: '60000.00',
      directPaidAmount: '35000.00',
      paidAmount: '95000.00',
      recognizedCost: '155000.00',
      pendingCheques: '20000.00',
      openDisbursementOrders: '10000.00',
      pendingCommitments: '30000.00',
      unpaidIncurred: '60000.00',
      remainingContractAmount: '105000.00',
      shareOfPaidPercent: '100.00',
      contractorsCount: 1,
    };
    expect(report.categoryBreakdown[0]).toMatchObject(expected);
    expect(report.cashFlowSummary.totalPaid).toBe('95000.00');
    expect(report.cashFlowSummary.totalPendingCheques).toBe('20000.00');
    expect(report.profitAndLoss).toMatchObject({
      contractorWorkCost: '120000.00',
      directExpenseCost: '35000.00',
      totalRecognizedCosts: '155000.00',
    });

    const detail = await fetchData(
      a,
      `/reports/projects/${w.project111.id}/categories/${w.category.id}`,
    );
    expect(detail.category).toMatchObject(expected);
    expect(detail.contractorAccounts).toHaveLength(1);
    expect(detail.contractorAccounts[0].contractorName).toBe('مؤسسة البنيان للخرسانة');
    expect(
      detail.extracts.map((e: { id: number; status: string }) => [e.id, e.status]),
    ).toEqual([
      [extract1.id, 'partially_paid'],
      [extract2.id, 'cancelled'],
      [extract3.id, 'rejected'],
    ]);
    expect(
      detail.vouchers.map((v: { amount: string; moneyStatus: string }) => [v.amount, v.moneyStatus]),
    ).toEqual([
      ['50000.00', 'paid'],
      ['20000.00', 'pending'],
      ['35000.00', 'paid'],
      ['5000.00', 'paid'],
      ['5000.00', 'paid'],
    ]);
    expect(detail.disbursementOrders).toHaveLength(1);
    expect(detail.disbursementOrders[0]).toMatchObject({
      id: order.id,
      paidAmount: '5000.00',
      remainingAmount: '10000.00',
    });

    const officialName = 'الشركة المتقدمة للمقاولات المحدودة';
    const renamed = await a.patch(`/companies/${w.advanced.id}`).send({ legalName: officialName });
    expect(renamed.status, JSON.stringify(renamed.body)).toBe(200);

    const excel = await a
      .get(`/reports/projects/${w.project111.id}/pnl/excel`)
      .buffer(true)
      .parse((r, cb) => {
        const chunks: Buffer[] = [];
        r.on('data', (chunk: Buffer) => chunks.push(chunk));
        r.on('end', () => cb(null, Buffer.concat(chunks)));
      });
    expect(excel.status).toBe(200);
    const workbook = new ExcelJS.Workbook();
    await workbook.xlsx.load(excel.body);
    expect(workbook.creator).toBe(officialName);
    expect(String(workbook.getWorksheet('ملخص المشروع')!.getCell('A1').value)).toContain(
      officialName,
    );
    const sheet = workbook.getWorksheet('الصرف والتكلفة حسب البند')!;
    expect(sheet).toBeDefined();
    const row = sheet.getRow(2).values as unknown[];
    expect(row[1]).toBe('الخرسانة');
    for (const amount of [200000, 155000, 95000, 60000, 35000, 20000, 10000, 30000]) {
      expect(row).toContain(amount);
    }
  });

  it('3. isolates supervisors, journal, audit, notifications, idempotency and numbering', async () => {
    const w = await buildWorld();
    const { agent, h, a } = w;

    const userBody = { password: PASSWORD, companyIds: [w.holding.id] };
    await created(h, '/users', {
      ...userBody,
      fullName: 'صندوق القابضة',
      loginName: 'treasury_h',
      role: 'treasury',
    });
    await created(h, '/users', {
      ...userBody,
      fullName: 'صندوق المجموعة',
      loginName: 'treasury_both',
      role: 'treasury',
      companyIds: [w.holding.id, w.advanced.id],
    });
    const supervisor = await created(h, '/users', {
      ...userBody,
      fullName: 'مشرف مشترك',
      loginName: 'sup_shared',
      role: 'supervisor',
      companyIds: [w.holding.id, w.advanced.id],
    });

    // Assigning in one company must not wipe the assignment made in the other.
    for (const [client, projectId] of [
      [h, w.project105.id],
      [a, w.project111.id],
    ] as Array<[Client, number]>) {
      const res = await client
        .patch(`/users/${supervisor.id}`)
        .send({ assignedProjectIds: [projectId] });
      expect(res.status, JSON.stringify(res.body)).toBe(200);
      expect(res.body.data.assignedProjectIds).toEqual([projectId]);
    }
    const assignments = await SupervisorProject.findAll({
      where: { supervisor_user_id: supervisor.id },
    });
    expect(assignments.map((s) => s.project_id).sort()).toEqual(
      [w.project105.id, w.project111.id].sort(),
    );
    const supToken = await loginTestAdmin(agent, 'sup_shared', PASSWORD);
    for (const [companyId, projectId] of [
      [w.holding.id, w.project105.id],
      [w.advanced.id, w.project111.id],
    ]) {
      const projects = await fetchData(companyClient(agent, supToken, companyId), '/projects');
      expect(projects.map((p: { id: number }) => p.id)).toEqual([projectId]);
    }

    // First document of each kind in each company.
    const extractBody = { amount: '1000.00', extractDate: '2026-02-01', workSummary: 'صب' };
    const extractH = await created(h, '/extracts', {
      ...extractBody,
      contractorAccountId: w.account105.id,
    });
    const extractA = await created(a, '/extracts', {
      ...extractBody,
      contractorAccountId: w.account111.id,
    });
    expect(extractH.extract_no).toBe('M-00-1001');
    expect(extractA.extract_no).toBe('M-00-1001');

    const chequeH = await deliveredCheque(h, {
      accountId: w.account105.id,
      bankAccountId: w.bankH.id,
      amount: '3000.00',
      chequeNo: 'H-1',
    });
    await ok(h, `/cheques/${chequeH.cheque.id}/clear`, { eventDate: '2026-03-20' });
    const chequeA = await deliveredCheque(a, {
      accountId: w.account111.id,
      bankAccountId: w.bankA.id,
      amount: '4000.00',
      chequeNo: 'A-1',
    });
    expect(chequeH.voucher_no).toBe('00-1001');
    expect(chequeA.voucher_no).toBe('00-1001');
    expect(await Voucher.count({ where: { voucher_no: '00-1001' } })).toBe(2);

    const orderBody = {
      beneficiaryName: 'مستفيد',
      orderDate: '2026-03-12',
      amount: '500.00',
      purposeSummary: 'مصروف تشغيلي',
    };
    const dsbH = await created(h, '/disbursement-orders', orderBody);
    const dsbA = await created(a, '/disbursement-orders', orderBody);
    expect(dsbH.order_no).toBe('DSB-1001');
    expect(dsbA.order_no).toBe('DSB-1001');

    // Journal: a holding cheque settlement never shows up in advanced.
    const journalUrl = '/journals/daily?fromDate=2026-03-01&toDate=2026-03-31';
    const journalH = await fetchData(h, journalUrl);
    expect(
      journalH.sections.chequeSettlements.map((s: { chequeNo: string }) => s.chequeNo),
    ).toEqual(['H-1']);
    const journalA = await fetchData(a, journalUrl);
    expect(journalA.sections.chequeSettlements).toEqual([]);
    expect(
      journalA.sections.cheques.map((v: { voucherId: number }) => v.voucherId),
    ).toEqual([chequeA.id]);

    // Audit and notifications for a holding-only member.
    const holdingToken = await loginTestAdmin(agent, 'treasury_h', PASSWORD);
    const holdingOnly = companyClient(agent, holdingToken, w.holding.id);
    const intruder = companyClient(agent, holdingToken, w.advanced.id);
    for (const url of ['/audit-events', '/notifications', `/contractors/${w.contractor.id}`]) {
      expect((await intruder.get(url)).status, url).toBe(403);
    }

    const advancedAuditIds = new Set(
      (await AuditEvent.findAll({ where: { company_id: w.advanced.id } })).map((e) => e.id),
    );
    expect(advancedAuditIds.size).toBeGreaterThan(0);
    expect(await AuditEvent.count({ where: { company_id: null } })).toBe(0);
    const auditRes = await holdingOnly.get('/audit-events?limit=100');
    expect(auditRes.status).toBe(200);
    expect(auditRes.body.meta.totalPages).toBe(1);
    expect(auditRes.body.data.length).toBeGreaterThan(0);
    expect(auditRes.body.data.filter((e: { id: number }) => advancedAuditIds.has(e.id))).toEqual(
      [],
    );

    const holdingNotifications = (await fetchData(holdingOnly, '/notifications')).items;
    expect(holdingNotifications.length).toBeGreaterThan(0);
    expect(
      holdingNotifications.every((n: { companyId: number }) => n.companyId === w.holding.id),
    ).toBe(true);
    const bothToken = await loginTestAdmin(agent, 'treasury_both', PASSWORD);
    const bothInAdvanced = (
      await fetchData(companyClient(agent, bothToken, w.advanced.id), '/notifications')
    ).items;
    expect(bothInAdvanced.length).toBeGreaterThan(0);
    expect(
      bothInAdvanced.every((n: { companyId: number }) => n.companyId === w.advanced.id),
    ).toBe(true);
    expect(
      await Notification.count({
        where: {
          user_id: (await UserCompany.findAll({ where: { company_id: w.advanced.id } })).map(
            (m) => m.user_id,
          ),
          company_id: null,
        },
      }),
    ).toBe(0);

    // Body companyId that contradicts the header.
    const vouchersBefore = await Voucher.count();
    const mismatch = await a.post('/vouchers').send({
      companyId: w.holding.id,
      direction: 'disbursement',
      purpose: 'direct_expense',
      paymentMethod: 'cash',
      amount: '10.00',
      voucherDate: '2026-03-15',
      partyName: 'طلب محفوظ',
      lines: [{ amount: '10.00', projectId: w.project111.id, expenseCategoryId: w.category.id }],
    });
    expect(mismatch.status).toBe(409);
    expect(mismatch.body.error.code).toBe('COMPANY_MISMATCH');
    expect(await Voucher.count()).toBe(vouchersBefore);

    // The same Idempotency-Key is independent per company.
    const key = 'phase11-shared-order-key';
    const siteOrder = (projectId: number, quantity = '5') => ({
      projectId,
      contractorId: w.contractor.id,
      items: [{ itemName: 'إسمنت', quantity, unit: 'كيس' }],
    });
    const send = (client: Client, body: object) =>
      client.post('/orders').set('Idempotency-Key', key).send(body);

    const firstH = await send(h, siteOrder(w.project105.id));
    const firstA = await send(a, siteOrder(w.project111.id));
    expect(firstH.status).toBe(201);
    expect(firstA.status).toBe(201);
    expect(firstA.headers['x-idempotent-replay']).toBeUndefined();
    expect(firstA.body.data.id).not.toBe(firstH.body.data.id);

    for (const [client, projectId, first] of [
      [h, w.project105.id, firstH],
      [a, w.project111.id, firstA],
    ] as const) {
      const replay = await send(client, siteOrder(projectId));
      expect(replay.status).toBe(201);
      expect(replay.headers['x-idempotent-replay']).toBe('true');
      expect(replay.body.data.id).toBe(first.body.data.id);
      expect((await send(client, siteOrder(projectId, '6'))).status).toBe(409);
      const listed = await fetchData(client, '/orders');
      expect(listed.map((o: { id: number }) => o.id)).toEqual([first.body.data.id]);
    }
    expect(await ContractorOrder.count()).toBe(2);
  });
});
