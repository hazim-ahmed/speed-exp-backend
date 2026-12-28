import 'attachment_models.dart';
import 'custody_models.dart';
import 'json_helpers.dart';

class BankAccountModel {
  final int? companyId;
  const BankAccountModel({
    this.companyId,
    required this.id,
    required this.bankName,
    required this.accountLabel,
    required this.accountLast4,
    required this.openedOn,
    required this.isActive,
    this.currentBalance,
    this.createdAt,
    this.updatedAt,
  });

  final int id;
  final String bankName;
  final String accountLabel;
  final String accountLast4;
  final String openedOn;
  final bool isActive;
  final String? currentBalance;
  final String? createdAt;
  final String? updatedAt;

  String get displayName => '$bankName - $accountLabel (****$accountLast4)';

  factory BankAccountModel.fromJson(Map<String, dynamic> json) {
    return BankAccountModel(
      companyId: parseNullableInt(json['companyId'] ?? json['company_id']),
      id: parseInt(json['id']),
      bankName: parseString(json['bank_name'] ?? json['bankName']),
      accountLabel: parseString(json['account_label'] ?? json['accountLabel']),
      accountLast4: parseString(json['account_last4'] ?? json['accountLast4']),
      openedOn: parseString(json['opened_on'] ?? json['openedOn']),
      isActive: parseBool(json['is_active'] ?? json['isActive'], true),
      currentBalance: json['currentBalance'] != null
          ? parseMoneyString(json['currentBalance'])
          : null,
      createdAt: parseNullableString(json['created_at']),
      updatedAt: parseNullableString(json['updated_at']),
    );
  }
}

class BankCreateResult {
  const BankCreateResult({
    required this.bankAccount,
    required this.currentBalance,
  });

  final BankAccountModel bankAccount;
  final String currentBalance;

  factory BankCreateResult.fromJson(Map<String, dynamic> json) {
    return BankCreateResult(
      bankAccount: BankAccountModel.fromJson(
        asJsonMap(json['bankAccount']) ?? const {},
      ),
      currentBalance: parseMoneyString(json['currentBalance']),
    );
  }
}

class BankChequeEventSummary {
  const BankChequeEventSummary({
    required this.id,
    required this.status,
    required this.eventDate,
  });

  final int id;
  final String status;
  final String eventDate;

  factory BankChequeEventSummary.fromJson(Map<String, dynamic> json) {
    return BankChequeEventSummary(
      id: parseInt(json['id']),
      status: parseString(json['status']),
      eventDate: parseString(json['eventDate'] ?? json['event_date']),
    );
  }
}

class BankTransactionItem {
  const BankTransactionItem({
    required this.id,
    required this.transactionType,
    required this.direction,
    required this.amount,
    required this.effectiveDate,
    this.bankReference,
    this.note,
    required this.runningBalance,
    this.voucher,
    this.chequeEvent,
    this.attachments = const [],
  });

  final int id;
  final String transactionType;
  final String direction; // inflow | outflow
  final String amount;
  final String effectiveDate;
  final String? bankReference;
  final String? note;
  final String runningBalance;
  final CustodyVoucherSummary? voucher;
  final BankChequeEventSummary? chequeEvent;
  final List<AttachmentModel> attachments;

  factory BankTransactionItem.fromJson(Map<String, dynamic> json) {
    final voucherMap = asJsonMap(json['voucher']);
    final chequeEventMap = asJsonMap(json['chequeEvent']);
    return BankTransactionItem(
      id: parseInt(json['id']),
      transactionType:
          parseString(json['transactionType'] ?? json['transaction_type']),
      direction: parseString(json['direction']),
      amount: parseMoneyString(json['amount']),
      effectiveDate:
          parseString(json['effectiveDate'] ?? json['effective_date']),
      bankReference:
          parseNullableString(json['bankReference'] ?? json['bank_reference']),
      note: parseNullableString(json['note']),
      runningBalance: parseMoneyString(json['runningBalance']),
      voucher:
          voucherMap != null ? CustodyVoucherSummary.fromJson(voucherMap) : null,
      chequeEvent: chequeEventMap != null
          ? BankChequeEventSummary.fromJson(chequeEventMap)
          : null,
      attachments: asJsonList(json['attachments'])
          .map(AttachmentModel.fromJson)
          .toList(),
    );
  }
}

class BankStatementModel {
  const BankStatementModel({
    required this.bankAccount,
    this.fromDate,
    this.toDate,
    required this.openingBalance,
    required this.totalInflows,
    required this.totalOutflows,
    required this.closingBalance,
    required this.transactions,
  });

  final BankAccountModel bankAccount;
  final String? fromDate;
  final String? toDate;
  final String openingBalance;
  final String totalInflows;
  final String totalOutflows;
  final String closingBalance;
  final List<BankTransactionItem> transactions;

  factory BankStatementModel.fromJson(Map<String, dynamic> json) {
    final period = asJsonMap(json['period']);
    return BankStatementModel(
      bankAccount: BankAccountModel.fromJson(
        asJsonMap(json['bankAccount']) ?? const {},
      ),
      fromDate: parseNullableString(period?['fromDate']),
      toDate: parseNullableString(period?['toDate']),
      openingBalance: parseMoneyString(json['openingBalance']),
      totalInflows: parseMoneyString(json['totalInflows']),
      totalOutflows: parseMoneyString(json['totalOutflows']),
      closingBalance: parseMoneyString(json['closingBalance']),
      transactions: asJsonList(json['transactions'])
          .map(BankTransactionItem.fromJson)
          .toList(),
    );
  }
}
