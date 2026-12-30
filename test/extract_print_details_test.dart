import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:speed_exp/core/api_client.dart';
import 'package:speed_exp/features/extracts/extract_print_details_form.dart';
import 'package:speed_exp/models/models.dart';
import 'package:speed_exp/services/api_service.dart';

void main() {
  const details = ExtractPrintDetails(
    items: [
      ExtractPrintItem(
        description: 'لياسة',
        unit: 'م2',
        previousQuantity: '10',
        currentQuantity: '5.5',
        unitPrice: '20',
        previousPaid: '200.00',
      ),
    ],
    bankDetails: ExtractBankDetails(bankName: 'الراجحي', iban: 'SA00'),
    signatories: ExtractSignatories(siteEngineer: 'أحمد'),
  );

  test('old records have no print details', () {
    final model = ContractorExtractModel.fromJson({'id': 1, 'amount': '5'});
    expect(model.printDetails, isNull);
  });

  test(
    'create sends details and loads them back, amount stays manual',
    () async {
      late Map<String, dynamic> sent;
      final api = ApiService(
        client: ApiClient(
          baseUrl: 'https://example.invalid/api/v1',
          initialToken: 'test',
          httpClient: MockClient((request) async {
            sent = jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response.bytes(
              utf8.encode(
                jsonEncode({
                  'success': true,
                  'data': {
                    'id': 1,
                    'amount': sent['amount'],
                    'print_details': sent['printDetails'],
                  },
                }),
              ),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }),
        ),
      );

      final created = await api.createExtract(
        contractorAccountId: 1,
        amount: '999.00',
        extractDate: '2026-12-30',
        workSummary: 'أعمال',
        printDetails: details,
      );

      expect(sent['printDetails']['schemaVersion'], 1);
      expect(sent['amount'], '999.00');
      expect(created.amount, '999.00');
      expect(created.printDetails!.toJson(), details.toJson());
    },
  );

  testWidgets('form adds, validates and removes rows on a narrow screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = ExtractPrintDetailsController();
    addTearDown(controller.dispose);
    final formKey = GlobalKey<FormState>();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Directionality(
            textDirection: TextDirection.rtl,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: ExtractPrintDetailsForm(controller: controller),
              ),
            ),
          ),
        ),
      ),
    );
    expect(controller.value, isNull);

    await tester.tap(find.text('إضافة بند'));
    await tester.pump();
    expect(controller.value, isNull);

    Finder field(String label) => find.widgetWithText(TextFormField, label);
    await tester.enterText(field('الكمية الحالية'), '3');
    expect(formKey.currentState!.validate(), isFalse);

    await tester.enterText(field('وصف البند *'), 'دهان');
    expect(formKey.currentState!.validate(), isTrue);
    expect(controller.value!.items.single.currentQuantity, '3');
    expect(controller.value!.items.single.previousQuantity, '');

    await tester.ensureVisible(find.byTooltip('حذف البند'));
    await tester.tap(find.byTooltip('حذف البند'));
    await tester.pumpAndSettle();
    expect(controller.value, isNull);
    expect(tester.takeException(), isNull);
  });
}
