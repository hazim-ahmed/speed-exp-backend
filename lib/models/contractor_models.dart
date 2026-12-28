import 'json_helpers.dart';

class ContractorModel {
  const ContractorModel({
    required this.id,
    required this.name,
    this.phone,
    this.referenceNo,
    required this.isActive,
    this.createdAt,
    this.updatedAt,
  });

  final int id;
  final String name;
  final String? phone;
  final String? referenceNo;
  final bool isActive;
  final String? createdAt;
  final String? updatedAt;

  factory ContractorModel.fromJson(Map<String, dynamic> json) {
    return ContractorModel(
      id: parseInt(json['id']),
      name: parseString(json['name']),
      phone: parseNullableString(json['phone']),
      referenceNo:
          parseNullableString(json['reference_no'] ?? json['referenceNo']),
      isActive: parseBool(json['is_active'] ?? json['isActive'], true),
      createdAt: parseNullableString(json['created_at']),
      updatedAt: parseNullableString(json['updated_at']),
    );
  }
}

class ContractorProjectAccountModel {
  final int? companyId;
  const ContractorProjectAccountModel({
    this.companyId,
    required this.id,
    required this.contractorId,
    required this.projectId,
    this.expenseCategoryId,
    this.agreementMode = 'fixed',
    required this.originalAgreedAmount,
    this.openingPaidAmount = '0.00',
    required this.agreedOn,
    required this.workDescription,
    this.agreementReference,
    required this.status,
    this.createdAt,
    this.updatedAt,
  });

  final int id;
  final int contractorId;
  final int projectId;
  final int? expenseCategoryId;
  final String agreementMode;
  final String originalAgreedAmount;
  final String openingPaidAmount;
  final String agreedOn;
  final String workDescription;
  final String? agreementReference;
  final String status;
  final String? createdAt;
  final String? updatedAt;

  bool get isOpenAgreement => agreementMode == 'open';

  factory ContractorProjectAccountModel.fromJson(Map<String, dynamic> json) {
    return ContractorProjectAccountModel(
      companyId: parseNullableInt(json['companyId'] ?? json['company_id']),
      id: parseInt(json['id']),
      contractorId: parseInt(json['contractor_id'] ?? json['contractorId']),
      projectId: parseInt(json['project_id'] ?? json['projectId']),
      expenseCategoryId: parseNullableInt(
        json['expense_category_id'] ?? json['expenseCategoryId'],
      ),
      agreementMode: parseString(
        json['agreement_mode'] ?? json['agreementMode'],
        'fixed',
      ),
      originalAgreedAmount: parseMoneyString(
        json['original_agreed_amount'] ?? json['originalAgreedAmount'],
      ),
      openingPaidAmount: parseMoneyString(
        json['opening_paid_amount'] ?? json['openingPaidAmount'] ?? '0.00',
      ),
      agreedOn: parseString(json['agreed_on'] ?? json['agreedOn']),
      workDescription:
          parseString(json['work_description'] ?? json['workDescription']),
      agreementReference: parseNullableString(
        json['agreement_reference'] ?? json['agreementReference'],
      ),
      status: parseString(json['status'], 'active'),
      createdAt: parseNullableString(json['created_at']),
      updatedAt: parseNullableString(json['updated_at']),
    );
  }
}

class ContractorAccountAdjustmentModel {
  const ContractorAccountAdjustmentModel({
    required this.id,
    required this.accountId,
    required this.adjustmentType,
    required this.amount,
    required this.effectiveDate,
    required this.reason,
    this.recordedBy,
    this.createdAt,
  });

  final int id;
  final int accountId;
  final String adjustmentType; // increase | decrease
  final String amount;
  final String effectiveDate;
  final String reason;
  final int? recordedBy;
  final String? createdAt;

  factory ContractorAccountAdjustmentModel.fromJson(Map<String, dynamic> json) {
    return ContractorAccountAdjustmentModel(
      id: parseInt(json['id']),
      accountId: parseInt(json['account_id'] ?? json['accountId']),
      adjustmentType:
          parseString(json['adjustment_type'] ?? json['adjustmentType']),
      amount: parseMoneyString(json['amount']),
      effectiveDate:
          parseString(json['effective_date'] ?? json['effectiveDate']),
      reason: parseString(json['reason']),
      recordedBy: parseNullableInt(json['recorded_by']),
      createdAt: parseNullableString(json['created_at']),
    );
  }
}

/// Computed statement returned in `camelCase` by:
/// - `GET /contractor-accounts/:id/statement`
/// - `GET /contractors/:id` (`projectAccounts[]`)
/// - `GET /reports/projects/:id/pnl` (`contractors[]`)
class ContractorAccountStatement {
  final int? companyId;
  const ContractorAccountStatement({
    this.companyId,
    required this.accountId,
    required this.contractorId,
    required this.contractorName,
    required this.projectId,
    required this.costCenterCode,
    required this.projectName,
    this.expenseCategoryId,
    this.expenseCategoryName,
    required this.agreedOn,
    required this.workDescription,
    this.agreementReference,
    required this.status,
    this.agreementMode = 'fixed',
    required this.originalAgreedAmount,
    this.openingPaidAmount = '0.00',
    required this.totalIncreases,
    required this.totalDecreases,
    required this.currentAgreedAmount,
    required this.paidCash,
    required this.paidBankTransfer,
    required this.paidChequesCleared,
    required this.refundedAmount,
    required this.netPaid,
    required this.pendingCheques,
    required this.remainingFromAgreement,
    required this.availableToPay,
    required this.executedWorkAmount,
    required this.dueForExecutedWork,
  });

