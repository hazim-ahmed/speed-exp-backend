import puppeteer from 'puppeteer-core';
import { config } from '../config/env';
import { logger } from '../config/logger';
import { AppError } from '../errors/AppError';
import { ErrorCodes } from '../errors/errorCodes';
import { AuditEvent, Project, User, Voucher, VoucherLine } from '../models';
import { resolveChromiumPath } from '../utils/chromium';
import { tafqeetSar } from '../utils/tafqeet';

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

export function buildCashVoucherHtml(voucher: Voucher): string {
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
      size: A4;
      margin: 16mm;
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
      font-size: 13px;
      line-height: 1.6;
    }
    .voucher-frame {
      border: 2px solid #0f4c5c;
      border-radius: 8px;
      padding: 20px 24px;
    }
    .header {
      display: flex;
      justify-content: space-between;
      align-items: center;
      border-bottom: 2px solid #0f4c5c;
      padding-bottom: 12px;
      margin-bottom: 18px;
    }
    .company-name {
      font-size: 20px;
      font-weight: bold;
      color: #0f4c5c;
    }
    .doc-title {
      font-size: 18px;
      font-weight: bold;
      background: #0f4c5c;
      color: #ffffff;
      padding: 6px 18px;
      border-radius: 4px;
    }
    .meta-grid {
      display: grid;
      grid-template-columns: repeat(3, 1fr);
      gap: 10px;
      margin-bottom: 16px;
      background: #f4f7f9;
      padding: 12px;
      border-radius: 6px;
      border: 1px solid #d9e2ec;
    }
    .meta-item label {
      display: block;
      font-size: 11px;
      color: #52606d;
    }
    .meta-item strong {
      font-size: 13px;
      color: #102a43;
    }
    .amount-box {
      display: flex;
      justify-content: space-between;
      align-items: center;
      background: #eef6f7;
      border: 1px solid #0f4c5c;
      border-radius: 6px;
      padding: 12px 16px;
      margin-bottom: 16px;
      gap: 16px;
    }
    .amount-words {
      flex: 1;
      min-width: 0;
      display: flex;
      align-items: baseline;
      gap: 8px;
    }
    .amount-words .field-label {
      flex-shrink: 0;
      white-space: nowrap;
      margin-left: 0;
    }
    .amount-words-value {
      font-weight: bold;
      color: #102a43;
      line-height: 1.6;
    }
    .amount-numeric {
      flex-shrink: 0;
      font-size: 18px;
      font-weight: bold;
      color: #0f4c5c;
      white-space: nowrap;
      direction: ltr;
      border: 1px dashed #0f4c5c;
      padding: 6px 12px;
      background: #ffffff;
      border-radius: 4px;
    }
    .field-row {
      margin-bottom: 12px;
      padding-bottom: 8px;
      border-bottom: 1px dashed #cbd2d9;
    }
    .field-label {
      color: #52606d;
      font-weight: bold;
      margin-left: 8px;
    }
    table {
      width: 100%;
      border-collapse: collapse;
      margin-top: 12px;
      margin-bottom: 20px;
    }
    th, td {
      border: 1px solid #bcccdc;
      padding: 8px 10px;
      text-align: right;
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
    }
    .signatures {
      display: grid;
      grid-template-columns: repeat(3, 1fr);
      gap: 20px;
      margin-top: 32px;
      padding-top: 16px;
    }
    .sig-box {
      border-top: 1px solid #486581;
      padding-top: 8px;
      text-align: center;
    }
    .sig-title {
      font-weight: bold;
      color: #243b53;
    }
    .sig-sub {
      font-size: 11px;
      color: #627d98;
      margin-top: 28px;
    }
    .footer-note {
      margin-top: 18px;
      font-size: 10px;
      color: #627d98;
      text-align: center;
    }
  </style>
</head>
<body>
  <div class="voucher-frame">
    <div class="header">
      <div class="company-name">${escapeHtml(config.companyName)}</div>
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

  const html = buildCashVoucherHtml(voucher);
  let browser;
  try {
    const executablePath = resolveChromiumPath();
    browser = await puppeteer.launch({
      executablePath,
      headless: true,
      args: ['--no-sandbox', '--disable-setuid-sandbox', '--disable-dev-shm-usage'],
    });
    const page = await browser.newPage();
    await page.setContent(html, { waitUntil: 'networkidle0' });
    const pdfUint8 = await page.pdf({
      format: 'A4',
      printBackground: true,
      margin: { top: '12mm', right: '12mm', bottom: '12mm', left: '12mm' },
    });

    await AuditEvent.create({
      entity_type: 'voucher',
      entity_id: voucher.id,
      action: 'printed',
      actor_user_id: actorUserId,
      metadata: { voucherNo: voucher.voucher_no },
    });

    return {
      pdfBuffer: Buffer.from(pdfUint8),
      voucherNo: voucher.voucher_no,
    };
  } catch (err) {
    logger.error({ err, voucherId }, 'Chromium PDF generation failed');
    throw new AppError(
      500,
      ErrorCodes.PDF_GENERATION_FAILED,
      'تعذر توليد ملف PDF للسند النقدي',
    );
  } finally {
    if (browser) {
      await browser.close().catch(() => undefined);
    }
  }
}
