import 'cheque_models.dart';
import 'json_helpers.dart';

class DailyJournalPeriod {
  const DailyJournalPeriod({
    required this.fromDate,
    required this.toDate,
  });

  final String fromDate;
  final String toDate;

  factory DailyJournalPeriod.fromJson(Map<String, dynamic> json) {
    return DailyJournalPeriod(
      fromDate: parseString(json['fromDate']),
      toDate: parseString(json['toDate']),
    );
  }
}

class CashCustodySummary {
  const CashCustodySummary({
    required this.openingBalance,
    required this.cashReceiptsTotal,
    required this.cashDisbursementsTotal,
    required this.closingBalance,
  });

  final String openingBalance;
  final String cashReceiptsTotal;
  final String cashDisbursementsTotal;
  final String closingBalance;

  factory CashCustodySummary.fromJson(Map<String, dynamic> json) {
    return CashCustodySummary(
      openingBalance: parseMoneyString(json['openingBalance']),
      cashReceiptsTotal: parseMoneyString(json['cashReceiptsTotal']),
      cashDisbursementsTotal: parseMoneyString(json['cashDisbursementsTotal']),
      closingBalance: parseMoneyString(json['closingBalance']),
    );
  }
}

class JournalVoucherLineItem {
  const JournalVoucherLineItem({
    required this.id,
    required this.amount,
    this.projectId,
    this.contractorAccountId,
    this.description,
  });

  final int id;
  final String amount;
  final int? projectId;
  final int? contractorAccountId;
  final String? description;

  factory JournalVoucherLineItem.fromJson(Map<String, dynamic> json) {
    return JournalVoucherLineItem(
      id: parseInt(json['id']),
      amount: parseMoneyString(json['amount']),
      projectId: parseNullableInt(json['projectId']),
      contractorAccountId: parseNullableInt(json['contractorAccountId']),
      description: parseNullableString(json['description']),
    );
  }
}

class JournalVoucherEntry {
  const JournalVoucherEntry({
    required this.voucherId,
    this.voucherNo,
    required this.voucherDate,
    this.createdAt,
    required this.direction,
    required this.purpose,
    required this.paymentMethod,
    required this.amount,
    required this.partyName,
    this.description,
    this.bankReference,
    this.relatedVoucherId,
    this.lines = const [],
    this.cheque,
  });

  final int voucherId;
  final String? voucherNo;
  final String voucherDate;
  final String? createdAt;
  final String direction;
  final String purpose;
  final String paymentMethod;
  final String amount;
  final String partyName;
  final String? description;
  final String? bankReference;
  final int? relatedVoucherId;
  final List<JournalVoucherLineItem> lines;
  final ChequeModel? cheque;

  factory JournalVoucherEntry.fromJson(Map<String, dynamic> json) {
    final chequeMap = asJsonMap(json['cheque']);
    return JournalVoucherEntry(
      voucherId: parseInt(json['voucherId']),
      voucherNo: parseNullableString(json['voucherNo']),
      voucherDate: parseString(json['voucherDate']),
      createdAt: parseNullableString(json['createdAt']),
      direction: parseString(json['direction']),
      purpose: parseString(json['purpose']),
      paymentMethod: parseString(json['paymentMethod']),
      amount: parseMoneyString(json['amount']),
      partyName: parseString(json['partyName']),
      description: parseNullableString(json['description']),
      bankReference: parseNullableString(json['bankReference']),
      relatedVoucherId: parseNullableInt(json['relatedVoucherId']),
      lines: asJsonList(json['lines'])
          .map(JournalVoucherLineItem.fromJson)
          .toList(),
      cheque: chequeMap != null ? ChequeModel.fromJson(chequeMap) : null,
    );
  }
}

class SettlementBankInfo {
  const SettlementBankInfo({
    required this.id,
    required this.bankName,
    required this.accountLabel,
    required this.accountLast4,
  });

  final int id;
  final String bankName;
  final String accountLabel;
  final String accountLast4;

