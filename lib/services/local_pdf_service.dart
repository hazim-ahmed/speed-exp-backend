import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/api_client.dart';
import '../core/formatters.dart';
import '../core/tafqeet.dart';
import '../models/models.dart';

class LocalPdfService {
  LocalPdfService._();
  static ApiClient? client;

  static pw.ThemeData? _cachedTheme;

  static Future<pw.ThemeData> _getArabicTheme() async {
    if (_cachedTheme != null) return _cachedTheme!;
    final regularData = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
    final boldData = await rootBundle.load('assets/fonts/Amiri-Bold.ttf');
    final regular = pw.Font.ttf(regularData);
    final bold = pw.Font.ttf(boldData);
    _cachedTheme = pw.ThemeData.withFont(
      base: regular,
      bold: bold,
    );
    return _cachedTheme!;
  }

  static final PdfColor _primary = PdfColor.fromHex('#0F4C5C');
  static final PdfColor _border = PdfColor.fromHex('#BCCCDC');
  static final PdfColor _softBg = PdfColor.fromHex('#F4F7F9');
  static final PdfColor _accentBg = PdfColor.fromHex('#EEF6F7');
  static final PdfColor _muted = PdfColor.fromHex('#52606D');

  static pw.Widget _header(String companyName, String docTitle) {
    return pw.Container(
      padding: const pw.EdgeInsets.only(bottom: 8),
      decoration: pw.BoxDecoration(
        border: pw.Border(
          bottom: pw.BorderSide(color: _primary, width: 1.5),
        ),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            companyName,
            style: pw.TextStyle(
              fontSize: 15,
              fontWeight: pw.FontWeight.bold,
              color: _primary,
            ),
          ),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: pw.BoxDecoration(
              color: _primary,
              borderRadius: pw.BorderRadius.circular(4),
            ),
            child: pw.Text(
              docTitle,
              style: pw.TextStyle(
                fontSize: 12,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _metaBox(String label, String value) {
    return pw.Expanded(
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(fontSize: 9, color: _muted),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: 10.5,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _infoCard(String label, String value) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: _border),
          borderRadius: pw.BorderRadius.circular(4),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              label,
              style: pw.TextStyle(fontSize: 9, color: _muted),
            ),
            pw.SizedBox(height: 2),
            pw.Text(
              value,
              style: pw.TextStyle(
                fontSize: 10.5,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static pw.Widget _amountBanner(String wordsLabel, String amount) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: pw.BoxDecoration(
        color: _accentBg,
        border: pw.Border.all(color: _primary),
        borderRadius: pw.BorderRadius.circular(4),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Expanded(
            child: pw.Text(
              '$wordsLabel ${tafqeetSar(amount)}',
              style: pw.TextStyle(
                fontSize: 10.5,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ),
          pw.SizedBox(width: 10),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: pw.BoxDecoration(
              color: PdfColors.white,
              border: pw.Border.all(color: _primary),
              borderRadius: pw.BorderRadius.circular(4),
            ),
            child: pw.Directionality(
              textDirection: pw.TextDirection.ltr,
              child: pw.Text(
                '${AppFormatters.formatMoney(amount)} SAR',
                style: pw.TextStyle(
                  fontSize: 12.5,
                  fontWeight: pw.FontWeight.bold,
                  color: _primary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _signaturesRow(List<(String, String)> items) {
    return pw.Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) pw.SizedBox(width: 14),
          pw.Expanded(
            child: pw.Container(
              padding: const pw.EdgeInsets.only(top: 6),
              decoration: pw.BoxDecoration(
                border: pw.Border(
                  top: pw.BorderSide(color: _muted, width: 0.8),
                ),
              ),
              child: pw.Column(
                children: [
                  pw.Text(
                    items[i].$1,
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 16),
                  pw.Text(
                    items[i].$2,
                    style: pw.TextStyle(fontSize: 9, color: _muted),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  static pw.Widget _tableCell(
    String text, {
    bool isHeader = false,
    bool alignEnd = false,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: pw.Text(
        text,
        textAlign: alignEnd ? pw.TextAlign.left : pw.TextAlign.right,
        style: pw.TextStyle(
          fontSize: isHeader ? 9.5 : 9.5,
          fontWeight: isHeader ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
  }

  /// Generates an A5 Landscape Cash Voucher PDF (`سند صرف نقدي` / `سند قبض نقدي`).
  static Future<Uint8List> generateCashVoucherPdf(
    VoucherModel voucher, {
    String? companyName,
  }) async {
    final displayName = companyName ?? client?.companyName ?? '';
    final theme = await _getArabicTheme();
    final pdf = pw.Document(theme: theme);
    final isReceipt = voucher.direction == 'receipt';
    final title = isReceipt ? 'سند قبض نقدي' : 'سند صرف نقدي';
    final partyLabel =
        isReceipt ? 'استلمنا من السيد / السادة' : 'اصرفوا للسيد / السادة';

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a5.landscape,
        margin: const pw.EdgeInsets.symmetric(horizontal: 22, vertical: 18),
        textDirection: pw.TextDirection.rtl,
        build: (context) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: _primary, width: 1.4),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                _header(displayName, title),
                pw.SizedBox(height: 10),
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: pw.BoxDecoration(
                    color: _softBg,
                    border: pw.Border.all(color: _border),
                    borderRadius: pw.BorderRadius.circular(4),
                  ),
                  child: pw.Row(
                    children: [
                      _metaBox(
                        'رقم السند',
                        voucher.voucherNo ?? '#${voucher.id}',
                      ),
                      _metaBox('تاريخ العملية', voucher.voucherDate),
                      _metaBox(
                        'الغرض',
                        AppFormatters.voucherPurposeLabel(voucher.purpose),
                      ),
                    ],
                  ),
                ),
                pw.SizedBox(height: 10),
                pw.Text(
                  '$partyLabel:  ${voucher.partyName}',
                  style: pw.TextStyle(
                    fontSize: 11,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 8),
                _amountBanner('مبلغ وقدره كتابةً:', voucher.amount),
                if (voucher.description != null &&
                    voucher.description!.trim().isNotEmpty) ...[
                  pw.SizedBox(height: 8),
                  pw.Text(
                    'البيان: ${voucher.description}',
                    style: const pw.TextStyle(fontSize: 10),
                  ),
                ],
                if (voucher.lines.isNotEmpty) ...[
                  pw.SizedBox(height: 10),
                  pw.Table(
                    border: pw.TableBorder.all(color: _border, width: 0.7),
                    columnWidths: {
                      0: const pw.FlexColumnWidth(1.4),
                      1: const pw.FlexColumnWidth(2.6),
                      2: const pw.FlexColumnWidth(2.2),
                      3: const pw.FlexColumnWidth(0.6),
                    },
                    children: [
                      pw.TableRow(
                        decoration: pw.BoxDecoration(color: _softBg),
                        children: [
                          _tableCell('المبلغ', isHeader: true, alignEnd: true),
                          _tableCell('البيان التفصيلي', isHeader: true),
                          _tableCell('المشروع / مركز التكلفة', isHeader: true),
                          _tableCell('#', isHeader: true),
                        ],
                      ),
                      for (var i = 0; i < voucher.lines.length; i++)
                        pw.TableRow(
                          children: [
                            _tableCell(
                              '${AppFormatters.formatMoney(voucher.lines[i].amount)} ريال',
                              alignEnd: true,
                            ),
                            _tableCell(
                              voucher.lines[i].description ?? '—',
                            ),
                            _tableCell(
                              voucher.lines[i].project?.displayName ??
                                  voucher.lines[i].contractorAccount
                                      ?.workDescription ??
                                  'عام / غير محدد',
                            ),
                            _tableCell('${i + 1}'),
                          ],
                        ),
                    ],
                  ),
                ],
                pw.SizedBox(height: 18),
                _signaturesRow([
                  (isReceipt ? 'المُسلِّم' : 'المستلم', 'الاسم والتوقيع'),
                  (
                    'أمين العهدة / المُدخِل',
                    voucher.creator?.fullName ?? '',
                  ),
                  ('اعتماد التأكيد', voucher.confirmer?.fullName ?? ''),
                ]),
                pw.SizedBox(height: 8),
                pw.Center(
                  child: pw.Text(
                    'سند مؤكد رقم ${voucher.voucherNo ?? voucher.id}${voucher.confirmedAt != null ? ' | ${voucher.confirmedAt}' : ''}',
                    style: pw.TextStyle(fontSize: 8.5, color: _muted),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return pdf.save();
  }

  /// Generates an A4 Portrait Contractor Extract PDF (`شهادة مستخلص مقاول`).
  static Future<Uint8List> generateExtractPdf(
    ContractorExtractModel extract, {
    String? companyName,
  }) async {
    final displayName = companyName ?? client?.companyName ?? '';
    final theme = await _getArabicTheme();
    final pdf = pw.Document(theme: theme);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 26, vertical: 24),
        textDirection: pw.TextDirection.rtl,
        build: (context) => [
          _header(displayName, 'شهادة مستخلص مقاول'),
          pw.SizedBox(height: 12),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: pw.BoxDecoration(
              color: _softBg,
              border: pw.Border.all(color: _border),
              borderRadius: pw.BorderRadius.circular(4),
            ),
            child: pw.Row(
              children: [
                _metaBox('رقم المستخلص', extract.extractNo),
                _metaBox('تاريخ المستخلص', extract.extractDate),
                _metaBox('المشرف المُصدر', extract.supervisor?.fullName ?? '—'),
                _metaBox(
                  'الحالة',
                  ContractorExtractModel.statusLabel(extract.status),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 10),
          pw.Row(
            children: [
              _infoCard(
                'المقاول',
                extract.contractorAccount?.contractor?.name ?? '—',
              ),
              pw.SizedBox(width: 10),
              _infoCard(
                'المشروع / مركز التكلفة',
                extract.contractorAccount?.project?.displayName ?? '—',
              ),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.Row(
            children: [
              _infoCard(
                'بند المصروف',
                extract.contractorAccount?.expenseCategory?.name ?? '—',
              ),
              pw.SizedBox(width: 10),
              _infoCard('رقم حساب المقاول', '#${extract.contractorAccountId}'),
            ],
          ),
          pw.SizedBox(height: 12),
          _amountBanner('قيمة المستخلص كتابةً:', extract.amount),
          pw.SizedBox(height: 12),
          pw.Table(
            border: pw.TableBorder.all(color: _border, width: 0.7),
            children: [
              pw.TableRow(
                decoration: pw.BoxDecoration(color: _softBg),
                children: [
                  _tableCell('المتبقي للصرف', isHeader: true, alignEnd: true),
                  _tableCell('المصروف حتى الآن', isHeader: true, alignEnd: true),
                  _tableCell('إجمالي المستخلص', isHeader: true, alignEnd: true),
                ],
              ),
              pw.TableRow(
                children: [
                  _tableCell(
                    '${AppFormatters.formatMoney(extract.remainingAmount)} ريال',
                    alignEnd: true,
                  ),
                  _tableCell(
                    '${AppFormatters.formatMoney(extract.paidAmount)} ريال',
                    alignEnd: true,
                  ),
                  _tableCell(
                    '${AppFormatters.formatMoney(extract.amount)} ريال',
                    alignEnd: true,
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Text(
            'بيان الأعمال المنجزة',
            style: pw.TextStyle(
              fontSize: 11,
              fontWeight: pw.FontWeight.bold,
              color: _primary,
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: _softBg,
              border: pw.Border.all(color: _border),
              borderRadius: pw.BorderRadius.circular(4),
            ),
            child: pw.Text(
              extract.workSummary,
              style: const pw.TextStyle(fontSize: 10),
            ),
          ),
          if (extract.notes != null && extract.notes!.trim().isNotEmpty) ...[
            pw.SizedBox(height: 10),
            pw.Text(
              'ملاحظات',
              style: pw.TextStyle(
                fontSize: 11,
                fontWeight: pw.FontWeight.bold,
                color: _primary,
              ),
            ),
            pw.SizedBox(height: 4),
            pw.Container(
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                color: _softBg,
                border: pw.Border.all(color: _border),
                borderRadius: pw.BorderRadius.circular(4),
              ),
              child: pw.Text(
                extract.notes!,
                style: const pw.TextStyle(fontSize: 10),
              ),
            ),
          ],
          pw.SizedBox(height: 26),
          _signaturesRow([
            ('المشرف المُصدر', extract.supervisor?.fullName ?? ''),
            ('المقاول', extract.contractorAccount?.contractor?.name ?? ''),
            ('اعتماد الصرف / المحاسب العام', 'الاسم والتوقيع'),
          ]),
          pw.SizedBox(height: 14),
          pw.Center(
            child: pw.Text(
              '$displayName — مستند صادر آليًا',
              style: pw.TextStyle(fontSize: 9, color: _muted),
            ),
          ),
        ],
      ),
    );

    return pdf.save();
  }

  /// Generates an A4 Portrait Contractor Account Statement PDF (`كشف حساب مقاول`).
  static Future<Uint8List> generateContractorStatementPdf(
    ContractorAccountStatement statement, {
    String? asOfDate,
    String? companyName,
  }) async {
    final displayName = companyName ?? client?.companyName ?? '';
    final theme = await _getArabicTheme();
    final pdf = pw.Document(theme: theme);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 26, vertical: 24),
        textDirection: pw.TextDirection.rtl,
        build: (context) => [
          _header(displayName, 'كشف حساب مقاول في مشروع'),
          pw.SizedBox(height: 10),
          pw.Row(
            children: [
              _infoCard('المقاول', statement.contractorName),
              pw.SizedBox(width: 10),
              _infoCard(
                'المشروع / مركز التكلفة',
                '${statement.costCenterCode} - ${statement.projectName}',
              ),
            ],
          ),
          if (asOfDate != null && asOfDate.isNotEmpty) ...[
            pw.SizedBox(height: 6),
            pw.Text(
              'حتى تاريخ: $asOfDate',
              style: pw.TextStyle(fontSize: 9.5, color: _muted),
            ),
          ],
          pw.SizedBox(height: 12),
          pw.Table(
            border: pw.TableBorder.all(color: _border, width: 0.7),
            children: [
              pw.TableRow(
                decoration: pw.BoxDecoration(color: _softBg),
                children: [
                  _tableCell('المتاح للدفع', isHeader: true, alignEnd: true),
                  _tableCell('الشيكات المعلقة', isHeader: true, alignEnd: true),
                  _tableCell('المدفوع فعليًا', isHeader: true, alignEnd: true),
                  _tableCell(
                    statement.isOpenAgreement ? 'العمل المنفذ' : 'الاتفاق الحالي',
                    isHeader: true,
                    alignEnd: true,
                  ),
                ],
              ),
              pw.TableRow(
                children: [
                  _tableCell(
                    '${AppFormatters.formatMoney(statement.availableToPay)} ريال',
                    alignEnd: true,
                  ),
                  _tableCell(
                    '${AppFormatters.formatMoney(statement.pendingCheques)} ريال',
                    alignEnd: true,
                  ),
                  _tableCell(
                    '${AppFormatters.formatMoney(statement.netPaid)} ريال',
                    alignEnd: true,
                  ),
                  _tableCell(
                    '${AppFormatters.formatMoney(statement.isOpenAgreement ? statement.executedWorkAmount : statement.currentAgreedAmount)} ريال',
                    alignEnd: true,
                  ),
                ],
              ),
            ],
          ),
          if (statement.workDescription.isNotEmpty) ...[
            pw.SizedBox(height: 12),
            pw.Text(
              'وصف الأعمال',
              style: pw.TextStyle(
                fontSize: 11,
                fontWeight: pw.FontWeight.bold,
                color: _primary,
              ),
            ),
            pw.SizedBox(height: 4),
            pw.Container(
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                color: _softBg,
                border: pw.Border.all(color: _border),
                borderRadius: pw.BorderRadius.circular(4),
              ),
              child: pw.Text(
                statement.workDescription,
                style: const pw.TextStyle(fontSize: 10),
              ),
            ),
          ],
          pw.SizedBox(height: 20),
          pw.Center(
            child: pw.Text(
              '$displayName — كشف حساب صادر آليًا',
              style: pw.TextStyle(fontSize: 9, color: _muted),
            ),
          ),
        ],
      ),
    );

    return pdf.save();
  }
}