  final int accountId;
  final int contractorId;
  final String contractorName;
  final int projectId;
  final String costCenterCode;
  final String projectName;
  final int? expenseCategoryId;
  final String? expenseCategoryName;
  final String agreedOn;
  final String workDescription;
  final String? agreementReference;
  final String status;
  final String agreementMode;
  final String originalAgreedAmount;
  final String openingPaidAmount;
  final String totalIncreases;
  final String totalDecreases;
  final String currentAgreedAmount;
  final String paidCash;
  final String paidBankTransfer;
  final String paidChequesCleared;
  final String refundedAmount;
  final String netPaid;
  final String pendingCheques;
  final String remainingFromAgreement;
  final String availableToPay;
  final String executedWorkAmount;
  final String dueForExecutedWork;

  bool get isOpenAgreement => agreementMode == 'open';

  factory ContractorAccountStatement.fromJson(Map<String, dynamic> json) {
    return ContractorAccountStatement(
      companyId: parseNullableInt(json['companyId'] ?? json['company_id']),
      accountId: parseInt(json['accountId']),
      contractorId: parseInt(json['contractorId']),
      contractorName: parseString(json['contractorName']),
      projectId: parseInt(json['projectId']),
      costCenterCode: parseString(json['costCenterCode']),
      projectName: parseString(json['projectName']),
      expenseCategoryId: parseNullableInt(json['expenseCategoryId']),
      expenseCategoryName: parseNullableString(json['expenseCategoryName']),
      agreedOn: parseString(json['agreedOn']),
      workDescription: parseString(json['workDescription']),
      agreementReference: parseNullableString(json['agreementReference']),
      status: parseString(json['status'], 'active'),
      agreementMode: parseString(
        json['agreementMode'] ?? json['agreement_mode'],
        'fixed',
      ),
      originalAgreedAmount: parseMoneyString(json['originalAgreedAmount']),
      openingPaidAmount:
          parseMoneyString(json['openingPaidAmount'] ?? '0.00'),
      totalIncreases: parseMoneyString(json['totalIncreases']),
      totalDecreases: parseMoneyString(json['totalDecreases']),
      currentAgreedAmount: parseMoneyString(json['currentAgreedAmount']),
      paidCash: parseMoneyString(json['paidCash']),
      paidBankTransfer: parseMoneyString(json['paidBankTransfer']),
      paidChequesCleared: parseMoneyString(json['paidChequesCleared']),
      refundedAmount: parseMoneyString(json['refundedAmount']),
      netPaid: parseMoneyString(json['netPaid']),
      pendingCheques: parseMoneyString(json['pendingCheques']),
      remainingFromAgreement: parseMoneyString(json['remainingFromAgreement']),
      availableToPay: parseMoneyString(json['availableToPay']),
      executedWorkAmount: parseMoneyString(json['executedWorkAmount']),
      dueForExecutedWork: parseMoneyString(json['dueForExecutedWork']),
    );
  }
}

class ContractorSummaryModel {
  const ContractorSummaryModel({
    required this.totalAgreedAmount,
    required this.totalExecutedWorkAmount,
    required this.totalNetPaid,
    required this.totalPendingCheques,
    required this.totalRemainingFromAgreement,
    required this.totalAvailableToPay,
    required this.totalDueForExecutedWork,
  });

  final String totalAgreedAmount;
  final String totalExecutedWorkAmount;
  final String totalNetPaid;
  final String totalPendingCheques;
  final String totalRemainingFromAgreement;
  final String totalAvailableToPay;
  final String totalDueForExecutedWork;

  factory ContractorSummaryModel.fromJson(Map<String, dynamic> json) {
    return ContractorSummaryModel(
      totalAgreedAmount: parseMoneyString(json['totalAgreedAmount']),
      totalExecutedWorkAmount: parseMoneyString(json['totalExecutedWorkAmount']),
      totalNetPaid: parseMoneyString(json['totalNetPaid']),
      totalPendingCheques: parseMoneyString(json['totalPendingCheques']),
      totalRemainingFromAgreement:
          parseMoneyString(json['totalRemainingFromAgreement']),
      totalAvailableToPay: parseMoneyString(json['totalAvailableToPay']),
      totalDueForExecutedWork:
          parseMoneyString(json['totalDueForExecutedWork']),
    );
  }
}

class ContractorDetailModel {
  const ContractorDetailModel({
    required this.contractor,
    required this.projectAccounts,
    required this.summary,
  });

  final ContractorModel contractor;
  final List<ContractorAccountStatement> projectAccounts;
  final ContractorSummaryModel summary;

  factory ContractorDetailModel.fromJson(Map<String, dynamic> json) {
    return ContractorDetailModel(
      contractor:
          ContractorModel.fromJson(asJsonMap(json['contractor']) ?? const {}),
      projectAccounts: asJsonList(json['projectAccounts'])
          .map(ContractorAccountStatement.fromJson)
          .toList(),
      summary: ContractorSummaryModel.fromJson(
        asJsonMap(json['summary']) ?? const {},
      ),
    );
  }
}

class AdjustmentResult {
  const AdjustmentResult({
    required this.adjustment,
    required this.statement,
  });

  final ContractorAccountAdjustmentModel adjustment;
  final ContractorAccountStatement statement;

  factory AdjustmentResult.fromJson(Map<String, dynamic> json) {
    return AdjustmentResult(
      adjustment: ContractorAccountAdjustmentModel.fromJson(
        asJsonMap(json['adjustment']) ?? const {},
      ),
      statement: ContractorAccountStatement.fromJson(
        asJsonMap(json['statement']) ?? const {},
      ),
    );
  }
}
