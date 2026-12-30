import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:speed_exp/core/api_client.dart';
import 'package:speed_exp/models/models.dart';
import 'package:speed_exp/services/local_pdf_service.dart';

/// Lightweight structural + text + bounding-box PDF inspector (pure Dart, no browser).
class _PdfInspection {
  _PdfInspection({
    required this.pageCount,
    required this.mediaBoxes,
    required this.imageObjectCount,
    required this.pageStreams,
    required this.pageTexts,
    required this.combinedText,
  });

  final int pageCount;
  final List<List<double>> mediaBoxes;
  final int imageObjectCount;
  final List<String> pageStreams;
  final List<String> pageTexts;
  final String combinedText;

  static _PdfInspection parse(Uint8List bytes) {
    final raw = latin1.decode(bytes);

    final pageMatches =
        RegExp(r'/Type\s*/Page(?![sA-Za-z])').allMatches(raw).toList();
    final mediaBoxes = RegExp(r'/MediaBox\s*\[([^\]]+)\]')
        .allMatches(raw)
        .map(
          (m) => m
              .group(1)!
              .trim()
              .split(RegExp(r'\s+'))
              .map(double.parse)
              .toList(),
        )
        .toList();
    final imageMatches =
        RegExp(r'/Subtype\s*/Image\b').allMatches(raw).toList();

    // Parse PDF indirect objects so we can accurately map /F1, /F2 -> /ToUnicode CMap.
    final objToUnicodeRef = <int, int>{}; // fontObjId -> toUnicodeObjId
    final objToUnicodeMap = <int, Map<int, String>>{}; // toUnicodeObjId -> cmap
    final fontNameToObjId = <String, int>{}; // "F1" -> fontObjId
    final streams = <String>[];

    // Map font resource names (e.g. "/F1 12 0 R") to their font object IDs.
    for (final m in RegExp(r'/(F\d+)\s+(\d+)\s+0\s+R').allMatches(raw)) {
      fontNameToObjId[m.group(1)!] = int.parse(m.group(2)!);
    }

    // Scan all indirect objects ("<id> 0 obj ... endobj").
    final objHeaderRegex = RegExp(r'(\d+)\s+0\s+obj\b');
    final objMatches = objHeaderRegex.allMatches(raw).toList();
    for (var i = 0; i < objMatches.length; i++) {
      final objId = int.parse(objMatches[i].group(1)!);
      final objStart = objMatches[i].end;
      final objEnd = raw.indexOf('endobj', objStart);
      if (objEnd == -1) continue;
      final objBody = raw.substring(objStart, objEnd);

      // Font object referencing a ToUnicode stream: "/ToUnicode 18 0 R".
      final tuMatch = RegExp(r'/ToUnicode\s+(\d+)\s+0\s+R').firstMatch(objBody);
      if (tuMatch != null) {
        objToUnicodeRef[objId] = int.parse(tuMatch.group(1)!);
      }

      // Check if this object contains a stream.
      final streamMatch =
          RegExp(r'<<(.*?)>>\s*stream\r?\n', dotAll: true).firstMatch(objBody);
      if (streamMatch == null) continue;
      final dict = streamMatch.group(1) ?? '';
      if (dict.contains('/Subtype /Image') || dict.contains('/Length1')) {
        continue;
      }

      final streamStartAbs = objStart + streamMatch.end;
      final streamEndAbs = raw.indexOf('endstream', streamStartAbs);
      if (streamEndAbs == -1 || streamEndAbs > objEnd) continue;

      var endIdx = streamEndAbs;
      while (endIdx > streamStartAbs &&
          (bytes[endIdx - 1] == 0x0A || bytes[endIdx - 1] == 0x0D)) {
        endIdx--;
      }
      final slice = bytes.sublist(streamStartAbs, endIdx);
      try {
        final decodedBytes =
            dict.contains('/FlateDecode') ? zlib.decode(slice) : slice;
        final text = latin1.decode(decodedBytes, allowInvalid: true);
        if (text.contains('begincmap')) {
          objToUnicodeMap[objId] = _parseToUnicodeCMap(text);
        } else if (text.contains('BT') ||
            text.contains(' Do') ||
            text.contains(' re')) {
          streams.add(text);
        }
      } catch (_) {
        // Ignore binary font streams.
      }
    }

    // Build fontName ("F1", "F2", ...) -> CMap lookup.
    final fontCmaps = <String, Map<int, String>>{};
    for (final entry in fontNameToObjId.entries) {
      final tuObjId = objToUnicodeRef[entry.value];
      if (tuObjId != null && objToUnicodeMap.containsKey(tuObjId)) {
        fontCmaps[entry.key] = objToUnicodeMap[tuObjId]!;
      }
    }

    final pageTexts = <String>[];
    for (final stream in streams) {
      pageTexts.add(_decodeStreamText(stream, fontCmaps));
    }

    return _PdfInspection(
      pageCount: pageMatches.length,
      mediaBoxes: mediaBoxes,
      imageObjectCount: imageMatches.length,
      pageStreams: streams,
      pageTexts: pageTexts,
      combinedText: pageTexts.join('\n'),
    );
  }

