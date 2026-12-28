import 'auth_models.dart';
import 'json_helpers.dart';

class CashCustodyModel {
  final int? companyId;
  const CashCustodyModel({
    this.companyId,
    required this.id,
    required this.holderUserId,
    required this.name,
    required this.openedOn,
    this.createdAt,
    this.updatedAt,
    this.holder,
  });

  final int id;
  final int holderUserId;
  final String name;
  final String openedOn;
  final String? createdAt;
  final String? updatedAt;
  final UserModel? holder;

  factory CashCustodyModel.fromJson(Map<String, dynamic> json) {
    final holderMap = asJsonMap(json['holder']);
    return CashCustodyModel(
      companyId: parseNullableInt(json['companyId'] ?? json['company_id']),
      id: parseInt(json['id']),
      holderUserId: parseInt(json['holder_user_id'] ?? json['holderUserId']),
      name: parseString(json['name']),
      openedOn: parseString(json['opened_on'] ?? json['openedOn']),
      createdAt: parseNullableString(json['created_at']),
      updatedAt: parseNullableString(json['updated_at']),
      holder: holderMap != null ? UserModel.fromJson(holderMap) : null,
    );
  }
}

class CustodyOverviewModel {
  const CustodyOverviewModel({
    required this.custody,
    required this.currentBalance,
  });

  final CashCustodyModel custody;
  final String currentBalance;

  factory CustodyOverviewModel.fromJson(Map<String, dynamic> json) {
    final custodyMap = asJsonMap(json['custody']) ?? json;
    return CustodyOverviewModel(
      custody: CashCustodyModel.fromJson(custodyMap),
      currentBalance: parseMoneyString(
        json['currentBalance'] ?? json['current_balance'],
      ),
    );
  }
}

class CustodyVoucherSummary {
  const CustodyVoucherSummary({
    required this.id,
    this.voucherNo,
    required this.direction,
    required this.purpose,
    required this.partyName,
  });

  final int id;
  final String? voucherNo;
  final String direction;
  final String purpose;
  final String partyName;

  factory CustodyVoucherSummary.fromJson(Map<String, dynamic> json) {
    return CustodyVoucherSummary(
      id: parseInt(json['id']),
      voucherNo: parseNullableString(json['voucherNo'] ?? json['voucher_no']),
      direction: parseString(json['direction']),
      purpose: parseString(json['purpose']),
      partyName: parseString(json['partyName'] ?? json['party_name']),
    );
  }
}

class CustodyMovementItem {
  const CustodyMovementItem({
    required this.id,
    required this.movementType,
    required this.effectiveDate,
    required this.amount,
    required this.runningBalance,
    this.note,
    this.voucher,
  });

  final int id;
  final String movementType; // opening | inflow | outflow
  final String effectiveDate;
  final String amount;
  final String runningBalance;
  final String? note;
  final CustodyVoucherSummary? voucher;

  factory CustodyMovementItem.fromJson(Map<String, dynamic> json) {
    final voucherMap = asJsonMap(json['voucher']);
    return CustodyMovementItem(
      id: parseInt(json['id']),
      movementType:
          parseString(json['movementType'] ?? json['movement_type']),
      effectiveDate:
          parseString(json['effectiveDate'] ?? json['effective_date']),
      amount: parseMoneyString(json['amount']),
      runningBalance: parseMoneyString(json['runningBalance']),
      note: parseNullableString(json['note']),
      voucher:
          voucherMap != null ? CustodyVoucherSummary.fromJson(voucherMap) : null,
    );
  }
}

class CustodyStatementModel {
  const CustodyStatementModel({
    required this.custody,
    this.fromDate,
    this.toDate,
    required this.openingBalance,
    required this.totalInflows,
    required this.totalOutflows,
    required this.closingBalance,
    required this.movements,
  });

  final CashCustodyModel custody;
  final String? fromDate;
  final String? toDate;
  final String openingBalance;
  final String totalInflows;
  final String totalOutflows;
  final String closingBalance;
  final List<CustodyMovementItem> movements;

  factory CustodyStatementModel.fromJson(Map<String, dynamic> json) {
    final period = asJsonMap(json['period']);
    return CustodyStatementModel(
      custody:
          CashCustodyModel.fromJson(asJsonMap(json['custody']) ?? const {}),
      fromDate: parseNullableString(period?['fromDate']),
      toDate: parseNullableString(period?['toDate']),
      openingBalance: parseMoneyString(json['openingBalance']),
      totalInflows: parseMoneyString(json['totalInflows']),
      totalOutflows: parseMoneyString(json['totalOutflows']),
      closingBalance: parseMoneyString(json['closingBalance']),
      movements: asJsonList(json['movements'])
          .map(CustodyMovementItem.fromJson)
          .toList(),
    );
  }
}
