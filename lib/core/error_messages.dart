import 'dart:async';

import 'api_exception.dart';

/// Maps exceptions into clean, actionable Arabic messages without leaking
/// raw technical stack traces or `$e` strings to end users.
class AppErrorMessages {
  const AppErrorMessages._();

  static String friendly(
    Object error, {
    String fallback = 'تعذر إتمام العملية حاليًا. تحقق من الاتصال ثم أعد المحاولة.',
  }) {
    if (error is ApiException) {
      final msg = error.message.trim();
      if (msg.isNotEmpty) return msg;
    }
    if (error is TimeoutException) {
      return 'انتهت مهلة الاتصال بالخادم. يرجى التحقق من الإنترنت والمحاولة مرة أخرى.';
    }
    if (error is FormatException) {
      return 'صيغة البيانات المدخلة أو المستلمة غير صالحة. يرجى مراجعة الحقول والمحاولة مجددًا.';
    }
    if (error is StateError) {
      final msg = error.message.trim();
      if (msg.isNotEmpty && _containsArabic(msg)) {
        return msg;
      }
    }
    return fallback;
  }

  static bool _containsArabic(String value) {
    return RegExp(r'[\u0600-\u06FF]').hasMatch(value);
  }
}
