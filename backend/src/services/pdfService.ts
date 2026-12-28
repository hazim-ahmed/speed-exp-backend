import { Op } from 'sequelize';
import puppeteer, { Browser, PDFOptions } from 'puppeteer-core';
import { config } from '../config/env';
import { logger } from '../config/logger';
import { AppError } from '../errors/AppError';
import { ErrorCodes } from '../errors/errorCodes';
import {
  AuditEvent,
  Cheque,
  Contractor,
  ContractorAccountAdjustment,
  ContractorExtract,
  ContractorProjectAccount,
  ExpenseCategory,
  Project,
  User,
  Voucher,
  VoucherLine,
} from '../models';
import { resolveChromiumPath } from '../utils/chromium';
import { tafqeetSar } from '../utils/tafqeet';
import { getCompanyDisplayName } from './companyService';
import { computeContractorAccountStatement, ContractorAccountStatement } from './contractorService';
import { ActorContext, getExtractById } from './extractService';

function escapeHtml(value: string): string {
  return value
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function formatNumberWithCommas(amountStr: string): string {
  const [intPart, decPart] = Number(amountStr).toFixed(2).split('.');
  const formattedInt = intPart.replace(/\B(?=(\d{3})+(?!\d))/g, ',');
  return `${formattedInt}.${decPart}`;
}

function formatConfirmedAtRiyadh(value: Date | string): string {
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) {
    return '';
  }
  const parts = new Intl.DateTimeFormat('en-GB', {
    timeZone: 'Asia/Riyadh',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    second: '2-digit',
    hour12: false,
  }).formatToParts(date);

  const get = (type: Intl.DateTimeFormatPartTypes) =>
    parts.find((p) => p.type === type)?.value ?? '';
  const hour = get('hour') === '24' ? '00' : get('hour');
  return `${get('year')}-${get('month')}-${get('day')} ${hour}:${get('minute')}:${get('second')} +03:00`;
}

function purposeLabelAr(purpose: string): string {
  const labels: Record<string, string> = {
    contractor_payment: 'دفعة مقاول',
    direct_expense: 'مصروف مباشر',
    client_receipt: 'قبض من عميل',
    custody_funding: 'تمويل عهدة',
    custody_return: 'إرجاع عهدة',
    correction: 'سند تصحيح / استرجاع',
    other: 'أخرى',
  };
  return labels[purpose] ?? purpose;
}

