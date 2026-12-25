import 'json_helpers.dart';

class AuditEventModel {
  const AuditEventModel({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.action,
    required this.actorUserId,
    this.actorName,
    this.actorLoginName,
    this.actorRole,
    required this.occurredAt,
    this.reason,
    this.metadata,
  });

  final int id;
  final String entityType;
  final int entityId;
  final String action;
  final int actorUserId;
  final String? actorName;
  final String? actorLoginName;
  final String? actorRole;
  final String occurredAt;
  final String? reason;
  final Map<String, dynamic>? metadata;

  factory AuditEventModel.fromJson(Map<String, dynamic> json) {
    return AuditEventModel(
      id: parseInt(json['id']),
      entityType: parseString(json['entityType'] ?? json['entity_type']),
      entityId: parseInt(json['entityId'] ?? json['entity_id']),
      action: parseString(json['action']),
      actorUserId: parseInt(json['actorUserId'] ?? json['actor_user_id']),
      actorName: parseNullableString(json['actorName'] ?? json['actor_name']),
      actorLoginName: parseNullableString(
        json['actorLoginName'] ?? json['actor_login_name'],
      ),
      actorRole: parseNullableString(json['actorRole'] ?? json['actor_role']),
      occurredAt: parseString(json['occurredAt'] ?? json['occurred_at']),
      reason: parseNullableString(json['reason']),
      metadata: asJsonMap(json['metadata']),
    );
  }
}
