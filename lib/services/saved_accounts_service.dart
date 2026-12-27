import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stores non-sensitive metadata for previously signed-in accounts so users can
/// pick an account quickly without storing plaintext passwords on the device.
class SavedAccount {
  const SavedAccount({
    required this.loginName,
    required this.fullName,
    required this.role,
  });

  final String loginName;
  final String fullName;
  final String role;

  Map<String, dynamic> toJson() => {
        'loginName': loginName,
        'fullName': fullName,
        'role': role,
      };

  factory SavedAccount.fromJson(Map<String, dynamic> json) {
    return SavedAccount(
      loginName: json['loginName']?.toString() ?? '',
      fullName: json['fullName']?.toString() ?? '',
      role: json['role']?.toString() ?? 'admin',
    );
  }
}

class SavedAccountsService extends ChangeNotifier {
  SavedAccountsService._();

  static final SavedAccountsService instance = SavedAccountsService._();
  static const String _legacyStorageKey = 'speed_exp_saved_accounts_v1';
  static const String _storageKey = 'speed_exp_saved_accounts_v2';

  final List<SavedAccount> _accounts = [];
  bool _loaded = false;

  List<SavedAccount> get accounts => List.unmodifiable(_accounts);

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();

      // Migrate & scrub any legacy v1 entries that stored plaintext passwords.
      final legacyRaw = prefs.getString(_legacyStorageKey);
      if (legacyRaw != null && legacyRaw.isNotEmpty) {
        try {
          final legacyList = jsonDecode(legacyRaw) as List<dynamic>;
          final migrated = legacyList
              .whereType<Map>()
              .map((m) => SavedAccount.fromJson(m.cast<String, dynamic>()))
              .where((a) => a.loginName.isNotEmpty)
              .toList();
          _accounts
            ..clear()
            ..addAll(migrated);
          await prefs.setString(
            _storageKey,
            jsonEncode(_accounts.map((a) => a.toJson()).toList()),
          );
        } catch (_) {}
        await prefs.remove(_legacyStorageKey);
      }

      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final list = jsonDecode(raw) as List<dynamic>;
        _accounts
          ..clear()
          ..addAll(
            list
                .whereType<Map>()
                .map((m) => SavedAccount.fromJson(m.cast<String, dynamic>()))
                .where((a) => a.loginName.isNotEmpty),
          );
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_legacyStorageKey);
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
