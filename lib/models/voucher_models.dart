import 'attachment_models.dart';
import 'auth_models.dart';
import 'bank_models.dart';
import 'cheque_models.dart';
import 'contractor_models.dart';
import 'json_helpers.dart';
import 'project_models.dart';

class VoucherLineModel {
  const VoucherLineModel({
    required this.id,
    required this.voucherId,
    required this.amount,
    this.projectId,
    this.contractorAccountId,
    this.extractId,
    this.expenseCategoryId,
    this.revenueEntryId,
    this.costEntryId,
    this.relatedLineId,
    this.description,
    this.project,
    this.contractorAccount,
    this.expenseCategory,
  });

  final int id;
  final int voucherId;
  final String amount;
  final int? projectId;
  final int? contractorAccountId;
  final int? extractId;
  final int? expenseCategoryId;
  final int? revenueEntryId;
  final int? costEntryId;
  final int? relatedLineId;
  final String? description;
  final ProjectModel? project;
  final ContractorProjectAccountModel? contractorAccount;
  final ExpenseCategoryModel? expenseCategory;

  factory VoucherLineModel.fromJson(Map<String, dynamic> json) {
    final projectMap = asJsonMap(json['project']);
    final accMap = asJsonMap(json['contractorAccount']);
    final catMap = asJsonMap(json['expenseCategory']);
    return VoucherLineModel(
      id: parseInt(json['id']),
      voucherId: parseInt(json['voucher_id'] ?? json['voucherId']),
      amount: parseMoneyString(json['amount']),
      projectId: parseNullableInt(json['project_id'] ?? json['projectId']),
      contractorAccountId: parseNullableInt(
        json['contractor_account_id'] ?? json['contractorAccountId'],
      ),
      extractId: parseNullableInt(json['extract_id'] ?? json['extractId']),
      expenseCategoryId: parseNullableInt(
        json['expense_category_id'] ?? json['expenseCategoryId'],
      ),
      revenueEntryId: parseNullableInt(
        json['revenue_entry_id'] ?? json['revenueEntryId'],
      ),
      costEntryId:
          parseNullableInt(json['cost_entry_id'] ?? json['costEntryId']),
      relatedLineId:
          parseNullableInt(json['related_line_id'] ?? json['relatedLineId']),
      description: parseNullableString(json['description']),
      project: projectMap != null ? ProjectModel.fromJson(projectMap) : null,
      contractorAccount: accMap != null
          ? ContractorProjectAccountModel.fromJson(accMap)
          : null,
      expenseCategory:
          catMap != null ? ExpenseCategoryModel.fromJson(catMap) : null,
    );
  }
}

class VoucherModel {
  final int? companyId;
  const VoucherModel({
    this.companyId,
    required this.id,
    this.voucherNo,
    required this.status,
    required this.direction,
    required this.purpose,
    required this.paymentMethod,
    required this.amount,
    required this.voucherDate,
    required this.partyName,
    this.description,
    this.relatedVoucherId,
    this.bankAccountId,
    this.bankReference,
    this.bankExecutionDate,
    this.draftChequeNo,
    this.draftChequeIssuedOn,
    this.draftChequeDueOn,
    this.extractOverrideReason,
    this.createdBy,
    this.createdAt,
    this.confirmedBy,
    this.confirmedAt,
    this.lines = const [],
    this.bankAccount,
    this.cheque,
    this.attachments = const [],
    this.creator,
    this.confirmer,
  });

  final int id;
  final String? voucherNo;
  final String status; // draft | confirmed | cancelled
  final String direction; // receipt | disbursement
  final String purpose;
  final String paymentMethod; // cash | bank_transfer | cheque
  final String amount;
  final String voucherDate;
  final String partyName;
  final String? description;
  final int? relatedVoucherId;
  final int? bankAccountId;
  final String? bankReference;
  final String? bankExecutionDate;
  final String? draftChequeNo;
  final String? draftChequeIssuedOn;
  final String? draftChequeDueOn;
  final String? extractOverrideReason;
  final int? createdBy;
  final String? createdAt;
  final int? confirmedBy;
  final String? confirmedAt;
  final List<VoucherLineModel> lines;
  final BankAccountModel? bankAccount;
  final ChequeModel? cheque;
  final List<AttachmentModel> attachments;
  final UserModel? creator;
  final UserModel? confirmer;

  bool get isDraft => status == 'draft';
  bool get isConfirmed => status == 'confirmed';
  bool get isCancelled => status == 'cancelled';
  bool get isCash => paymentMethod == 'cash';

