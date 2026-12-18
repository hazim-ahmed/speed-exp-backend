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
    default:
      return role;
  }
}

class UserModel {
  const UserModel({
    required this.id,
    required this.fullName,
    required this.loginName,
    required this.role,
    this.supervisorCode,
    this.isActive = true,
    this.canCreateSupervisors = false,
  });

  final int id;
  final String fullName;
  final String loginName;
  final String role;
  final String? supervisorCode;
  final bool isActive;
  final bool canCreateSupervisors;

  bool get isAdmin => role == 'admin';
  bool get isTreasury => role == 'treasury';
  bool get isSupervisor => role == 'supervisor';
  bool get isBoardMember => role == 'board_member';
  bool get canWriteVouchers => isAdmin || isTreasury || isSupervisor;
  bool get canManageSupervisors =>
      isAdmin || (isTreasury && canCreateSupervisors);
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
      isActive: parseBool(json['isActive'] ?? json['is_active'], true),
      canCreateSupervisors: parseBool(
        json['canCreateSupervisors'] ?? json['can_create_supervisors'],
        false,
      ),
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
    required this.id,
    required this.fullName,
    required this.loginName,
    required this.role,
    this.supervisorCode,
    required this.isActive,
    this.canCreateSupervisors = false,
    this.createdAt,
    this.cashCustody,
  });

  final int id;
  final String fullName;
  final String loginName;
  final String role;
  final String? supervisorCode;
  final bool isActive;
  final bool canCreateSupervisors;
  final String? createdAt;
  final CashCustodyModel? cashCustody;

  String get roleLabel => userRoleLabel(role);

  factory UserProfileModel.fromJson(Map<String, dynamic> json) {
    final custodyMap = asJsonMap(
      json['cashCustody'] ?? json['cash_custody'] ?? json['custody'],
    );
    return UserProfileModel(
      id: parseInt(json['id']),
      fullName: parseString(json['full_name'] ?? json['fullName']),
      loginName: parseString(json['login_name'] ?? json['loginName']),
      role: parseString(json['role'], 'admin'),
      supervisorCode: parseNullableString(
        json['supervisorCode'] ?? json['supervisor_code'],
      ),
      isActive: parseBool(json['is_active'] ?? json['isActive'], true),
      canCreateSupervisors: parseBool(
        json['canCreateSupervisors'] ?? json['can_create_supervisors'],
        false,
      ),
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
      isActive: isActive,
      canCreateSupervisors: canCreateSupervisors,
    );
  }
}
