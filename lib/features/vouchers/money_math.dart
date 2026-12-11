/// Exact integer-halala (10^-2) decimal string math utilities.
/// Strictly avoids `double` to preserve monetary precision.
class MoneyMath {
  const MoneyMath._();

  static final RegExp _positiveMoneyRegex = RegExp(r'^\d+(\.\d{1,2})?$');

  /// Validates that [raw] is a valid non-negative decimal string with up to 2 decimal places.
  static bool isValidDecimal(String raw) {
    return _positiveMoneyRegex.hasMatch(raw.trim());
  }

  /// Parses a decimal string (e.g. `"1250.5"`, `"1250.50"`, `"-10.25"`) into integer halalas (`BigInt`).
  /// Returns `null` if invalid.
  static BigInt? tryParseHalalas(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final isNegative = trimmed.startsWith('-');
    final unsigned = isNegative ? trimmed.substring(1) : trimmed;
    if (!_positiveMoneyRegex.hasMatch(unsigned)) return null;

    final parts = unsigned.split('.');
    final intPart = BigInt.tryParse(parts[0]);
    if (intPart == null) return null;

    final decStr = parts.length > 1 ? parts[1].padRight(2, '0') : '00';
    final decPart = BigInt.tryParse(decStr);
    if (decPart == null) return null;

    final total = intPart * BigInt.from(100) + decPart;
    return isNegative ? -total : total;
  }

  /// Returns `true` if [raw] is a valid strictly positive (> 0.00) decimal string.
  static bool isPositive(String raw) {
    final halalas = tryParseHalalas(raw);
    return halalas != null && halalas > BigInt.zero;
  }

  /// Formats integer halalas (`BigInt`) into a normalized `"1234.50"` string.
  static String formatHalalas(BigInt halalas) {
    final isNegative = halalas.isNegative;
    final abs = halalas.abs();
    final hundred = BigInt.from(100);
    final intPart = abs ~/ hundred;
    final decPart = (abs % hundred).toString().padLeft(2, '0');
    return '${isNegative ? '-' : ''}$intPart.$decPart';
  }

  /// Sums a list of decimal strings using exact `BigInt` halalas.
  /// Unparseable entries are treated as zero.
  static String sumStrings(Iterable<String> values) {
    var total = BigInt.zero;
    for (final v in values) {
      final h = tryParseHalalas(v);
      if (h != null) {
        total += h;
      }
    }
    return formatHalalas(total);
  }

  /// Compares two decimal strings for exact numeric equality (e.g. `"100"` == `"100.00"`).
  static bool areEqual(String a, String b) {
    final ha = tryParseHalalas(a);
    final hb = tryParseHalalas(b);
    if (ha == null || hb == null) return false;
    return ha == hb;
  }

  /// Infers a MIME type from a filename extension for multipart uploads.
  static String guessMimeType(String filename) {
    final lower = filename.toLowerCase();
    if (lower.endsWith('.pdf')) return 'application/pdf';
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.webp')) return 'image/webp';
    return 'application/octet-stream';
  }

  /// Enhances backend API error messages with clear Arabic explanations for known error codes,
  /// and appends field-level validation messages when `code == 'VALIDATION_ERROR'` and `details` is present.
  static String friendlyErrorMessage(
    String? code,
    String fallbackMessage, {
    dynamic details,
  }) {
    switch (code) {
      case 'VALIDATION_ERROR':
        if (details is List && details.isNotEmpty) {
          final msgs = <String>[];
          for (final item in details) {
            if (item is Map) {
              final msg = item['message']?.toString().trim();
              if (msg != null && msg.isNotEmpty) {
                msgs.add(msg);
              }
            } else if (item != null) {
              final msg = item.toString().trim();
              if (msg.isNotEmpty) {
                msgs.add(msg);
              }
            }
          }
          if (msgs.isNotEmpty) {
            return '$fallbackMessage\n• ${msgs.join('\n• ')}';
          }
        }
        return fallbackMessage;
      case 'INSUFFICIENT_CUSTODY_BALANCE':
        return 'رصيد العهدة النقدية غير كافٍ لتأكيد هذا السند. ($fallbackMessage)';
      case 'BANK_PROOF_REQUIRED':
        return 'يجب إرفاق إثبات التحويل البنكي (ملف PDF أو صورة) قبل تأكيد سند التحويل البنكي.';
      case 'CONTRACTOR_OVERPAYMENT':
        return 'المبلغ يتجاوز الرصيد المتاح للدفع في حساب المقاول للمشروع. ($fallbackMessage)';
      case 'CUSTODY_NOT_FOUND':
        return 'لا توجد عهدة نقدية مفتوحة لحسابك. يرجى إنشاء العهدة أولًا من شاشة العهدة النقدية.';
      case 'NETWORK_ERROR':
        return 'تعذر الاتصال بالخادم. تم التحقق من حالة السند على الخادم.';
      default:
        return fallbackMessage;
    }
  }
}
