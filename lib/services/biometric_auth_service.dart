import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

class BiometricCredentials {
  const BiometricCredentials({
    required this.loginName,
    required this.password,
  });

  final String loginName;
  final String password;
}

class BiometricAuthService {
  BiometricAuthService._();

  static const _enabledKey = 'speed_exp_biometric_enabled';
  static const _loginNameKey = 'speed_exp_biometric_login_name';
  static const _passwordKey = 'speed_exp_biometric_password';

  static final LocalAuthentication _auth = LocalAuthentication();

  static Future<bool> isDeviceSupported() async {
    if (kIsWeb) return false;
    try {
      final supported = await _auth.isDeviceSupported();
      final canCheck = await _auth.canCheckBiometrics;
      return supported && canCheck;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> isEnabled() async {
    if (kIsWeb) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      final enabled = prefs.getBool(_enabledKey) ?? false;
      final login = prefs.getString(_loginNameKey) ?? '';
      final pass = prefs.getString(_passwordKey) ?? '';
      return enabled && login.isNotEmpty && pass.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  static Future<void> enable({
    required String loginName,
    required String password,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, true);
    await prefs.setString(_loginNameKey, loginName.trim());
    await prefs.setString(_passwordKey, password);
  }

  static Future<void> disable() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, false);
    await prefs.remove(_loginNameKey);
    await prefs.remove(_passwordKey);
  }

  static Future<BiometricCredentials?> authenticateAndGetCredentials() async {
    if (kIsWeb) return null;
    try {
      final enabled = await isEnabled();
      if (!enabled) return null;
      final didAuthenticate = await _auth.authenticate(
        localizedReason: 'تأكيد الهوية بالبصمة أو الوجه للدخول إلى بنيان المالي',
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: false,
        ),
      );
      if (!didAuthenticate) return null;
      final prefs = await SharedPreferences.getInstance();
      final login = prefs.getString(_loginNameKey) ?? '';
      final pass = prefs.getString(_passwordKey) ?? '';
      if (login.isEmpty || pass.isEmpty) return null;
      return BiometricCredentials(loginName: login, password: pass);
    } catch (_) {
      return null;
    }
  }
}
