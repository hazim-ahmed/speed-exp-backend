import '../models/json_helpers.dart';
import '../models/models.dart';
import 'api_service.dart';

extension OrderApi on ApiService {
  Future<List<ProjectModel>> listMyContractorProjects() async {
    final res = await client.get('/orders/my-projects');
    return asJsonList(res['data']).map(ProjectModel.fromJson).toList();
  }

  Future<List<ContractorOrderModel>> listOrders({
    String? status,
    String? procurementStatus,
    int? projectId,
    int? contractorId,
  }) async {
    final res = await client.get(
      '/orders',
      queryParameters: {
        if (status != null && status.isNotEmpty) 'status': status,
        if (procurementStatus != null && procurementStatus.isNotEmpty)
          'procurementStatus': procurementStatus,
        'projectId': ?projectId,
        'contractorId': ?contractorId,
      },
    );
    return asJsonList(res['data']).map(ContractorOrderModel.fromJson).toList();
  }

  Future<ContractorOrderModel> getOrder(int id) async {
    final res = await client.get('/orders/$id');
    return ContractorOrderModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<ContractorOrderModel> createOrder({
    required int projectId,
    int? contractorId,
    String? neededByDate,
    String? notes,
    required List<Map<String, dynamic>> items,
    String? idempotencyKey,
  }) async {
    if (idempotencyKey != null && idempotencyKey.startsWith('offline-order-c0-')) {
      idempotencyKey = idempotencyKey.replaceFirst('offline-order-c0-', 'offline-order-c${client.companyId ?? 0}-');
    }
    final res = await client.post(
      '/orders',
      extraHeaders: idempotencyKey != null && idempotencyKey.trim().isNotEmpty
          ? {'Idempotency-Key': idempotencyKey.trim()}
          : null,
      body: {
        'projectId': projectId,
        'contractorId': ?contractorId,
        if (neededByDate != null && neededByDate.isNotEmpty)
          'neededByDate': neededByDate,
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
        'items': items,
      },
    );
    return ContractorOrderModel.fromJson(
      asJsonMap(res['data']) ?? const {},
    );
  }

  Future<ContractorOrderModel> updateOrder(
    int orderId, {
    String? supervisorNote,
    List<Map<String, dynamic>>? items,
  }) async {
    final res = await client.patch(
      '/orders/$orderId',
      body: {
        if (supervisorNote != null) 'supervisorNote': supervisorNote.trim(),
        'items': ?items,
      },
    );
    return ContractorOrderModel.fromJson(
      asJsonMap(res['data']) ?? const {},
    );
  }

  Future<ContractorOrderModel> approveOrder(
    int orderId, {
    String? supervisorNote,
    List<Map<String, dynamic>>? items,
  }) async {
    final res = await client.post(
      '/orders/$orderId/approve',
      body: {
        if (supervisorNote != null && supervisorNote.trim().isNotEmpty)
          'supervisorNote': supervisorNote.trim(),
        'items': ?items,
      },
    );
    return ContractorOrderModel.fromJson(
      asJsonMap(res['data']) ?? const {},
    );
  }

  Future<ContractorOrderModel> rejectOrder(
    int orderId, {
    required String reason,
  }) async {
    final res = await client.post(
      '/orders/$orderId/reject',
      body: {'reason': reason.trim()},
    );
    return ContractorOrderModel.fromJson(
      asJsonMap(res['data']) ?? const {},
    );
  }

  Future<ContractorOrderModel> deliverOrder(
    int orderId, {
    String? deliveryNote,
    List<Map<String, dynamic>>? items,
  }) async {
    final res = await client.post(
      '/orders/$orderId/deliver',
      body: {
        if (deliveryNote != null && deliveryNote.trim().isNotEmpty)
          'deliveryNote': deliveryNote.trim(),
        'items': ?items,
      },
    );
    return ContractorOrderModel.fromJson(
      asJsonMap(res['data']) ?? const {},
    );
  }

  Future<ContractorOrderModel> updateOrderProcurement(
    int orderId, {
    required String procurementStatus,
    String? procurementNote,
  }) async {
    final res = await client.post(
      '/orders/$orderId/procurement',
      body: {
        'procurementStatus': procurementStatus,
        if (procurementNote != null && procurementNote.trim().isNotEmpty)
          'procurementNote': procurementNote.trim(),
      },
    );
    return ContractorOrderModel.fromJson(
      asJsonMap(res['data']) ?? const {},
    );
  }

  Future<ContractorOrderModel> cancelOrder(int orderId, {String? reason}) async {
    final res = await client.post('/orders/$orderId/cancel', body: {
      if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
    });
    return ContractorOrderModel.fromJson(
      asJsonMap(res['data']) ?? const {},
    );
  }
}
