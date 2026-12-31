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

class ExtractPrintItem {
  const ExtractPrintItem({
    this.description = '',
    this.unit = '',
    this.previousQuantity = '',
    this.currentQuantity = '',
    this.unitPrice = '',
    this.previousPaid = '',
  });

  final String description;
  final String unit;
  final String previousQuantity;
  final String currentQuantity;
  final String unitPrice;
  final String previousPaid;

  bool get isEmpty => toJson().values.every((v) => v.toString().isEmpty);

  factory ExtractPrintItem.fromJson(Map<String, dynamic> json) {
    return ExtractPrintItem(
      description: parseString(json['description']),
      unit: parseString(json['unit']),
      previousQuantity: parseString(json['previousQuantity']),
      currentQuantity: parseString(json['currentQuantity']),
      unitPrice: parseString(json['unitPrice']),
      previousPaid: parseString(json['previousPaid']),
    );
  }

  Map<String, dynamic> toJson() => {
    'description': description,
    'unit': unit,
    'previousQuantity': previousQuantity,
    'currentQuantity': currentQuantity,
    'unitPrice': unitPrice,
    'previousPaid': previousPaid,
  };
}

class ExtractBankDetails {
  const ExtractBankDetails({
    this.bankName = '',
    this.accountHolder = '',
    this.iban = '',
  });

  final String bankName;
  final String accountHolder;
  final String iban;

  bool get isEmpty => toJson().values.every((v) => v.toString().isEmpty);

  factory ExtractBankDetails.fromJson(Map<String, dynamic> json) {
    return ExtractBankDetails(
      bankName: parseString(json['bankName']),
      accountHolder: parseString(json['accountHolder']),
      iban: parseString(json['iban']),
    );
  }

  Map<String, dynamic> toJson() => {
    'bankName': bankName,
    'accountHolder': accountHolder,
    'iban': iban,
  };
}

class ExtractSignatories {
  const ExtractSignatories({
    this.projectEngineer = '',
    this.siteEngineer = '',
    this.contractor = '',
    this.accountsManager = '',
    this.projectsManager = '',
    this.regionalManager = '',
  });

  final String projectEngineer;
  final String siteEngineer;
  final String contractor;
  final String accountsManager;
  final String projectsManager;
  final String regionalManager;

  bool get isEmpty => toJson().values.every((v) => v.toString().isEmpty);

  factory ExtractSignatories.fromJson(Map<String, dynamic> json) {
    return ExtractSignatories(
      projectEngineer: parseString(json['projectEngineer']),
      siteEngineer: parseString(json['siteEngineer']),
      contractor: parseString(json['contractor']),
      accountsManager: parseString(json['accountsManager']),
      projectsManager: parseString(json['projectsManager']),
      regionalManager: parseString(json['regionalManager']),
    );
  }

  Map<String, dynamic> toJson() => {
    'projectEngineer': projectEngineer,
    'siteEngineer': siteEngineer,
    'contractor': contractor,
    'accountsManager': accountsManager,
    'projectsManager': projectsManager,
    'regionalManager': regionalManager,
  };
}

/// Documentary data for the printed extract; never affects the extract amount.
class ExtractPrintDetails {
  const ExtractPrintDetails({
    this.items = const [],
    this.bankDetails = const ExtractBankDetails(),
    this.signatories = const ExtractSignatories(),
  });

  static const int schemaVersion = 1;
  static const int maxItems = 100;

  final List<ExtractPrintItem> items;
  final ExtractBankDetails bankDetails;
  final ExtractSignatories signatories;

  bool get isEmpty =>
      items.isEmpty && bankDetails.isEmpty && signatories.isEmpty;

  factory ExtractPrintDetails.fromJson(Map<String, dynamic> json) {
    return ExtractPrintDetails(
      items: asJsonList(json['items']).map(ExtractPrintItem.fromJson).toList(),
      bankDetails: ExtractBankDetails.fromJson(
        asJsonMap(json['bankDetails']) ?? const {},
      ),
      signatories: ExtractSignatories.fromJson(
        asJsonMap(json['signatories']) ?? const {},
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
    'items': items.map((item) => item.toJson()).toList(),
    'bankDetails': bankDetails.toJson(),
    'signatories': signatories.toJson(),
  };
}

/// The single unconfirmed disbursement voucher already linked to an extract.
class ExtractPendingDraftVoucher {
  const ExtractPendingDraftVoucher({
    required this.id,
    required this.amount,
    required this.paymentMethod,
    required this.voucherDate,
    this.createdBy,
  });

  final int id;
  final String amount;
  final String paymentMethod;
  final String voucherDate;
  final int? createdBy;

  factory ExtractPendingDraftVoucher.fromJson(Map<String, dynamic> json) {
    return ExtractPendingDraftVoucher(
      id: parseInt(json['id']),
      amount: parseMoneyString(json['amount']),
      paymentMethod: parseString(
        json['paymentMethod'] ?? json['payment_method'],
      ),
      voucherDate: parseString(json['voucherDate'] ?? json['voucher_date']),
      createdBy: parseNullableInt(json['createdBy'] ?? json['created_by']),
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
    this.printDetails,
    this.pendingDraftVoucher,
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
  final ExtractPrintDetails? printDetails;
  final ExtractPendingDraftVoucher? pendingDraftVoucher;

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
    final printMap =
        asJsonMap(json['printDetails'] ?? json['print_details']);
    final draftMap = asJsonMap(
      json['pendingDraftVoucher'] ?? json['pending_draft_voucher'],
    );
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
      printDetails: printMap != null
          ? ExtractPrintDetails.fromJson(printMap)
          : null,
      pendingDraftVoucher: draftMap != null
          ? ExtractPendingDraftVoucher.fromJson(draftMap)
          : null,
    );
  }
}