export function buildCashVoucherHtml(
  voucher: Voucher,
  companyName: string = config.companyName,
): string {
  const hydrated = voucher as Voucher & {
    lines?: Array<VoucherLine & { project?: Project | null }>;
    creator?: User | null;
    confirmer?: User | null;
  };

  const isReceipt = voucher.direction === 'receipt';
  const title = isReceipt ? 'سند قبض نقدي' : 'سند صرف نقدي';
  const partyLabel = isReceipt ? 'استلمنا من السيد / السادة' : 'اصرفوا للسيد / السادة';
  const amountWords = tafqeetSar(voucher.amount);
  const amountNumeric = formatNumberWithCommas(voucher.amount);
  const confirmedAtStr = voucher.confirmed_at
    ? formatConfirmedAtRiyadh(voucher.confirmed_at)
    : '';

  const linesRows = (hydrated.lines ?? [])
    .map((line, index) => {
      const projectText = line.project
        ? `${escapeHtml(line.project.cost_center_code)} - ${escapeHtml(line.project.name)}`
        : '—';
      return `
        <tr>
          <td>${index + 1}</td>
          <td>${projectText}</td>
          <td>${escapeHtml(line.description || voucher.description || '—')}</td>
          <td class="num">${formatNumberWithCommas(line.amount)} ريال</td>
        </tr>
      `;
    })
    .join('');

  return `<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
  <meta charset="UTF-8" />
  <style>
    @page {
      size: 210mm 148mm;
      margin: 7mm 9mm;
    }
    * {
      box-sizing: border-box;
    }
    body {
      font-family: "Tahoma", "Arial", "DejaVu Sans", sans-serif;
      color: #1a2433;
      margin: 0;
      padding: 0;
      direction: rtl;
      font-size: 11px;
      line-height: 1.45;
    }
    .voucher-frame {
      border: 1.5px solid #0f4c5c;
      border-radius: 6px;
      padding: 10px 14px;
    }
    .header {
      display: flex;
      justify-content: space-between;
      align-items: center;
      border-bottom: 1.5px solid #0f4c5c;
      padding-bottom: 6px;
      margin-bottom: 8px;
    }
    .company-name {
      font-size: 15px;
      font-weight: bold;
      color: #0f4c5c;
    }
    .doc-title {
      font-size: 14px;
      font-weight: bold;
      background: #0f4c5c;
      color: #ffffff;
      padding: 4px 14px;
      border-radius: 4px;
    }
    .meta-grid {
      display: grid;
      grid-template-columns: repeat(3, 1fr);
      gap: 8px;
      margin-bottom: 8px;
      background: #f4f7f9;
      padding: 6px 10px;
      border-radius: 5px;
      border: 1px solid #d9e2ec;
    }
    .meta-item label {
      display: block;
      font-size: 10px;
      color: #52606d;
    }
    .meta-item strong {
      font-size: 11.5px;
      color: #102a43;
    }
    .amount-box {
      display: flex;
      justify-content: space-between;
      align-items: center;
      background: #eef6f7;
      border: 1px solid #0f4c5c;
      border-radius: 5px;
      padding: 6px 12px;
      margin-bottom: 8px;
      gap: 12px;
    }
    .amount-words {
      flex: 1;
      min-width: 0;
      display: flex;
      align-items: baseline;
      gap: 6px;
    }
    .amount-words .field-label {
      flex-shrink: 0;
      white-space: nowrap;
      margin-left: 0;
    }
    .amount-words-value {
      font-weight: bold;
      color: #102a43;
      line-height: 1.45;
    }
    .amount-numeric {
      flex-shrink: 0;
      font-size: 14px;
      font-weight: bold;
      color: #0f4c5c;
      white-space: nowrap;
      direction: ltr;
      border: 1px dashed #0f4c5c;
      padding: 4px 10px;
      background: #ffffff;
      border-radius: 4px;
    }
    .field-row {
      margin-bottom: 6px;
      padding-bottom: 4px;
      border-bottom: 1px dashed #cbd2d9;
      overflow-wrap: anywhere;
    }
    .field-label {
      color: #52606d;
      font-weight: bold;
      margin-left: 6px;
    }
    table {
      width: 100%;
      border-collapse: collapse;
      margin-top: 6px;
      margin-bottom: 10px;
      font-size: 11px;
    }
    thead {
      display: table-header-group;
    }
    tr {
      break-inside: avoid;
      page-break-inside: avoid;
    }
    th, td {
      border: 1px solid #bcccdc;
      padding: 4px 7px;
      text-align: right;
      overflow-wrap: anywhere;
    }
    th {
      background: #f0f4f8;
      color: #102a43;
      font-weight: bold;
    }
    td.num {
      text-align: left;
      direction: ltr;
      font-weight: bold;
      white-space: nowrap;
    }
    .signatures {
      display: grid;
      grid-template-columns: repeat(3, 1fr);
      gap: 14px;
      margin-top: 14px;
      padding-top: 8px;
      break-inside: avoid;
      page-break-inside: avoid;
    }
    .sig-box {
      border-top: 1px solid #486581;
      padding-top: 5px;
      text-align: center;
    }
    .sig-title {
      font-weight: bold;
      color: #243b53;
      font-size: 11px;
    }
    .sig-sub {
      font-size: 10px;
      color: #627d98;
      margin-top: 16px;
    }
    .footer-note {
      margin-top: 8px;
      font-size: 9.5px;
      color: #627d98;
      text-align: center;
      break-inside: avoid;
      page-break-inside: avoid;
    }
  </style>
</head>
<body>
  <div class="voucher-frame">
    <div class="header">
      <div class="company-name">${escapeHtml(companyName)}</div>
      <div class="doc-title">${title}</div>
    </div>

    <div class="meta-grid">
      <div class="meta-item">
        <label>رقم السند</label>
        <strong>${escapeHtml(voucher.voucher_no || '')}</strong>
      </div>
      <div class="meta-item">
        <label>تاريخ العملية</label>
        <strong>${escapeHtml(voucher.voucher_date)}</strong>
      </div>
      <div class="meta-item">
        <label>الغرض</label>
        <strong>${escapeHtml(purposeLabelAr(voucher.purpose))}</strong>
      </div>
    </div>

    <div class="field-row">
      <span class="field-label">${partyLabel}:</span>
      <span><strong>${escapeHtml(voucher.party_name)}</strong></span>
    </div>

    <div class="amount-box">
      <div class="amount-words">
        <span class="field-label">مبلغ وقدره كتابةً:</span>
        <span class="amount-words-value">${escapeHtml(amountWords)}</span>
      </div>
      <div class="amount-numeric">${amountNumeric} SAR</div>
    </div>

    <div class="field-row">
      <span class="field-label">البيان:</span>
      <span>${escapeHtml(voucher.description || '—')}</span>
    </div>

    <table>
      <thead>
        <tr>
          <th style="width: 48px;">#</th>
          <th>المشروع / مركز التكلفة</th>
          <th>البيان التفصيلي</th>
          <th style="width: 140px;">المبلغ</th>
        </tr>
      </thead>
      <tbody>
        ${linesRows}
      </tbody>
    </table>

    <div class="signatures">
      <div class="sig-box">
        <div class="sig-title">${isReceipt ? 'المُسلِّم' : 'المستلم'}</div>
        <div class="sig-sub">الاسم والتوقيع</div>
      </div>
      <div class="sig-box">
        <div class="sig-title">أمين العهدة / المُدخِل</div>
        <div class="sig-sub">${escapeHtml(hydrated.creator?.full_name || '')}</div>
      </div>
      <div class="sig-box">
        <div class="sig-title">اعتماد التأكيد</div>
        <div class="sig-sub">${escapeHtml(hydrated.confirmer?.full_name || '')}</div>
      </div>
    </div>

    <div class="footer-note">
      سند مؤكد رقم ${escapeHtml(voucher.voucher_no || '')} | وقت التأكيد: <span dir="ltr">${escapeHtml(confirmedAtStr)}</span>
    </div>
  </div>
</body>
</html>`;
}

