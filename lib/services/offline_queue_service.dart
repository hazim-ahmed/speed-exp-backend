import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  });

  final String id;
  final String type; // 'voucher' | 'order'
  final String title;
  final Map<String, dynamic> payload;
  final String createdAtIso;
  final String? lastError;

  OfflineDraftItem copyWith({String? lastError}) {
    return OfflineDraftItem(
      id: id,
      type: type,
      title: title,
      payload: payload,
      createdAtIso: createdAtIso,
      lastError: lastError,
    );
  }

  Map<String, dynamic> toJson() => {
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
  OfflineQueueService._();

  static final OfflineQueueService instance = OfflineQueueService._();

  static const String _storageKey = 'speed_exp_offline_draft_queue_v1';

  final List<OfflineDraftItem> _items = [];
  bool _loaded = false;
  bool _isSyncing = false;

  List<OfflineDraftItem> get items => List.unmodifiable(_items);
  int get pendingCount => _items.length;
  bool get isSyncing => _isSyncing;

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final list = jsonDecode(raw) as List<dynamic>;
        _items
          ..clear()
          ..addAll(
            list
                .whereType<Map>()
                .map((m) => OfflineDraftItem.fromJson(m.cast<String, dynamic>())),
          );
      }
    } catch (_) {
      // Ignore storage corruption
    }
    notifyListeners();
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _storageKey,
        jsonEncode(_items.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<void> enqueue({
    required String type,
    required String title,
    required Map<String, dynamic> payload,
  }) async {
    await ensureLoaded();
    final item = OfflineDraftItem(
      id: '${DateTime.now().microsecondsSinceEpoch}',
      type: type,
      title: title,
      payload: payload,
      createdAtIso: DateTime.now().toIso8601String(),
    );
    _items.add(item);
    await _persist();
    notifyListeners();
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

  Future<OfflineSyncResult> syncAll(ApiService apiService) async {
    await ensureLoaded();
    if (_isSyncing || _items.isEmpty) {
      return const OfflineSyncResult(syncedCount: 0, failedCount: 0);
    }

    _isSyncing = true;
    notifyListeners();

    var synced = 0;
    var failed = 0;
    final remaining = <OfflineDraftItem>[];

    for (final item in List<OfflineDraftItem>.from(_items)) {
      try {
        if (item.type == 'voucher') {
          await apiService.client.post('/vouchers', body: item.payload);
          synced++;
        } else if (item.type == 'order') {
          final rawItems = (item.payload['items'] as List?)
                  ?.whereType<Map>()
                  .map((m) => m.cast<String, dynamic>())
                  .toList() ??
              const <Map<String, dynamic>>[];
          await apiService.createOrder(
            projectId: (item.payload['projectId'] as num).toInt(),
            contractorId: (item.payload['contractorId'] as num?)?.toInt(),
            neededByDate: item.payload['neededByDate']?.toString(),
            notes: item.payload['notes']?.toString(),
            items: rawItems,
          );
          synced++;
        } else {
          synced++;
        }
      } catch (e) {
        failed++;
        remaining.add(item.copyWith(lastError: e.toString()));
      }
    }

    _items
      ..clear()
      ..addAll(remaining);
    await _persist();
    _isSyncing = false;
    notifyListeners();

    return OfflineSyncResult(syncedCount: synced, failedCount: failed);
  }
}
