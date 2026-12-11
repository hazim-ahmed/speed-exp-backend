import 'package:flutter/foundation.dart';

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

  Future<void> initialize() async {
    _isInitializing = true;
    notifyListeners();
    try {
      final token = await apiService.client.loadSavedToken();
      if (token != null && token.isNotEmpty) {
        final profile = await apiService.getCurrentUser();
        _currentUser = profile.toUserModel();
      }
    } on ApiException catch (e) {
      if (e.isUnauthorized) {
        await apiService.client.clearToken();
        _currentUser = null;
      }
    } catch (_) {
      _currentUser = null;
    } finally {
      _isInitializing = false;
      notifyListeners();
    }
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
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> logout({String? message}) async {
    await apiService.client.clearToken();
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