const BROWSER_IDLE_TIMEOUT_MS = 3 * 60 * 1000;
let sharedBrowser: Browser | null = null;
let sharedBrowserLaunch: Promise<Browser> | null = null;
let browserIdleTimer: NodeJS.Timeout | null = null;
let renderQueue: Promise<void> = Promise.resolve();

function scheduleBrowserIdleClose(): void {
  if (browserIdleTimer) {
    clearTimeout(browserIdleTimer);
  }
  browserIdleTimer = setTimeout(() => {
    const toClose = sharedBrowser;
    sharedBrowser = null;
    browserIdleTimer = null;
    if (toClose) {
      void toClose.close().catch(() => undefined);
    }
  }, BROWSER_IDLE_TIMEOUT_MS);
  browserIdleTimer.unref?.();
}

async function getSharedBrowser(): Promise<Browser> {
  if (sharedBrowser && sharedBrowser.connected) {
    scheduleBrowserIdleClose();
    return sharedBrowser;
  }

  if (sharedBrowserLaunch) {
    return sharedBrowserLaunch;
  }

  const executablePath = resolveChromiumPath();
  sharedBrowserLaunch = puppeteer
    .launch({
      executablePath,
      headless: true,
      timeout: 120000,
      protocolTimeout: 120000,
      args: [
        '--no-sandbox',
        '--disable-setuid-sandbox',
        '--disable-dev-shm-usage',
        '--disable-gpu',
        '--disable-software-rasterizer',
        '--no-zygote',
        '--disable-extensions',
        '--disable-background-networking',
        '--disable-default-apps',
        '--no-first-run',
        '--mute-audio',
        '--disable-features=site-per-process,Translate,BackForwardCache',
        '--renderer-process-limit=1',
        '--disable-ipc-flooding-protection',
        '--js-flags=--max-old-space-size=256',
      ],
    })
    .then((browser) => {
      sharedBrowser = browser;
      browser.on('disconnected', () => {
        if (sharedBrowser === browser) {
          sharedBrowser = null;
        }
      });
      scheduleBrowserIdleClose();
      return browser;
    })
    .finally(() => {
      sharedBrowserLaunch = null;
    });

  return sharedBrowserLaunch;
}

async function renderHtmlToPdf(html: string, pdfOptions: PDFOptions): Promise<Buffer> {
  const run = async (): Promise<Buffer> => {
    const browser = await getSharedBrowser();
    const page = await browser.newPage();
    try {
      await page.setContent(html, { waitUntil: 'domcontentloaded' });
      const pdfUint8 = await page.pdf(pdfOptions);
      scheduleBrowserIdleClose();
      return Buffer.from(pdfUint8);
    } catch (err) {
      if (!browser.connected) {
        sharedBrowser = null;
      }
      throw err;
    } finally {
      await page.close().catch(() => undefined);
    }
  };

  const resultPromise = renderQueue.then(run, run);
  renderQueue = resultPromise.then(
    () => undefined,
    () => undefined,
  );
  return resultPromise;
}

export async function renderCashVoucherHtml(
  voucherId: number,
  actorUserId: number,
): Promise<{ html: string; voucherNo: string }> {
  const voucher = await Voucher.findByPk(voucherId, {
    include: [
      {
        model: VoucherLine,
        as: 'lines',
        include: [{ model: Project, as: 'project' }],
      },
      { model: User, as: 'creator', attributes: ['id', 'full_name'] },
      { model: User, as: 'confirmer', attributes: ['id', 'full_name'] },
    ],
  });

  if (!voucher) {
    throw AppError.notFound('السند غير موجود');
  }

  if (voucher.status !== 'confirmed' || !voucher.voucher_no) {
    throw AppError.conflict(
      ErrorCodes.VOUCHER_NOT_CONFIRMED,
      'لا يمكن طباعة السند قبل تأكيده ومنحه رقمًا رسميًا',
    );
  }

  if (voucher.payment_method !== 'cash') {
    throw AppError.badRequest(
      ErrorCodes.VOUCHER_NOT_PRINTABLE,
      'الطباعة متاحة للسندات النقدية المؤكدة فقط',
    );
  }

  await AuditEvent.create({
    entity_type: 'voucher',
    entity_id: voucher.id,
    action: 'voucher_printed_html',
    company_id: voucher.company_id,
    actor_user_id: actorUserId,
    metadata: { voucherNo: voucher.voucher_no },
  });

  return {
    html: buildCashVoucherHtml(voucher, await getCompanyDisplayName(voucher.company_id)),
    voucherNo: voucher.voucher_no,
  };
}

