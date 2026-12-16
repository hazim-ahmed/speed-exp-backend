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
      totalDirectExpensesPaid:
          parseMoneyString(json['totalDirectExpensesPaid']),
      totalPaid: parseMoneyString(json['totalPaid']),
      totalPendingCheques: parseMoneyString(json['totalPendingCheques']),
      totalContractorsRemainingFromAgreement:
          parseMoneyString(json['totalContractorsRemainingFromAgreement']),
      totalContractorsDueForExecutedWork:
          parseMoneyString(json['totalContractorsDueForExecutedWork']),
    );
  }
}

class ProjectCategoryBreakdown {
  const ProjectCategoryBreakdown({
    this.expenseCategoryId,
    required this.expenseCategoryName,
    required this.recognizedCost,
    required this.paidAmount,
    required this.pendingCheques,
  });

  final int? expenseCategoryId;
  final String expenseCategoryName;
  final String recognizedCost;
  final String paidAmount;
  final String pendingCheques;

  factory ProjectCategoryBreakdown.fromJson(Map<String, dynamic> json) {
    return ProjectCategoryBreakdown(
      expenseCategoryId: parseNullableInt(json['expenseCategoryId']),
      expenseCategoryName: parseString(json['expenseCategoryName'], 'غير مصنف'),
      recognizedCost: parseMoneyString(json['recognizedCost']),
      paidAmount: parseMoneyString(json['paidAmount']),
      pendingCheques: parseMoneyString(json['pendingCheques']),
    );
  }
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
      totalInflow: parseMoneyString(json['totalInflow'] ?? json['totalInflows']),
      totalOutflow:
          parseMoneyString(json['totalOutflow'] ?? json['totalOutflows']),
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
      currentBalance:
          parseMoneyString(json['currentBalance'] ?? json['balance']),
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

  factory ExecutiveContractorsSummaryModel.fromJson(
    Map<String, dynamic> json,
  ) {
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