  static Map<int, String> _parseToUnicodeCMap(String cmap) {
    final map = <int, String>{};
    // Parse beginbfchar ... endbfchar
    for (final block in RegExp(
      r'beginbfchar(.*?)endbfchar',
      dotAll: true,
    ).allMatches(cmap)) {
      for (final pair in RegExp(
        r'<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>',
      ).allMatches(block.group(1)!)) {
        final gid = int.parse(pair.group(1)!, radix: 16);
        map[gid] = _hexUtf16ToString(pair.group(2)!);
      }
    }
    // Parse beginbfrange ... endbfrange
    for (final block in RegExp(
      r'beginbfrange(.*?)endbfrange',
      dotAll: true,
    ).allMatches(cmap)) {
      for (final triple in RegExp(
        r'<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>',
      ).allMatches(block.group(1)!)) {
        final start = int.parse(triple.group(1)!, radix: 16);
        final end = int.parse(triple.group(2)!, radix: 16);
        var dst = int.parse(triple.group(3)!, radix: 16);
        for (var gid = start; gid <= end; gid++, dst++) {
          map[gid] = String.fromCharCode(dst);
        }
      }
    }
    return map;
  }

  static String _hexUtf16ToString(String hex) {
    final units = <int>[];
    for (var i = 0; i + 4 <= hex.length; i += 4) {
      units.add(int.parse(hex.substring(i, i + 4), radix: 16));
    }
    return String.fromCharCodes(units);
  }

  static String _decodeStreamText(
    String stream,
    Map<String, Map<int, String>> fontCmaps,
  ) {
    final buf = StringBuffer();
    var activeFont = fontCmaps.keys.isNotEmpty ? fontCmaps.keys.first : '';
    final tokenRegex = RegExp(
      r'/(F\d+)\s+[\d.]+\s+Tf|<([0-9A-Fa-f]+)>\s*Tj|\[([^\]]+)\]\s*TJ|\(([^)]*)\)\s*Tj',
    );
    for (final m in tokenRegex.allMatches(stream)) {
      if (m.group(1) != null) {
        activeFont = m.group(1)!;
      } else if (m.group(2) != null) {
        _appendHexGlyphs(buf, m.group(2)!, fontCmaps[activeFont]);
        buf.write(' ');
      } else if (m.group(3) != null) {
        for (final h in RegExp(r'<([0-9A-Fa-f]+)>').allMatches(m.group(3)!)) {
          _appendHexGlyphs(buf, h.group(1)!, fontCmaps[activeFont]);
        }
        buf.write(' ');
      } else if (m.group(4) != null) {
        buf.write(m.group(4)!);
        buf.write(' ');
      }
    }
    return buf.toString();
  }

  static void _appendHexGlyphs(
    StringBuffer buf,
    String hex,
    Map<int, String>? cmap,
  ) {
    if (cmap == null) return;
    for (var i = 0; i + 4 <= hex.length; i += 4) {
      final gid = int.parse(hex.substring(i, i + 4), radix: 16);
      final ch = cmap[gid];
      if (ch != null) {
        buf.write(ch);
      }
    }
  }

