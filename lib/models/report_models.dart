import 'contractor_models.dart';
import 'json_helpers.dart';

class ProjectPnlProjectInfo {
  const ProjectPnlProjectInfo({
    required this.id,
    required this.costCenterCode,
    required this.name,
    required this.status,
  });

  final int id;
  final String costCenterCode;
  final String name;
  final String status;

  factory ProjectPnlProjectInfo.fromJson(Map<String, dynamic> json) {
    return ProjectPnlProjectInfo(
      id: parseInt(json['id']),
      costCenterCode: parseString(json['costCenterCode']),
      name: parseString(json['name']),
      status: parseString(json['status'], 'active'),
    );
  }
}

class ProfitAndLossSummary {
  const ProfitAndLossSummary({
    required this.netRecognizedRevenue,
    required this.contractorWorkCost,
    required this.directExpenseCost,
    required this.totalRecognizedCosts,
    required this.projectResult,
    required this.resultType,
  });

  final String netRecognizedRevenue;
  final String contractorWorkCost;
  final String directExpenseCost;
  final String totalRecognizedCosts;
  final String projectResult;
  final String resultType; // profit | loss | breakeven

  factory ProfitAndLossSummary.fromJson(Map<String, dynamic> json) {
    return ProfitAndLossSummary(
      netRecognizedRevenue: parseMoneyString(json['netRecognizedRevenue']),
      contractorWorkCost: parseMoneyString(json['contractorWorkCost']),
      directExpenseCost: parseMoneyString(json['directExpenseCost']),
      totalRecognizedCosts: parseMoneyString(json['totalRecognizedCosts']),
      projectResult: parseMoneyString(json['projectResult']),
      resultType: parseString(json['resultType'], 'breakeven'),
    );
  }
}

class CashFlowSummary {
  const CashFlowSummary({
    required this.totalCollected,
    required this.remainingToCollect,
    required this.pendingClientCheques,
    required this.totalContractorsPaid,
    required this.totalDirectExpensesPaid,
    required this.totalPaid,
    required this.totalPendingCheques,
    required this.totalContractorsRemainingFromAgreement,
    required this.totalContractorsDueForExecutedWork,
  });

  final String totalCollected;
  final String remainingToCollect;
  final String pendingClientCheques;
  final String totalContractorsPaid;
  final String totalDirectExpensesPaid;
  final String totalPaid;
  final String totalPendingCheques;
  final String totalContractorsRemainingFromAgreement;
  final String totalContractorsDueForExecutedWork;

  factory CashFlowSummary.fromJson(Map<String, dynamic> json) {
    return CashFlowSummary(
      totalCollected: parseMoneyString(json['totalCollected']),
      remainingToCollect: parseMoneyString(json['remainingToCollect']),
      pendingClientCheques: parseMoneyString(json['pendingClientCheques']),
      totalContractorsPaid: parseMoneyString(json['totalContractorsPaid']),
      totalDirectExpensesPaid: parseMoneyString(
        json['totalDirectExpensesPaid'],
      ),
      totalPaid: parseMoneyString(json['totalPaid']),
      totalPendingCheques: parseMoneyString(json['totalPendingCheques']),
      totalContractorsRemainingFromAgreement: parseMoneyString(
        json['totalContractorsRemainingFromAgreement'],
      ),
      totalContractorsDueForExecutedWork: parseMoneyString(
        json['totalContractorsDueForExecutedWork'],
      ),
    );
  }
}

class ProjectCategoryBreakdown {
  const ProjectCategoryBreakdown({
    this.expenseCategoryId,
    required this.expenseCategoryName,
    this.contractedAmount = '0.00',
    this.recognizedCost = '0.00',
    this.directPaidAmount = '0.00',
    this.contractorsPaidAmount = '0.00',
    this.paidAmount = '0.00',
    this.pendingCheques = '0.00',
    this.openDisbursementOrders = '0.00',
    this.pendingCommitments = '0.00',
    this.unpaidIncurred = '0.00',
    this.remainingContractAmount = '0.00',
    this.shareOfPaidPercent = '0.00',
    this.contractorsCount = 0,
  });

  final int? expenseCategoryId;
  final String expenseCategoryName;
  final String contractedAmount;
  final String directPaidAmount;
  final String contractorsPaidAmount;
  final String openDisbursementOrders;
  final String pendingCommitments;
  final String unpaidIncurred;
  final String remainingContractAmount;
  final String shareOfPaidPercent;
  final int contractorsCount;
  final String recognizedCost;
  final String paidAmount;
  final String pendingCheques;

