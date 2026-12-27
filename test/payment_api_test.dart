import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:speed_exp/core/api_client.dart';
import 'package:speed_exp/core/attachment_picker.dart';
import 'package:speed_exp/services/api_service.dart';
import 'package:speed_exp/services/disbursement_order_api.dart';

void main() {
  test('bank transfer sends proof and key, cash stays JSON', () async {
    final requests = <http.Request>[];
    final api = ApiService(
      client: ApiClient(
        baseUrl: 'https://example.invalid/api/v1',
        initialToken: 'test',
        httpClient: MockClient((request) async {
          requests.add(request);
          return http.Response('{"success":true,"data":{"id":8}}', 200);
        }),
      ),
    );
    for (final bank in [true, false]) {
      final order = await api.payDisbursementOrder(
        8,
        amount: '100.00',
        paymentMethod: bank ? 'bank_transfer' : 'cash',
        voucherDate: '2026-02-02',
        bankAccountId: bank ? 4 : null,
        bankReference: bank ? 'ref123' : null,
        idempotencyKey: bank ? 'transfer-1' : 'cash-1',
        proof: bank
            ? PickedAttachmentData(
                bytes: Uint8List.fromList(utf8.encode('%PDF-1.4')),
                filename: 'proof.pdf',
                mimeType: 'application/pdf',
              )
            : null,
      );
      expect(order.id, 8);
      expect(requests.last.url.path, '/api/v1/disbursement-orders/8/pay');
      expect(requests.last.headers['Authorization'], 'Bearer test');
    }
    expect(
      requests.first.headers['Content-Type'],
      contains('multipart/form-data'),
    );
    final body = utf8.decode(requests.first.bodyBytes);
    for (final value in [
      'name="file"',
      'proof.pdf',
      '%PDF-1.4',
      'transfer-1',
      'ref123',
      'bankAccountId',
    ]) {
      expect(body, contains(value));
    }
    expect(jsonDecode(requests.last.body)['idempotencyKey'], 'cash-1');
  });
}