export async function renderCashVoucherPdf(
  voucherId: number,
  actorUserId: number,
): Promise<{ pdfBuffer: Buffer; voucherNo: string }> {
  const voucher = await Voucher.findByPk(voucherId, {
    include: [
      {
        model: VoucherLine,
        as: 'lines',
        include: [{ model: Project, as: 'project' }],
      },
      { model: User, as: 'creator', attributes: ['id', 'full_name'] },
      { model: User, as: 'confirmer', attributes: ['id', 'full_name'] },
    ],
  });

  if (!voucher) {
    throw AppError.notFound('السند غير موجود');
  }

  if (voucher.status !== 'confirmed' || !voucher.voucher_no) {
    throw AppError.conflict(
      ErrorCodes.VOUCHER_NOT_CONFIRMED,
      'لا يمكن طباعة السند قبل تأكيده ومنحه رقمًا رسميًا',
    );
  }

  if (voucher.payment_method !== 'cash') {
    throw AppError.badRequest(
      ErrorCodes.VOUCHER_NOT_PRINTABLE,
      'توليد PDF متاح للسندات النقدية المؤكدة فقط',
    );
  }

  const html = buildCashVoucherHtml(voucher, await getCompanyDisplayName(voucher.company_id));
  try {
    const pdfBuffer = await renderHtmlToPdf(html, {
      width: '210mm',
      height: '148mm',
      preferCSSPageSize: true,
      printBackground: true,
      margin: { top: '7mm', right: '9mm', bottom: '7mm', left: '9mm' },
    });

    await AuditEvent.create({
      entity_type: 'voucher',
      entity_id: voucher.id,
      action: 'printed',
      company_id: voucher.company_id,
      actor_user_id: actorUserId,
      metadata: { voucherNo: voucher.voucher_no },
    });

    return {
      pdfBuffer,
      voucherNo: voucher.voucher_no,
    };
  } catch (err) {
    logger.error({ err, voucherId }, 'Chromium PDF generation failed');
    throw new AppError(
      500,
      ErrorCodes.PDF_GENERATION_FAILED,
      'تعذر توليد ملف PDF للسند النقدي',
    );
  }
}