  factory SettlementBankInfo.fromJson(Map<String, dynamic> json) {
    return SettlementBankInfo(
      id: parseInt(json['id']),
      bankName: parseString(json['bankName']),
      accountLabel: parseString(json['accountLabel']),
      accountLast4: parseString(json['accountLast4']),
    );
  }
}

class SettlementOriginalVoucherInfo {
  const SettlementOriginalVoucherInfo({
    required this.id,
    this.voucherNo,
    required this.voucherDate,
    required this.purpose,
  });

  final int id;
  final String? voucherNo;
  final String voucherDate;
  final String purpose;

  factory SettlementOriginalVoucherInfo.fromJson(Map<String, dynamic> json) {
    return SettlementOriginalVoucherInfo(
      id: parseInt(json['id']),
      voucherNo: parseNullableString(json['voucherNo']),
      voucherDate: parseString(json['voucherDate']),
      purpose: parseString(json['purpose']),
    );
  }
}

class ChequeSettlementItem {
  const ChequeSettlementItem({
    required this.chequeEventId,
    required this.chequeId,
    required this.chequeNo,
    required this.settlementDate,
    required this.amount,
    required this.direction,
    required this.partyName,
    this.bankAccount,
    this.originalVoucher,
  });

  final int chequeEventId;
  final int chequeId;
  final String chequeNo;
  final String settlementDate;
  final String amount;
  final String direction;
  final String partyName;
  final SettlementBankInfo? bankAccount;
  final SettlementOriginalVoucherInfo? originalVoucher;

  factory ChequeSettlementItem.fromJson(Map<String, dynamic> json) {
    final bankMap = asJsonMap(json['bankAccount']);
    final origMap = asJsonMap(json['originalVoucher']);
    return ChequeSettlementItem(
      chequeEventId: parseInt(json['chequeEventId']),
      chequeId: parseInt(json['chequeId']),
      chequeNo: parseString(json['chequeNo']),
      settlementDate: parseString(json['settlementDate']),
      amount: parseMoneyString(json['amount']),
      direction: parseString(json['direction']),
      partyName: parseString(json['partyName']),
      bankAccount:
          bankMap != null ? SettlementBankInfo.fromJson(bankMap) : null,
      originalVoucher: origMap != null
          ? SettlementOriginalVoucherInfo.fromJson(origMap)
          : null,
    );
  }
}

class DailyJournalSections {
  const DailyJournalSections({
    required this.cashMovements,
    required this.bankTransfers,
    required this.cheques,
    required this.chequeSettlements,
  });

  final List<JournalVoucherEntry> cashMovements;
  final List<JournalVoucherEntry> bankTransfers;
  final List<JournalVoucherEntry> cheques;
  final List<ChequeSettlementItem> chequeSettlements;

  factory DailyJournalSections.fromJson(Map<String, dynamic> json) {
    return DailyJournalSections(
      cashMovements: asJsonList(json['cashMovements'])
          .map(JournalVoucherEntry.fromJson)
          .toList(),
      bankTransfers: asJsonList(json['bankTransfers'])
          .map(JournalVoucherEntry.fromJson)
          .toList(),
      cheques: asJsonList(json['cheques'])
          .map(JournalVoucherEntry.fromJson)
          .toList(),
      chequeSettlements: asJsonList(json['chequeSettlements'])
          .map(ChequeSettlementItem.fromJson)
          .toList(),
    );
  }
}

class DailyJournalModel {
  const DailyJournalModel({
    required this.period,
    required this.cashCustodySummary,
    required this.sections,
  });

  final DailyJournalPeriod period;
  final CashCustodySummary cashCustodySummary;
  final DailyJournalSections sections;

  factory DailyJournalModel.fromJson(Map<String, dynamic> json) {
    return DailyJournalModel(
      period: DailyJournalPeriod.fromJson(
        asJsonMap(json['period']) ?? const {},
      ),
      cashCustodySummary: CashCustodySummary.fromJson(
        asJsonMap(json['cashCustodySummary']) ?? const {},
      ),
      sections: DailyJournalSections.fromJson(
        asJsonMap(json['sections']) ?? const {},
      ),
    );
  }
}
