import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

class BiometricSession {
  const BiometricSession({
    required this.loginName,
    required this.token,
  });

  final String loginName;
  final String token;
}

class BiometricAuthService {
  BiometricAuthService._();

  static const _enabledKey = 'speed_exp_biometric_enabled';
  static const _loginNameKey = 'speed_exp_biometric_login_name';
  static const _tokenKey = 'speed_exp_biometric_session_token';
  static const _legacyPasswordKey = 'speed_exp_biometric_password';

  static final LocalAuthentication _auth = LocalAuthentication();

  static Future<void> _scrubLegacyPassword(SharedPreferences prefs) async {
    if (prefs.containsKey(_legacyPasswordKey)) {
      await prefs.remove(_legacyPasswordKey);
    }
  }

  static Future<bool> isDeviceSupported() async {
    if (kIsWeb) return false;
    try {
      final supported = await _auth.isDeviceSupported();
      final canCheck = await _auth.canCheckBiometrics;
      return supported || canCheck;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> isEnabled() async {
    if (kIsWeb) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      await _scrubLegacyPassword(prefs);
      final enabled = prefs.getBool(_enabledKey) ?? false;
      final login = prefs.getString(_loginNameKey) ?? '';
      final token = prefs.getString(_tokenKey) ?? '';
      return enabled && login.isNotEmpty && token.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  static Future<void> enable({
    required String loginName,
    required String token,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await _scrubLegacyPassword(prefs);
    await prefs.setBool(_enabledKey, true);
    await prefs.setString(_loginNameKey, loginName.trim());
    await prefs.setString(_tokenKey, token.trim());
  }

  static Future<void> updateTokenIfEnabled({
    required String loginName,
    required String token,
  }) async {
    if (kIsWeb) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await _scrubLegacyPassword(prefs);
      final enabled = prefs.getBool(_enabledKey) ?? false;
      final savedLogin = prefs.getString(_loginNameKey) ?? '';
      if (enabled &&
          savedLogin.toLowerCase() == loginName.trim().toLowerCase()) {
        await prefs.setString(_tokenKey, token.trim());
      }
    } catch (_) {}
  }

  static Future<void> disable() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, false);
    await prefs.remove(_loginNameKey);
    await prefs.remove(_tokenKey);
    await prefs.remove(_legacyPasswordKey);
  }

  static Future<BiometricSession?> authenticateAndGetSession() async {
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
      await _scrubLegacyPassword(prefs);
      final login = prefs.getString(_loginNameKey) ?? '';
      final token = prefs.getString(_tokenKey) ?? '';
      if (login.isEmpty || token.isEmpty) return null;
      return BiometricSession(loginName: login, token: token);
    } catch (_) {
      return null;
    }
  }
}
