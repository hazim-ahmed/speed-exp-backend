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
  static final Map<String, pw.MemoryImage> _letterheadCache = {};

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

  static Future<pw.MemoryImage?> _loadLetterhead(String? companyCode) async {
    final asset = switch (companyCode?.trim().toLowerCase()) {
      'holding' => 'assets/printing/holding_letterhead.png',
      'advanced' => 'assets/printing/advanced_letterhead.png',
      _ => null,
    };
    if (asset == null) return null;
    final cached = _letterheadCache[asset];
    if (cached != null) return cached;
    final data = await rootBundle.load(asset);
    final image = pw.MemoryImage(data.buffer.asUint8List());
    _letterheadCache[asset] = image;
    return image;
  }

  static final PdfColor _primary = PdfColor.fromHex('#0F4C5C');
  static final PdfColor _border = PdfColor.fromHex('#BCCCDC');
  static final PdfColor _softBg = PdfColor.fromHex('#F4F7F9');
  static final PdfColor _zebraBg = PdfColor.fromHex('#FAFBFD');
  static final PdfColor _accentBg = PdfColor.fromHex('#EEF6F7');
  static final PdfColor _muted = PdfColor.fromHex('#52606D');
  static final PdfColor _dangerBg = PdfColor.fromHex('#FDF2F2');
  static final PdfColor _dangerBorder = PdfColor.fromHex('#D9534F');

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

  static String? _trimmedOrNull(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static bool _isItemNonEmpty(ExtractPrintItem item) {
    return _trimmedOrNull(item.description) != null ||
        _trimmedOrNull(item.unit) != null ||
        _trimmedOrNull(item.previousQuantity) != null ||
        _trimmedOrNull(item.currentQuantity) != null ||
        _trimmedOrNull(item.unitPrice) != null ||
        _trimmedOrNull(item.previousPaid) != null;
  }

  static pw.Widget _keepTogether(pw.Widget child) {
    // Horizontal Flex (pw.Row) has canSpan == false in package:pdf, keeping
    // compact blocks (like bank details or one signature row) atomic across page breaks.
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [pw.Expanded(child: child)],
    );
  }

  static pw.Widget _sectionTitle(String title, {String? subtitle}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 1.5),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Text(
            title,
            style: pw.TextStyle(
              fontSize: 9.8,
              fontWeight: pw.FontWeight.bold,
              color: _primary,
            ),
          ),
          if (subtitle != null && subtitle.isNotEmpty)
            pw.Text(
              subtitle,
              style: pw.TextStyle(fontSize: 7.8, color: _muted),
            ),
        ],
      ),
    );
  }

  static pw.Widget _metaGridCell(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(fontSize: 7.5, color: _muted),
          ),
          pw.SizedBox(height: 1),
          pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: 8.8,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _extractItemCell(
    String text, {
    bool isHeader = false,
    pw.TextAlign textAlign = pw.TextAlign.right,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: pw.Text(
        text,
        textAlign: textAlign,
        style: pw.TextStyle(
          fontSize: isHeader ? 8.2 : 8.0,
          fontWeight: isHeader ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: isHeader ? _primary : PdfColors.black,
        ),
      ),
    );
  }

  static pw.Widget _extractCompactCell(
    String text, {
    bool isHeader = false,
    bool alignEnd = false,
    PdfColor? color,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: pw.Text(
        text,
        textAlign: alignEnd ? pw.TextAlign.left : pw.TextAlign.right,
        style: pw.TextStyle(
          fontSize: 8.8,
          fontWeight:
              (isHeader || color != null) ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: color ?? (isHeader ? _primary : PdfColors.black),
        ),
      ),
    );
  }

  static pw.Widget _extractAmountBanner(String wordsLabel, String amount) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: pw.BoxDecoration(
        color: _accentBg,
        border: pw.Border.all(color: _primary, width: 0.9),
        borderRadius: pw.BorderRadius.circular(4),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Expanded(
            child: pw.Text(
              '$wordsLabel ${tafqeetSar(amount)}',
              style: pw.TextStyle(
                fontSize: 9.2,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ),
          pw.SizedBox(width: 8),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: pw.BoxDecoration(
              color: PdfColors.white,
              border: pw.Border.all(color: _primary, width: 0.9),
              borderRadius: pw.BorderRadius.circular(3),
            ),
            child: pw.Directionality(
              textDirection: pw.TextDirection.ltr,
              child: pw.Text(
                '${AppFormatters.formatMoney(amount)} SAR',
                style: pw.TextStyle(
                  fontSize: 10.5,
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

  static pw.Widget _buildExtractMetaTable(ContractorExtractModel extract) {
    final account = extract.contractorAccount;
    final project = account?.project;
    final contractorName = _trimmedOrNull(account?.contractor?.name) ?? '—';
    final projectName = _trimmedOrNull(project?.name) ?? '—';
    final projectCode = _trimmedOrNull(project?.costCenterCode) ?? '—';
    final workType = _trimmedOrNull(account?.expenseCategory?.name) ??
        _trimmedOrNull(account?.workDescription) ??
        '—';
    final supervisorName = _trimmedOrNull(extract.supervisor?.fullName) ?? '—';

    // Note: pw.Table always places column 0 on the left and column N-1 on the right.
    return pw.Table(
      border: pw.TableBorder.all(color: _border, width: 0.7),
      columnWidths: const {
        0: pw.FlexColumnWidth(1.0),
        1: pw.FlexColumnWidth(1.0),
        2: pw.FlexColumnWidth(1.1),
      },
      children: [
        pw.TableRow(
          decoration: pw.BoxDecoration(color: _softBg),
          children: [
            _metaGridCell(
              'حالة المستخلص',
              ContractorExtractModel.statusLabel(extract.status),
            ),
            _metaGridCell('تاريخ الطلب', extract.extractDate),
            _metaGridCell('رقم المستخلص', extract.extractNo),
          ],
        ),
        pw.TableRow(
          children: [
            _metaGridCell(
              'رقم الطلب / الحساب',
              '#${extract.id} / حساب #${extract.contractorAccountId}',
            ),
            _metaGridCell('رقم المشروع', projectCode),
            _metaGridCell('اسم المشروع', projectName),
          ],
        ),
        pw.TableRow(
          decoration: pw.BoxDecoration(color: _zebraBg),
          children: [
            _metaGridCell('المشرف المُصدر', supervisorName),
            _metaGridCell('نوع الأعمال / بند المصروف', workType),
            _metaGridCell('اسم المقاول', contractorName),
          ],
        ),
      ],
    );
  }

  static List<pw.Widget> _buildExtractFinancialSummary(
    ContractorExtractModel extract, {
    required bool hasDetailItems,
  }) {
    // Authoritative manual amount: NEVER derive or replace extract.amount from items.
    return [
      _extractAmountBanner(
        'المبلغ المطلوب تحويله (المعتمد يدويًا) كتابةً:',
        extract.amount,
      ),
      pw.SizedBox(height: 5),
      pw.Table(
        border: pw.TableBorder.all(color: _border, width: 0.7),
        columnWidths: const {
          0: pw.FlexColumnWidth(1),
          1: pw.FlexColumnWidth(1),
          2: pw.FlexColumnWidth(1.15),
        },
        children: [
          pw.TableRow(
            decoration: pw.BoxDecoration(color: _softBg),
            children: [
              _extractCompactCell(
                'المتبقي للصرف فعليًا',
                isHeader: true,
                alignEnd: true,
              ),
              _extractCompactCell(
                'المصروف فعليًا حتى الآن',
                isHeader: true,
                alignEnd: true,
              ),
              _extractCompactCell(
                'المبلغ المطلوب بالمستخلص (يدوي)',
                isHeader: true,
                alignEnd: true,
              ),
            ],
          ),
          pw.TableRow(
            children: [
              _extractCompactCell(
                '${AppFormatters.formatMoney(extract.remainingAmount)} ريال',
                alignEnd: true,
              ),
              _extractCompactCell(
                '${AppFormatters.formatMoney(extract.paidAmount)} ريال',
                alignEnd: true,
              ),
              _extractCompactCell(
                '${AppFormatters.formatMoney(extract.amount)} ريال',
                alignEnd: true,
                color: _primary,
              ),
            ],
          ),
        ],
      ),
      if (hasDetailItems) ...[
        pw.SizedBox(height: 2.5),
        pw.Text(
          'تنويه: المبلغ المطلوب بالمستخلص أعلاه هو المبلغ اليدوي المعتمد من المشرف، وجدول تفاصيل الأعمال أدناه توثيقي ولا يُستبدل به المبلغ المعتمد.',
          style: pw.TextStyle(fontSize: 7.5, color: _muted),
        ),
      ],
    ];
  }

  static List<String> _chunkCellText(String? raw, int maxChars) {
    final text = _trimmedOrNull(raw);
    if (text == null) return const ['—'];
    if (text.length <= maxChars) return [text];

    final chunks = <String>[];
    var start = 0;
    while (start < text.length) {
      var end = start + maxChars;
      if (end >= text.length) {
        chunks.add(text.substring(start).trim());
        break;
      }
      final splitAt = text.lastIndexOf(RegExp(r'\s'), end);
      if (splitAt > start + (maxChars ~/ 2)) {
        end = splitAt;
      }
      final piece = text.substring(start, end).trim();
      if (piece.isNotEmpty) {
        chunks.add(piece);
      }
      start = end;
      while (start < text.length && text[start].trim().isEmpty) {
        start++;
      }
    }
    return chunks.isEmpty ? const ['—'] : chunks;
  }

  static List<pw.Widget> _buildExtractItemsSection(
    List<ExtractPrintItem> items,
    String authoritativeAmount,
  ) {
    // RTL visual order right-to-left:
    // col 6: م | col 5: بيان الأعمال | col 4: الوحدة | col 3: الكمية السابقة
    // col 2: الكمية الحالية | col 1: سعر الوحدة | col 0: المستلم سابقًا
    final dataRows = <pw.TableRow>[];
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      // Chunk oversized cell text into continuation rows so no single TableRow
      // can ever exceed A4 usable page height (e.g. 500-char text in narrow cells).
      final prevPaidChunks = _chunkCellText(item.previousPaid, 80);
      final unitPriceChunks = _chunkCellText(item.unitPrice, 80);
      final currQtyChunks = _chunkCellText(item.currentQuantity, 80);
      final prevQtyChunks = _chunkCellText(item.previousQuantity, 80);
      final unitChunks = _chunkCellText(item.unit, 55);
      final descChunks = _chunkCellText(item.description, 300);

      var subRows = prevPaidChunks.length;
      for (final len in [
        unitPriceChunks.length,
        currQtyChunks.length,
        prevQtyChunks.length,
        unitChunks.length,
        descChunks.length,
      ]) {
        if (len > subRows) subRows = len;
      }

      final rowDecoration = i.isOdd ? pw.BoxDecoration(color: _zebraBg) : null;
      for (var r = 0; r < subRows; r++) {
        dataRows.add(
          pw.TableRow(
            decoration: rowDecoration,
            children: [
              _extractItemCell(
                r < prevPaidChunks.length ? prevPaidChunks[r] : '',
                textAlign: pw.TextAlign.center,
              ),
              _extractItemCell(
                r < unitPriceChunks.length ? unitPriceChunks[r] : '',
                textAlign: pw.TextAlign.center,
              ),
              _extractItemCell(
                r < currQtyChunks.length ? currQtyChunks[r] : '',
                textAlign: pw.TextAlign.center,
              ),
              _extractItemCell(
                r < prevQtyChunks.length ? prevQtyChunks[r] : '',
                textAlign: pw.TextAlign.center,
              ),
              _extractItemCell(
                r < unitChunks.length ? unitChunks[r] : '',
                textAlign: pw.TextAlign.center,
              ),
              _extractItemCell(
                r < descChunks.length ? descChunks[r] : '',
              ),
              _extractItemCell(
                r == 0 ? '${i + 1}' : '',
                textAlign: pw.TextAlign.center,
              ),
            ],
          ),
        );
      }
    }

    return [
      _sectionTitle(
        'تفاصيل الأعمال المنفذة',
        subtitle: 'عدد البنود: ${items.length}',
      ),
      pw.Table(
        border: pw.TableBorder.all(color: _border, width: 0.6),
        defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
        columnWidths: const {
          0: pw.FlexColumnWidth(1.25), // المستلم سابقًا
          1: pw.FlexColumnWidth(1.1), // سعر الوحدة
          2: pw.FlexColumnWidth(1.1), // الكمية الحالية
          3: pw.FlexColumnWidth(1.1), // الكمية السابقة
          4: pw.FlexColumnWidth(0.85), // الوحدة
          5: pw.FlexColumnWidth(3.0), // بيان الأعمال
          6: pw.FlexColumnWidth(0.55), // م
        },
        children: [
          pw.TableRow(
            repeat: true,
            decoration: pw.BoxDecoration(color: _softBg),
            children: [
              _extractItemCell(
                'المستلم سابقًا',
                isHeader: true,
                textAlign: pw.TextAlign.center,
              ),
              _extractItemCell(
                'سعر الوحدة',
                isHeader: true,
                textAlign: pw.TextAlign.center,
              ),
              _extractItemCell(
                'الكمية الحالية',
                isHeader: true,
                textAlign: pw.TextAlign.center,
              ),
              _extractItemCell(
                'الكمية السابقة',
                isHeader: true,
                textAlign: pw.TextAlign.center,
              ),
              _extractItemCell(
                'الوحدة',
                isHeader: true,
                textAlign: pw.TextAlign.center,
              ),
              _extractItemCell('بيان الأعمال', isHeader: true),
              _extractItemCell(
                'م',
                isHeader: true,
                textAlign: pw.TextAlign.center,
              ),
            ],
          ),
          ...dataRows,
        ],
      ),
      pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: pw.BoxDecoration(
          color: _accentBg,
          border: pw.Border(
            left: pw.BorderSide(color: _border, width: 0.7),
            right: pw.BorderSide(color: _border, width: 0.7),
            bottom: pw.BorderSide(color: _border, width: 0.7),
          ),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'المبلغ المطلوب بالمستخلص (المعتمد يدويًا — ريال سعودي)',
              style: pw.TextStyle(
                fontSize: 9,
                fontWeight: pw.FontWeight.bold,
                color: _primary,
              ),
            ),
            pw.Directionality(
              textDirection: pw.TextDirection.ltr,
              child: pw.Text(
                '${AppFormatters.formatMoney(authoritativeAmount)} SAR',
                style: pw.TextStyle(
                  fontSize: 9.5,
                  fontWeight: pw.FontWeight.bold,
                  color: _primary,
                ),
              ),
            ),
          ],
        ),
      ),
    ];
  }

  static List<pw.Widget> _buildLongTextSection(
    String title,
    String body, {
    PdfColor? backgroundColor,
    PdfColor? borderColor,
  }) {
    final normalized = body.replaceAll('\r\n', '\n').trim();
    if (normalized.isEmpty) return const [];
    return [
      _sectionTitle(title),
      // pw.Container forwards canSpan from pw.Text(overflow: TextOverflow.span),
      // allowing multi-page pagination for long descriptions/notes without overflow.
      pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: pw.BoxDecoration(
          color: backgroundColor ?? _softBg,
          border: pw.Border.all(color: borderColor ?? _border, width: 0.7),
          borderRadius: pw.BorderRadius.circular(4),
        ),
        child: pw.Text(
          normalized,
          overflow: pw.TextOverflow.span,
          style: const pw.TextStyle(fontSize: 9, lineSpacing: 1.5),
        ),
      ),
    ];
  }

  static pw.Widget _buildBankDetailsSection(ContractorExtractModel extract) {
    final bank = extract.printDetails?.bankDetails;
    final contractorFallback =
        _trimmedOrNull(extract.contractorAccount?.contractor?.name);
    final accountHolder =
        _trimmedOrNull(bank?.accountHolder) ?? contractorFallback;
    final bankName = _trimmedOrNull(bank?.bankName);
    final iban = _trimmedOrNull(bank?.iban);

    const placeholderShort = '................................';
    const placeholderIban =
        '........................................................';

    return _keepTogether(
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          _sectionTitle('بيانات التحويل البنكي'),
          pw.Table(
            border: pw.TableBorder.all(color: _border, width: 0.7),
            columnWidths: const {
              0: pw.FlexColumnWidth(1.0),
              1: pw.FlexColumnWidth(1.2),
            },
            children: [
              pw.TableRow(
                children: [
                  _metaGridCell(
                    'البنك',
                    bankName ?? placeholderShort,
                  ),
                  _metaGridCell(
                    'اسم المستفيد / المقاول',
                    accountHolder ?? placeholderShort,
                  ),
                ],
              ),
            ],
          ),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
            decoration: pw.BoxDecoration(
              color: _zebraBg,
              border: pw.Border(
                left: pw.BorderSide(color: _border, width: 0.7),
                right: pw.BorderSide(color: _border, width: 0.7),
                bottom: pw.BorderSide(color: _border, width: 0.7),
              ),
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Text(
                  'رقم الآيبان (IBAN):',
                  style: pw.TextStyle(
                    fontSize: 8.2,
                    fontWeight: pw.FontWeight.bold,
                    color: _muted,
                  ),
                ),
                pw.SizedBox(width: 8),
                pw.Expanded(
                  child: iban != null
                      ? pw.Directionality(
                          textDirection: pw.TextDirection.ltr,
                          child: pw.Text(
                            iban,
                            textAlign: pw.TextAlign.right,
                            style: pw.TextStyle(
                              fontSize: 9,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                        )
                      : pw.Text(
                          placeholderIban,
                          style: pw.TextStyle(fontSize: 8.5, color: _muted),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _signatoryBox(String roleTitle, String? personName) {
    final name = _trimmedOrNull(personName);
    return pw.Expanded(
      child: pw.Container(
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: _border, width: 0.7),
          borderRadius: pw.BorderRadius.circular(3),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Container(
              padding:
                  const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 2.5),
              decoration: pw.BoxDecoration(
                color: _softBg,
                border: pw.Border(
                  bottom: pw.BorderSide(color: _border, width: 0.6),
                ),
              ),
              child: pw.Text(
                roleTitle,
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                  fontSize: 8.5,
                  fontWeight: pw.FontWeight.bold,
                  color: _primary,
                ),
              ),
            ),
            pw.Padding(
              padding: const pw.EdgeInsets.fromLTRB(6, 2, 6, 3),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'الاسم: ${name ?? '........................'}',
                    style: pw.TextStyle(
                      fontSize: 8.2,
                      fontWeight:
                          name != null ? pw.FontWeight.bold : pw.FontWeight.normal,
                      color: name != null ? PdfColors.black : _muted,
                    ),
                  ),
                  pw.SizedBox(height: 7),
                  pw.Text(
                    'التوقيع: ........................',
                    style: pw.TextStyle(fontSize: 8, color: _muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static pw.Widget _signatoriesGridRow(List<(String, String?)> entries) {
    return _keepTogether(
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < entries.length; i++) ...[
            if (i > 0) pw.SizedBox(width: 8),
            _signatoryBox(entries[i].$1, entries[i].$2),
          ],
        ],
      ),
    );
  }

  static List<pw.Widget> _buildSignatoriesSection(
    ContractorExtractModel extract,
  ) {
    final sig = extract.printDetails?.signatories;
    final contractorName = _trimmedOrNull(sig?.contractor) ??
        _trimmedOrNull(extract.contractorAccount?.contractor?.name);

    final topRow = _signatoriesGridRow([
      ('المقاول', contractorName),
      ('مهندس الموقع', sig?.siteEngineer),
      ('مهندس المشروع', sig?.projectEngineer),
    ]);
    final bottomRow = _signatoriesGridRow([
      ('مدير المنطقة', sig?.regionalManager),
      ('مدير عام المشاريع', sig?.projectsManager),
      ('مدير الحسابات', sig?.accountsManager),
    ]);
    final title = _sectionTitle('الاعتمادات والتوقيعات');
    // Short names keep both rows on one page; very long ones could exceed a
    // page as a single block, so those rows may break apart.
    final compact = [
      contractorName,
      sig?.siteEngineer,
      sig?.projectEngineer,
      sig?.regionalManager,
      sig?.projectsManager,
      sig?.accountsManager,
    ].every((name) => (name?.length ?? 0) <= 80);
    pw.Widget column(List<pw.Widget> children) => _keepTogether(
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: children,
      ),
    );

    return compact
        ? [column([title, topRow, pw.SizedBox(height: 4), bottomRow])]
        : [column([title, topRow]), pw.SizedBox(height: 4), bottomRow];
  }

  /// Generates an A4 Portrait Contractor Extract PDF (`طلب تحويل مستخلص`).
  static Future<Uint8List> generateExtractPdf(
    ContractorExtractModel extract, {
    String? companyName,
    String? companyCode,
  }) async {
    final displayName = companyName ?? client?.companyName ?? '';
    final code = companyCode ?? client?.companyCode;
    final letterhead = await _loadLetterhead(code);
    final theme = await _getArabicTheme();
    final pdf = pw.Document(theme: theme);

    final items = (extract.printDetails?.items ?? const <ExtractPrintItem>[])
        .where(_isItemNonEmpty)
        .toList();
    final contractorName =
        _trimmedOrNull(extract.contractorAccount?.contractor?.name);
    final rejectReason = _trimmedOrNull(extract.rejectReason);
    final notes = _trimmedOrNull(extract.notes);

    // Letterhead safe margins (measured against holding & advanced A4 PNGs:
    // top header line ends ~109pt from top; bottom-left artwork starts ~76pt from bottom at x=36pt).
    final pageMargin = letterhead == null
        ? const pw.EdgeInsets.fromLTRB(36, 28, 36, 32)
        : const pw.EdgeInsets.fromLTRB(36, 120, 36, 86);

    pdf.addPage(
      pw.MultiPage(
        maxPages: 100,
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          textDirection: pw.TextDirection.rtl,
          margin: pageMargin,
          buildBackground: letterhead == null
              ? null
              : (_) => pw.FullPage(
                    ignoreMargins: true,
                    child: pw.Image(letterhead, fit: pw.BoxFit.fill),
                  ),
        ),
        header: (context) {
          if (context.pageNumber == 1) return pw.SizedBox();
          return pw.Container(
            margin: const pw.EdgeInsets.only(bottom: 6),
            padding: const pw.EdgeInsets.only(bottom: 1.5),
            decoration: pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(color: _border, width: 0.6),
              ),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'تابع: طلب تحويل مستخلص — رقم ${extract.extractNo}',
                  style: pw.TextStyle(
                    fontSize: 8.5,
                    fontWeight: pw.FontWeight.bold,
                    color: _primary,
                  ),
                ),
                if (contractorName != null)
                  pw.Text(
                    'المقاول: $contractorName',
                    style: pw.TextStyle(fontSize: 8.5, color: _muted),
                  ),
              ],
            ),
          );
        },
        footer: (context) => pw.Container(
          margin: const pw.EdgeInsets.only(top: 5),
          padding: const pw.EdgeInsets.only(top: 3),
          decoration: pw.BoxDecoration(
            border: pw.Border(
              top: pw.BorderSide(color: _border, width: 0.5),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                displayName.isNotEmpty
                    ? '$displayName — طلب تحويل مستخلص رقم ${extract.extractNo}'
                    : 'طلب تحويل مستخلص رقم ${extract.extractNo}',
                style: pw.TextStyle(fontSize: 7.8, color: _muted),
              ),
              pw.Text(
                'صفحة ${context.pageNumber} من ${context.pagesCount}',
                style: pw.TextStyle(fontSize: 7.8, color: _muted),
              ),
            ],
          ),
        ),
        build: (context) => [
          if (letterhead == null)
            _header(displayName, 'طلب تحويل مستخلص')
          else
            pw.Center(
              child: pw.Container(
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 3),
                decoration: pw.BoxDecoration(
                  color: _accentBg,
                  border: pw.Border.all(color: _primary, width: 0.9),
                  borderRadius: pw.BorderRadius.circular(4),
                ),
                child: pw.Text(
                  'طلب تحويل مستخلص',
                  style: pw.TextStyle(
                    fontSize: 13,
                    fontWeight: pw.FontWeight.bold,
                    color: _primary,
                  ),
                ),
              ),
            ),
          pw.SizedBox(height: 4),
          _buildExtractMetaTable(extract),
          if (rejectReason != null) ...[
            pw.SizedBox(height: 6),
            ..._buildLongTextSection(
              'سبب الرفض',
              rejectReason,
              backgroundColor: _dangerBg,
              borderColor: _dangerBorder,
            ),
          ],
          pw.SizedBox(height: 4),
          ..._buildExtractFinancialSummary(
            extract,
            hasDetailItems: items.isNotEmpty,
          ),
          if (items.isNotEmpty) ...[
            pw.SizedBox(height: 4),
            ..._buildExtractItemsSection(items, extract.amount),
          ],
          pw.SizedBox(height: 4),
          ..._buildLongTextSection('بيان الأعمال المنجزة', extract.workSummary),
          if (notes != null) ...[
            pw.SizedBox(height: 4),
            ..._buildLongTextSection('ملاحظات', notes),
          ],
          pw.SizedBox(height: 4),
          _buildBankDetailsSection(extract),
          pw.SizedBox(height: 4),
          ..._buildSignatoriesSection(extract),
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