export function buildContractorStatementHtml(
  statement: ContractorAccountStatement,
  adjustments: ContractorAccountAdjustment[],
  paymentLines: Array<{
    voucherNo: string;
    voucherDate: string;
    direction: string;
    paymentMethod: string;
    description: string;
    amount: string;
  }>,
  asOfDate?: string,
  companyName: string = config.companyName,
): string {
  const paymentMethodAr = (m: string) =>
    m === 'cash' ? 'نقدي' : m === 'bank_transfer' ? 'تحويل بنكي' : m === 'cheque' ? 'شيك' : m;

  const adjustmentRows =
    adjustments.length === 0
      ? '<tr><td colspan="4" class="empty">لا توجد تعديلات على الاتفاق</td></tr>'
      : adjustments
          .map(
            (adj) => `
          <tr>
            <td>${escapeHtml(adj.effective_date)}</td>
            <td>${adj.adjustment_type === 'increase' ? 'زيادة (+)' : 'تخفيض (-)'}</td>
            <td>${escapeHtml(adj.reason)}</td>
            <td class="num">${formatNumberWithCommas(adj.amount)} ريال</td>
          </tr>`,
          )
          .join('');

  const paymentRows =
    paymentLines.length === 0
      ? '<tr><td colspan="6" class="empty">لا توجد دفعات مسجلة</td></tr>'
      : paymentLines
          .map(
            (p, idx) => `
          <tr>
            <td>${idx + 1}</td>
            <td dir="ltr">${escapeHtml(p.voucherNo)}</td>
            <td dir="ltr">${escapeHtml(p.voucherDate)}</td>
            <td>${p.direction === 'receipt' ? 'استرجاع / تصحيح' : paymentMethodAr(p.paymentMethod)}</td>
            <td>${escapeHtml(p.description || '—')}</td>
            <td class="num">${formatNumberWithCommas(p.amount)} ريال</td>
          </tr>`,
          )
          .join('');

  return `<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
  <meta charset="UTF-8" />
  <style>
    @page { size: A4 portrait; margin: 14mm 12mm; }
    * { box-sizing: border-box; }
    body { font-family: "Noto Sans Arabic", "Tahoma", sans-serif; color: #0f172a; font-size: 11px; margin: 0; }
    .header { display: flex; justify-content: space-between; align-items: flex-start; border-bottom: 2px solid #0f4c81; padding-bottom: 10px; margin-bottom: 12px; }
    .company { font-size: 16px; font-weight: 800; color: #0f4c81; }
    .doc-title { font-size: 14px; font-weight: 700; margin-top: 2px; }
    .meta { font-size: 10px; color: #475569; text-align: left; }
    .info-box { background: #f8fafc; border: 1px solid #e2e8f0; border-radius: 8px; padding: 10px 12px; margin-bottom: 12px; display: grid; grid-template-columns: 1fr 1fr; gap: 6px 16px; }
    .info-row span.lbl { color: #475569; font-weight: 600; }
    .grid { display: grid; grid-template-columns: repeat(4, 1fr); gap: 8px; margin-bottom: 14px; }
    .kpi { border: 1px solid #e2e8f0; border-radius: 8px; padding: 8px 10px; background: #ffffff; }
    .kpi .k-lbl { font-size: 9.5px; color: #475569; margin-bottom: 4px; }
    .kpi .k-val { font-size: 12.5px; font-weight: 800; color: #0f172a; direction: ltr; text-align: right; }
    .kpi.primary .k-val { color: #0f4c81; }
    .kpi.positive .k-val { color: #15803d; }
    h3 { font-size: 12px; color: #0f4c81; margin: 12px 0 6px; border-right: 3px solid #0f4c81; padding-right: 6px; }
    table { width: 100%; border-collapse: collapse; margin-bottom: 12px; }
    th, td { border: 1px solid #cbd5e1; padding: 6px 8px; text-align: right; font-size: 10.5px; }
    th { background: #f1f5f9; font-weight: 700; }
    td.num { direction: ltr; text-align: left; font-weight: 600; white-space: nowrap; }
    td.empty { text-align: center; color: #64748b; padding: 10px; }
    .footer { margin-top: 16px; font-size: 9.5px; color: #64748b; text-align: center; border-top: 1px dashed #cbd5e1; padding-top: 8px; }
  </style>
</head>
<body>
  <div class="header">
    <div>
      <div class="company">${escapeHtml(companyName)}</div>
      <div class="doc-title">كشف حساب مقاول</div>
    </div>
    <div class="meta">
      <div>تاريخ الكشف: <span dir="ltr">${escapeHtml(asOfDate || new Date().toISOString().slice(0, 10))}</span></div>
      <div>رقم الحساب: #${statement.accountId}</div>
    </div>
  </div>

  <div class="info-box">
    <div class="info-row"><span class="lbl">المقاول:</span> ${escapeHtml(statement.contractorName)}</div>
    <div class="info-row"><span class="lbl">المشروع:</span> ${escapeHtml(statement.costCenterCode)} - ${escapeHtml(statement.projectName)}</div>
    <div class="info-row"><span class="lbl">البند:</span> ${escapeHtml(statement.expenseCategoryName || 'عقد عام')}</div>
    <div class="info-row"><span class="lbl">تاريخ الاتفاق:</span> <span dir="ltr">${escapeHtml(statement.agreedOn)}</span></div>
    <div class="info-row" style="grid-column: span 2;"><span class="lbl">وصف الأعمال:</span> ${escapeHtml(statement.workDescription)}</div>
  </div>

  <div class="grid">
    <div class="kpi primary"><div class="k-lbl">الاتفاق الحالي</div><div class="k-val">${formatNumberWithCommas(statement.currentAgreedAmount)} ر.س</div></div>
    <div class="kpi positive"><div class="k-lbl">صافي المدفوع</div><div class="k-val">${formatNumberWithCommas(statement.netPaid)} ر.س</div></div>
    <div class="kpi"><div class="k-lbl">الشيكات المعلقة</div><div class="k-val">${formatNumberWithCommas(statement.pendingCheques)} ر.س</div></div>
    <div class="kpi"><div class="k-lbl">المتبقي من الاتفاق</div><div class="k-val">${formatNumberWithCommas(statement.remainingFromAgreement)} ر.س</div></div>
  </div>

  <table>
    <tr>
      <th>الاتفاق الأصلي</th>
      <th>الزيادات</th>
      <th>التخفيضات</th>
      <th>المدفوع السابق</th>
      <th>مدفوع نقدي</th>
      <th>تحويل بنكي</th>
      <th>شيكات محصلة</th>
      <th>المتاح للدفع</th>
    </tr>
    <tr>
      <td class="num">${formatNumberWithCommas(statement.originalAgreedAmount)}</td>
      <td class="num">${formatNumberWithCommas(statement.totalIncreases)}</td>
      <td class="num">${formatNumberWithCommas(statement.totalDecreases)}</td>
      <td class="num">${formatNumberWithCommas(statement.openingPaidAmount)}</td>
      <td class="num">${formatNumberWithCommas(statement.paidCash)}</td>
      <td class="num">${formatNumberWithCommas(statement.paidBankTransfer)}</td>
      <td class="num">${formatNumberWithCommas(statement.paidChequesCleared)}</td>
      <td class="num">${formatNumberWithCommas(statement.availableToPay)}</td>
    </tr>
  </table>

  <h3>تعديلات الاتفاق</h3>
  <table>
    <thead>
      <tr><th>التاريخ</th><th>النوع</th><th>السبب</th><th>المبلغ</th></tr>
    </thead>
    <tbody>${adjustmentRows}</tbody>
  </table>

  <h3>سجل السندات والدفعات المؤكدة</h3>
  <table>
    <thead>
      <tr><th>#</th><th>رقم السند</th><th>التاريخ</th><th>الطريقة / النوع</th><th>البيان</th><th>المبلغ</th></tr>
    </thead>
    <tbody>${paymentRows}</tbody>
  </table>

  <div class="footer">${escapeHtml(companyName)} — كشف حساب صادر آليًا</div>
</body>
</html>`;
}

