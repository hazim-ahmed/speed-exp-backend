import 'dart:math';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api_exception.dart';
import 'api_service.dart';
import 'order_api.dart';

class OfflineDraftItem {
  const OfflineDraftItem({
    required this.id,
    required this.type,
    required this.title,
    required this.payload,
    required this.createdAtIso,
    this.lastError,
    this.companyId,
    this.companyName,
    this.isBlocked = false,
  });

  final String id;
  final String type; // 'voucher' | 'order'
  final String title;
  final Map<String, dynamic> payload;
  final String createdAtIso;
  final String? lastError;
  final int? companyId;
  final String? companyName;
  final bool isBlocked;

  OfflineDraftItem copyWith({String? lastError, bool? isBlocked}) {
    return OfflineDraftItem(
      companyId: companyId,
      companyName: companyName,
      isBlocked: isBlocked ?? this.isBlocked,
      id: id,
      type: type,
      title: title,
      payload: payload,
      createdAtIso: createdAtIso,
      lastError: lastError,
    );
  }

  Map<String, dynamic> toJson() => {
    'companyId': companyId,
    'companyName': companyName,
    'isBlocked': isBlocked,
    'id': id,
    'type': type,
    'title': title,
    'payload': payload,
    'createdAtIso': createdAtIso,
    if (lastError != null) 'lastError': lastError,
  };

  factory OfflineDraftItem.fromJson(Map<String, dynamic> json) {
    return OfflineDraftItem(
      id: json['id']?.toString() ?? '',
      companyId: int.tryParse('${json['companyId']}'),
      companyName: json['companyName']?.toString(),
      isBlocked: json['isBlocked'] == true,
      type: json['type']?.toString() ?? 'voucher',
      title: json['title']?.toString() ?? 'مسودة بدون عنوان',
      payload: (json['payload'] as Map?)?.cast<String, dynamic>() ?? const {},
      createdAtIso: json['createdAtIso']?.toString() ?? '',
      lastError: json['lastError']?.toString(),
    );
  }
}

class OfflineSyncResult {
  const OfflineSyncResult({
    required this.syncedCount,
    required this.failedCount,
  });

  final int syncedCount;
  final int failedCount;
}

class OfflineQueueService extends ChangeNotifier {
  OfflineQueueService._(this._storageKey, this._companyId);
  final int? _companyId;
  String? _companyName;

  // v1 has no owner. Leave it untouched rather than guessing ownership.
  final String? _storageKey;
  static final _queues = Expando<Map<String?, OfflineQueueService>>();

  static OfflineQueueService forApi(ApiService api) {
    final client = api.client;
    final queues = _queues[client] ??= {};
    String? key;
    final parts = client.token?.split('.');
    if (parts != null && parts.length == 3) {
      try {
        final claims = jsonDecode(
          utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
        );
        final id = claims is Map ? claims['sub'] : null;
        if (id is int && id > 0) {
          final companyPart = client.companyId ?? 0;
          key =
              'speed_exp_offline_draft_queue_v2_${Uri.encodeComponent(client.baseUrl)}_${id}_c$companyPart';
        }
      } on FormatException {
        // No draft access without a usable session identity.
      }
    }
    return queues.putIfAbsent(
      key,
      () => OfflineQueueService._(key, client.companyId),
    ).._companyName = client.companyName;
  }

  final List<OfflineDraftItem> _items = [];
  Future<void>? _loading;
  bool _isSyncing = false;

  List<OfflineDraftItem> get items => List.unmodifiable(_items);
  int get pendingCount => _items.length;
  bool get isSyncing => _isSyncing;

