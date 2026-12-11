import 'json_helpers.dart';

class AttachmentModel {
  const AttachmentModel({
    required this.id,
    this.voucherId,
    this.chequeEventId,
    required this.attachmentType,
    required this.originalName,
    this.storageKey,
    required this.mimeType,
    this.sizeBytes,
    this.uploadedBy,
    this.uploadedAt,
  });

  final int id;
  final int? voucherId;
  final int? chequeEventId;
  final String attachmentType;
  final String originalName;
  final String? storageKey;
  final String mimeType;
  final int? sizeBytes;
  final int? uploadedBy;
  final String? uploadedAt;

  factory AttachmentModel.fromJson(Map<String, dynamic> json) {
    return AttachmentModel(
      id: parseInt(json['id']),
      voucherId: parseNullableInt(json['voucher_id'] ?? json['voucherId']),
      chequeEventId:
          parseNullableInt(json['cheque_event_id'] ?? json['chequeEventId']),
      attachmentType:
          parseString(json['attachment_type'] ?? json['attachmentType']),
      originalName: parseString(json['original_name'] ?? json['originalName']),
      storageKey:
          parseNullableString(json['storage_key'] ?? json['storageKey']),
      mimeType: parseString(json['mime_type'] ?? json['mimeType']),
      sizeBytes: parseNullableInt(json['size_bytes'] ?? json['sizeBytes']),
      uploadedBy: parseNullableInt(json['uploaded_by'] ?? json['uploadedBy']),
      uploadedAt:
          parseNullableString(json['uploaded_at'] ?? json['uploadedAt']),
    );
  }
}
