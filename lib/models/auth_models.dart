import 'custody_models.dart';
import 'json_helpers.dart';

class UserModel {
  const UserModel({
    required this.id,
    required this.fullName,
    required this.loginName,
    required this.role,
    this.isActive = true,
  });

  final int id;
  final String fullName;
  final String loginName;
  final String role;
  final bool isActive;

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: parseInt(json['id']),
      fullName: parseString(json['fullName'] ?? json['full_name']),
      loginName: parseString(json['loginName'] ?? json['login_name']),
      role: parseString(json['role'], 'admin'),
      isActive: parseBool(json['isActive'] ?? json['is_active'], true),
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
    required this.isActive,
    this.createdAt,
    this.cashCustody,
  });

  final int id;
  final String fullName;
  final String loginName;
  final String role;
  final bool isActive;
  final String? createdAt;
  final CashCustodyModel? cashCustody;

  factory UserProfileModel.fromJson(Map<String, dynamic> json) {
    final custodyMap = asJsonMap(json['cashCustody'] ?? json['cash_custody']);
    return UserProfileModel(
      id: parseInt(json['id']),
      fullName: parseString(json['full_name'] ?? json['fullName']),
      loginName: parseString(json['login_name'] ?? json['loginName']),
      role: parseString(json['role'], 'admin'),
      isActive: parseBool(json['is_active'] ?? json['isActive'], true),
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
      isActive: isActive,
    );
  }
}
