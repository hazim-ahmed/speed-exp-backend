/// Parsing helpers for JSON responses from the Speed-Exp backend.
/// Monetary fields are ALWAYS kept as [String] (never converted to `double`).
int parseInt(dynamic value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim()) ?? fallback;
  return fallback;
}

int? parseNullableInt(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

String parseString(dynamic value, [String fallback = '']) {
  if (value == null) return fallback;
  return value.toString();
}

String? parseNullableString(dynamic value) {
  if (value == null) return null;
  return value.toString();
}

bool parseBool(dynamic value, [bool fallback = false]) {
  if (value is bool) return value;
  if (value is String) {
    final lower = value.toLowerCase();
    if (lower == 'true' || lower == '1') return true;
    if (lower == 'false' || lower == '0') return false;
  }
  if (value is num) return value != 0;
  return fallback;
}

/// Ensures any monetary JSON value is preserved as a decimal [String].
String parseMoneyString(dynamic value, [String fallback = '0.00']) {
  if (value == null) return fallback;
  final s = value.toString().trim();
  return s.isEmpty ? fallback : s;
}

Map<String, dynamic>? asJsonMap(dynamic value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) {
    return value.map((k, v) => MapEntry(k.toString(), v));
  }
  return null;
}

List<Map<String, dynamic>> asJsonList(dynamic value) {
  if (value is! List) return const [];
  return value.map(asJsonMap).whereType<Map<String, dynamic>>().toList();
}
