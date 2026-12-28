import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_exception.dart';
import '../models/company_models.dart';
import 'config.dart';

class DownloadedFile {
  const DownloadedFile({
    required this.bytes,
    required this.contentType,
    this.filename,
  });

  final Uint8List bytes;
  final String contentType;
  final String? filename;
}

class ApiClient {
  ApiClient({
    String? baseUrl,
    http.Client? httpClient,
    this.onUnauthorized,
    String? initialToken,
  }) : baseUrl = (baseUrl ?? AppConfig.apiBaseUrl).replaceAll(
         RegExp(r'/+$'),
         '',
       ),
       _client = httpClient ?? http.Client(),
       _token = (initialToken != null && initialToken.isNotEmpty)
           ? initialToken
           : null;

  final String baseUrl;
  final http.Client _client;

  /// Invoked when any authenticated request receives HTTP 401.
  VoidCallback? onUnauthorized;

  String? _token;
  int? _companyId;
  int? _companyUserId;
  CompanySummary? currentCompany;
  String? get companyName => currentCompany?.displayLegalName;
  String? get companyCode => currentCompany?.code;
  final _revision = ValueNotifier<int>(0);
  ValueListenable<int> get sessionChanges => _revision;
  int get _session => _revision.value;

  void _checkSession(int session) {
    if (session != _session) {
      throw const ApiException(
        code: 'SESSION_CHANGED',
        message: 'تغيرت جلسة المستخدم',
      );
    }
  }

  String? get token => _token;
  bool get hasToken => _token != null && _token!.isNotEmpty;
  int? get companyId => _companyId;

