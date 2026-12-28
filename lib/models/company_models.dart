import 'json_helpers.dart';

class CompanySummary {
  const CompanySummary({
    required this.id,
    required this.code,
    required this.name,
    this.isDefault = false,
    this.legalName,
    this.crNumber,
    this.vatNumber,
    this.address,
    this.phone,
  });
  final String? legalName;
  final String? crNumber;
  final String? vatNumber;
  final String? address;
  final String? phone;
  String get displayLegalName =>
      (legalName != null && legalName!.trim().isNotEmpty)
      ? legalName!.trim()
      : name;
  final int id;
  final String code;
  final String name;
  final bool isDefault;

  factory CompanySummary.fromJson(Map<String, dynamic> json) => CompanySummary(
    id: parseInt(json['id']),
    code: parseString(json['code']),
    name: parseString(json['name']),
    legalName: parseNullableString(json['legalName'] ?? json['legal_name']),
    crNumber: parseNullableString(json['crNumber'] ?? json['cr_number']),
    vatNumber: parseNullableString(json['vatNumber'] ?? json['vat_number']),
    address: parseNullableString(json['address']),
    phone: parseNullableString(json['phone']),
    isDefault: parseBool(json['isDefault'] ?? json['is_default']),
  );
}
