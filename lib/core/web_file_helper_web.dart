import 'dart:convert';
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

  /// Opens an HTML document in a new tab and triggers the browser's native
  /// print dialog (which also supports Save as PDF). Returns `true` on Web.
  static Future<bool> printHtml(String html, {String title = 'document'}) async {
    final bytes = Uint8List.fromList(utf8.encode(html));
    final blob = _createBlob(bytes, 'text/html;charset=utf-8');
    final url = web.URL.createObjectURL(blob);
    final opened = web.window.open(url, '_blank');
    if (opened != null) {
      Future<void>.delayed(const Duration(milliseconds: 350), () {
        try {
          opened.document.title = title;
          opened.focus();
          opened.print();
        } catch (_) {
          // User can still press Ctrl+P in the opened tab.
        }
      });
      Future<void>.delayed(const Duration(minutes: 2), () {
        web.URL.revokeObjectURL(url);
      });
      return true;
    }

    // Fallback to hidden iframe if popup was blocked.
    final iframe = web.document.createElement('iframe') as web.HTMLIFrameElement;
    iframe.style.position = 'fixed';
    iframe.style.right = '0';
    iframe.style.bottom = '0';
    iframe.style.width = '0';
    iframe.style.height = '0';
    iframe.style.border = '0';
    iframe.src = url;
    web.document.body?.append(iframe);
    Future<void>.delayed(const Duration(milliseconds: 450), () {
      try {
        iframe.contentWindow?.focus();
        iframe.contentWindow?.print();
      } catch (_) {}
    });
    Future<void>.delayed(const Duration(minutes: 1), () {
      iframe.remove();
      web.URL.revokeObjectURL(url);
    });
    return true;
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