  factory ProjectCategoryBreakdown.fromJson(Map<String, dynamic> json) {
    return ProjectCategoryBreakdown(
      expenseCategoryId: parseNullableInt(json['expenseCategoryId']),
      expenseCategoryName: parseString(json['expenseCategoryName'], 'غير مصنف'),
      recognizedCost: parseMoneyString(json['recognizedCost']),
      contractedAmount: parseMoneyString(json['contractedAmount']),
      directPaidAmount: parseMoneyString(json['directPaidAmount']),
      contractorsPaidAmount: parseMoneyString(json['contractorsPaidAmount']),
      openDisbursementOrders: parseMoneyString(json['openDisbursementOrders']),
      pendingCommitments: parseMoneyString(json['pendingCommitments']),
      unpaidIncurred: parseMoneyString(json['unpaidIncurred']),
      remainingContractAmount: parseMoneyString(
        json['remainingContractAmount'],
      ),
      shareOfPaidPercent: parseMoneyString(json['shareOfPaidPercent']),
      contractorsCount: parseInt(json['contractorsCount']),
      paidAmount: parseMoneyString(json['paidAmount']),
      pendingCheques: parseMoneyString(json['pendingCheques']),
    );
  }
}

class CategoryExtractItem {
  const CategoryExtractItem({
    required this.id,
    required this.extractNo,
    required this.extractDate,
    required this.contractorName,
    required this.workSummary,
    required this.amount,
    required this.paidAmount,
    required this.status,
  });
  final int id;
  final String extractNo,
      extractDate,
      contractorName,
      workSummary,
      amount,
      paidAmount,
      status;
  factory CategoryExtractItem.fromJson(Map<String, dynamic> json) =>
      CategoryExtractItem(
        id: parseInt(json['id']),
        extractNo: parseString(json['extractNo']),
        extractDate: parseString(json['extractDate']),
        contractorName: parseString(json['contractorName']),
        workSummary: parseString(json['workSummary']),
        amount: parseMoneyString(json['amount']),
        paidAmount: parseMoneyString(json['paidAmount']),
        status: parseString(json['status']),
      );
}

class CategoryVoucherLineItem {
  const CategoryVoucherLineItem({
    required this.voucherId,
    required this.lineId,
    required this.voucherNo,
    required this.voucherDate,
    required this.direction,
    required this.purpose,
    required this.paymentMethod,
    this.partyName,
    required this.description,
    required this.amount,
    required this.moneyStatus,
  });
  final int voucherId, lineId;
  final String voucherNo,
      voucherDate,
      direction,
      purpose,
      paymentMethod,
      description,
      amount,
      moneyStatus;
  final String? partyName;
  factory CategoryVoucherLineItem.fromJson(Map<String, dynamic> json) =>
      CategoryVoucherLineItem(
        voucherId: parseInt(json['voucherId']),
        lineId: parseInt(json['lineId']),
        voucherNo: parseString(json['voucherNo']),
        voucherDate: parseString(json['voucherDate']),
        direction: parseString(json['direction']),
        purpose: parseString(json['purpose']),
        paymentMethod: parseString(json['paymentMethod']),
        partyName: parseNullableString(json['partyName']),
        description: parseString(json['description']),
        amount: parseMoneyString(json['amount']),
        moneyStatus: parseString(json['moneyStatus']),
      );
}

class CategoryCostEntryItem {
  const CategoryCostEntryItem({
    required this.id,
    required this.costType,
    required this.effectiveDate,
    this.referenceNo,
    required this.description,
    required this.amount,
    this.extractId,
  });
  final int id;
  final String costType, effectiveDate, description, amount;
  final String? referenceNo;
  final int? extractId;
  factory CategoryCostEntryItem.fromJson(Map<String, dynamic> json) =>
      CategoryCostEntryItem(
        id: parseInt(json['id']),
        costType: parseString(json['costType']),
        effectiveDate: parseString(json['effectiveDate']),
        referenceNo: parseNullableString(json['referenceNo']),
        description: parseString(json['description']),
        amount: parseMoneyString(json['amount']),
        extractId: parseNullableInt(json['extractId']),
      );
}

