import 'contractor_models.dart';
import 'json_helpers.dart';

class ProjectModel {
  final int? companyId;
  const ProjectModel({
    this.companyId,
    required this.id,
    required this.costCenterCode,
    required this.name,
    required this.status,
    this.createdAt,
    this.updatedAt,
  });

  final int id;
  final String costCenterCode;
  final String name;
  final String status; // active | completed | on_hold
  final String? createdAt;
  final String? updatedAt;

  String get displayName => '$costCenterCode - $name';

  factory ProjectModel.fromJson(Map<String, dynamic> json) {
    return ProjectModel(
      companyId: parseNullableInt(json['companyId'] ?? json['company_id']),
      id: parseInt(json['id']),
      costCenterCode:
          parseString(json['cost_center_code'] ?? json['costCenterCode']),
      name: parseString(json['name']),
      status: parseString(json['status'], 'active'),
      createdAt: parseNullableString(json['created_at']),
      updatedAt: parseNullableString(json['updated_at']),
    );
  }
}

class ExpenseCategoryModel {
  const ExpenseCategoryModel({
    required this.id,
    required this.name,
    required this.isActive,
    this.createdAt,
  });

  final int id;
  final String name;
  final bool isActive;
  final String? createdAt;

  factory ExpenseCategoryModel.fromJson(Map<String, dynamic> json) {
    return ExpenseCategoryModel(
      id: parseInt(json['id']),
      name: parseString(json['name']),
      isActive: parseBool(json['is_active'] ?? json['isActive'], true),
      createdAt: parseNullableString(json['created_at']),
    );
  }
}

class ProjectRevenueModel {
  const ProjectRevenueModel({
    required this.id,
    required this.projectId,
    required this.clientName,
    required this.amount,
    required this.effectiveDate,
    this.referenceNo,
    this.description,
    required this.status,
    this.relatedEntryId,
    this.createdBy,
    this.createdAt,
  });

  final int id;
  final int projectId;
  final String clientName;
  final String amount;
  final String effectiveDate;
  final String? referenceNo;
  final String? description;
  final String status;
  final int? relatedEntryId;
  final int? createdBy;
  final String? createdAt;

  factory ProjectRevenueModel.fromJson(Map<String, dynamic> json) {
    return ProjectRevenueModel(
      id: parseInt(json['id']),
      projectId: parseInt(json['project_id'] ?? json['projectId']),
      clientName: parseString(json['client_name'] ?? json['clientName']),
      amount: parseMoneyString(json['amount']),
      effectiveDate:
          parseString(json['effective_date'] ?? json['effectiveDate']),
      referenceNo:
          parseNullableString(json['reference_no'] ?? json['referenceNo']),
      description: parseNullableString(json['description']),
      status: parseString(json['status'], 'active'),
      relatedEntryId:
          parseNullableInt(json['related_entry_id'] ?? json['relatedEntryId']),
      createdBy: parseNullableInt(json['created_by']),
      createdAt: parseNullableString(json['created_at']),
    );
  }
}

class ProjectCostEntryModel {
  const ProjectCostEntryModel({
    required this.id,
    required this.projectId,
    this.contractorAccountId,
    this.expenseCategoryId,
    required this.costType,
    required this.amount,
    required this.effectiveDate,
    this.referenceNo,
    this.description,
    required this.status,
    this.relatedEntryId,
    this.createdBy,
    this.createdAt,
    this.contractorAccount,
    this.expenseCategory,
  });

  final int id;
  final int projectId;
  final int? contractorAccountId;
  final int? expenseCategoryId;
  final String costType; // contractor_work | direct_expense
  final String amount;
  final String effectiveDate;
  final String? referenceNo;
  final String? description;
  final String status;
  final int? relatedEntryId;
  final int? createdBy;
  final String? createdAt;
  final ContractorProjectAccountModel? contractorAccount;
  final ExpenseCategoryModel? expenseCategory;

  factory ProjectCostEntryModel.fromJson(Map<String, dynamic> json) {
    final accMap = asJsonMap(json['contractorAccount']);
    final catMap = asJsonMap(json['expenseCategory']);
    return ProjectCostEntryModel(
      id: parseInt(json['id']),
      projectId: parseInt(json['project_id'] ?? json['projectId']),
      contractorAccountId: parseNullableInt(
        json['contractor_account_id'] ?? json['contractorAccountId'],
      ),
      expenseCategoryId: parseNullableInt(
        json['expense_category_id'] ?? json['expenseCategoryId'],
      ),
      costType: parseString(json['cost_type'] ?? json['costType']),
      amount: parseMoneyString(json['amount']),
      effectiveDate:
          parseString(json['effective_date'] ?? json['effectiveDate']),
      referenceNo:
          parseNullableString(json['reference_no'] ?? json['referenceNo']),
      description: parseNullableString(json['description']),
      status: parseString(json['status'], 'active'),
      relatedEntryId:
          parseNullableInt(json['related_entry_id'] ?? json['relatedEntryId']),
      createdBy: parseNullableInt(json['created_by']),
      createdAt: parseNullableString(json['created_at']),
      contractorAccount:
          accMap != null ? ContractorProjectAccountModel.fromJson(accMap) : null,
      expenseCategory:
          catMap != null ? ExpenseCategoryModel.fromJson(catMap) : null,
    );
  }
}
