import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:speed_exp/core/api_client.dart';
import 'package:speed_exp/features/vouchers/voucher_form_dialog.dart';
import 'package:speed_exp/models/models.dart';
import 'package:speed_exp/services/api_service.dart';

void main() {
  testWidgets('a total mismatch error is scrolled into view on save', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(600, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = ApiService(
      client: ApiClient(
        baseUrl: 'https://example.invalid/api/v1',
        httpClient: MockClient(
          (_) async => http.Response('{"success":true,"data":[]}', 200),
        ),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: VoucherFormDialog(
          apiService: api,
          initialExtract: const ContractorExtractModel(
            id: 1,
            extractNo: 'M-00-1001',
            contractorAccountId: 1,
            supervisorUserId: 1,
            extractDate: '2026-12-30',
            amount: '100.00',
            paidAmount: '0.00',
            workSummary: 'work',
            status: 'issued',
            contractorAccount: ExtractContractorAccountModel(
              id: 1,
              contractorId: 1,
              projectId: 1,
              expenseCategoryId: 2,
              workDescription: 'work',
              contractor: ContractorModel(id: 1, name: 'QA', isActive: true),
            ),
          ),
          projects: const [],
          bankAccounts: const [],
          expenseCategories: const [],
          contractors: const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byType(Checkbox));
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    final total = find.widgetWithText(TextFormField, '100.00').first;
    await tester.ensureVisible(total);
    await tester.enterText(total, '150.00');
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -600),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('حفظ كمسودة'));
    await tester.pumpAndSettle();

    expect(find.textContaining('لا يساوي مجموع البنود').hitTestable(),
        findsOneWidget);
  });
}
