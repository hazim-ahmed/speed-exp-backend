import 'attachment_models.dart';
import 'contractor_models.dart';
import 'json_helpers.dart';
import 'project_models.dart';

class ExtractSupervisorModel {
  const ExtractSupervisorModel({
    required this.id,
    required this.fullName,
    this.supervisorCode,
  });

  final int id;
  final String fullName;
  final String? supervisorCode;

  factory ExtractSupervisorModel.fromJson(Map<String, dynamic> json) {
    return ExtractSupervisorModel(
      id: parseInt(json['id']),
      fullName: parseString(json['full_name'] ?? json['fullName']),
      supervisorCode: parseNullableString(
        json['supervisor_code'] ?? json['supervisorCode'],
      ),
    );
  }
}

class ExtractContractorAccountModel {
  const ExtractContractorAccountModel({
    required this.id,
    required this.contractorId,
    required this.projectId,
    this.expenseCategoryId,
    this.workDescription,
    this.contractor,
    this.project,
    this.expenseCategory,
  });

  final int id;
  final int contractorId;
  final int projectId;
  final int? expenseCategoryId;
  final String? workDescription;
  final ContractorModel? contractor;
  final ProjectModel? project;
  final ExpenseCategoryModel? expenseCategory;

  factory ExtractContractorAccountModel.fromJson(Map<String, dynamic> json) {
    final contractorMap = asJsonMap(json['contractor']);
    final projectMap = asJsonMap(json['project']);
    final categoryMap =
        asJsonMap(json['expenseCategory'] ?? json['expense_category']);
    return ExtractContractorAccountModel(
      id: parseInt(json['id']),
      contractorId: parseInt(json['contractor_id'] ?? json['contractorId']),
      projectId: parseInt(json['project_id'] ?? json['projectId']),
      expenseCategoryId: parseNullableInt(
        json['expense_category_id'] ?? json['expenseCategoryId'],
      ),
      workDescription: parseNullableString(
        json['work_description'] ?? json['workDescription'],
      ),
      contractor:
          contractorMap != null ? ContractorModel.fromJson(contractorMap) : null,
      project: projectMap != null ? ProjectModel.fromJson(projectMap) : null,
      expenseCategory: categoryMap != null
          ? ExpenseCategoryModel.fromJson(categoryMap)
          : null,
    );
  }
}

class ContractorExtractModel {
  const ContractorExtractModel({
    required this.id,
    required this.extractNo,
    required this.contractorAccountId,
    required this.supervisorUserId,
    required this.extractDate,
    required this.amount,
    required this.paidAmount,
    required this.workSummary,
    this.notes,
    required this.status,
    this.rejectReason,
    this.needsReview = false,
    this.attachments = const [],
    this.createdAt,
    this.supervisor,
    this.contractorAccount,
  });

  final int id;
  final String extractNo;
  final int contractorAccountId;
  final int supervisorUserId;
  final String extractDate;
  final String amount;
  final String paidAmount;
  final String workSummary;
  final String? notes;
  final String status; // issued | partially_paid | paid | rejected | cancelled
  final String? rejectReason;
  final bool needsReview;
  final List<AttachmentModel> attachments;
  final String? createdAt;
  final ExtractSupervisorModel? supervisor;
  final ExtractContractorAccountModel? contractorAccount;

  bool get isIssued => status == 'issued';
  bool get isPartiallyPaid => status == 'partially_paid';
  bool get isPaid => status == 'paid';
  bool get isRejected => status == 'rejected';
  bool get isCancelled => status == 'cancelled';
  bool get canPay => isIssued || isPartiallyPaid;
  double get paidAmountNum =>
      _toHalalas(paidAmount).toDouble() / 100.0;
  bool get hasZeroPaid => _toHalalas(paidAmount) <= BigInt.zero;

  String get remainingAmount {
    final total = _toHalalas(amount);
    final paid = _toHalalas(paidAmount);
    final diff = total - paid;
    final clamped = diff < BigInt.zero ? BigInt.zero : diff;
    final hundred = BigInt.from(100);
    final intPart = clamped ~/ hundred;
    final decPart = (clamped % hundred).toString().padLeft(2, '0');
    return '$intPart.$decPart';
  }

  static BigInt _toHalalas(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return BigInt.zero;
    final isNeg = trimmed.startsWith('-');
    final unsigned = isNeg ? trimmed.substring(1) : trimmed;
    final parts = unsigned.split('.');
    final intPart = BigInt.tryParse(parts[0]) ?? BigInt.zero;
    final decStr = parts.length > 1
        ? parts[1].padRight(2, '0').substring(0, 2)
        : '00';
    final decPart = BigInt.tryParse(decStr) ?? BigInt.zero;
    final total = intPart * BigInt.from(100) + decPart;
    return isNeg ? -total : total;
  }

  static String statusLabel(String status) {
    switch (status) {
      case 'issued':
        return 'جاهز للصرف';
      case 'partially_paid':
        return 'مصروف جزئياً';
      case 'paid':
        return 'تم الصرف';
      case 'rejected':
        return 'مرفوض';
      case 'cancelled':
        return 'ملغى';
      default:
        return status;
    }
  }

  factory ContractorExtractModel.fromJson(Map<String, dynamic> json) {
    final supervisorMap = asJsonMap(json['supervisor']);
    final accountMap =
        asJsonMap(json['contractorAccount'] ?? json['contractor_account']);
    return ContractorExtractModel(
      id: parseInt(json['id']),
      extractNo: parseString(json['extract_no'] ?? json['extractNo']),
      contractorAccountId: parseInt(
        json['contractor_account_id'] ?? json['contractorAccountId'],
      ),
      supervisorUserId: parseInt(
        json['supervisor_user_id'] ?? json['supervisorUserId'],
      ),
      extractDate: parseString(json['extract_date'] ?? json['extractDate']),
      amount: parseMoneyString(json['amount']),
      paidAmount: parseMoneyString(
        json['paid_amount'] ?? json['paidAmount'] ?? '0.00',
      ),
      workSummary: parseString(json['work_summary'] ?? json['workSummary']),
      notes: parseNullableString(json['notes']),
      status: parseString(json['status'], 'issued'),
      rejectReason: parseNullableString(
        json['rejectReason'] ?? json['reject_reason'],
      ),
      needsReview: parseBool(
        json['needsReview'] ?? json['needs_review'],
        false,
      ),
      attachments: asJsonList(json['attachments'])
          .map(AttachmentModel.fromJson)
          .toList(),
      createdAt: parseNullableString(json['created_at'] ?? json['createdAt']),
      supervisor: supervisorMap != null
          ? ExtractSupervisorModel.fromJson(supervisorMap)
          : null,
      contractorAccount: accountMap != null
          ? ExtractContractorAccountModel.fromJson(accountMap)
          : null,
    );
  }
}