class CategoryDisbursementOrderItem {
  const CategoryDisbursementOrderItem({
    required this.id,
    required this.orderNo,
    required this.orderDate,
    required this.beneficiaryName,
    required this.purposeSummary,
    required this.amount,
    required this.paidAmount,
    required this.remainingAmount,
    required this.status,
  });
  final int id;
  final String orderNo,
      orderDate,
      beneficiaryName,
      purposeSummary,
      amount,
      paidAmount,
      remainingAmount,
      status;
  factory CategoryDisbursementOrderItem.fromJson(Map<String, dynamic> json) =>
      CategoryDisbursementOrderItem(
        id: parseInt(json['id']),
        orderNo: parseString(json['orderNo']),
        orderDate: parseString(json['orderDate']),
        beneficiaryName: parseString(json['beneficiaryName']),
        purposeSummary: parseString(json['purposeSummary']),
        amount: parseMoneyString(json['amount']),
        paidAmount: parseMoneyString(json['paidAmount']),
        remainingAmount: parseMoneyString(json['remainingAmount']),
        status: parseString(json['status']),
      );
}

class ProjectCategoryDetailReport {
  const ProjectCategoryDetailReport({
    required this.project,
    this.asOfDate,
    required this.category,
    this.contractorAccounts = const [],
    this.extracts = const [],
    this.vouchers = const [],
    this.costEntries = const [],
    this.disbursementOrders = const [],
  });
  final ProjectPnlProjectInfo project;
  final String? asOfDate;
  final ProjectCategoryBreakdown category;
  final List<ContractorAccountStatement> contractorAccounts;
  final List<CategoryExtractItem> extracts;
  final List<CategoryVoucherLineItem> vouchers;
  final List<CategoryCostEntryItem> costEntries;
  final List<CategoryDisbursementOrderItem> disbursementOrders;
  factory ProjectCategoryDetailReport.fromJson(Map<String, dynamic> json) =>
      ProjectCategoryDetailReport(
        project: ProjectPnlProjectInfo.fromJson(
          asJsonMap(json['project']) ?? const {},
        ),
        asOfDate: parseNullableString(json['asOfDate']),
        category: ProjectCategoryBreakdown.fromJson(
          asJsonMap(json['category']) ?? const {},
        ),
        contractorAccounts: asJsonList(json['contractorAccounts'])
            .map(ContractorAccountStatement.fromJson)
            .toList(),
        extracts: asJsonList(json['extracts'])
            .map(CategoryExtractItem.fromJson)
            .toList(),
        vouchers: asJsonList(json['vouchers'])
            .map(CategoryVoucherLineItem.fromJson)
            .toList(),
        costEntries: asJsonList(json['costEntries'])
            .map(CategoryCostEntryItem.fromJson)
            .toList(),
        disbursementOrders: asJsonList(json['disbursementOrders'])
            .map(CategoryDisbursementOrderItem.fromJson)
            .toList(),
      );
}

class ProjectPnlReport {
  const ProjectPnlReport({
    required this.project,
    this.asOfDate,
    required this.profitAndLoss,
    required this.cashFlowSummary,
    required this.contractors,
    this.categoryBreakdown = const [],
  });

  final ProjectPnlProjectInfo project;
  final String? asOfDate;
  final ProfitAndLossSummary profitAndLoss;
  final CashFlowSummary cashFlowSummary;
  final List<ContractorAccountStatement> contractors;
  final List<ProjectCategoryBreakdown> categoryBreakdown;

  factory ProjectPnlReport.fromJson(Map<String, dynamic> json) {
    return ProjectPnlReport(
      project: ProjectPnlProjectInfo.fromJson(
        asJsonMap(json['project']) ?? const {},
      ),
      asOfDate: parseNullableString(json['asOfDate']),
      profitAndLoss: ProfitAndLossSummary.fromJson(
        asJsonMap(json['profitAndLoss']) ?? const {},
      ),
      cashFlowSummary: CashFlowSummary.fromJson(
        asJsonMap(json['cashFlowSummary']) ?? const {},
      ),
      contractors: asJsonList(json['contractors'])
          .map(ContractorAccountStatement.fromJson)
          .toList(),
      categoryBreakdown: asJsonList(json['categoryBreakdown'])
          .map(ProjectCategoryBreakdown.fromJson)
          .toList(),
    );
  }
}

class TreasurySummaryModel {
  const TreasurySummaryModel({
    required this.balance,
    required this.totalInflow,
    required this.totalOutflow,
  });

  final String balance;
  final String totalInflow;
  final String totalOutflow;

  factory TreasurySummaryModel.fromJson(Map<String, dynamic> json) {
    return TreasurySummaryModel(
      balance: parseMoneyString(json['balance'] ?? json['currentBalance']),
      totalInflow: parseMoneyString(
        json['totalInflow'] ?? json['totalInflows'],
      ),
      totalOutflow: parseMoneyString(
        json['totalOutflow'] ?? json['totalOutflows'],
      ),
    );
  }
}

