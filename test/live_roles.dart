import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speed_exp/services/offline_queue_service.dart';
import 'package:speed_exp/core/attachment_picker.dart';
// Run explicitly against backend/tests/helpers/flutterServer.ts only.
import 'package:flutter_test/flutter_test.dart';
import 'package:speed_exp/core/api_client.dart';
import 'package:speed_exp/core/api_exception.dart';
import 'package:speed_exp/services/api_service.dart';
import 'package:speed_exp/services/order_api.dart';
import 'package:speed_exp/services/disbursement_order_api.dart';

const url = 'http://127.0.0.1:18437/api/v1';
const roles = [
  'admin',
  'treasury',
  'supervisor',
  'board_member',
  'contractor',
  'guard',
  'procurement',
];

void main() {
  final sessions = <String, ApiService>{};
  setUpAll(() async {
    for (final role in roles) {
      final login = await ApiService(client: ApiClient(baseUrl: url))
          .login(loginName: 'flutter_$role', password: 'AdminPassword123!');
      expect(login.user.role, role);
      sessions[role] = ApiService(
        client: ApiClient(baseUrl: url, initialToken: login.token),
      );
    }
  });
  Future<void> check(bool allowed, Future<dynamic> Function() call) async {
    if (allowed) {
      await call();
    } else {
      await expectLater(
        call(),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 403)),
      );
    }
  }

  for (final role in roles) {
    test('live access $role', () async {
      final api = sessions[role]!;
      expect((await api.getCurrentUser()).role, role);
      await api.listOrders();
      final finance = ['admin', 'treasury'].contains(role);
      final reports = finance || role == 'board_member';
      await check(role == 'admin', api.listUsers);
      await check(reports, api.listBankAccounts);
      await check(reports || role == 'supervisor', () => api.listVouchers());
      await check(role == 'contractor', api.listMyContractorProjects);
      await check(reports, () => api.expensesSummary());
      await check(reports, () => api.listDisbursementOrders());
      await check(
        finance,
        () => api.createDisbursementOrder(
          beneficiaryName: 'Test recipient',
          orderDate: '2026-02-01',
          amount: '25.00',
          purposeSummary: 'Test request',
        ),
      );
    });
  }
  test('contractor to supervisor to procurement to guard', () async {
    final contractor = sessions['contractor']!;
    final project = (await contractor.listMyContractorProjects()).single;
    final key = 'live-${DateTime.now().microsecondsSinceEpoch}';
    Future<int> create() async => (await contractor.createOrder(
      projectId: project.id,
      idempotencyKey: key,
      items: [
        {'itemName': 'إسمنت', 'quantity': '10', 'unit': 'كيس'},
      ],
    )).id;
    final id = await create();
    expect(id, greaterThan(0));
    expect(await create(), id);
    await check(false, () => sessions['board_member']!.approveOrder(id));
    await check(false, () => sessions['guard']!.approveOrder(id));
    expect((await sessions['supervisor']!.approveOrder(id)).status, 'approved');
    await sessions['procurement']!.updateOrderProcurement(
      id,
      procurementStatus: 'provided',
    );
    final guard = sessions['guard']!;
    final item = (await guard.getOrder(id)).items.single;
    final delivered = await guard.deliverOrder(
      id,
      items: [
        {'id': item.id, 'receivedQuantity': '10'},
      ],
    );
    expect(delivered.status, 'delivered');
    expect((await contractor.getOrder(id)).status, 'delivered');
  });
  test('treasury issues, admin pays, replay preserves amount', () async {
    final admin = sessions['admin']!;
    final order = await sessions['treasury']!.createDisbursementOrder(
      beneficiaryName: 'Test recipient',
      orderDate: '2026-02-01',
      amount: '100.00',
      purposeSummary: 'Test payment',
    );
    Future<dynamic> pay(String role) => sessions[role]!.payDisbursementOrder(
      order.id,
      amount: '50.00',
      paymentMethod: 'cash',
      voucherDate: '2026-02-02',
      idempotencyKey: 'payment-${order.id}',
    );
    await check(false, () => pay('procurement'));
    await pay('admin');
    await pay('admin');
    expect((await admin.getDisbursementOrder(order.id)).paidAmountNum, 50);
    expect(
      (await admin.getDisbursementOrder(order.id)).status,
      'partially_paid',
    );
  });

  for (final role in ['treasury', 'guard']) {
    test('optional grant and revocation for $role', () async {
      final admin = sessions['admin']!;
      final id = (await sessions[role]!.getCurrentUser()).id;
      final isTreasury = role == 'treasury';
      Future<void> toggle(bool enabled) async {
        await admin.updateUser(
          id,
          canCreateSupervisors: isTreasury ? enabled : null,
          canCreateDisbursementOrders: isTreasury ? null : enabled,
        );
      }

      Future<ApiService> login() async {
        final auth = await ApiService(client: ApiClient(baseUrl: url))
            .login(loginName: 'flutter_$role', password: 'AdminPassword123!');
        return ApiService(
          client: ApiClient(baseUrl: url, initialToken: auth.token),
        );
      }

      Future<void> verify(bool enabled) async {
        final api = await login();
        sessions[role] = api;
        final user = (await api.getCurrentUser()).toUserModel();
        if (isTreasury) {
          expect(user.canManageSupervisors, enabled);
          await check(enabled, api.listUsers);
        } else {
          expect(user.canCreateDisbursementOrders, enabled);
          await check(
            enabled,
            () => api.createDisbursementOrder(
              beneficiaryName: 'Test guard',
              orderDate: '2026-02-01',
              amount: '15.00',
              purposeSummary: 'Testing grant',
            ),
          );
        }
      }

      await toggle(true);
      try {
        await verify(true);
      } finally {
        await toggle(false);
      }
      await verify(false);
    });
  }
  test('lost order response then offline replay creates one row', () async {
    SharedPreferences.setMockInitialValues({});
    final api = sessions['contractor']!;
    final project = (await api.listMyContractorProjects()).single;
    final id = OfflineQueueService.newId();
    final items = [
      {'itemName': 'حديد', 'quantity': '5', 'unit': 'طن'},
    ];
    final client = http.Client();
    addTearDown(client.close);
    var dropped = false;
    final flaky = ApiService(
      client: ApiClient(
        baseUrl: url,
        initialToken: api.client.token,
        httpClient: MockClient((req) async {
          final response = await client.post(
            req.url,
            headers: req.headers,
            body: req.bodyBytes,
          );
          if (!dropped && response.statusCode == 201) {
            dropped = true;
            throw http.ClientException('Lost response after commit');
          }
          return response;
        }),
      ),
    );
    await expectLater(
      flaky.createOrder(
        projectId: project.id,
        items: items,
        notes: id,
        idempotencyKey: OfflineQueueService.keyFor('order', id),
      ),
      throwsA(
        isA<ApiException>().having((e) => e.code, 'code', 'NETWORK_ERROR'),
      ),
    );
    expect(dropped, isTrue);
    final queue = OfflineQueueService.forApi(flaky);
    await queue.enqueue(
      id: id,
      type: 'order',
      title: 'test',
      payload: {'items': items, 'notes': id, 'projectId': project.id},
    );
    expect((await queue.syncAll(flaky)).syncedCount, 1);
    final orders = (await api.listOrders()).where((o) => o.notes == id);
    expect(orders, hasLength(1));
    await api.cancelOrder(orders.single.id, reason: 'test');
  });
  test('treasury bank transfer with multipart proof', () async {
    final api = sessions['treasury']!;
    final bank = await api.createBankAccount(
      bankName: 'Test bank',
      accountLabel: 'Flutter test',
      accountLast4: '6789',
      openedOn: '2026-01-01',
      openingBalance: '500.00',
    );
    final order = await api.createDisbursementOrder(
      beneficiaryName: 'Bank test',
      orderDate: '2026-02-01',
      amount: '100.00',
      purposeSummary: 'Proof test',
    );
    final result = await api.payDisbursementOrder(
      order.id,
      amount: '100.00',
      paymentMethod: 'bank_transfer',
      voucherDate: '2026-02-02',
      bankAccountId: bank.bankAccount.id,
      bankReference: 'REF-${order.id}',
      idempotencyKey: 'wire-${order.id}',
      proof: PickedAttachmentData(
        bytes: Uint8List.fromList('%PDF-1.4'.codeUnits),
        filename: 'proof.pdf',
        mimeType: 'application/pdf',
      ),
    );
    expect(result.isPaid, isTrue);
    expect(result.paidAmountNum, 100);
  });

  test(
    'voucher queue stays with admin across guard login and replays once',
    () async {
      SharedPreferences.setMockInitialValues({});
      final token = sessions['admin']!.client.token!;
      final api = ApiService(
        client: ApiClient(baseUrl: url, initialToken: token),
      );
      final id = OfflineQueueService.newId();
      final category = await api.createExpenseCategory(name: 'Fuel $id');
      final payload = {
        'direction': 'disbursement',
        'purpose': 'other',
        'paymentMethod': 'cash',
        'amount': '250.00',
        'voucherDate': '2026-02-10',
        'partyName': id,
        'lines': [
          {
            'amount': '250.00',
            'expenseCategoryId': category.id,
            'description': 'Fuel',
          },
        ],
      };
      final q = OfflineQueueService.forApi(api);
      await q.enqueue(id: id, type: 'voucher', title: id, payload: payload);
      await api.client.setToken(sessions['guard']!.client.token);
      final guard = OfflineQueueService.forApi(api);
      await guard.ensureLoaded();
      expect(guard.pendingCount, 0);
      expect((await q.syncAll(api)).syncedCount, 0);
      await api.client.setToken(token);
      for (var i = 0; i < 2; i++) {
        if (i == 1) {
          await q.enqueue(id: id, type: 'voucher', title: id, payload: payload);
        }
        expect((await q.syncAll(api)).syncedCount, 1);
      }
      expect(
        (await api.listVouchers()).where((v) => v.partyName == id),
        hasLength(1),
      );
    },
  );
}
