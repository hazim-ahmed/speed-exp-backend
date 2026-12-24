class WebPushSubscribeResult {
  const WebPushSubscribeResult({
    required this.ok,
    this.endpoint,
    this.p256dh,
    this.auth,
    this.error,
  });

  final bool ok;
  final String? endpoint;
  final String? p256dh;
  final String? auth;
  final String? error;
}

class WebPushHelper {
  static bool isSupported() => false;

  static String getPermission() => 'unsupported';

  static Future<bool> isSubscribed() async => false;

  static Future<WebPushSubscribeResult> subscribe(String publicKey) async {
    return const WebPushSubscribeResult(ok: false, error: 'unsupported');
  }

  static Future<String?> unsubscribe() async => null;
}