  factory VoucherModel.fromJson(Map<String, dynamic> json) {
    final bankMap = asJsonMap(json['bankAccount']);
    final chequeMap = asJsonMap(json['cheque']);
    final creatorMap = asJsonMap(json['creator']);
    final confirmerMap = asJsonMap(json['confirmer']);
    return VoucherModel(
      companyId: parseNullableInt(json['companyId'] ?? json['company_id']),
      id: parseInt(json['id']),
      voucherNo: parseNullableString(json['voucher_no'] ?? json['voucherNo']),
      status: parseString(json['status'], 'draft'),
      direction: parseString(json['direction']),
      purpose: parseString(json['purpose']),
      paymentMethod:
          parseString(json['payment_method'] ?? json['paymentMethod']),
      amount: parseMoneyString(json['amount']),
      voucherDate: parseString(json['voucher_date'] ?? json['voucherDate']),
      partyName: parseString(json['party_name'] ?? json['partyName']),
      description: parseNullableString(json['description']),
      relatedVoucherId: parseNullableInt(
        json['related_voucher_id'] ?? json['relatedVoucherId'],
      ),
      bankAccountId: parseNullableInt(
        json['bank_account_id'] ?? json['bankAccountId'],
      ),
      bankReference:
          parseNullableString(json['bank_reference'] ?? json['bankReference']),
      bankExecutionDate: parseNullableString(
        json['bank_execution_date'] ?? json['bankExecutionDate'],
      ),
      draftChequeNo: parseNullableString(json['draft_cheque_no']),
      draftChequeIssuedOn: parseNullableString(json['draft_cheque_issued_on']),
      draftChequeDueOn: parseNullableString(json['draft_cheque_due_on']),
      extractOverrideReason: parseNullableString(
        json['extractOverrideReason'] ?? json['extract_override_reason'],
      ),
      createdBy: parseNullableInt(json['created_by']),
      createdAt: parseNullableString(json['created_at']),
      confirmedBy: parseNullableInt(json['confirmed_by']),
      confirmedAt:
          parseNullableString(json['confirmed_at'] ?? json['confirmedAt']),
      lines: asJsonList(json['lines'])
          .map(VoucherLineModel.fromJson)
          .toList(),
      bankAccount:
          bankMap != null ? BankAccountModel.fromJson(bankMap) : null,
      cheque: chequeMap != null ? ChequeModel.fromJson(chequeMap) : null,
      attachments: asJsonList(json['attachments'])
          .map(AttachmentModel.fromJson)
          .toList(),
      creator: creatorMap != null ? UserModel.fromJson(creatorMap) : null,
      confirmer:
          confirmerMap != null ? UserModel.fromJson(confirmerMap) : null,
    );
  }
}

// --- Request Input DTOs (camelCase as expected by backend) ---

class VoucherLineInput {
  const VoucherLineInput({
    required this.amount,
    this.projectId,
    this.contractorAccountId,
    this.extractId,
    this.expenseCategoryId,
    this.revenueEntryId,
    this.costEntryId,
    this.relatedLineId,
    this.description,
  });

  final String amount;
  final int? projectId;
  final int? contractorAccountId;
  final int? extractId;
  final int? expenseCategoryId;
  final int? revenueEntryId;
  final int? costEntryId;
  final int? relatedLineId;
  final String? description;

  Map<String, dynamic> toJson() {
    return {
      'amount': amount,
      if (projectId != null) 'projectId': projectId,
      if (contractorAccountId != null)
        'contractorAccountId': contractorAccountId,
      if (extractId != null) 'extractId': extractId,
      if (expenseCategoryId != null) 'expenseCategoryId': expenseCategoryId,
      if (revenueEntryId != null) 'revenueEntryId': revenueEntryId,
      if (costEntryId != null) 'costEntryId': costEntryId,
      if (relatedLineId != null) 'relatedLineId': relatedLineId,
      if (description != null && description!.trim().isNotEmpty)
        'description': description!.trim(),
    };
  }
}

class ChequeInput {
  const ChequeInput({
    this.bankAccountId,
    required this.chequeNo,
    required this.issuedOn,
    required this.dueOn,
  });

  final int? bankAccountId;
  final String chequeNo;
  final String issuedOn;
  final String dueOn;

  Map<String, dynamic> toJson() {
    return {
      if (bankAccountId != null) 'bankAccountId': bankAccountId,
      'chequeNo': chequeNo,
      'issuedOn': issuedOn,
      'dueOn': dueOn,
    };
  }
}

class CreateVoucherInput {
  const CreateVoucherInput({
    required this.direction,
    required this.purpose,
    required this.paymentMethod,
    required this.amount,
    required this.voucherDate,
    required this.partyName,
    this.description,
    this.relatedVoucherId,
    this.bankAccountId,
    this.bankReference,
    this.bankExecutionDate,
    this.cheque,
    this.extractOverrideReason,
    required this.lines,
  });

