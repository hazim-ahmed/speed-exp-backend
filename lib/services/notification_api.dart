import '../models/json_helpers.dart';
import '../models/notification_models.dart';
import 'api_service.dart';

extension NotificationApi on ApiService {
  Future<NotificationsFeedModel> getNotifications() async {
    final res = await client.get('/notifications');
    final dataMap = asJsonMap(res['data']);
    if (dataMap != null) {
      return NotificationsFeedModel.fromJson(dataMap);
    }
    if (res['data'] is List) {
      final items =
          asJsonList(res['data']).map(AppNotificationModel.fromJson).toList();
      return NotificationsFeedModel(
        unreadCount: items.where((item) => !item.isRead).length,
        items: items,
      );
    }
    return const NotificationsFeedModel(
      unreadCount: 0,
      items: [],
    );
  }

  Future<AppNotificationModel?> markNotificationRead(int notificationId) async {
    final res = await client.post(
      '/notifications/$notificationId/read',
      body: const {},
    );
    final dataMap = asJsonMap(res['data']);
    if (dataMap == null) return null;
    if (dataMap.containsKey('id')) {
      return AppNotificationModel.fromJson(dataMap);
    }
    final nested = asJsonMap(dataMap['notification']);
    if (nested != null) {
      return AppNotificationModel.fromJson(nested);
    }
    return null;
  }

  Future<int> markAllNotificationsRead() async {
    final res = await client.post(
      '/notifications/read-all',
      body: const {},
    );
    final dataMap = asJsonMap(res['data']);
    return parseInt(dataMap?['updated'] ?? dataMap?['updatedCount']);
  }

  Future<void> registerDeviceToken(
    String token, {
    String platform = 'android',
  }) async {
    await client.post(
      '/notifications/devices',
      body: {
        'token': token,
        'platform': platform,
      },
    );
  }

  Future<void> unregisterDeviceToken(String token) async {
    await client.post(
      '/notifications/devices/remove',
      body: {'token': token},
    );
  }
}