class SupervisorCustodySummaryModel {
  const SupervisorCustodySummaryModel({
    this.userId,
    required this.name,
    required this.loginName,
    required this.role,
    this.supervisorCode,
    this.custodyName,
    required this.currentBalance,
    required this.totalSpent,
    required this.totalFunded,
  });

  final int? userId;
  final String name;
  final String loginName;
  final String role;
  final String? supervisorCode;
  final String? custodyName;
  final String currentBalance;
  final String totalSpent;
  final String totalFunded;

  factory SupervisorCustodySummaryModel.fromJson(Map<String, dynamic> json) {
    return SupervisorCustodySummaryModel(
      userId: parseNullableInt(json['userId'] ?? json['id']),
      name: parseString(json['name'] ?? json['fullName']),
      loginName: parseString(json['loginName'] ?? json['login_name']),
      role: parseString(json['role'], 'supervisor'),
      supervisorCode: parseNullableString(
        json['supervisorCode'] ?? json['supervisor_code'],
      ),
      custodyName: parseNullableString(json['custodyName']),
      currentBalance: parseMoneyString(
        json['currentBalance'] ?? json['balance'],
      ),
      totalSpent: parseMoneyString(
        json['totalSpent'] ?? json['totalOutflow'] ?? json['totalOutflows'],
      ),
      totalFunded: parseMoneyString(
        json['totalFunded'] ?? json['totalInflow'] ?? json['totalInflows'],
      ),
    );
  }
}

class ExecutiveProjectsSummaryModel {
  const ExecutiveProjectsSummaryModel({
    required this.count,
    required this.totalNetRevenue,
    required this.totalRecognizedCosts,
    required this.totalPaid,
  });

  final int count;
  final String totalNetRevenue;
  final String totalRecognizedCosts;
  final String totalPaid;

  factory ExecutiveProjectsSummaryModel.fromJson(Map<String, dynamic> json) {
    return ExecutiveProjectsSummaryModel(
      count: parseInt(json['count']),
      totalNetRevenue: parseMoneyString(json['totalNetRevenue']),
      totalRecognizedCosts: parseMoneyString(json['totalRecognizedCosts']),
      totalPaid: parseMoneyString(json['totalPaid']),
    );
  }
}

class ExecutiveContractorsSummaryModel {
  const ExecutiveContractorsSummaryModel({
    required this.totalAgreed,
    required this.totalNetPaid,
    required this.totalPendingCheques,
    required this.totalRemaining,
  });

  final String totalAgreed;
  final String totalNetPaid;
  final String totalPendingCheques;
  final String totalRemaining;

  factory ExecutiveContractorsSummaryModel.fromJson(Map<String, dynamic> json) {
    return ExecutiveContractorsSummaryModel(
      totalAgreed: parseMoneyString(json['totalAgreed']),
      totalNetPaid: parseMoneyString(json['totalNetPaid']),
      totalPendingCheques: parseMoneyString(json['totalPendingCheques']),
      totalRemaining: parseMoneyString(json['totalRemaining']),
    );
  }
}

class ExecutiveOverviewReport {
  const ExecutiveOverviewReport({
    this.asOfDate,
    required this.treasurySummary,
    required this.supervisorsSummary,
    required this.projectsSummary,
    required this.contractorsSummary,
  });

  final String? asOfDate;
  final TreasurySummaryModel treasurySummary;
  final List<SupervisorCustodySummaryModel> supervisorsSummary;
  final ExecutiveProjectsSummaryModel projectsSummary;
  final ExecutiveContractorsSummaryModel contractorsSummary;

  factory ExecutiveOverviewReport.fromJson(Map<String, dynamic> json) {
    return ExecutiveOverviewReport(
      asOfDate: parseNullableString(json['asOfDate']),
      treasurySummary: TreasurySummaryModel.fromJson(
        asJsonMap(json['treasurySummary']) ?? const {},
      ),
      supervisorsSummary: asJsonList(json['supervisorsSummary'])
          .map(SupervisorCustodySummaryModel.fromJson)
          .toList(),
      projectsSummary: ExecutiveProjectsSummaryModel.fromJson(
        asJsonMap(json['projectsSummary']) ?? const {},
      ),
      contractorsSummary: ExecutiveContractorsSummaryModel.fromJson(
        asJsonMap(json['contractorsSummary']) ?? const {},
      ),
    );
  }
}
