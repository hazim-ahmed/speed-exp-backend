import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/auth_models.dart';
import '../services/api_service.dart';
import '../services/biometric_auth_service.dart';
import '../services/saved_accounts_service.dart';
import 'api_exception.dart';
import 'config.dart';

class SavedSession {
  const SavedSession({required this.token, required this.user});

  final String token;
  final UserModel user;
}

class AuthController extends ChangeNotifier {
  AuthController({
    required this.apiService,
    UserModel? initialUser,
  })  : _currentUser = initialUser,
        _isInitializing = initialUser == null {
    apiService.client.onUnauthorized = _handleUnauthorized;
  }

  final ApiService apiService;

  UserModel? _currentUser;
  bool _isInitializing = true;
  bool _isLoading = false;
  String? _sessionMessage;

  UserModel? get currentUser => _currentUser;
  bool get isAuthenticated => _currentUser != null;
  bool get isInitializing => _isInitializing;
  bool get isLoading => _isLoading;
  String? get sessionMessage => _sessionMessage;

  static const String _cachedUserKey = 'speed_exp_cached_user';

  /// Preloads any saved token and user profile from local storage before `runApp`
  /// so the app opens directly to the authenticated shell without a splash delay.
  static Future<SavedSession?> loadSavedSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString(AppConfig.tokenStorageKey);
      if (token == null || token.isEmpty) return null;

      final cachedRaw = prefs.getString(_cachedUserKey);
      if (cachedRaw != null && cachedRaw.isNotEmpty) {
        try {
          final map = jsonDecode(cachedRaw) as Map<String, dynamic>;
          final cached = UserModel.fromJson(map);
          if (_decodeUserFromJwt(token)?.id == cached.id) {
            return SavedSession(token: token, user: cached);
          }
        } catch (_) {
          // Fall back to decoding the JWT payload locally.
        }
      }

