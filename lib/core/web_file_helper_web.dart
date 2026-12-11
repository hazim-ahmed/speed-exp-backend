import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Web implementation using `package:web/web.dart` + `dart:js_interop`
/// for opening, downloading, and printing PDF / binary attachments.
class WebFileHelper {
  const WebFileHelper._();

  static bool get isSupported => true;

  static web.Blob _createBlob(Uint8List bytes, String mimeType) {
    final parts = <JSAny>[bytes.toJS].toJS;
    return web.Blob(parts, web.BlobPropertyBag(type: mimeType));
  }

  /// Opens PDF bytes in a new browser tab for preview / native browser print.
  static void openPdfBytes(Uint8List bytes, {String filename = 'document.pdf'}) {
    final blob = _createBlob(bytes, 'application/pdf');
    final url = web.URL.createObjectURL(blob);
    web.window.open(url, '_blank');
    Future<void>.delayed(const Duration(minutes: 2), () {
      web.URL.revokeObjectURL(url);
    });
  }

  /// Opens PDF bytes in a new window/tab and triggers browser print if allowed,
  /// falling back gracefully to native PDF viewer.
  static void printPdfBytes(Uint8List bytes, {String filename = 'document.pdf'}) {
    final blob = _createBlob(bytes, 'application/pdf');
    final url = web.URL.createObjectURL(blob);
    final opened = web.window.open(url, '_blank');
    if (opened != null) {
      Future<void>.delayed(const Duration(milliseconds: 700), () {
        try {
          opened.print();
        } catch (_) {
          // Browser PDF viewer handles printing natively if cross-context print is blocked.
        }
      });
    }
    Future<void>.delayed(const Duration(minutes: 2), () {
      web.URL.revokeObjectURL(url);
    });
  }

  /// Triggers an immediate file download in the browser.
  static void downloadBytes(
    Uint8List bytes, {
    required String filename,
    String mimeType = 'application/octet-stream',
  }) {
    final blob = _createBlob(bytes, mimeType);
    final url = web.URL.createObjectURL(blob);
    final anchor = web.document.createElement('a') as web.HTMLAnchorElement;
    anchor.href = url;
    anchor.download = filename;
    anchor.style.display = 'none';
    web.document.body?.append(anchor);
    anchor.click();
    anchor.remove();
    Future<void>.delayed(const Duration(seconds: 10), () {
      web.URL.revokeObjectURL(url);
    });
  }
}