  Future<void> ensureLoaded() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_storageKey == null) return;
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final list = jsonDecode(raw) as List<dynamic>;
        _items
          ..clear()
          ..addAll(
            list.whereType<Map>().map(
              (m) => OfflineDraftItem.fromJson(m.cast<String, dynamic>()),
            ),
          );
      }
    } catch (_) {
      // Ignore storage corruption
    }
    notifyListeners();
  }

  Future<bool> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_storageKey == null) return false;
      return await prefs.setString(
        _storageKey,
        jsonEncode(_items.map((e) => e.toJson()).toList()),
      );
    } catch (_) {
      return false;
    }
  }

  static String newId() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  static String keyFor(String type, String id, {int? companyId}) =>
      'offline-$type-c${companyId ?? 0}-$id';

  Future<bool> enqueue({
    required String id,
    required String type,
    required String title,
    required Map<String, dynamic> payload,
  }) async {
    await ensureLoaded();
    if (_storageKey == null) throw StateError('يلزم تسجيل الدخول لحفظ المسودة');
    final item = OfflineDraftItem(
      companyId: _companyId,
      companyName: _companyName,
      id: id,
      type: type,
      title: title,
      payload: payload,
      createdAtIso: DateTime.now().toIso8601String(),
    );
    _items.add(item);
    final persisted = await _persist();
    notifyListeners();
    return persisted;
  }

  Future<void> removeById(String id) async {
    await ensureLoaded();
    _items.removeWhere((e) => e.id == id);
    await _persist();
    notifyListeners();
  }

  Future<void> clearAll() async {
    await ensureLoaded();
    _items.clear();
    await _persist();
    notifyListeners();
  }

  Future<OfflineSyncResult> syncAll(
    ApiService apiService, {
    String? retryId,
  }) async {
    final initialCompanyId = apiService.client.companyId;
    final token = apiService.client.token;
    final revision = apiService.client.sessionChanges.value;
    bool changed() =>
        apiService.client.token != token ||
        apiService.client.companyId != initialCompanyId ||
        apiService.client.sessionChanges.value != revision;
    await ensureLoaded();
    if (changed()) {
      return const OfflineSyncResult(syncedCount: 0, failedCount: 0);
    }
    if (!identical(this, forApi(apiService)) || _storageKey == null) {
      return OfflineSyncResult(syncedCount: 0, failedCount: _items.length);
    }
    if (_isSyncing || _items.isEmpty) {
      return const OfflineSyncResult(syncedCount: 0, failedCount: 0);
    }

    _isSyncing = true;
    notifyListeners();

    var synced = 0;
    var failed = 0;

    for (final item in List<OfflineDraftItem>.from(_items)) {
      if (changed()) break;
      if (retryId != null ? item.id != retryId : item.isBlocked) continue;
      if (item.companyId != null && item.companyId != initialCompanyId) {
        continue;
      }
      if (!_items.contains(item)) continue;
      final idemKey = keyFor(item.type, item.id, companyId: initialCompanyId);
      try {
        if (item.type == 'voucher') {
          final response = await apiService.client.post(
            '/vouchers',
            body: item.payload,
            extraHeaders: {'Idempotency-Key': idemKey},
          );
          final data = response['data'];
          if (changed()) break;
          if (data is! Map || (int.tryParse(data['id'].toString()) ?? 0) <= 0) {
            throw StateError('لم يؤكد الخادم رقم السند');
          }
          _items.remove(item);
          synced++;
        } else if (item.type == 'order') {
          final rawItems =
              (item.payload['items'] as List?)
                  ?.whereType<Map>()
                  .map((m) => m.cast<String, dynamic>())
                  .toList() ??
              const <Map<String, dynamic>>[];
          final order = await apiService.createOrder(
            projectId: (item.payload['projectId'] as num).toInt(),
            contractorId: (item.payload['contractorId'] as num?)?.toInt(),
            neededByDate: item.payload['neededByDate']?.toString(),
            notes: item.payload['notes']?.toString(),
            items: rawItems,
            idempotencyKey: idemKey,
          );
          if (changed()) break;
          if (order.id <= 0) throw StateError('لم يؤكد الخادم رقم الطلبية');
          _items.remove(item);
          synced++;
        } else {
          throw StateError('نوع مسودة غير مدعوم للمزامنة: ${item.type}');
        }
      } catch (e) {
        if (changed()) break;
        failed++;
        final index = _items.indexOf(item);
        final blocked =
            e is ApiException && const {403, 404, 409}.contains(e.statusCode);
        if (index >= 0) {
          _items[index] = item.copyWith(
            isBlocked: blocked,
            lastError: blocked
                ? 'أُوقفت المزامنة التلقائية (${e.statusCode}): ${e.message}'
                : e.toString(),
          );
        }
      }
    }

    await _persist();
    _isSyncing = false;
    notifyListeners();

    return OfflineSyncResult(syncedCount: synced, failedCount: failed);
  }
}
