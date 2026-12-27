import 'json_helpers.dart';

class ContractorOrderItemModel {
  const ContractorOrderItemModel({
    required this.id,
    required this.orderId,
    required this.itemName,
    required this.quantity,
    required this.unit,
    this.notes,
    this.receivedQuantity,
    this.sortOrder = 0,
  });

  final int id;
  final int orderId;
  final String itemName;
  final String quantity;
  final String unit;
  final String? notes;
  final String? receivedQuantity;
  final int sortOrder;

  factory ContractorOrderItemModel.fromJson(Map<String, dynamic> json) {
    return ContractorOrderItemModel(
      id: parseInt(json['id']),
      orderId: parseInt(json['orderId'] ?? json['order_id']),
      itemName: parseString(json['itemName'] ?? json['item_name']),
      quantity: parseString(json['quantity'], '0'),
      unit: parseString(json['unit'], 'وحدة'),
      notes: parseNullableString(json['notes']),
      receivedQuantity: parseNullableString(
        json['receivedQuantity'] ?? json['received_quantity'],
      ),
      sortOrder: parseInt(json['sortOrder'] ?? json['sort_order']),
    );
  }

  Map<String, dynamic> toInputJson() {
    return {
      'itemName': itemName,
      'quantity': quantity,
      'unit': unit,
      if (notes != null && notes!.trim().isNotEmpty) 'notes': notes!.trim(),
    };
  }
}

class ContractorOrderModel {
  const ContractorOrderModel({
    required this.id,
    required this.orderNo,
    required this.contractorId,
    required this.projectId,
    required this.createdByUserId,
    required this.status,
    this.neededByDate,
    this.notes,
    this.supervisorNote,
    this.rejectReason,
    this.reviewedByUserId,
    this.reviewedAt,
    this.wasModified = false,
    this.deliveryNote,
    this.deliveredByUserId,
    this.deliveredAt,
    this.procurementStatus,
    this.procurementNote,
    this.procurementByUserId,
    this.procurementUpdatedAt,
    this.createdAt,
    this.contractorName,
    this.contractorPhone,
    this.projectCode,
    this.projectName,
    this.creatorName,
    this.reviewerName,
    this.receiverName,
    this.procurementUserName,
    this.items = const [],
  });

  final int id;
  final String orderNo;
  final int contractorId;
  final int projectId;
  final int createdByUserId;
  final String status;
  final String? neededByDate;
  final String? notes;
  final String? supervisorNote;
  final String? rejectReason;
  final int? reviewedByUserId;
  final String? reviewedAt;
  final bool wasModified;
  final String? deliveryNote;
  final int? deliveredByUserId;
  final String? deliveredAt;
  final String? procurementStatus;
  final String? procurementNote;
  final int? procurementByUserId;
  final String? procurementUpdatedAt;
  final String? createdAt;
  final String? contractorName;
  final String? contractorPhone;
  final String? projectCode;
  final String? projectName;
  final String? creatorName;
  final String? reviewerName;
  final String? receiverName;
  final String? procurementUserName;
  final List<ContractorOrderItemModel> items;

  bool get isPending => status == 'pending';
  bool get isApproved => status == 'approved';
  bool get isDelivered => status == 'delivered';
  bool get isRejected => status == 'rejected';
  bool get isCancelled => status == 'cancelled';
  bool get isProcurementAvailable => procurementStatus == 'available';
  bool get isProcurementUnavailable => procurementStatus == 'unavailable';
  bool get isProcurementProvided => procurementStatus == 'provided';

  String get procurementStatusLabel {
    switch (procurementStatus) {
      case 'available':
        return 'متوفر';
      case 'unavailable':
        return 'غير متوفر';
      case 'provided':
        return 'تم التوفير';
      default:
        return 'بانتظار فحص المشتريات';
    }
  }

  String get projectDisplayName {
    if (projectCode != null &&
        projectCode!.isNotEmpty &&
        projectName != null &&
        projectName!.isNotEmpty) {
      return '$projectCode - $projectName';
    }
    return projectName ?? 'مشروع #$projectId';
  }

