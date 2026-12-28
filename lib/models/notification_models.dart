import 'json_helpers.dart';

class AppNotificationModel {
  final int? companyId;
  const AppNotificationModel({
    this.companyId,
    required this.id,
    required this.userId,
    required this.type,
    required this.title,
    required this.body,
    this.entityType,
    this.entityId,
    required this.isRead,
    this.readAt,
    required this.createdAt,
  });

  final int id;
  final int userId;
  final String type;
  final String title;
  final String body;
  final String? entityType;
  final int? entityId;
  final bool isRead;
  final String? readAt;
  final String createdAt;

  AppNotificationModel copyWith({
    bool? isRead,
    String? readAt,
  }) {
    return AppNotificationModel(
      companyId: companyId,
      id: id,
      userId: userId,
      type: type,
      title: title,
      body: body,
      entityType: entityType,
      entityId: entityId,
      isRead: isRead ?? this.isRead,
      readAt: readAt ?? this.readAt,
      createdAt: createdAt,
    );
  }

  factory AppNotificationModel.fromJson(Map<String, dynamic> json) {
    final rawEntityType =
        parseNullableString(json['entityType'] ?? json['entity_type'])?.trim();
    final rawReadAt =
        parseNullableString(json['readAt'] ?? json['read_at'])?.trim();
    final normalizedReadAt =
        (rawReadAt != null && rawReadAt.isNotEmpty) ? rawReadAt : null;
    final rawIsRead = json['isRead'] ?? json['is_read'];
    final isRead = rawIsRead != null
        ? (parseBool(rawIsRead) || normalizedReadAt != null)
        : normalizedReadAt != null;

    return AppNotificationModel(
      companyId: parseNullableInt(json['companyId'] ?? json['company_id']),
      id: parseInt(json['id']),
      userId: parseInt(json['userId'] ?? json['user_id']),
      type: parseString(json['type']),
      title: parseString(json['title']),
      body: parseString(json['body']),
      entityType:
          (rawEntityType != null && rawEntityType.isNotEmpty) ? rawEntityType : null,
      entityId: parseNullableInt(json['entityId'] ?? json['entity_id']),
      isRead: isRead,
      readAt: normalizedReadAt,
      createdAt: parseString(json['createdAt'] ?? json['created_at']),
    );
  }
}

class NotificationsFeedModel {
  const NotificationsFeedModel({
    required this.unreadCount,
    required this.items,
  });

  final int unreadCount;
  final List<AppNotificationModel> items;

  factory NotificationsFeedModel.fromJson(Map<String, dynamic> json) {
    final items = asJsonList(json['items'] ?? json['notifications'])
        .map(AppNotificationModel.fromJson)
        .toList();
    final rawUnread = json['unreadCount'] ?? json['unread_count'];
    final unreadCount = rawUnread != null
        ? parseInt(rawUnread)
        : items.where((item) => !item.isRead).length;

    return NotificationsFeedModel(
      unreadCount: unreadCount < 0 ? 0 : unreadCount,
      items: items,
    );
  }
}
