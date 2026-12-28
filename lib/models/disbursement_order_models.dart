import 'json_helpers.dart';

class DisbursementOrderModel {
  final int? companyId;
  const DisbursementOrderModel({
    this.companyId,
    required this.id,
    required this.orderNo,
    required this.createdByUserId,
    required this.beneficiaryName,
    this.beneficiaryPhone,
    this.projectId,
    this.expenseCategoryId,
    required this.orderDate,
    required this.amount,
    required this.paidAmount,
    required this.purposeSummary,
    this.notes,
    required this.status,
    this.rejectReason,
    this.paidVoucherId,
    this.creatorName,
    this.rejectorName,
    this.projectCode,
    this.projectName,
    this.expenseCategoryName,
    this.paidVoucherNo,
  });

  final int id;
  final String orderNo;
  final int createdByUserId;
  final String beneficiaryName;
  final String? beneficiaryPhone;
  final int? projectId;
  final int? expenseCategoryId;
  final String orderDate;
  final String amount;
  final String paidAmount;
  final String purposeSummary;
  final String? notes;
  final String status;
  final String? rejectReason;
  final int? paidVoucherId;
  final String? creatorName;
  final String? rejectorName;
  final String? projectCode;
  final String? projectName;
  final String? expenseCategoryName;
  final String? paidVoucherNo;

  double get amountNum => double.tryParse(amount) ?? 0.0;
  double get paidAmountNum => double.tryParse(paidAmount) ?? 0.0;
  double get remainingAmountNum {
    final rem = amountNum - paidAmountNum;
    return rem < 0 ? 0.0 : rem;
  }

  String get remainingAmount => remainingAmountNum.toStringAsFixed(2);

  bool get isIssued => status == 'issued';
  bool get isPartiallyPaid => status == 'partially_paid';
  bool get isPaid => status == 'paid';
  bool get isRejected => status == 'rejected';
  bool get isCancelled => status == 'cancelled';

  String get projectDisplayName {
    if (projectCode != null &&
        projectCode!.isNotEmpty &&
        projectName != null &&
        projectName!.isNotEmpty) {
      return '$projectCode - $projectName';
    }
    return projectName ?? 'مصروف عام (بدون مشروع)';
  }

  String get statusLabel {
    switch (status) {
      case 'issued':
        return 'صادر (بانتظار الصرف)';
      case 'partially_paid':
        return 'مصروف جزئياً';
      case 'paid':
        return 'مصروف بالكامل';
      case 'rejected':
        return 'مرفوض';
      case 'cancelled':
        return 'ملغي';
      default:
        return status;
    }
  }

  factory DisbursementOrderModel.fromJson(Map<String, dynamic> json) {
    final creatorMap = asJsonMap(json['creator']);
    final rejectorMap = asJsonMap(json['rejector']);
    final projectMap = asJsonMap(json['project']);
    final categoryMap = asJsonMap(json['expenseCategory']);
    final voucherMap = asJsonMap(json['paidVoucher']);

    return DisbursementOrderModel(
      companyId: parseNullableInt(json['companyId'] ?? json['company_id']),
      id: parseInt(json['id']),
      orderNo: parseString(json['orderNo'] ?? json['order_no']),
      createdByUserId:
          parseInt(json['createdByUserId'] ?? json['created_by_user_id']),
      beneficiaryName:
          parseString(json['beneficiaryName'] ?? json['beneficiary_name']),
      beneficiaryPhone: parseNullableString(
        json['beneficiaryPhone'] ?? json['beneficiary_phone'],
      ),
      projectId: parseNullableInt(json['projectId'] ?? json['project_id']),
      expenseCategoryId: parseNullableInt(
        json['expenseCategoryId'] ?? json['expense_category_id'],
      ),
      orderDate: parseString(json['orderDate'] ?? json['order_date']),
      amount: parseMoneyString(json['amount']),
      paidAmount: parseMoneyString(json['paidAmount'] ?? json['paid_amount']),
      purposeSummary:
          parseString(json['purposeSummary'] ?? json['purpose_summary']),
      notes: parseNullableString(json['notes']),
      status: parseString(json['status'], 'issued'),
      rejectReason: parseNullableString(
        json['rejectReason'] ?? json['reject_reason'],
      ),
      paidVoucherId: parseNullableInt(
        json['paidVoucherId'] ?? json['paid_voucher_id'],
      ),
      creatorName: parseNullableString(
        creatorMap?['fullName'] ?? creatorMap?['full_name'],
      ),
      rejectorName: parseNullableString(
        rejectorMap?['fullName'] ?? rejectorMap?['full_name'],
      ),
      projectCode: parseNullableString(
        projectMap?['costCenterCode'] ?? projectMap?['cost_center_code'],
      ),
      projectName: parseNullableString(projectMap?['name']),
      expenseCategoryName: parseNullableString(categoryMap?['name']),
      paidVoucherNo: parseNullableString(
        voucherMap?['voucherNo'] ?? voucherMap?['voucher_no'],
      ),
    );
  }
}
