class ApiException implements Exception {
  const ApiException({
    required this.message,
    this.statusCode,
    this.code,
    this.details,
  });

  final String message;
  final int? statusCode;
  final String? code;
  final dynamic details;

  bool get isUnauthorized => statusCode == 401;
  bool get isNotFound => statusCode == 404;
  bool get isConflict => statusCode == 409;
  bool get isValidation => statusCode == 400 || statusCode == 422;

  factory ApiException.network([String? detail]) {
    return ApiException(
      code: 'NETWORK_ERROR',
      message: detail ?? 'تعذر الاتصال بالخادم. يرجى التحقق من تشغيل الخادم والاتصال بالشبكة.',
    );
  }

  factory ApiException.fromResponse({
    required int statusCode,
    Map<String, dynamic>? body,
  }) {
    final errorObj = body?['error'];
    if (errorObj is Map<String, dynamic>) {
      final msg = errorObj['message']?.toString().trim();
      return ApiException(
        statusCode: statusCode,
        code: errorObj['code']?.toString(),
        message: (msg != null && msg.isNotEmpty)
            ? msg
            : _defaultMessageForStatus(statusCode),
        details: errorObj['details'],
      );
    }
    return ApiException(
      statusCode: statusCode,
      code: 'HTTP_$statusCode',
      message: _defaultMessageForStatus(statusCode),
    );
  }

  static String _defaultMessageForStatus(int statusCode) {
    switch (statusCode) {
      case 400:
        return 'البيانات المدخلة غير صالحة.';
      case 401:
        return 'انتهت صلاحية الجلسة أو بيانات الدخول غير صحيحة. يرجى تسجيل الدخول مجددًا.';
      case 403:
        return 'ليس لديك صلاحية لتنفيذ هذا الإجراء.';
      case 404:
        return 'العنصر المطلوب غير موجود.';
      case 409:
        return 'تعارض في حالة العملية أو السجل موجود مسبقًا.';
      case 422:
        return 'تعذر تنفيذ العملية بسبب مخالفة قواعد المحاسبة.';
      default:
        if (statusCode >= 500) {
          return 'حدث خطأ داخلي في الخادم. يرجى المحاولة لاحقًا.';
        }
        return 'حدث خطأ غير متوقع (رمز الحالة: $statusCode).';
    }
  }

  @override
  String toString() => message;
}
