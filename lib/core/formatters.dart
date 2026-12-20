import 'config.dart';

/// Pure string-based money & date formatting utilities.
/// Never converts monetary values to `double` to avoid floating-point precision loss.
class AppFormatters {
  const AppFormatters._();

  /// Formats a decimal string like `"12500.50"` or `"-5000.00"` into `"12,500.50"` or `"-5,000.00"`.
  static String formatMoney(String rawAmount, {bool showCurrency = false}) {
    final trimmed = rawAmount.trim();
    if (trimmed.isEmpty) {
      return showCurrency ? '0.00 ${AppConfig.defaultCurrency}' : '0.00';
    }

    final isNegative = trimmed.startsWith('-');
    final unsigned = isNegative ? trimmed.substring(1) : trimmed;
    final parts = unsigned.split('.');
    final intPart = parts[0].isEmpty ? '0' : parts[0];
    final decPart = parts.length > 1
        ? parts[1].padRight(2, '0').substring(0, parts[1].length >= 2 ? parts[1].length : 2)
        : '00';

    final buffer = StringBuffer();
    for (var i = 0; i < intPart.length; i++) {
      final remaining = intPart.length - i;
      if (i > 0 && remaining % 3 == 0) {
        buffer.write(',');
      }
      buffer.write(intPart[i]);
    }

    final formatted = '${isNegative ? '-' : ''}${buffer.toString()}.$decPart';
    return showCurrency ? '$formatted ${AppConfig.defaultCurrency}' : formatted;
  }

  /// Returns true if a decimal string represents a strictly negative value.
  static bool isNegativeAmount(String rawAmount) {
    final trimmed = rawAmount.trim();
    if (!trimmed.startsWith('-')) return false;
    final digitsOnly = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
    return digitsOnly.split('').any((c) => c != '0');
  }

  /// Returns true if a decimal string represents zero (`0`, `0.00`, `-0.00`).
  static bool isZeroAmount(String rawAmount) {
    final digitsOnly = rawAmount.replaceAll(RegExp(r'[^0-9]'), '');
    if (digitsOnly.isEmpty) return true;
    return digitsOnly.split('').every((c) => c == '0');
  }

  /// Formats a [DateTime] into backend `YYYY-MM-DD` format.
  static String formatIsoDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Returns today's date in `YYYY-MM-DD`.
  static String todayIso() => formatIsoDate(DateTime.now());

  /// Safely parses `YYYY-MM-DD` into a [DateTime].
  static DateTime? parseIsoDate(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    return DateTime.tryParse(value.trim());
  }

  // --- Arabic Enum Labels ---

  static String projectStatusLabel(String status) {
    switch (status) {
      case 'active':
        return 'نشط';
      case 'completed':
        return 'مكتمل';
      case 'on_hold':
        return 'متوقف مؤقتًا';
      default:
        return status;
    }
  }

  static String voucherStatusLabel(String status) {
    switch (status) {
      case 'draft':
        return 'مسودة';
      case 'confirmed':
        return 'مؤكد';
      case 'cancelled':
        return 'ملغى';
      default:
        return status;
    }
  }

  static String voucherDirectionLabel(String direction) {
    switch (direction) {
      case 'receipt':
        return 'سند قبض';
      case 'disbursement':
        return 'سند صرف';
      default:
        return direction;
    }
  }

  static String voucherPurposeLabel(String purpose) {
    switch (purpose) {
      case 'contractor_payment':
        return 'دفعة مقاول';
      case 'direct_expense':
        return 'مصروف مباشر';
      case 'client_receipt':
        return 'تحصيل عميل';
      case 'custody_funding':
        return 'تمويل عهدة';
      case 'custody_return':
        return 'إرجاع عهدة';
      case 'correction':
        return 'تصحيح / استرجاع';
      case 'other':
        return 'مصروفات مكتب / أخرى';
      default:
        return purpose;
    }
  }

