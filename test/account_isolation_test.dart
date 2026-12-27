import 'dart:convert';

import 'package:speed_exp/core/auth_controller.dart';
import 'package:speed_exp/core/config.dart';
import 'package:material_ui/material_ui.dart';
import 'package:speed_exp/features/offline/offline_queue_dialog.dart';

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speed_exp/core/api_client.dart';
import 'package:speed_exp/core/api_exception.dart';
import 'package:speed_exp/services/api_service.dart';
import 'package:speed_exp/services/offline_queue_service.dart';

const a = 'x.eyJzdWIiOjF9.a';
const b = 'x.eyJzdWIiOjJ9.b';
const legacy = 'speed_exp_offline_draft_queue_v1';
Future<void> add(OfflineQueueService queue, String id) =>
    queue.enqueue(id: id, type: 'voucher', title: id, payload: {'notes': id});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(
    () => SharedPreferences.setMockInitialValues({legacy: '[{"id":"old"}]'}),
  );
  test('account switch, logout, restart and server separation', () async {
    final api = ApiService(
      client: ApiClient(initialToken: a, baseUrl: 'https://example.invalid'),
    );
    final first = OfflineQueueService.forApi(api);
    await add(first, 'first');
    expect(first.pendingCount, 1);
    await api.client.setToken(b);
    final second = OfflineQueueService.forApi(api);
    await second.ensureLoaded();
    expect(second.items, isEmpty);
    await add(second, 'second');
    expect((await first.syncAll(api)).syncedCount, 0);
    await second.clearAll();
    await api.client.clearToken();
    expect(OfflineQueueService.forApi(api).items, isEmpty);
    await expectLater(
      add(OfflineQueueService.forApi(api), 'no-user'),
      throwsStateError,
    );
    for (final host in ['example.invalid', 'other.invalid']) {
      final next = OfflineQueueService.forApi(
        ApiService(
          client: ApiClient(
            initialToken: 'x.eyJzdWIiOjF9.renewed',
            baseUrl: 'https://$host',
          ),
        ),
      );
      await next.ensureLoaded();
      expect(
        next.items.map((e) => e.id),
        host == 'example.invalid' ? ['first'] : [],
      );
    }
    expect(
      (await SharedPreferences.getInstance()).getString(legacy),
      '[{"id":"old"}]',
    );
  });
  for (final status in [201, 401]) {
    test(
      'switch during sync, old HTTP $status cannot affect next account',
      () async {
        final started = Completer<void>();
        final finish = Completer<void>();
        final sent = <String?>[];
        final api = ApiService(
          client: ApiClient(
            initialToken: a,
            httpClient: MockClient((req) async {
              sent.add(req.headers['Authorization']);
              if (!started.isCompleted) started.complete();
              await finish.future;
              return http.Response('{}', status);
            }),
          ),
        );
        final first = OfflineQueueService.forApi(api);
        await add(first, '1');
        await add(first, '2');
        final sync = first.syncAll(api);
        await started.future;
        await api.client.setToken(b);
        finish.complete();
        await sync;
        expect(sent, ['Bearer $a']);
        expect(api.client.token, b);
        expect(OfflineQueueService.forApi(api).items, isEmpty);
        expect(first.pendingCount, 2);
      },
    );
  }
  test(
    'socket loss reports a network error and preserves unsent draft',
    () async {
      final api = ApiService(
        client: ApiClient(
          initialToken: a,
          httpClient: MockClient(
            (_) async => throw http.ClientException('offline'),
          ),
        ),
      );
      await expectLater(
        api.client.post('/orders'),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'NETWORK_ERROR'),
        ),
      );
      final queue = OfflineQueueService.forApi(api);
      await add(queue, 'pending');
      expect((await queue.syncAll(api)).failedCount, 1);
      expect(queue.items.single.id, 'pending');
    },
  );

  testWidgets('open draft dialog changes owner immediately', (tester) async {
    final api = ApiService(client: ApiClient(initialToken: a));
    await tester.binding.setSurfaceSize(const Size(360, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await add(OfflineQueueService.forApi(api), 'draft-A');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: OfflineQueueDialog(apiService: api)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('draft-A'), findsOneWidget);
    await api.client.setToken(b);
    await tester.pumpAndSettle();
    expect(find.text('draft-A'), findsNothing);
    await add(OfflineQueueService.forApi(api), 'draft-B');
    await tester.pumpAndSettle();
    expect(find.text('draft-B'), findsOneWidget);
    await api.client.clearToken();
    await tester.pumpAndSettle();
    expect(find.text('draft-B'), findsNothing);
  });

  test('cached profile from another login is ignored at startup', () async {
    final claims = base64Url.encode(
      utf8.encode(
        jsonEncode({'sub': 2, 'loginName': 'second', 'role': 'guard'}),
      ),
    );
    SharedPreferences.setMockInitialValues({
      AppConfig.tokenStorageKey: 'x.$claims.x',
      'speed_exp_cached_user': jsonEncode({
        'id': 1,
        'loginName': 'first',
        'role': 'admin',
      }),
    });
    final saved = await AuthController.loadSavedSession();
    expect(saved?.user.id, 2);
    expect(saved?.user.role, 'guard');
  });
  test('HTTP success without a voucher ID retains the draft', () async {
    final api = ApiService(
      client: ApiClient(
        initialToken: a,
        httpClient: MockClient((_) async => http.Response('<html/>', 200)),
      ),
    );
    final queue = OfflineQueueService.forApi(api);
    await add(queue, 'pending');
    expect((await queue.syncAll(api)).failedCount, 1);
    expect(queue.items.single.id, 'pending');
  });
}
