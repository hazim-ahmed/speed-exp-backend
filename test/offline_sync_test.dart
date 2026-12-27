import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speed_exp/core/api_client.dart';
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
      expect((await sync).syncedCount, 1);
      expect(queue.items.single.id, 'second');
      expect(keys, ['offline-voucher-$id', 'offline-voucher-$id']);
    },
  );
}
