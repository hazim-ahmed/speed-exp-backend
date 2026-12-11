import 'attachment_models.dart';
import 'auth_models.dart';
import 'bank_models.dart';
import 'json_helpers.dart';
import 'voucher_models.dart';

class ChequeEventModel {
  const ChequeEventModel({
    required this.id,
    required this.chequeId,
    required this.status,
    required this.eventDate,
    this.recordedAt,
    this.recordedById,
    this.note,
    this.recordedBy,
    this.attachments = const [],
  });

  final int id;
  final int chequeId;
  final String status; // issued | delivered | cleared | bounced | cancelled
  final String eventDate;
  final String? recordedAt;
  final int? recordedById;
  final String? note;
  final UserModel? recordedBy;
  final List<AttachmentModel> attachments;

  factory ChequeEventModel.fromJson(Map<String, dynamic> json) {
    final recordedByMap = asJsonMap(json['recordedBy']);
    return ChequeEventModel(
      id: parseInt(json['id']),
      chequeId: parseInt(json['cheque_id'] ?? json['chequeId']),
      status: parseString(json['status']),
      eventDate: parseString(json['event_date'] ?? json['eventDate']),
      recordedAt: parseNullableString(json['recorded_at']),
      recordedById: parseNullableInt(json['recorded_by']),
      note: parseNullableString(json['note']),
      recordedBy:
          recordedByMap != null ? UserModel.fromJson(recordedByMap) : null,
      attachments: asJsonList(json['attachments'])
          .map(AttachmentModel.fromJson)
          .toList(),
    );
  }
}

class ChequeModel {
  const ChequeModel({
    required this.id,
    required this.voucherId,
    required this.bankAccountId,
    required this.chequeNo,
    required this.issuedOn,
    required this.dueOn,
    required this.currentStatus,
    this.amount,
    this.createdAt,
    this.updatedAt,
    this.bankAccount,
    this.voucher,
    this.events = const [],
  });

  final int id;
  final int voucherId;
  final int bankAccountId;
  final String chequeNo;
  final String issuedOn;
  final String dueOn;
  final String currentStatus;
  final String? amount;
  final String? createdAt;
  final String? updatedAt;
  final BankAccountModel? bankAccount;
  final VoucherModel? voucher;
  final List<ChequeEventModel> events;

  /// Effective cheque amount (from direct field if present, otherwise from linked voucher).
  String get effectiveAmount => amount ?? voucher?.amount ?? '0.00';

  factory ChequeModel.fromJson(Map<String, dynamic> json) {
    final bankMap = asJsonMap(json['bankAccount']);
    final voucherMap = asJsonMap(json['voucher']);
    final parsedVoucher =
        voucherMap != null ? VoucherModel.fromJson(voucherMap) : null;
    return ChequeModel(
      id: parseInt(json['id']),
      voucherId: parseInt(json['voucher_id'] ?? json['voucherId']),
      bankAccountId:
          parseInt(json['bank_account_id'] ?? json['bankAccountId']),
      chequeNo: parseString(json['cheque_no'] ?? json['chequeNo']),
      issuedOn: parseString(json['issued_on'] ?? json['issuedOn']),
      dueOn: parseString(json['due_on'] ?? json['dueOn']),
      currentStatus:
          parseString(json['current_status'] ?? json['currentStatus']),
      amount: json['amount'] != null
          ? parseMoneyString(json['amount'])
          : parsedVoucher?.amount,
      createdAt: parseNullableString(json['created_at']),
      updatedAt: parseNullableString(json['updated_at']),
      bankAccount:
          bankMap != null ? BankAccountModel.fromJson(bankMap) : null,
      voucher: parsedVoucher,
      events: asJsonList(json['events'])
          .map(ChequeEventModel.fromJson)
          .toList(),
    );
  }
}

class ChequeActionResult {
  const ChequeActionResult({
    required this.cheque,
    required this.idempotent,
  });

  final ChequeModel cheque;
  final bool idempotent;
}