export async function renderContractorStatementHtml(
  accountId: number,
  asOfDate?: string,
): Promise<{ html: string; filename: string }> {
  const statement = await computeContractorAccountStatement(accountId, { asOfDate });

  const adjWhere: Record<string, unknown> = { account_id: accountId };
  if (asOfDate) {
    adjWhere.effective_date = { [Op.lte]: asOfDate };
  }
  const adjustments = await ContractorAccountAdjustment.findAll({
    where: adjWhere,
    order: [['effective_date', 'ASC'], ['id', 'ASC']],
  });

  const voucherWhere: Record<string, unknown> = { status: 'confirmed' };
  if (asOfDate) {
    voucherWhere.voucher_date = { [Op.lte]: asOfDate };
  }
  const lines = await VoucherLine.findAll({
    where: { contractor_account_id: accountId },
    include: [
      {
        model: Voucher,
        as: 'voucher',
        where: voucherWhere,
        required: true,
        include: [{ model: Cheque, as: 'cheque', required: false }],
      },
    ],
    order: [[{ model: Voucher, as: 'voucher' }, 'voucher_date', 'ASC'], ['id', 'ASC']],
  });

  const paymentLines = lines.map((line) => {
    const v = (line as VoucherLine & { voucher: Voucher }).voucher;
    return {
      voucherNo: v.voucher_no ?? `#${v.id}`,
      voucherDate: v.voucher_date,
      direction: v.direction,
      paymentMethod: v.payment_method,
      description: line.description ?? v.description ?? '',
      amount: line.amount,
    };
  });

  return {
    html: buildContractorStatementHtml(
      statement,
      adjustments,
      paymentLines,
      asOfDate,
      await getCompanyDisplayName(statement.companyId),
    ),
    filename: `contractor-account-${accountId}.html`,
  };
}

export async function renderContractorStatementPdf(
  accountId: number,
  asOfDate?: string,
): Promise<{ pdfBuffer: Buffer; filename: string }> {
  const statement = await computeContractorAccountStatement(accountId, { asOfDate });

  const adjWhere: Record<string, unknown> = { account_id: accountId };
  if (asOfDate) {
    adjWhere.effective_date = { [Op.lte]: asOfDate };
  }
  const adjustments = await ContractorAccountAdjustment.findAll({
    where: adjWhere,
    order: [['effective_date', 'ASC'], ['id', 'ASC']],
  });

  const voucherWhere: Record<string, unknown> = { status: 'confirmed' };
  if (asOfDate) {
    voucherWhere.voucher_date = { [Op.lte]: asOfDate };
  }
  const lines = await VoucherLine.findAll({
    where: { contractor_account_id: accountId },
    include: [
      {
        model: Voucher,
        as: 'voucher',
        where: voucherWhere,
        required: true,
        include: [{ model: Cheque, as: 'cheque', required: false }],
      },
    ],
    order: [[{ model: Voucher, as: 'voucher' }, 'voucher_date', 'ASC'], ['id', 'ASC']],
  });

  const paymentLines = lines.map((line) => {
    const v = (line as VoucherLine & { voucher: Voucher }).voucher;
    return {
      voucherNo: v.voucher_no ?? `#${v.id}`,
      voucherDate: v.voucher_date,
      direction: v.direction,
      paymentMethod: v.payment_method,
      description: line.description ?? v.description ?? '',
      amount: line.amount,
    };
  });

  const html = buildContractorStatementHtml(
    statement,
    adjustments,
    paymentLines,
    asOfDate,
    await getCompanyDisplayName(statement.companyId),
  );
  try {
    const pdfBuffer = await renderHtmlToPdf(html, {
      format: 'A4',
      printBackground: true,
      margin: { top: '12mm', right: '10mm', bottom: '12mm', left: '10mm' },
    });
    return {
      pdfBuffer,
      filename: `contractor-account-${accountId}.pdf`,
    };
  } catch (err) {
    logger.error({ err, accountId }, 'Contractor statement PDF generation failed');
    throw new AppError(
      500,
      ErrorCodes.PDF_GENERATION_FAILED,
      'تعذر توليد ملف PDF لكشف حساب المقاول',
    );
  }
}

function extractStatusLabelAr(status: string): string {
  const labels: Record<string, string> = {
    issued: 'جاهز للصرف',
    partially_paid: 'مصروف جزئياً',
    paid: 'تم الصرف',
    cancelled: 'ملغى',
  };
  return labels[status] ?? status;
}

