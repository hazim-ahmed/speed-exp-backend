import 'dart:typed_data';

/// Non-web stub for PDF preview / binary file download / printing.
class WebFileHelper {
  const WebFileHelper._();

  static bool get isSupported => false;

  static void openPdfBytes(Uint8List bytes, {String filename = 'document.pdf'}) {
    throw UnsupportedError('معاينة PDF متاحة حاليًا على متصفح الويب.');
  }

  static void printPdfBytes(Uint8List bytes, {String filename = 'document.pdf'}) {
    throw UnsupportedError('طباعة PDF متاحة حاليًا على متصفح الويب.');
  }

  static void downloadBytes(
    Uint8List bytes, {
    required String filename,
    String mimeType = 'application/octet-stream',
  }) {
    throw UnsupportedError('تنزيل الملفات متاح حاليًا على متصفح الويب.');
  }
}
