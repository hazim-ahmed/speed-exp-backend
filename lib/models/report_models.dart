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

class ProjectPnlReport {
  const ProjectPnlReport({
    required this.project,
    this.asOfDate,
    required this.profitAndLoss,
    required this.cashFlowSummary,
    required this.contractors,
  });

  final ProjectPnlProjectInfo project;
  final String? asOfDate;
  final ProfitAndLossSummary profitAndLoss;
  final CashFlowSummary cashFlowSummary;
  final List<ContractorAccountStatement> contractors;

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
    );
  }
}
