import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SavedAccount {
  const SavedAccount({
    required this.loginName,
    required this.password,
    required this.fullName,
    required this.role,
  });

  final String loginName;
  final String password;
  final String fullName;
  final String role;

  Map<String, dynamic> toJson() => {
        'loginName': loginName,
        'password': password,
        'fullName': fullName,
        'role': role,
      };

  factory SavedAccount.fromJson(Map<String, dynamic> json) {
    return SavedAccount(
      loginName: json['loginName']?.toString() ?? '',
      password: json['password']?.toString() ?? '',
      fullName: json['fullName']?.toString() ?? '',
      role: json['role']?.toString() ?? 'admin',
    );
  }
}

class SavedAccountsService extends ChangeNotifier {
  SavedAccountsService._();

  static final SavedAccountsService instance = SavedAccountsService._();
  static const String _storageKey = 'speed_exp_saved_accounts_v1';

  final List<SavedAccount> _accounts = [];
  bool _loaded = false;

  List<SavedAccount> get accounts => List.unmodifiable(_accounts);

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final list = jsonDecode(raw) as List<dynamic>;
        _accounts
          ..clear()
          ..addAll(
            list
                .whereType<Map>()
                .map((m) => SavedAccount.fromJson(m.cast<String, dynamic>()))
                .where((a) => a.loginName.isNotEmpty && a.password.isNotEmpty),
          );
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _storageKey,
        jsonEncode(_accounts.map((a) => a.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<void> upsertAccount(SavedAccount account) async {
    await ensureLoaded();
    final idx = _accounts.indexWhere(
      (a) => a.loginName.toLowerCase() == account.loginName.toLowerCase(),
    );
    if (idx >= 0) {
      _accounts[idx] = account;
    } else {
      _accounts.add(account);
    }
    await _persist();
    notifyListeners();
  }

  Future<void> removeAccount(String loginName) async {
    await ensureLoaded();
    _accounts.removeWhere(
      (a) => a.loginName.toLowerCase() == loginName.toLowerCase(),
    );
    await _persist();
    notifyListeners();
  }
}
