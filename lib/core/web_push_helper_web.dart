import 'dart:convert';
import 'dart:js_interop';

@JS('bunyanWebPush.isSupported')
external JSBoolean _jsIsSupported();

@JS('bunyanWebPush.getPermission')
external JSString _jsGetPermission();

@JS('bunyanWebPush.isSubscribed')
external JSPromise<JSBoolean> _jsIsSubscribed();

@JS('bunyanWebPush.subscribe')
external JSPromise<JSString> _jsSubscribe(JSString publicKey);

@JS('bunyanWebPush.unsubscribe')
external JSPromise<JSString> _jsUnsubscribe();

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
  static bool isSupported() {
    try {
      return _jsIsSupported().toDart;
    } catch (_) {
      return false;
    }
  }

  static String getPermission() {
    try {
      return _jsGetPermission().toDart;
    } catch (_) {
      return 'unsupported';
    }
  }

  static Future<bool> isSubscribed() async {
    try {
      final res = await _jsIsSubscribed().toDart;
      return res.toDart;
    } catch (_) {
      return false;
    }
  }

  static Future<WebPushSubscribeResult> subscribe(String publicKey) async {
    try {
      final raw = (await _jsSubscribe(publicKey.toJS).toDart).toDart;
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return WebPushSubscribeResult(
        ok: map['ok'] == true,
        endpoint: map['endpoint']?.toString(),
        p256dh: map['p256dh']?.toString(),
        auth: map['auth']?.toString(),
        error: map['error']?.toString(),
      );
    } catch (_) {
      return const WebPushSubscribeResult(ok: false, error: 'error');
    }
  }

  static Future<String?> unsubscribe() async {
    try {
      final endpoint = (await _jsUnsubscribe().toDart).toDart;
      return endpoint.isEmpty ? null : endpoint;
    } catch (_) {
      return null;
    }
  }
}
