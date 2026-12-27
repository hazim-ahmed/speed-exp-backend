import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speed_exp/services/biometric_auth_service.dart';
import 'package:speed_exp/services/saved_accounts_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('SavedAccountsService migrates legacy v1 data and strips passwords',
      () async {
    SharedPreferences.setMockInitialValues({
      'speed_exp_saved_accounts_v1': jsonEncode([
        {
          'loginName': 'admin',
          'password': 'SuperSecretPassword123',
          'fullName': 'المدير العام',
          'role': 'admin',
        },
      ]),
    });

    await SavedAccountsService.instance.ensureLoaded();
    final prefs = await SharedPreferences.getInstance();

    expect(prefs.containsKey('speed_exp_saved_accounts_v1'), isFalse);
    final v2Raw = prefs.getString('speed_exp_saved_accounts_v2') ?? '';
    expect(v2Raw.contains('SuperSecretPassword123'), isFalse);
    expect(SavedAccountsService.instance.accounts.length, 1);
    expect(SavedAccountsService.instance.accounts.first.loginName, 'admin');
  });

  test('BiometricAuthService scrubs legacy plaintext password key', () async {
    SharedPreferences.setMockInitialValues({
      'speed_exp_biometric_enabled': true,
      'speed_exp_biometric_login_name': 'admin',
      'speed_exp_biometric_password': 'OldPlaintextPassword!',
    });

    final enabled = await BiometricAuthService.isEnabled();
    final prefs = await SharedPreferences.getInstance();

    expect(enabled, isFalse);
    expect(prefs.containsKey('speed_exp_biometric_password'), isFalse);
  });
}
