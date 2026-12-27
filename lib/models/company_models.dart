import 'json_helpers.dart';

class CompanySummary {
  const CompanySummary({required this.id, required this.code, required this.name, this.isDefault = false});
  final int id;
  final String code;
  final String name;
  final bool isDefault;

  factory CompanySummary.fromJson(Map<String, dynamic> json) => CompanySummary(
        id: parseInt(json['id']),
        code: parseString(json['code']),
        name: parseString(json['name']),
        isDefault: parseBool(json['isDefault'] ?? json['is_default']),
      );
}