  /// Checks whether all non-background text transforms (`Tm`) stay inside the
  /// expected vertical safe band `[minY, maxY]` on every page.
  void expectTextWithinVerticalSafeZone({
    required double minY,
    required double maxY,
  }) {
    final tmRegex = RegExp(
      r'([-\d.]+)\s+([-\d.]+)\s+([-\d.]+)\s+([-\d.]+)\s+([-\d.]+)\s+([-\d.]+)\s+Tm',
    );
    final cmRegex = RegExp(
      r'([-\d.]+)\s+([-\d.]+)\s+([-\d.]+)\s+([-\d.]+)\s+([-\d.]+)\s+([-\d.]+)\s+cm',
    );

    for (var pageIdx = 0; pageIdx < pageStreams.length; pageIdx++) {
      final stream = pageStreams[pageIdx];
      // Track CTM stack (`q` / `Q` + `cm`) to compute absolute Y of every `Tm`.
      final stack = <List<double>>[
        [1, 0, 0, 1, 0, 0],
      ];
      final lines = stream.split('\n');
      for (final rawLine in lines) {
        final line = rawLine.trim();
        if (line == 'q') {
          stack.add(List<double>.from(stack.last));
        } else if (line == 'Q') {
          if (stack.length > 1) stack.removeLast();
        } else {
          final cm = cmRegex.firstMatch(line);
          if (cm != null) {
            final a = double.parse(cm.group(1)!);
            final b = double.parse(cm.group(2)!);
            final c = double.parse(cm.group(3)!);
            final d = double.parse(cm.group(4)!);
            final e = double.parse(cm.group(5)!);
            final f = double.parse(cm.group(6)!);
            final cur = stack.last;
            // Multiply cur * newCm
            stack[stack.length - 1] = [
              cur[0] * a + cur[2] * b,
              cur[1] * a + cur[3] * b,
              cur[0] * c + cur[2] * d,
              cur[1] * c + cur[3] * d,
              cur[0] * e + cur[2] * f + cur[4],
              cur[1] * e + cur[3] * f + cur[5],
            ];
            continue;
          }
          final tm = tmRegex.firstMatch(line);
          if (tm != null) {
            final tx = double.parse(tm.group(5)!);
            final ty = double.parse(tm.group(6)!);
            final cur = stack.last;
            final absY = cur[1] * tx + cur[3] * ty + cur[5];
            expect(
              absY,
              inInclusiveRange(minY, maxY),
              reason:
                  'Page ${pageIdx + 1} text Y=$absY intruded outside safe zone [$minY, $maxY]',
            );
          }
        }
      }
    }
  }
}

