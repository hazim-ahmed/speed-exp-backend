import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/auth_models.dart';
import '../services/api_service.dart';
import 'api_exception.dart';

class AuthController extends ChangeNotifier {
  AuthController({required this.apiService}) {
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

  Future<void> initialize() async {
    _isInitializing = true;
    notifyListeners();
    try {
      final token = await apiService.client.loadSavedToken();
      if (token != null && token.isNotEmpty) {
        final prefs = await SharedPreferences.getInstance();
        final cachedRaw = prefs.getString(_cachedUserKey);
        if (cachedRaw != null && cachedRaw.isNotEmpty) {
          final map = jsonDecode(cachedRaw) as Map<String, dynamic>;
          _currentUser = UserModel.fromJson(map);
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
    try {
      final profile = await apiService
          .getCurrentUser()
          .timeout(const Duration(seconds: 4));
      _currentUser = profile.toUserModel();
      await _saveCachedUser(_currentUser!);
      notifyListeners();
    } on ApiException catch (e) {
      if (e.isUnauthorized) {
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
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> logout({String? message}) async {
    await apiService.client.clearToken();
    await _clearCachedUser();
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
