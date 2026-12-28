import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speed_exp/core/api_client.dart';
import 'package:speed_exp/models/company_models.dart';
import 'package:speed_exp/services/api_service.dart';
import 'package:speed_exp/services/offline_queue_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'retry preserves the key and does not discard concurrent drafts',
    () async {
      SharedPreferences.setMockInitialValues({});

      final id = OfflineQueueService.newId();
      final started = Completer<void>();
      final resume = Completer<void>();
      final keys = <String?>[];
      final api = ApiService(
        client: ApiClient(
          initialToken: 'x.eyJzdWIiOjF9.x',
          baseUrl: 'https://example.invalid/api/v1',
          httpClient: MockClient((req) async {
            keys.add(req.headers['Idempotency-Key']);
            if (keys.length == 1) return http.Response('{}', 503);
            started.complete();
            await resume.future;
            return http.Response('{"success":true,"data":{"id":5}}', 201);
          }),
        ),
      );
      final queue = OfflineQueueService.forApi(api);
      await queue.enqueue(id: id, type: 'voucher', title: 'A', payload: {});
      expect((await queue.syncAll(api)).failedCount, 1);
      final sync = queue.syncAll(api);
      await started.future;
      await queue.enqueue(id: 'second', type: 'order', title: 'B', payload: {});
      resume.complete();
      expect(await sync, isA<OfflineSyncResult>().having((r) => r.syncedCount, 'syncedCount', 1));
      expect(queue.items.single.id, 'second');
      expect(keys, ['offline-voucher-c0-$id', 'offline-voucher-c0-$id']);
    },
  );

  test(
    'stores company context, scopes idempotency key by companyId, and blocks auto-retry on 409',
    () async {
      SharedPreferences.setMockInitialValues({});

      final calls = <String?>[];
      var shouldFail409 = true;
      final client = ApiClient(
        initialToken: 'x.eyJzdWIiOjF9.x',
        baseUrl: 'https://example.invalid/api/v1',
        httpClient: MockClient((req) async {
          calls.add(req.headers['Idempotency-Key']);
          if (shouldFail409) {
            return http.Response.bytes(
              utf8.encode(
                '{"success":false,"error":{"code":"COMPANY_MISMATCH","message":"تعارض شركة"}}',
              ),
              409,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
          return http.Response('{"success":true,"data":{"id":99}}', 201);
        }),
      );
      client.currentCompany = const CompanySummary(
        id: 2,
        code: 'advanced',
        name: 'المتقدمة',
      );
      await client.setCompanyId(2, userId: 1);
      final api = ApiService(client: client);
      final queue = OfflineQueueService.forApi(api);

      await queue.enqueue(id: 'draft42', type: 'voucher', title: 'خرسانة 111', payload: {});
      expect(queue.items.single.companyId, 2);
      expect(queue.items.single.companyName, 'المتقدمة');

      final firstSync = await queue.syncAll(api);
      expect(firstSync.failedCount, 1);
      expect(queue.items.single.isBlocked, isTrue);
      expect(calls, ['offline-voucher-c2-draft42']);

      // Subsequent automatic sync skips blocked item
      final secondSync = await queue.syncAll(api);
      expect(secondSync.syncedCount, 0);
      expect(secondSync.failedCount, 0);
      expect(calls.length, 1);

      // Explicit manual retry via retryId sends it once resolved
      shouldFail409 = false;
      final manualRetry = await queue.syncAll(api, retryId: 'draft42');
      expect(manualRetry.syncedCount, 1);
      expect(queue.items, isEmpty);
      expect(calls, ['offline-voucher-c2-draft42', 'offline-voucher-c2-draft42']);
    },
  );
}