  Future<String?> loadSavedToken() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(AppConfig.tokenStorageKey);
    _token = (saved != null && saved.isNotEmpty) ? saved : null;
    clearCompanyMemory();
    _revision.value++;
    return _token;
  }

  void clearCompanyMemory() {
    _companyUserId = null;
    currentCompany = null;
    if (_companyId != null) {
      _companyId = null;
      _revision.value++;
    }
  }

  Future<void> loadCompanyForUser(int userId) async {
    clearCompanyMemory();
    _companyUserId = userId;
    final session = _session;
    final prefs = await SharedPreferences.getInstance();
    if (session != _session || _companyUserId != userId) return;
    _companyId = prefs.getInt('speed_exp_company_id_$userId');
    if (_companyId != null) {
      final name = prefs.getString(
        'speed_exp_company_name_${userId}_$_companyId',
      );
      if (name != null) {
        currentCompany = CompanySummary(
          id: _companyId!,
          name: name,
          code:
              prefs.getString('speed_exp_company_code_${userId}_$_companyId') ??
              '',
        );
      }
      _revision.value++;
    }
  }

  Future<void> setCompanyId(int? id, {int? userId}) async {
    final owner = userId ?? _companyUserId;
    if (currentCompany?.id != id) currentCompany = null;
    if (_companyId != id || owner != _companyUserId) {
      _companyId = id;
      _companyUserId = owner;
      _revision.value++;
    }
    if (owner == null) return;
    final company = currentCompany;
    final prefs = await SharedPreferences.getInstance();
    final key = 'speed_exp_company_id_$owner';
    if (id == null) {
      await prefs.remove(key);
    } else {
      await prefs.setInt(key, id);
      if (company != null) {
        await prefs.setString(
          'speed_exp_company_name_${owner}_$id',
          company.displayLegalName,
        );
        await prefs.setString(
          'speed_exp_company_code_${owner}_$id',
          company.code,
        );
      }
    }
  }

  Future<void> setToken(String? token) async {
    if (token == null || token != _token) clearCompanyMemory();
    _token = (token != null && token.isNotEmpty) ? token : null;
    _revision.value++;
    final prefs = await SharedPreferences.getInstance();
    if (_token == null) {
      await prefs.remove(AppConfig.tokenStorageKey);
    } else {
      await prefs.setString(AppConfig.tokenStorageKey, _token!);
    }
  }

  Future<void> clearToken() => setToken(null);

  Uri _buildUri(String path, [Map<String, dynamic>? queryParameters]) {
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final rawUri = Uri.parse('$baseUrl$normalizedPath');
    if (queryParameters == null || queryParameters.isEmpty) {
      return rawUri;
    }
    final filtered = <String, String>{};
    queryParameters.forEach((key, value) {
      if (value != null && value.toString().trim().isNotEmpty) {
        filtered[key] = value.toString();
      }
    });
    if (filtered.isEmpty) return rawUri;
    return rawUri.replace(queryParameters: filtered);
  }

  Map<String, String> _headers({bool includeJsonContentType = true}) {
    final headers = <String, String>{'Accept': 'application/json'};
    if (includeJsonContentType) {
      headers['Content-Type'] = 'application/json; charset=utf-8';
    }
    if (_token != null && _token!.isNotEmpty) {
      headers['Authorization'] = 'Bearer $_token';
    }
    if (_companyId != null) headers['X-Company-Id'] = _companyId.toString();
    return headers;
  }

  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    bool handleUnauthorized = true,
  }) async {
    try {
      final session = _session;
      final response = await _client.get(
        _buildUri(path, queryParameters),
        headers: _headers(includeJsonContentType: false)
          ..removeWhere(
            (key, _) =>
                (path == '/companies' || path == '/auth/me') &&
                key == 'X-Company-Id',
          ),
      );
      _checkSession(session);
      return await _handleJsonResponse(
        response,
        handleUnauthorized: handleUnauthorized,
      );
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException.network();
    }
  }

  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? queryParameters,
    Map<String, String>? extraHeaders,
    bool handleUnauthorized = true,
  }) async {
    try {
      final headers = _headers();
      if (path == '/auth/login') {
        headers.remove('Authorization');
        headers.remove('X-Company-Id');
      }
      if (extraHeaders != null && extraHeaders.isNotEmpty) {
        headers.addAll(extraHeaders);
      }
      final session = _session;
      final response = await _client.post(
        _buildUri(path, queryParameters),
        headers: headers,
        body: body != null ? jsonEncode(body) : null,
      );
      _checkSession(session);
      return await _handleJsonResponse(
        response,
        handleUnauthorized: handleUnauthorized,
      );
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException.network();
    }
  }

  Future<Map<String, dynamic>> put(
    String path, {
    Map<String, dynamic>? body,
    bool handleUnauthorized = true,
  }) async {
    try {
      final session = _session;
      final response = await _client.put(
        _buildUri(path),
        headers: _headers(),
        body: body != null ? jsonEncode(body) : null,
      );
      _checkSession(session);
      return await _handleJsonResponse(
        response,
        handleUnauthorized: handleUnauthorized,
      );
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException.network();
    }
  }

  Future<Map<String, dynamic>> patch(
    String path, {
    Map<String, dynamic>? body,
    bool handleUnauthorized = true,
  }) async {
    try {
      final session = _session;
      final response = await _client.patch(
        _buildUri(path),
        headers: _headers(),
        body: body != null ? jsonEncode(body) : null,
      );
      _checkSession(session);
      return await _handleJsonResponse(
        response,
        handleUnauthorized: handleUnauthorized,
      );
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException.network();
    }
  }

  Future<Map<String, dynamic>> uploadMultipart(
    String path, {
    required Uint8List bytes,
    required String filename,
    required String mimeType,
    String fileField = 'file',
    Map<String, String> fields = const {},
  }) async {
    try {
      final request = http.MultipartRequest('POST', _buildUri(path));
      if (_token != null && _token!.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $_token';
      }
      if (_companyId != null) {
        request.headers['X-Company-Id'] = _companyId.toString();
      }
      request.headers['Accept'] = 'application/json';
      request.fields.addAll(fields);
      request.files.add(
        http.MultipartFile.fromBytes(
          fileField,
          bytes,
          filename: filename,
          contentType: MediaType.parse(mimeType),
        ),
      );
      final session = _session;
      final streamed = await _client.send(request);
      final response = await http.Response.fromStream(streamed);
      _checkSession(session);
      return await _handleJsonResponse(response, handleUnauthorized: true);
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException.network();
    }
  }

  Future<DownloadedFile> downloadBytes(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      final headers = <String, String>{};
      if (_token != null && _token!.isNotEmpty) {
        headers['Authorization'] = 'Bearer $_token';
      }
      if (_companyId != null) headers['X-Company-Id'] = _companyId.toString();
      final session = _session;
      final response = await _client.get(
        _buildUri(path, queryParameters),
        headers: headers,
      );

      _checkSession(session);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final contentType =
            response.headers['content-type'] ?? 'application/octet-stream';
        final disposition = response.headers['content-disposition'];
        final filename = _extractFilename(disposition);
        return DownloadedFile(
          bytes: response.bodyBytes,
          contentType: contentType,
          filename: filename,
        );
      }

      Map<String, dynamic>? errorJson;
      try {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is Map<String, dynamic>) {
          errorJson = decoded;
        }
      } catch (_) {}

      if (response.statusCode == 401) {
        await clearToken();
        if (_token == null) onUnauthorized?.call();
      }
      throw ApiException.fromResponse(
        statusCode: response.statusCode,
        body: errorJson,
      );
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException.network();
    }
  }

  Future<Map<String, dynamic>> _handleJsonResponse(
    http.Response response, {
    required bool handleUnauthorized,
  }) async {
    Map<String, dynamic>? decoded;
    if (response.bodyBytes.isNotEmpty) {
      try {
        final raw = jsonDecode(utf8.decode(response.bodyBytes));
        if (raw is Map<String, dynamic>) {
          decoded = raw;
        }
      } catch (_) {
        decoded = null;
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (decoded != null && decoded['success'] == false) {
        throw ApiException.fromResponse(
          statusCode: response.statusCode,
          body: decoded,
        );
      }
      return decoded ?? <String, dynamic>{'success': true, 'data': null};
    }

    if (response.statusCode == 401 && handleUnauthorized) {
      await clearToken();
      if (_token == null) onUnauthorized?.call();
    }

    throw ApiException.fromResponse(
      statusCode: response.statusCode,
      body: decoded,
    );
  }

  String? _extractFilename(String? contentDisposition) {
    if (contentDisposition == null || contentDisposition.isEmpty) return null;
    final utf8Match = RegExp(
      r"filename\*=UTF-8''([^;]+)",
      caseSensitive: false,
    ).firstMatch(contentDisposition);
    if (utf8Match != null) {
      return Uri.decodeComponent(utf8Match.group(1)!.trim());
    }
    final basicMatch = RegExp(
      r'filename="?([^";]+)"?',
      caseSensitive: false,
    ).firstMatch(contentDisposition);
    return basicMatch?.group(1)?.trim();
  }

  void dispose() {
    _revision.dispose();
    _client.close();
  }
}