  String get statusLabel {
    switch (status) {
      case 'pending':
        return 'قيد المراجعة';
      case 'approved':
        return wasModified ? 'موافق عليها (معدّلة)' : 'موافق عليها';
      case 'delivered':
        return 'تم الاستلام في الموقع';
      case 'rejected':
        return 'مرفوضة';
      case 'cancelled':
        return 'ملغاة';
      default:
        return status;
    }
  }

  factory ContractorOrderModel.fromJson(Map<String, dynamic> json) {
    final contractorMap = asJsonMap(json['contractor']);
    final projectMap = asJsonMap(json['project']);
    final creatorMap = asJsonMap(json['creator']);
    final reviewerMap = asJsonMap(json['reviewer']);
    final receiverMap = asJsonMap(json['receiver']);
    final procurementUserMap = asJsonMap(json['procurementUser']);
    final rawItems = asJsonList(json['items']);

    return ContractorOrderModel(
      id: parseInt(json['id']),
      orderNo: parseString(json['orderNo'] ?? json['order_no']),
      contractorId: parseInt(json['contractorId'] ?? json['contractor_id']),
      projectId: parseInt(json['projectId'] ?? json['project_id']),
      createdByUserId:
          parseInt(json['createdByUserId'] ?? json['created_by_user_id']),
      status: parseString(json['status'], 'pending'),
      neededByDate: parseNullableString(
        json['neededByDate'] ?? json['needed_by_date'],
      ),
      notes: parseNullableString(json['notes']),
      supervisorNote: parseNullableString(
        json['supervisorNote'] ?? json['supervisor_note'],
      ),
      rejectReason: parseNullableString(
        json['rejectReason'] ?? json['reject_reason'],
      ),
      reviewedByUserId: parseNullableInt(
        json['reviewedByUserId'] ?? json['reviewed_by_user_id'],
      ),
      reviewedAt: parseNullableString(
        json['reviewedAt'] ?? json['reviewed_at'],
      ),
      wasModified: parseBool(
        json['wasModified'] ?? json['was_modified'],
        false,
      ),
      deliveryNote: parseNullableString(
        json['deliveryNote'] ?? json['delivery_note'],
      ),
      deliveredByUserId: parseNullableInt(
        json['deliveredByUserId'] ?? json['delivered_by_user_id'],
      ),
      deliveredAt: parseNullableString(
        json['deliveredAt'] ?? json['delivered_at'],
      ),
      procurementStatus: parseNullableString(
        json['procurementStatus'] ?? json['procurement_status'],
      ),
      procurementNote: parseNullableString(
        json['procurementNote'] ?? json['procurement_note'],
      ),
      procurementByUserId: parseNullableInt(
        json['procurementByUserId'] ?? json['procurement_by_user_id'],
      ),
      procurementUpdatedAt: parseNullableString(
        json['procurementUpdatedAt'] ?? json['procurement_updated_at'],
      ),
      createdAt: parseNullableString(
        json['createdAt'] ?? json['created_at'],
      ),
      contractorName: parseNullableString(contractorMap?['name']),
      contractorPhone: parseNullableString(contractorMap?['phone']),
      projectCode: parseNullableString(
        projectMap?['costCenterCode'] ?? projectMap?['cost_center_code'],
      ),
      projectName: parseNullableString(projectMap?['name']),
      creatorName: parseNullableString(
        creatorMap?['fullName'] ?? creatorMap?['full_name'],
      ),
      reviewerName: parseNullableString(
        reviewerMap?['fullName'] ?? reviewerMap?['full_name'],
      ),
      receiverName: parseNullableString(
        receiverMap?['fullName'] ?? receiverMap?['full_name'],
      ),
      procurementUserName: parseNullableString(
        procurementUserMap?['fullName'] ?? procurementUserMap?['full_name'],
      ),
      items: rawItems.map(ContractorOrderItemModel.fromJson).toList(),
    );
  }
}