  final String direction;
  final String purpose;
  final String paymentMethod;
  final String amount;
  final String voucherDate;
  final String partyName;
  final String? description;
  final int? relatedVoucherId;
  final int? bankAccountId;
  final String? bankReference;
  final String? bankExecutionDate;
  final ChequeInput? cheque;
  final String? extractOverrideReason;
  final List<VoucherLineInput> lines;

  Map<String, dynamic> toJson() {
    return {
      'direction': direction,
      'purpose': purpose,
      'paymentMethod': paymentMethod,
      'amount': amount,
      'voucherDate': voucherDate,
      'partyName': partyName,
      if (description != null && description!.trim().isNotEmpty)
        'description': description!.trim(),
      if (relatedVoucherId != null) 'relatedVoucherId': relatedVoucherId,
      if (bankAccountId != null) 'bankAccountId': bankAccountId,
      if (bankReference != null && bankReference!.trim().isNotEmpty)
        'bankReference': bankReference!.trim(),
      if (bankExecutionDate != null && bankExecutionDate!.trim().isNotEmpty)
        'bankExecutionDate': bankExecutionDate!.trim(),
      if (cheque != null) 'cheque': cheque!.toJson(),
      if (extractOverrideReason != null &&
          extractOverrideReason!.trim().isNotEmpty)
        'extractOverrideReason': extractOverrideReason!.trim(),
      'lines': lines.map((l) => l.toJson()).toList(),
    };
  }
}

class ConfirmVoucherInput {
  const ConfirmVoucherInput({
    this.bankAccountId,
    this.bankReference,
    this.bankExecutionDate,
    this.cheque,
  });

  final int? bankAccountId;
  final String? bankReference;
  final String? bankExecutionDate;
  final ChequeInput? cheque;

  Map<String, dynamic> toJson() {
    return {
      if (bankAccountId != null) 'bankAccountId': bankAccountId,
      if (bankReference != null && bankReference!.trim().isNotEmpty)
        'bankReference': bankReference!.trim(),
      if (bankExecutionDate != null && bankExecutionDate!.trim().isNotEmpty)
        'bankExecutionDate': bankExecutionDate!.trim(),
      if (cheque != null) 'cheque': cheque!.toJson(),
    };
  }
}

class ConfirmVoucherResult {
  const ConfirmVoucherResult({
    required this.voucher,
    required this.idempotent,
  });

  final VoucherModel voucher;
  final bool idempotent;
}

class CorrectVoucherLineInput {
  const CorrectVoucherLineInput({
    required this.relatedLineId,
    required this.amount,
    this.description,
  });

  final int relatedLineId;
  final String amount;
  final String? description;

  Map<String, dynamic> toJson() {
    return {
      'relatedLineId': relatedLineId,
      'amount': amount,
      if (description != null && description!.trim().isNotEmpty)
        'description': description!.trim(),
    };
  }
}

class CorrectVoucherInput {
  const CorrectVoucherInput({
    this.paymentMethod,
    required this.voucherDate,
    required this.reason,
    this.partyName,
    this.description,
    this.bankAccountId,
    this.bankReference,
    this.bankExecutionDate,
    required this.lines,
  });

  final String? paymentMethod; // cash | bank_transfer
  final String voucherDate;
  final String reason;
  final String? partyName;
  final String? description;
  final int? bankAccountId;
  final String? bankReference;
  final String? bankExecutionDate;
  final List<CorrectVoucherLineInput> lines;

  Map<String, dynamic> toJson() {
    return {
      if (paymentMethod != null) 'paymentMethod': paymentMethod,
      'voucherDate': voucherDate,
      'reason': reason,
      if (partyName != null && partyName!.trim().isNotEmpty)
        'partyName': partyName!.trim(),
      if (description != null && description!.trim().isNotEmpty)
        'description': description!.trim(),
      if (bankAccountId != null) 'bankAccountId': bankAccountId,
      if (bankReference != null && bankReference!.trim().isNotEmpty)
        'bankReference': bankReference!.trim(),
      if (bankExecutionDate != null && bankExecutionDate!.trim().isNotEmpty)
        'bankExecutionDate': bankExecutionDate!.trim(),
      'lines': lines.map((l) => l.toJson()).toList(),
    };
  }
}

class CorrectVoucherResult {
  const CorrectVoucherResult({
    required this.correctionVoucher,
    required this.confirmed,
  });

  final VoucherModel correctionVoucher;
  final bool confirmed;

  factory CorrectVoucherResult.fromJson(Map<String, dynamic> json) {
    return CorrectVoucherResult(
      correctionVoucher: VoucherModel.fromJson(
        asJsonMap(json['correctionVoucher']) ?? const {},
      ),
      confirmed: parseBool(json['confirmed']),
    );
  }
}