  static String paymentMethodLabel(String method) {
    switch (method) {
      case 'cash':
        return 'نقدي (عهدة)';
      case 'bank_transfer':
        return 'تحويل بنكي';
      case 'cheque':
        return 'شيك';
      default:
        return method;
    }
  }

  static String chequeStatusLabel(String status) {
    switch (status) {
      case 'issued':
        return 'صادر';
      case 'delivered':
        return 'مسلّم (معلّق)';
      case 'cleared':
        return 'مصروف / مسوّى';
      case 'bounced':
        return 'مرتجع';
      case 'cancelled':
        return 'ملغى';
      default:
        return status;
    }
  }

  static String pnlResultLabel(String resultType) {
    switch (resultType) {
      case 'profit':
        return 'ربح';
      case 'loss':
        return 'خسارة';
      case 'breakeven':
        return 'تعادل';
      default:
        return resultType;
    }
  }

  static String movementTypeLabel(String type) {
    switch (type) {
      case 'opening':
        return 'رصيد افتتاحي';
      case 'inflow':
        return 'وارد / قبض';
      case 'outflow':
        return 'صادر / صرف';
      default:
        return type;
    }
  }

  static String bankTransactionTypeLabel(String type) {
    switch (type) {
      case 'opening':
        return 'رصيد افتتاحي';
      case 'bank_transfer':
        return 'تحويل بنكي';
      case 'cheque_settlement':
        return 'تسوية شيك';
      case 'custody_funding':
        return 'تمويل عهدة';
      case 'custody_return':
        return 'إرجاع عهدة';
      default:
        return type;
    }
  }

  static String costTypeLabel(String type) {
    switch (type) {
      case 'contractor_work':
        return 'عمل مقاول منفذ';
      case 'direct_expense':
        return 'مصروف مباشر';
      default:
        return type;
    }
  }

  static String adjustmentTypeLabel(String type) {
    switch (type) {
      case 'increase':
        return 'زيادة اتفاق';
      case 'decrease':
        return 'تخفيض اتفاق';
      default:
        return type;
    }
  }

  static String attachmentTypeLabel(String type) {
    final normalized = type.trim().toLowerCase();
    switch (normalized) {
      case 'supporting_doc':
      case 'supporting_document':
        return 'مستند مؤيد';
      case 'transfer_proof':
      case 'bank_transfer_proof':
        return 'إثبات تحويل بنكي';
      case 'payment_proof':
        return 'إثبات دفع';
      case 'receipt':
      case 'receipt_proof':
        return 'إيصال / سند استلام';
      case 'invoice':
        return 'فاتورة';
      case 'extract_document':
      case 'extract_doc':
        return 'مرفق مستخلص';
      case 'cheque_image':
      case 'cheque_copy':
        return 'صورة الشيك';
      case 'cheque_issued':
        return 'إثبات إصدار شيك';
      case 'cheque_delivered':
        return 'إثبات تسليم شيك';
      case 'cheque_cleared':
        return 'إثبات صرف / تسوية شيك';
      case 'cheque_bounced':
        return 'إشعار ارتداد شيك';
      case 'cheque_cancelled':
        return 'إثبات إلغاء شيك';
      case 'other':
      case '':
        return 'مرفق عام';
      default:
        if (normalized.startsWith('cheque_')) {
          return 'مرفق شيك';
        }
        return type;
    }
  }

  static String attachmentMimeLabel(String mimeType) {
    final normalized = mimeType.trim().toLowerCase();
    if (normalized.contains('pdf')) return 'ملف PDF';
    if (normalized.contains('jpeg') || normalized.contains('jpg')) {
      return 'صورة JPEG';
    }
    if (normalized.contains('png')) return 'صورة PNG';
    if (normalized.contains('webp')) return 'صورة WebP';
    if (normalized.startsWith('image/')) return 'صورة';
    return mimeType;
  }
}
