import 'custody_models.dart';
import 'json_helpers.dart';

String userRoleLabel(String role) {
  switch (role) {
    case 'admin':
      return 'المحاسب العام';
    case 'treasury':
      return 'الصندوق';
    case 'supervisor':
      return 'مشرف مشاريع';
    case 'board_member':
      return 'عضو مجلس إدارة';
    case 'contractor':
      return 'مقاول';
    case 'guard':
      return 'حارس مشروع';
    case 'procurement':
      return 'مسؤول المشتريات';
    default:
      return role;
  }
}

class AssignedProjectSummary {
  const AssignedProjectSummary({
    required this.id,
    required this.costCenterCode,
    required this.name,
  });

  final int id;
  final String costCenterCode;
  final String name;

  factory AssignedProjectSummary.fromJson(Map<String, dynamic> json) {
    return AssignedProjectSummary(
      id: parseInt(json['id']),
      costCenterCode: parseString(
        json['costCenterCode'] ?? json['cost_center_code'],
      ),
      name: parseString(json['name']),
    );
  }
}

class UserModel {
  const UserModel({
    required this.id,
    required this.fullName,
    required this.loginName,
    required this.role,
    this.supervisorCode,
    this.contractorId,
    this.isActive = true,
    this.canCreateSupervisors = false,
    this.canCreateDisbursementOrders = false,
    this.assignedProjectIds = const [],
  });

  final int id;
  final String fullName;
  final String loginName;
  final String role;
  final String? supervisorCode;
  final int? contractorId;
  final bool isActive;
  final bool canCreateSupervisors;
  final bool canCreateDisbursementOrders;
  final List<int> assignedProjectIds;

  bool get isAdmin => role == 'admin';
  bool get isTreasury => role == 'treasury';
  bool get isSupervisor => role == 'supervisor';
  bool get isBoardMember => role == 'board_member';
  bool get isContractor => role == 'contractor';
  bool get isGuard => role == 'guard';
  bool get isProcurement => role == 'procurement';
  bool get canWriteVouchers => isAdmin || isTreasury || isSupervisor;
  bool get canManageSupervisors =>
      isAdmin || (isTreasury && canCreateSupervisors);
  bool get canAccessDisbursementOrders =>
      isAdmin || isTreasury || isBoardMember || canCreateDisbursementOrders;
  bool get canWriteDisbursementOrders =>
      isAdmin || isTreasury || canCreateDisbursementOrders;
  bool get isReadOnlyBoard => isBoardMember;
  String get roleLabel => userRoleLabel(role);

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: parseInt(json['id']),
      fullName: parseString(json['fullName'] ?? json['full_name']),
      loginName: parseString(json['loginName'] ?? json['login_name']),
      role: parseString(json['role'], 'admin'),
      supervisorCode: parseNullableString(
        json['supervisorCode'] ?? json['supervisor_code'],
      ),
      contractorId: parseNullableInt(
        json['contractorId'] ?? json['contractor_id'],
      ),
      isActive: parseBool(json['isActive'] ?? json['is_active'], true),
      canCreateSupervisors: parseBool(
        json['canCreateSupervisors'] ?? json['can_create_supervisors'],
        false,
      ),
      canCreateDisbursementOrders: parseBool(
        json['canCreateDisbursementOrders'] ??
            json['can_create_disbursement_orders'],
        false,
      ),
      assignedProjectIds: (json['assignedProjectIds'] as List<dynamic>? ??
              const [])
          .map(parseInt)
          .where((id) => id > 0)
          .toList(),
    );
  }
}

class LoginResult {
  const LoginResult({
    required this.token,
    required this.user,
  });

  final String token;
  final UserModel user;

  factory LoginResult.fromJson(Map<String, dynamic> json) {
    return LoginResult(
      token: parseString(json['token']),
      user: UserModel.fromJson(asJsonMap(json['user']) ?? const {}),
    );
  }
}

class UserProfileModel {
  const UserProfileModel({
    this.companyIds = const [],
    required this.id,
    required this.fullName,
    required this.loginName,
    required this.role,
    this.supervisorCode,
    this.contractorId,
    required this.isActive,
    this.canCreateSupervisors = false,
    this.canCreateDisbursementOrders = false,
    this.assignedProjectIds = const [],
    this.assignedProjects = const [],
    this.pushEnabled = false,
    this.fcmTokenCount = 0,
    this.webPushCount = 0,
    this.createdAt,
    this.cashCustody,
  });

  final List<int> companyIds;

  final int id;
  final String fullName;
  final String loginName;
  final String role;
  final String? supervisorCode;
  final int? contractorId;
  final bool isActive;
  final bool canCreateSupervisors;
  final bool canCreateDisbursementOrders;
  final List<int> assignedProjectIds;
  final List<AssignedProjectSummary> assignedProjects;
  final bool pushEnabled;
  final int fcmTokenCount;
  final int webPushCount;
  final String? createdAt;
  final CashCustodyModel? cashCustody;

  String get roleLabel => userRoleLabel(role);

  factory UserProfileModel.fromJson(Map<String, dynamic> json) {
    final custodyMap = asJsonMap(
      json['cashCustody'] ?? json['cash_custody'] ?? json['custody'],
    );
    final rawProjects = asJsonList(
      json['assignedProjects'] ?? json['assigned_projects'],
    );
    final parsedProjects = rawProjects
        .map(AssignedProjectSummary.fromJson)
        .toList();
    final parsedIds = (json['assignedProjectIds'] as List<dynamic>?)
            ?.map(parseInt)
            .where((id) => id > 0)
            .toList() ??
        parsedProjects.map((p) => p.id).toList();
    return UserProfileModel(
      companyIds: (json['companyIds'] as List<dynamic>? ?? const []).map(parseInt).toList(),
      id: parseInt(json['id']),
      fullName: parseString(json['full_name'] ?? json['fullName']),
      loginName: parseString(json['login_name'] ?? json['loginName']),
      role: parseString(json['role'], 'admin'),
      supervisorCode: parseNullableString(
        json['supervisorCode'] ?? json['supervisor_code'],
      ),
      contractorId: parseNullableInt(
        json['contractorId'] ?? json['contractor_id'],
      ),
      isActive: parseBool(json['is_active'] ?? json['isActive'], true),
      canCreateSupervisors: parseBool(
        json['canCreateSupervisors'] ?? json['can_create_supervisors'],
        false,
      ),
      canCreateDisbursementOrders: parseBool(
        json['canCreateDisbursementOrders'] ??
            json['can_create_disbursement_orders'],
        false,
      ),
      assignedProjectIds: parsedIds,
      assignedProjects: parsedProjects,
      pushEnabled: parseBool(json['pushEnabled'], false),
      fcmTokenCount: parseInt(json['fcmTokenCount'], 0),
      webPushCount: parseInt(json['webPushCount'], 0),
      createdAt: parseNullableString(json['created_at'] ?? json['createdAt']),
      cashCustody:
          custodyMap != null ? CashCustodyModel.fromJson(custodyMap) : null,
    );
  }

  UserModel toUserModel() {
    return UserModel(
      id: id,
      fullName: fullName,
      loginName: loginName,
      role: role,
      supervisorCode: supervisorCode,
      contractorId: contractorId,
      isActive: isActive,
      canCreateSupervisors: canCreateSupervisors,
      canCreateDisbursementOrders: canCreateDisbursementOrders,
      assignedProjectIds: assignedProjectIds,
    );
  }
}
