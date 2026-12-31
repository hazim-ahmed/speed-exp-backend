import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:speed_exp/core/api_client.dart';
import 'package:speed_exp/features/extracts/extracts_screen.dart';
import 'package:speed_exp/features/vouchers/voucher_detail_dialog.dart';
import 'package:speed_exp/features/vouchers/voucher_form_dialog.dart';
import 'package:speed_exp/models/models.dart';
import 'package:speed_exp/services/api_service.dart';

const _treasury = UserModel(
  id: 1,
  loginName: 'treasury',
  fullName: 'Treasury',
  role: 'treasury',
);

Map<String, dynamic> _extractJson({Map<String, dynamic>? draft}) => {
  'id': 7,
  'extract_no': 'M-00-1007',
  'contractor_account_id': 3,
  'supervisor_user_id': 2,
  'extract_date': '2026-12-30',
  'amount': '100.00',
  'paid_amount': '0.00',
  'work_summary': 'work',
  'status': 'issued',
  'contractorAccount': {
    'id': 3,
    'contractorId': 4,
    'projectId': 5,
    'contractor': {'id': 4, 'name': 'QA', 'is_active': true},
  },
  'pendingDraftVoucher': draft,
};

const _draftJson = {
  'id': 55,
  'amount': '100.00',
  'paymentMethod': 'cash',
  'voucherDate': '2026-12-31',
  'createdBy': 1,
};

const _voucherJson = {
  'id': 55,
  'direction': 'disbursement',
  'purpose': 'contractor_payment',
  'payment_method': 'cash',
  'amount': '100.00',
  'voucher_date': '2026-12-31',
  'party_name': 'QA',
  'status': 'draft',
};

class _FakeServer {
  _FakeServer({this.draft});

  Map<String, dynamic>? draft;
  bool conflictOnCreate = false;
  int draftsCreated = 0;

  late final api = ApiService(
    client: ApiClient(
      baseUrl: 'https://example.invalid/api/v1',
      initialToken: 'test',
      httpClient: MockClient(_handle),
    ),
  );

  Future<http.Response> _handle(http.Request request) async {
    final path = request.url.path.replaceFirst('/api/v1', '');
    if (request.method == 'POST' && path == '/vouchers') {
      if (conflictOnCreate) {
        draft = _draftJson;
        return _reply({
          'success': false,
          'error': {
            'code': 'CONFLICT',
            'message': 'يوجد مسودة سند صرف قائمة برقم #55',
            'details': {'extractId': 7, 'existingDraftVoucherId': 55},
          },
        }, 409);
      }
      draftsCreated++;
      draft = _draftJson;
      return _ok(_voucherJson);
    }
    if (path == '/extracts') return _ok([_extractJson(draft: draft)]);
    if (path == '/extracts/7') return _ok(_extractJson(draft: draft));
    if (path == '/vouchers/55') return _ok(_voucherJson);
    return _ok([]);
  }

  http.Response _ok(Object data) => _reply({'success': true, 'data': data});

  http.Response _reply(Object body, [int status = 200]) => http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

Future<void> _pumpScreen(WidgetTester tester, _FakeServer server) async {
  tester.view.physicalSize = const Size(900, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ExtractsScreen(apiService: server.api, currentUser: _treasury),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  test('parses a pending draft in camelCase and snake_case', () {
    for (final json in <Map<String, dynamic>>[
      {'pendingDraftVoucher': _draftJson},
      {
        'pending_draft_voucher': {
          'id': 55,
          'amount': '100.00',
          'payment_method': 'cash',
          'voucher_date': '2026-12-31',
          'created_by': 1,
        },
      },
    ]) {
      final draft = ContractorExtractModel.fromJson(json).pendingDraftVoucher!;
      expect(draft.id, 55);
      expect(draft.amount, '100.00');
      expect(draft.paymentMethod, 'cash');
      expect(draft.voucherDate, '2026-12-31');
      expect(draft.createdBy, 1);
    }
  });

  test('pending draft is null when omitted or null', () {
    expect(ContractorExtractModel.fromJson({}).pendingDraftVoucher, isNull);
    expect(
      ContractorExtractModel.fromJson({
        'pendingDraftVoucher': null,
      }).pendingDraftVoucher,
      isNull,
    );
  });

  testWidgets('an existing draft is opened instead of creating another', (
    tester,
  ) async {
    final server = _FakeServer(draft: _draftJson);
    await _pumpScreen(tester, server);

    expect(find.textContaining('مسودة صرف قائمة #55'), findsOneWidget);
    expect(find.text('صرف المستخلص'), findsNothing);

    await _tap(tester, find.text('رفض'));
    expect(find.textContaining('ألغِ المسودة أولاً'), findsOneWidget);
    expect(find.text('تأكيد الرفض'), findsNothing);

    await _tap(tester, find.text('فتح مسودة الصرف #55'));
    expect(find.byType(VoucherDetailDialog), findsOneWidget);
    expect(find.byType(VoucherFormDialog), findsNothing);
    expect(server.draftsCreated, 0);
  });

  testWidgets('a draft created elsewhere is opened from a stale card', (
    tester,
  ) async {
    final server = _FakeServer();
    await _pumpScreen(tester, server);
    server.draft = _draftJson;

    await _tap(tester, find.text('صرف المستخلص'));

    expect(find.byType(VoucherDetailDialog), findsOneWidget);
    expect(find.byType(VoucherFormDialog), findsNothing);
  });

  testWidgets('after saving a draft a second one cannot be created', (
    tester,
  ) async {
    final server = _FakeServer();
    await _pumpScreen(tester, server);

    await _tap(tester, find.text('صرف المستخلص'));
    await _tap(tester, find.text('حفظ كمسودة'));
    expect(find.byType(VoucherDetailDialog), findsOneWidget);
    await _tap(tester, find.byTooltip('إغلاق'));

    expect(find.text('صرف المستخلص'), findsNothing);
    await _tap(tester, find.text('فتح مسودة الصرف #55'));
    expect(find.byType(VoucherDetailDialog), findsOneWidget);
    expect(find.byType(VoucherFormDialog), findsNothing);
    expect(server.draftsCreated, 1);
  });

  testWidgets('a 409 conflict is shown and the extract is annotated', (
    tester,
  ) async {
    final server = _FakeServer()..conflictOnCreate = true;
    await _pumpScreen(tester, server);

    await _tap(tester, find.text('صرف المستخلص'));
    await _tap(tester, find.text('حفظ كمسودة'));

    expect(
      find.textContaining('يوجد مسودة سند صرف قائمة').hitTestable(),
      findsOneWidget,
    );
    expect(
      find.textContaining('لها مسودة #55', skipOffstage: false),
      findsWidgets,
    );
    expect(find.byType(VoucherFormDialog), findsOneWidget);
  });
}