ContractorExtractModel _buildRichExtract({
  int id = 42,
  String extractNo = 'EXT-2026-042',
  String amount = '18750.50',
  String paidAmount = '5000.00',
  String workSummary =
      'تنفيذ أعمال اللياسة والدهان الداخلي للدور الأول والثاني حسب المواصفات الفنية المعتمدة.',
  String? notes =
      'يُراعى مراجعة مطابقة الكميات مع مهندس الموقع قبل الصرف النهائي.',
  String status = 'partially_paid',
  String? rejectReason,
  ExtractPrintDetails? printDetails,
}) {
  return ContractorExtractModel(
    id: id,
    extractNo: extractNo,
    contractorAccountId: 17,
    supervisorUserId: 9,
    extractDate: '2026-12-29',
    amount: amount,
    paidAmount: paidAmount,
    workSummary: workSummary,
    notes: notes,
    status: status,
    rejectReason: rejectReason,
    supervisor: const ExtractSupervisorModel(
      id: 9,
      fullName: 'م. خالد العتيبي',
      supervisorCode: 'SUP-09',
    ),
    contractorAccount: const ExtractContractorAccountModel(
      id: 17,
      contractorId: 5,
      projectId: 3,
      expenseCategoryId: 2,
      workDescription: 'أعمال التشطيبات واللياسة',
      contractor: ContractorModel(
        id: 5,
        name: 'مؤسسة البناء المتقن للمقاولات',
        isActive: true,
      ),
      project: ProjectModel(
        id: 3,
        costCenterCode: 'PRJ-104',
        name: 'برج الواحة السكني — جدة',
        status: 'active',
      ),
      expenseCategory: ExpenseCategoryModel(
        id: 2,
        name: 'أعمال اللياسة والدهان',
        isActive: true,
      ),
    ),
    printDetails: printDetails,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LocalPdfService.generateExtractPdf', () {
    tearDown(() {
      LocalPdfService.client = null;
    });

    for (final code in ['holding', 'advanced']) {
      test('renders legacy extract (null printDetails) on 1 A4 page with $code letterhead inside safe margins', () async {
        final bytes = await LocalPdfService.generateExtractPdf(
          const ContractorExtractModel(
            id: 1,
            extractNo: 'EXT-001',
            contractorAccountId: 1,
            supervisorUserId: 1,
            extractDate: '2026-12-29',
            amount: '1000.00',
            paidAmount: '250.00',
            workSummary: 'تنفيذ أعمال اللياسة بالمشروع',
            status: 'issued',
          ),
          companyCode: code,
        );

        expect(String.fromCharCodes(bytes.take(4)), '%PDF');
        expect(bytes.length, greaterThan(10000));

        final inspected = _PdfInspection.parse(bytes);
        expect(inspected.pageCount, 1);
        expect(inspected.imageObjectCount, greaterThanOrEqualTo(1));
        expect(inspected.mediaBoxes, isNotEmpty);
        expect(inspected.mediaBoxes.first[2], closeTo(595.28, 0.1));
        expect(inspected.mediaBoxes.first[3], closeTo(841.89, 0.1));

        // Page 1 must draw the letterhead XObject image.
        expect(
          inspected.pageStreams.any((s) => RegExp(r'/I\d+\s+Do').hasMatch(s)),
          isTrue,
        );

        // All rendered text must remain strictly inside the letterhead safe margins:
        // top margin 120pt -> maxY ~722pt; bottom margin 86pt -> minY ~84pt.
        inspected.expectTextWithinVerticalSafeZone(minY: 82.0, maxY: 724.0);

        // Verify authoritative manual amount, paid, and remaining amounts appear.
        expect(inspected.combinedText, contains('1,000.00'));
        expect(inspected.combinedText, contains('250.00'));
        expect(inspected.combinedText, contains('750.00'));
        expect(inspected.combinedText, contains('EXT-001'));
      });
    }

    test('produces distinct letterhead PDFs for holding vs advanced and clean fallback when companyCode is null', () async {
      final extract = _buildRichExtract(
        printDetails: const ExtractPrintDetails(
          items: [
            ExtractPrintItem(
              description: 'لياسة داخلية للجدران مع الطرطشة والزوايا',
              unit: 'م2',
              previousQuantity: '120',
              currentQuantity: '85.5',
              unitPrice: '32.00',
              previousPaid: '3,840.00',
            ),
            ExtractPrintItem(
              description: 'دهان أساس ومعجون وجهين للأسقف',
              unit: 'م2',
              previousQuantity: '0',
              currentQuantity: '210',
              unitPrice: '18.50',
              previousPaid: '0.00',
            ),
          ],
          bankDetails: ExtractBankDetails(
            bankName: 'مصرف الراجحي',
            accountHolder: 'مؤسسة البناء المتقن للمقاولات',
            iban: 'SA0380000000608010167519',
          ),
          signatories: ExtractSignatories(
            projectEngineer: 'م. سامي الحربي',
            siteEngineer: 'م. عبدالله الشهري',
            contractor: 'أحمد السالم',
            accountsManager: 'أ. فهد الدوسري',
            projectsManager: 'م. تركي الغامدي',
            regionalManager: 'أ. ماجد القحطاني',
          ),
        ),
      );

      final holdingBytes = await LocalPdfService.generateExtractPdf(
        extract,
        companyName: 'شركة أبراج الرفاهية القابضة',
        companyCode: 'holding',
      );
      final advancedBytes = await LocalPdfService.generateExtractPdf(
        extract,
        companyName: 'شركة أبراج الرفاهية المتقدمة',
        companyCode: 'advanced',
      );
      final fallbackBytes = await LocalPdfService.generateExtractPdf(
        extract,
        companyName: 'شركة افتراضية',
      );

      expect(String.fromCharCodes(holdingBytes.take(4)), '%PDF');
      expect(String.fromCharCodes(advancedBytes.take(4)), '%PDF');
      expect(String.fromCharCodes(fallbackBytes.take(4)), '%PDF');

      // Holding and advanced embed different letterhead PNGs.
      expect(holdingBytes.length, isNot(equals(advancedBytes.length)));

      final holdingInfo = _PdfInspection.parse(holdingBytes);
      final advancedInfo = _PdfInspection.parse(advancedBytes);
      final fallbackInfo = _PdfInspection.parse(fallbackBytes);

      expect(holdingInfo.imageObjectCount, greaterThanOrEqualTo(1));
      expect(advancedInfo.imageObjectCount, greaterThanOrEqualTo(1));
      expect(fallbackInfo.imageObjectCount, 0);

      // Verify stored IBAN, project code, authoritative amount, and separate
      // previousQuantity / previousPaid values appear in the rendered PDF text.
      for (final info in [holdingInfo, advancedInfo, fallbackInfo]) {
        expect(info.combinedText, contains('SA0380000000608010167519'));
        expect(info.combinedText, contains('PRJ-104'));
        expect(info.combinedText, contains('18,750.50'));
        expect(info.combinedText, contains('5,000.00'));
        expect(info.combinedText, contains('13,750.50'));
        expect(info.combinedText, contains('120'));
        expect(info.combinedText, contains('85.5'));
        expect(info.combinedText, contains('3,840.00'));
      }

      holdingInfo.expectTextWithinVerticalSafeZone(minY: 82.0, maxY: 724.0);
      advancedInfo.expectTextWithinVerticalSafeZone(minY: 82.0, maxY: 724.0);
    });

    test('preserves authoritative manual extract.amount without deriving from item quantities and renders rejectReason', () async {
      // Deliberately provide item numbers whose naive product (100 * 999 = 99,900)
      // does NOT equal extract.amount (1234.56). Must render extract.amount verbatim
      // and NEVER compute/display 99,900.
      final extract = _buildRichExtract(
        amount: '1234.56',
        paidAmount: '200.00',
        status: 'rejected',
        rejectReason: 'عدم إرفاق محضر استلام الأعمال الموقّع من مهندس الموقع.',
        printDetails: const ExtractPrintDetails(
          items: [
            ExtractPrintItem(
              description: 'توريد وتركيب بلاط بورسلان للممرات',
              unit: 'م2',
              previousQuantity: '50',
              currentQuantity: '100',
              unitPrice: '999.00',
              previousPaid: '49,950.00',
            ),
          ],
          bankDetails: ExtractBankDetails(
            bankName: 'البنك الأهلي السعودي',
            accountHolder: '',
            iban: '',
          ),
          signatories: ExtractSignatories(),
        ),
      );

      final bytes = await LocalPdfService.generateExtractPdf(
        extract,
        companyCode: 'holding',
      );

      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
      final info = _PdfInspection.parse(bytes);
      expect(info.pageCount, greaterThanOrEqualTo(1));
      expect(info.combinedText, contains('1,234.56'));
      expect(info.combinedText, contains('200.00'));
      expect(info.combinedText, contains('1,034.56'));
      // Must NOT contain any derived 99,900 / 99900 total!
      expect(info.combinedText, isNot(contains('99,900')));
      expect(info.combinedText, isNot(contains('99900')));
      info.expectTextWithinVerticalSafeZone(minY: 82.0, maxY: 724.0);
    });

    test('paginates 100 detail items across multiple pages and repeats letterhead on every page inside safe margins', () async {
      final items = List<ExtractPrintItem>.generate(
        100,
        (i) => ExtractPrintItem(
          description:
              'بند رقم ${i + 1}: تنفيذ أعمال التشطيبات الداخلية والخارجية للمبنى رقم ${(i % 5) + 1} طبقًا للمخططات التنفيذية وجدول الكميات المعتمد.',
          unit: i.isEven ? 'م2' : 'م.ط',
          previousQuantity: '${(i + 1) * 10}',
          currentQuantity: '${(i + 1) * 5}.5',
          unitPrice: '${45 + (i % 20)}.00',
          previousPaid: '${(i + 1) * 450}.00',
        ),
      );

      final extract = _buildRichExtract(
        extractNo: 'EXT-2026-100-ITEMS',
        amount: '245000.00',
        paidAmount: '100000.00',
        printDetails: ExtractPrintDetails(
          items: items,
          bankDetails: const ExtractBankDetails(
            bankName: 'مصرف الإنماء',
            accountHolder: 'مؤسسة البناء المتقن للمقاولات',
            iban: 'SA4405000068200123456789',
          ),
          signatories: const ExtractSignatories(
            projectEngineer: 'م. سامي الحربي',
            siteEngineer: 'م. عبدالله الشهري',
            contractor: 'أحمد السالم',
            accountsManager: 'أ. فهد الدوسري',
            projectsManager: 'م. تركي الغامدي',
            regionalManager: 'أ. ماجد القحطاني',
          ),
        ),
      );

      for (final code in ['holding', 'advanced']) {
        final bytes = await LocalPdfService.generateExtractPdf(
          extract,
          companyCode: code,
        );

        expect(String.fromCharCodes(bytes.take(4)), '%PDF');
        final info = _PdfInspection.parse(bytes);

        // 100 multi-line items must cleanly paginate over multiple A4 pages.
        expect(info.pageCount, greaterThanOrEqualTo(5));
        expect(info.pageCount, lessThanOrEqualTo(25));

        // Letterhead XObject must be drawn on EVERY single page!
        final pagesWithLetterhead = info.pageStreams
            .where((s) => RegExp(r'/I\d+\s+Do').hasMatch(s))
            .length;
        expect(pagesWithLetterhead, equals(info.pageCount));

        // First and last item numbers and IBAN must appear in the rendered PDF.
        expect(info.combinedText, contains('100'));
        expect(info.combinedText, contains('245,000.00'));
        expect(info.combinedText, contains('SA4405000068200123456789'));

        // Continuation page (page 2) must repeat the items table headers
        // (separate previousQuantity & previousPaid columns) and document ref.
        expect(info.pageTexts.length, greaterThanOrEqualTo(2));
        expect(info.pageTexts[1], contains('EXT-2026-100-ITEMS'));
        expect(info.pageTexts[1], contains('ﺔﻴﻤﻜﻟﺍ ﺔﻘﺑﺎﺴﻟﺍ')); // الكمية السابقة
        expect(info.pageTexts[1], contains('ﻢﻠﺘﺴﻤﻟﺍ ﺎًﻘﺑﺎﺳ')); // المستلم سابقًا

        // Safe margin compliance across ALL generated pages.
        info.expectTextWithinVerticalSafeZone(minY: 82.0, maxY: 724.0);
      }
    });

    test('renders separate previousQuantity/previousPaid columns, clear manual vs paid/remaining labels, 6 signatories, and no automatic stamp', () async {
      final extract = _buildRichExtract(
        printDetails: const ExtractPrintDetails(
          items: [
            ExtractPrintItem(
              description: 'أعمال جبس بورد للأسقف',
              unit: 'م2',
              previousQuantity: '75',
              currentQuantity: '45',
              unitPrice: '80.00',
              previousPaid: '6,000.00',
            ),
          ],
          bankDetails: ExtractBankDetails(
            bankName: 'مصرف الراجحي',
            accountHolder: 'مؤسسة البناء المتقن للمقاولات',
            iban: 'SA0380000000608010167519',
          ),
          signatories: ExtractSignatories(
            projectEngineer: 'م. سامي الحربي',
            siteEngineer: 'م. عبدالله الشهري',
            contractor: 'أحمد السالم',
            accountsManager: 'أ. فهد الدوسري',
            projectsManager: 'م. تركي الغامدي',
            regionalManager: 'أ. ماجد القحطاني',
          ),
        ),
      );

      final bytes = await LocalPdfService.generateExtractPdf(
        extract,
        companyCode: 'holding',
      );
      final info = _PdfInspection.parse(bytes);

      // Clear labels: manual requested amount vs actual paid vs remaining.
      expect(info.combinedText, contains('ﻎﻠﺒﻤﻟﺍ ﺏﻮﻠﻄﻤﻟﺍ ﺺﻠﺨﺘﺴﻤﻟﺎﺑ (ﻱﻭﺪﻳ)'));
      expect(info.combinedText, contains('ﻑﻭﺮﺼﻤﻟﺍ ﺎًﻴﻠﻌﻓ ﻰﺘﺣ ﻥﻵﺍ'));
      expect(info.combinedText, contains('ﻲﻘﺒﺘﻤﻟﺍ ﻑﺮﺼﻠﻟ ﺎًﻴﻠﻌﻓ'));

      // Separate previous quantity and previous paid columns.
      expect(info.combinedText, contains('ﺔﻴﻤﻜﻟﺍ ﺔﻘﺑﺎﺴﻟﺍ')); // الكمية السابقة
      expect(info.combinedText, contains('ﺔﻴﻤﻜﻟﺍ ﺔﻴﻟﺎﺤﻟﺍ')); // الكمية الحالية
      expect(info.combinedText, contains('ﻢﻠﺘﺴﻤﻟﺍ ﺎًﻘﺑﺎﺳ')); // المستلم سابقًا
      expect(info.combinedText, contains('ﺮﻌﺳ ﺓﺪﺣﻮﻟﺍ')); // سعر الوحدة

      // Bank & signatories sections + all 6 roles.
      expect(info.combinedText, contains('ﺕﺎﻧﺎﻴﺑ ﻞﻳﻮﺤﺘﻟﺍ ﻲﻜﻨﺒﻟﺍ'));
      expect(info.combinedText, contains('ﺕﺍﺩﺎﻤﺘﻋﻻﺍ ﺕﺎﻌﻴﻗﻮﺘﻟﺍﻭ'));
      expect(info.combinedText, contains('ﻝﻭﺎﻘﻤﻟﺍ')); // المقاول
      expect(info.combinedText, contains('ﺱﺪﻨﻬﻣ ﻊﻗﻮﻤﻟﺍ')); // مهندس الموقع
      expect(info.combinedText, contains('ﺱﺪﻨﻬﻣ ﻉﻭﺮﺸﻤﻟﺍ')); // مهندس المشروع
      expect(info.combinedText, contains('ﺮﻳﺪﻣ ﺔﻘﻄﻨﻤﻟﺍ')); // مدير المنطقة
      expect(info.combinedText, contains('ﺮﻳﺪﻣ ﻡﺎﻋ ﻊﻳﺭﺎﺸﻤﻟﺍ')); // مدير عام المشاريع
      expect(info.combinedText, contains('ﺮﻳﺪﻣ ﺕﺎﺑﺎﺴﺤﻟﺍ')); // مدير الحسابات

      // No automatic stamp text ("مستند صادر آليًا").
      expect(info.combinedText, isNot(contains('ﺎًﻴﻟﺁ')));
    });

    test('fits a one-item extract with all details and no notes on 1 page', () async {
      final bytes = await LocalPdfService.generateExtractPdf(
        _buildRichExtract(
          notes: null,
          workSummary: 'QA concrete stage 1',
          printDetails: const ExtractPrintDetails(
            items: [
              ExtractPrintItem(
                description: 'Concrete works',
                unit: 'm3',
                previousQuantity: '10.00',
                currentQuantity: '25.50',
                unitPrice: '350.00',
                previousPaid: '1000.00',
              ),
            ],
            bankDetails: ExtractBankDetails(
              bankName: 'مصرف الراجحي',
              accountHolder: 'مؤسسة المقاول',
              iban: 'SA0380000000608010167519',
            ),
            signatories: ExtractSignatories(
              projectEngineer: 'م. أحمد',
              siteEngineer: 'م. خالد',
              contractor: 'QA Contractor',
              accountsManager: 'Accounts Mgr',
              projectsManager: 'Projects GM',
              regionalManager: 'Region Mgr',
            ),
          ),
        ),
        companyCode: 'holding',
      );
      final info = _PdfInspection.parse(bytes);
      expect(info.pageCount, 1);
      info.expectTextWithinVerticalSafeZone(minY: 82.0, maxY: 724.0);
    });
    test('resolves companyCode and companyName from LocalPdfService.client when omitted', () async {
      final extract = _buildRichExtract(
        printDetails: const ExtractPrintDetails(),
      );

      final holdingClient = ApiClient()
        ..currentCompany = const CompanySummary(
          id: 1,
          code: 'holding',
          name: 'القابضة',
          legalName: 'شركة أبراج الرفاهية القابضة',
        );
      LocalPdfService.client = holdingClient;
      final holdingBytes = await LocalPdfService.generateExtractPdf(extract);

      final advancedClient = ApiClient()
        ..currentCompany = const CompanySummary(
          id: 2,
          code: 'advanced',
          name: 'المتقدمة',
          legalName: 'شركة أبراج الرفاهية المتقدمة',
        );
      LocalPdfService.client = advancedClient;
      final advancedBytes = await LocalPdfService.generateExtractPdf(extract);

      expect(holdingBytes.length, isNot(equals(advancedBytes.length)));
      expect(_PdfInspection.parse(holdingBytes).imageObjectCount,
          greaterThanOrEqualTo(1));
      expect(_PdfInspection.parse(advancedBytes).imageObjectCount,
          greaterThanOrEqualTo(1));
    });

    test('handles all extract statuses and whitespace-only printDetails items safely', () async {
      for (final status in [
        'issued',
        'partially_paid',
        'paid',
        'rejected',
        'cancelled',
      ]) {
        final extract = _buildRichExtract(
          status: status,
          rejectReason: status == 'rejected' ? 'سبب رفض اختباري' : null,
          printDetails: const ExtractPrintDetails(
            items: [
              ExtractPrintItem(
                description: '   ',
                unit: ' ',
                previousQuantity: '',
                currentQuantity: '',
                unitPrice: '',
                previousPaid: '',
              ),
            ],
          ),
        );

        final bytes = await LocalPdfService.generateExtractPdf(
          extract,
          companyCode: 'advanced',
        );
        expect(String.fromCharCodes(bytes.take(4)), '%PDF');
        final info = _PdfInspection.parse(bytes);
        if (status == 'rejected') {
          expect(info.pageCount, inInclusiveRange(1, 2));
        } else {
          expect(info.pageCount, 1);
        }
        final pagesWithLetterhead = info.pageStreams
            .where((s) => RegExp(r'/I\d+\s+Do').hasMatch(s))
            .length;
        expect(pagesWithLetterhead, equals(info.pageCount));
        // Whitespace-only item must be ignored (no items table rendered).
        expect(info.combinedText, isNot(contains('ﺔﻴﻤﻜﻟﺍ ﺔﻘﺑﺎﺴﻟﺍ')));
        info.expectTextWithinVerticalSafeZone(minY: 82.0, maxY: 724.0);
      }
    });

    test('paginates very long workSummary and notes across multiple pages without overflow', () async {
      final longParagraph = List<String>.generate(
        35,
        (i) =>
            'الفقرة ${i + 1}: تم الانتهاء من تنفيذ الأعمال الإنشائية والمعمارية في القطاع رقم ${i + 1} وفقًا للمواصفات القياسية السعودية والكود السعودي للبناء، وتمت معاينة الجودة واستلام المقاسات على الطبيعة بحضور مهندس الموقع وممثل المقاول.',
      ).join('\n');

      final longNotes = List<String>.generate(
        25,
        (i) =>
            'ملاحظة ${i + 1}: يلتزم المقاول باستكمال معالجة الملاحظات الفنية الطفيفة وإزالة المخلفات قبل تسليم المرحلة التالية من المشروع.',
      ).join('\n');

      final extract = _buildRichExtract(
        extractNo: 'EXT-2026-LONG-TEXT',
        workSummary: longParagraph,
        notes: longNotes,
        printDetails: const ExtractPrintDetails(),
      );

      final bytes = await LocalPdfService.generateExtractPdf(
        extract,
        companyCode: 'advanced',
      );

      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
      final info = _PdfInspection.parse(bytes);

      expect(info.pageCount, greaterThanOrEqualTo(3));
      final pagesWithLetterhead = info.pageStreams
          .where((s) => RegExp(r'/I\d+\s+Do').hasMatch(s))
          .length;
      expect(pagesWithLetterhead, equals(info.pageCount));
      info.expectTextWithinVerticalSafeZone(minY: 82.0, maxY: 724.0);
    });

    test('handles max-length 500-char fields in items, bankDetails, and signatories safely', () async {
      final text500 =
          List.filled(25, 'نص اختباري طويل جدًا ').join().substring(0, 500);
      final extract = _buildRichExtract(
        extractNo: 'EXT-2026-MAX-CELLS',
        printDetails: ExtractPrintDetails(
          items: [
            ExtractPrintItem(
              description: text500,
              unit: 'متر مربع مسطح قياسي',
              previousQuantity: '12345.67',
              currentQuantity: '98765.43',
              unitPrice: '543.21',
              previousPaid: '1,234,567.89',
            ),
            ExtractPrintItem(
              description: text500,
              unit: text500,
              previousQuantity: text500,
              currentQuantity: text500,
              unitPrice: text500,
              previousPaid: text500,
            ),
          ],
          bankDetails: ExtractBankDetails(
            bankName: text500,
            accountHolder: text500,
            iban: 'SA0380000000608010167519',
          ),
          signatories: ExtractSignatories(
            projectEngineer: text500,
            siteEngineer: text500,
            contractor: text500,
            accountsManager: text500,
            projectsManager: text500,
            regionalManager: text500,
          ),
        ),
      );

      final bytes = await LocalPdfService.generateExtractPdf(
        extract,
        companyCode: 'holding',
      );

      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
      final info = _PdfInspection.parse(bytes);
      expect(info.pageCount, greaterThanOrEqualTo(2));
      final pagesWithLetterhead = info.pageStreams
          .where((s) => RegExp(r'/I\d+\s+Do').hasMatch(s))
          .length;
      expect(pagesWithLetterhead, equals(info.pageCount));
      info.expectTextWithinVerticalSafeZone(minY: 82.0, maxY: 724.0);
    });

    test('handles unbroken long strings without whitespace safely', () async {
      final unbroken500 = 'X' * 500;
      final extract = _buildRichExtract(
        extractNo: 'EXT-2026-UNBROKEN',
        workSummary: 'A' * 2000,
        notes: 'B' * 1500,
        printDetails: ExtractPrintDetails(
          items: [
            ExtractPrintItem(
              description: unbroken500,
              unit: unbroken500,
              previousQuantity: unbroken500,
              currentQuantity: unbroken500,
              unitPrice: unbroken500,
              previousPaid: unbroken500,
            ),
          ],
          bankDetails: ExtractBankDetails(
            bankName: unbroken500,
            accountHolder: unbroken500,
            iban: unbroken500,
          ),
          signatories: ExtractSignatories(
            projectEngineer: unbroken500,
            siteEngineer: unbroken500,
            contractor: unbroken500,
            accountsManager: unbroken500,
            projectsManager: unbroken500,
            regionalManager: unbroken500,
          ),
        ),
      );

      final bytes = await LocalPdfService.generateExtractPdf(
        extract,
        companyCode: 'advanced',
      );
      expect(String.fromCharCodes(bytes.take(4)), '%PDF');
      final info = _PdfInspection.parse(bytes);
      expect(info.pageCount, greaterThanOrEqualTo(3));
      info.expectTextWithinVerticalSafeZone(minY: 82.0, maxY: 724.0);
    });
  });
}
