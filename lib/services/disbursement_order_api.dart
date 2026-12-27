import '../core/attachment_picker.dart';
import '../models/json_helpers.dart';
import '../models/models.dart';
import 'api_service.dart';

extension DisbursementOrderApi on ApiService {
  Future<List<DisbursementOrderModel>> listDisbursementOrders({
    String? status,
    int? projectId,
    String? q,
  }) async {
    final res = await client.get(
      '/disbursement-orders',
      queryParameters: {
        if (status != null && status.isNotEmpty) 'status': status,
        'projectId': ?projectId,
        if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
      },
    );
    return asJsonList(res['data'])
        .map(DisbursementOrderModel.fromJson)
        .toList();
  }

  Future<DisbursementOrderModel> getDisbursementOrder(int id) async {
    final res = await client.get('/disbursement-orders/$id');
    return DisbursementOrderModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<DisbursementOrderModel> createDisbursementOrder({
    required String beneficiaryName,
    String? beneficiaryPhone,
    int? projectId,
    int? expenseCategoryId,
    required String orderDate,
    required String amount,
    required String purposeSummary,
    String? notes,
  }) async {
    final res = await client.post(
      '/disbursement-orders',
      body: {
        'beneficiaryName': beneficiaryName.trim(),
        if (beneficiaryPhone != null && beneficiaryPhone.trim().isNotEmpty)
          'beneficiaryPhone': beneficiaryPhone.trim(),
        'projectId': ?projectId,
        'expenseCategoryId': ?expenseCategoryId,
        'orderDate': orderDate,
        'amount': amount.trim(),
        'purposeSummary': purposeSummary.trim(),
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      },
    );
    return DisbursementOrderModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<DisbursementOrderModel> payDisbursementOrder(
    int orderId, {
    required String amount,
    required String paymentMethod,
    required String voucherDate,
    int? bankAccountId,
    String? bankReference,
    String? notes,
    required String idempotencyKey,
    PickedAttachmentData? proof,
  }) async {
    final body = <String, Object>{
      'amount': amount.trim(),
      'paymentMethod': paymentMethod,
      'voucherDate': voucherDate,
      'bankAccountId': ?bankAccountId,
      if (bankReference != null && bankReference.trim().isNotEmpty)
        'bankReference': bankReference.trim(),
      if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      'idempotencyKey': idempotencyKey.trim(),
    };
    final path = '/disbursement-orders/$orderId/pay';
    final res = proof == null
        ? await client.post(path, body: body)
        : await client.uploadMultipart(
            path,
            bytes: proof.bytes,
            filename: proof.filename,
            mimeType: proof.mimeType,
            fields: body.map((k, v) => MapEntry(k, v.toString())),
          );
    return DisbursementOrderModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<DisbursementOrderModel> rejectDisbursementOrder(
    int orderId, {
    required String reason,
  }) async {
    final res = await client.post(
      '/disbursement-orders/$orderId/reject',
      body: {'reason': reason.trim()},
    );
    return DisbursementOrderModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<DisbursementOrderModel> cancelDisbursementOrder(
    int orderId, {
    String? reason,
  }) async {
    final res = await client.post(
      '/disbursement-orders/$orderId/cancel',
      body: {
        if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
      },
    );
    return DisbursementOrderModel.fromJson(asJsonMap(res['data']) ?? const {});
  }
}