export function buildExtractHtml(
  extract: ContractorExtract,
  companyName: string = config.companyName,
): string {
  const hydrated = extract as ContractorExtract & {
    supervisor?: User | null;
    contractorAccount?: ContractorProjectAccount & {
      contractor?: Contractor | null;
      project?: Project | null;
      expenseCategory?: ExpenseCategory | null;
    };
    voucherLines?: Array<VoucherLine & { voucher?: Voucher | null }>;
  };

  const contractorName = hydrated.contractorAccount?.contractor?.name ?? '—';
  const project = hydrated.contractorAccount?.project;
  const projectLabel = project
    ? `${escapeHtml(project.cost_center_code)} - ${escapeHtml(project.name)}`
    : '—';
  const categoryName = hydrated.contractorAccount?.expenseCategory?.name ?? '—';
  const supervisorLabel = hydrated.supervisor
    ? `${escapeHtml(hydrated.supervisor.full_name)}${
        hydrated.supervisor.supervisor_code
          ? ` (${escapeHtml(hydrated.supervisor.supervisor_code)})`
          : ''
      }`
    : '—';

  const amountNum = Number(extract.amount);
  const paidNum = Number(extract.paid_amount ?? 0);
  const remainingNum = Math.max(0, amountNum - paidNum);
  const amountWords = tafqeetSar(extract.amount);

  const voucherRows = (hydrated.voucherLines ?? [])
    .filter((l) => l.voucher && l.voucher.status === 'confirmed')
    .map(
      (l, idx) => `
      <tr>
        <td>${idx + 1}</td>
        <td>${escapeHtml(l.voucher?.voucher_no ?? `#${l.voucher_id}`)}</td>
        <td>${escapeHtml(l.voucher?.voucher_date ?? '')}</td>
        <td>${escapeHtml(l.description || '—')}</td>
        <td class="num">${formatNumberWithCommas(l.amount)} ريال</td>
      </tr>`,
    )
    .join('');

  return `<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
  <meta charset="UTF-8" />
  <style>
    @page { size: A4; margin: 12mm 10mm; }
    * { box-sizing: border-box; }
    body {
      font-family: "Tahoma", "Arial", "DejaVu Sans", sans-serif;
      color: #102a43;
      direction: rtl;
      font-size: 12px;
      line-height: 1.5;
      margin: 0;
    }
    .frame {
      border: 1.5px solid #0f4c5c;
      border-radius: 6px;
      padding: 16px 18px;
    }
    .header {
      display: flex;
      justify-content: space-between;
      align-items: center;
      border-bottom: 2px solid #0f4c5c;
      padding-bottom: 10px;
      margin-bottom: 14px;
    }
    .company { font-size: 17px; font-weight: bold; color: #0f4c5c; }
    .doc-title {
      font-size: 15px;
      font-weight: bold;
      background: #0f4c5c;
      color: #ffffff;
      padding: 5px 16px;
      border-radius: 4px;
    }
    .meta-grid {
      display: grid;
      grid-template-columns: repeat(4, 1fr);
      gap: 10px;
      background: #f4f7f9;
      border: 1px solid #d9e2ec;
      border-radius: 5px;
      padding: 10px 12px;
      margin-bottom: 14px;
    }
    .meta-item label { display: block; font-size: 10.5px; color: #52606d; }
    .meta-item strong { font-size: 12.5px; color: #102a43; }
    .info-grid {
      display: grid;
      grid-template-columns: repeat(2, 1fr);
      gap: 10px;
      margin-bottom: 14px;
    }
    .info-box {
      border: 1px solid #d9e2ec;
      border-radius: 5px;
      padding: 8px 12px;
    }
    .info-box label { display: block; font-size: 10.5px; color: #52606d; }
    .info-box strong { font-size: 12.5px; color: #102a43; }
    .amount-box {
      display: flex;
      justify-content: space-between;
      align-items: center;
      background: #eef6f7;
      border: 1px solid #0f4c5c;
      border-radius: 5px;
      padding: 10px 14px;
      margin-bottom: 14px;
      gap: 12px;
    }
    .amount-words { flex: 1; }
    .amount-numeric {
      font-size: 16px;
      font-weight: bold;
      color: #0f4c5c;
      direction: ltr;
      white-space: nowrap;
      border: 1px dashed #0f4c5c;
      background: #ffffff;
      padding: 5px 12px;
      border-radius: 4px;
    }
    .section-title {
      font-size: 13px;
      font-weight: bold;
      color: #0f4c5c;
      margin: 12px 0 6px;
    }
    .work-box {
      border: 1px solid #bcccdc;
      background: #fafcfe;
      border-radius: 5px;
      padding: 10px 12px;
      white-space: pre-wrap;
      margin-bottom: 12px;
    }
    table {
      width: 100%;
      border-collapse: collapse;
      margin-bottom: 14px;
      font-size: 11.5px;
    }
    th, td {
      border: 1px solid #bcccdc;
      padding: 6px 8px;
      text-align: right;
    }
    th { background: #f0f4f8; font-weight: bold; }
    td.num { text-align: left; direction: ltr; font-weight: bold; white-space: nowrap; }
    .signatures {
      display: grid;
      grid-template-columns: repeat(3, 1fr);
      gap: 16px;
      margin-top: 28px;
      padding-top: 10px;
      break-inside: avoid;
    }
    .sig-box {
      border-top: 1px solid #486581;
      padding-top: 6px;
      text-align: center;
    }
    .sig-title { font-weight: bold; color: #243b53; font-size: 12px; }
    .sig-sub { font-size: 10.5px; color: #627d98; margin-top: 20px; }
    .footer {
      margin-top: 14px;
      font-size: 10px;
      color: #627d98;
      text-align: center;
    }
  </style>
</head>
<body>
  <div class="frame">
    <div class="header">
      <div class="company">${escapeHtml(companyName)}</div>
      <div class="doc-title">شهادة مستخلص مقاول</div>
    </div>

    <div class="meta-grid">
      <div class="meta-item">
        <label>رقم المستخلص</label>
        <strong>${escapeHtml(extract.extract_no)}</strong>
      </div>
      <div class="meta-item">
        <label>تاريخ المستخلص</label>
        <strong>${escapeHtml(extract.extract_date)}</strong>
      </div>
      <div class="meta-item">
        <label>المشرف المُصدر</label>
        <strong>${supervisorLabel}</strong>
      </div>
      <div class="meta-item">
        <label>الحالة</label>
        <strong>${escapeHtml(extractStatusLabelAr(extract.status))}</strong>
      </div>
    </div>

    <div class="info-grid">
      <div class="info-box">
        <label>المقاول</label>
        <strong>${escapeHtml(contractorName)}</strong>
      </div>
      <div class="info-box">
        <label>المشروع / مركز التكلفة</label>
        <strong>${projectLabel}</strong>
      </div>
      <div class="info-box">
        <label>بند المصروف</label>
        <strong>${escapeHtml(categoryName)}</strong>
      </div>
      <div class="info-box">
        <label>رقم حساب المقاول</label>
        <strong>#${extract.contractor_account_id}</strong>
      </div>
    </div>

    <div class="amount-box">
      <div class="amount-words">
        <strong>قيمة المستخلص كتابةً:</strong>
        <span>${escapeHtml(amountWords)}</span>
      </div>
      <div class="amount-numeric">${formatNumberWithCommas(extract.amount)} SAR</div>
    </div>

    <table>
      <thead>
        <tr>
          <th>إجمالي المستخلص</th>
          <th>المصروف حتى الآن</th>
          <th>المتبقي للصرف</th>
        </tr>
      </thead>
      <tbody>
        <tr>
          <td class="num">${formatNumberWithCommas(extract.amount)} ريال</td>
          <td class="num">${formatNumberWithCommas(paidNum.toFixed(2))} ريال</td>
          <td class="num">${formatNumberWithCommas(remainingNum.toFixed(2))} ريال</td>
        </tr>
      </tbody>
    </table>

    <div class="section-title">بيان الأعمال المنجزة</div>
    <div class="work-box">${escapeHtml(extract.work_summary)}</div>

    ${
      extract.notes
        ? `<div class="section-title">ملاحظات</div><div class="work-box">${escapeHtml(extract.notes)}</div>`
        : ''
    }

    ${
      voucherRows
        ? `<div class="section-title">سندات الصرف المرتبطة</div>
           <table>
             <thead>
               <tr><th>#</th><th>رقم السند</th><th>التاريخ</th><th>البيان</th><th>المبلغ</th></tr>
             </thead>
             <tbody>${voucherRows}</tbody>
           </table>`
        : ''
    }

    <div class="signatures">
      <div class="sig-box">
        <div class="sig-title">المشرف المُصدر</div>
        <div class="sig-sub">${supervisorLabel}</div>
      </div>
      <div class="sig-box">
        <div class="sig-title">المقاول</div>
        <div class="sig-sub">${escapeHtml(contractorName)}</div>
      </div>
      <div class="sig-box">
        <div class="sig-title">اعتماد الصرف / المحاسب العام</div>
        <div class="sig-sub">الاسم والتوقيع</div>
      </div>
    </div>

    <div class="footer">${escapeHtml(companyName)} — مستند صادر آليًا</div>
  </div>
</body>
</html>`;
}

async function resolveExtractCompanyName(extract: ContractorExtract): Promise<string> {
  const project = (
    extract as ContractorExtract & {
      contractorAccount?: ContractorProjectAccount & { project?: Project | null };
    }
  ).contractorAccount?.project;
  return project ? getCompanyDisplayName(project.company_id) : config.companyName;
}

export async function renderExtractHtml(
  extractId: number,
  actor?: ActorContext,
): Promise<{ html: string; extractNo: string }> {
  const extract = await getExtractById(extractId, undefined, actor);
  return {
    html: buildExtractHtml(extract, await resolveExtractCompanyName(extract)),
    extractNo: extract.extract_no,
  };
}

export async function renderExtractPdf(
  extractId: number,
  actor?: ActorContext,
): Promise<{ pdfBuffer: Buffer; extractNo: string }> {
  const extract = await getExtractById(extractId, undefined, actor);
  const html = buildExtractHtml(extract, await resolveExtractCompanyName(extract));
  try {
    const pdfBuffer = await renderHtmlToPdf(html, {
      format: 'A4',
      printBackground: true,
      margin: { top: '12mm', right: '10mm', bottom: '12mm', left: '10mm' },
    });
    return {
      pdfBuffer,
      extractNo: extract.extract_no,
    };
  } catch (err) {
    logger.error({ err, extractId }, 'Extract PDF generation failed');
    throw new AppError(
      500,
      ErrorCodes.PDF_GENERATION_FAILED,
      'تعذر توليد ملف PDF للمستخلص',
    );
  }
}