      final jwtUser = _decodeUserFromJwt(token);
      if (jwtUser != null) {
        return SavedSession(token: token, user: jwtUser);
      }
    } catch (_) {
      // Ignore storage errors on cold start.
    }
    return null;
  }

  static UserModel? _decodeUserFromJwt(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return null;
      final normalized = base64Url.normalize(parts[1]);
      final payload =
          jsonDecode(utf8.decode(base64Url.decode(normalized))) as Map<String, dynamic>;
      final exp = payload['exp'];
      if (exp is num && DateTime.now().millisecondsSinceEpoch >= exp * 1000) {
        return null;
      }
      final id = payload['sub'];
      final loginName = payload['loginName']?.toString() ?? '';
      final role = payload['role']?.toString() ?? '';
      if (id is! int || id <= 0 || loginName.isEmpty || role.isEmpty) return null;
      return UserModel(
        id: id.toInt(),
        fullName: loginName,
        loginName: loginName,
        role: role,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> initialize() async {
    if (_currentUser != null && apiService.client.hasToken) {
      if (_isInitializing) {
        _isInitializing = false;
        notifyListeners();
      }
      unawaited(_refreshUserSilently());
      return;
    }

    _isInitializing = true;
    notifyListeners();
    try {
      final token = await apiService.client.loadSavedToken();
      if (token != null && token.isNotEmpty) {
        final prefs = await SharedPreferences.getInstance();
        final cachedRaw = prefs.getString(_cachedUserKey);
        if (cachedRaw != null && cachedRaw.isNotEmpty) {
          try {
            final map = jsonDecode(cachedRaw) as Map<String, dynamic>;
            final cached = UserModel.fromJson(map);
            if (_decodeUserFromJwt(token)?.id != cached.id) {
              throw const FormatException('Session changed');
            }
            _currentUser = cached;
            _isInitializing = false;
            notifyListeners();
            unawaited(_refreshUserSilently());
            return;
          } catch (_) {
            // Fall through to JWT decode / network fetch.
          }
        }
        final jwtUser = _decodeUserFromJwt(token);
        if (jwtUser != null) {
          _currentUser = jwtUser;
          _isInitializing = false;
          notifyListeners();
          unawaited(_refreshUserSilently());
          return;
        }
        final profile = await apiService
            .getCurrentUser()
            .timeout(const Duration(seconds: 4));
        _currentUser = profile.toUserModel();
        await _saveCachedUser(_currentUser!);
      }
    } on ApiException catch (e) {
      if (e.isUnauthorized) {
        await apiService.client.clearToken();
        await _clearCachedUser();
        _currentUser = null;
      }
    } catch (_) {
      _currentUser = null;
    } finally {
      if (_isInitializing) {
        _isInitializing = false;
        notifyListeners();
      }
    }
  }

  Future<void> _refreshUserSilently() async {
    final token = apiService.client.token;
    try {
      final profile = await apiService
          .getCurrentUser()
          .timeout(const Duration(seconds: 4));
      _currentUser = profile.toUserModel();
      await _saveCachedUser(_currentUser!);
      notifyListeners();
    } on ApiException catch (e) {
      if (e.code == 'SESSION_CHANGED' && token == apiService.client.token && isAuthenticated) {
        unawaited(_refreshUserSilently());
      } else if (e.isUnauthorized && !apiService.client.hasToken) {
        await logout(message: 'انتهت صلاحية الجلسة، يرجى تسجيل الدخول مجددًا.');
      }
    } catch (_) {
      // Keep cached user on transient network error
    }
  }

  Future<void> _saveCachedUser(UserModel user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _cachedUserKey,
      jsonEncode({
        'id': user.id,
        'fullName': user.fullName,
        'loginName': user.loginName,
        'role': user.role,
        'supervisorCode': user.supervisorCode,
        'contractorId': user.contractorId,
        'canCreateSupervisors': user.canCreateSupervisors,
        'canCreateDisbursementOrders': user.canCreateDisbursementOrders,
        'assignedProjectIds': user.assignedProjectIds,
      }),
    );
  }

  Future<void> _clearCachedUser() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_cachedUserKey);
  }

  Future<void> login({
    required String loginName,
    required String password,
  }) async {
    _isLoading = true;
    _sessionMessage = null;
    notifyListeners();
    try {
      final result = await apiService.login(
        loginName: loginName,
        password: password,
      );
      await apiService.client.setToken(result.token);
      _currentUser = result.user;
      await _saveCachedUser(result.user);
      await SavedAccountsService.instance.upsertAccount(
        SavedAccount(
          loginName: loginName.trim(),
          fullName: result.user.fullName,
          role: result.user.role,
        ),
      );
      await BiometricAuthService.updateTokenIfEnabled(
        loginName: loginName.trim(),
        token: result.token,
      );
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> restoreSessionWithToken(String token) async {
    _isLoading = true;
    _sessionMessage = null;
    notifyListeners();
    try {
      await apiService.client.setToken(token);
      final profile = await apiService.getCurrentUser();
      final user = profile.toUserModel();
      _currentUser = user;
      await _saveCachedUser(user);
    } on ApiException catch (e) {
      if (e.isUnauthorized || e.statusCode == 403) {
        await apiService.client.clearToken();
        await _clearCachedUser();
        await BiometricAuthService.disable();
      }
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> logout({String? message}) async {
    await apiService.client.clearToken();
    await _clearCachedUser();
    await BiometricAuthService.disable();
    _currentUser = null;
    _sessionMessage = message;
    notifyListeners();
  }

  void clearSessionMessage() {
    if (_sessionMessage != null) {
      _sessionMessage = null;
      notifyListeners();
    }
  }

  void _handleUnauthorized() {
    if (_currentUser != null || _sessionMessage == null) {
      _currentUser = null;
      _sessionMessage = 'انتهت صلاحية الجلسة. يرجى تسجيل الدخول مرة أخرى.';
      notifyListeners();
    }
  }
}
