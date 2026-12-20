import 'dart:io';
import 'dart:typed_data';

import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Mobile/Desktop implementation for PDF preview, binary file download, and opening.
///
/// Files are written to the app's temporary directory and then handed to the
/// system: PDFs are opened in a viewer when one exists, and every other file
/// (Excel, attachments) goes through the native share sheet so the user can
/// save it to Files/Drive, open it in Excel, or send it via WhatsApp.
class WebFileHelper {
  const WebFileHelper._();

  static bool get isSupported => true;

  static String _mimeFor(String filename, String fallback) {
    final lower = filename.toLowerCase();
    if (lower.endsWith('.pdf')) return 'application/pdf';
    if (lower.endsWith('.xlsx')) {
      return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
    }
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.webp')) return 'image/webp';
    return fallback;
  }

  static Future<File> _writeTemp(Uint8List bytes, String filename) async {
    final dir = await getTemporaryDirectory();
    final safeName = filename.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final file = File('${dir.path}${Platform.pathSeparator}$safeName');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  static Future<void> _share(File file, String mimeType) async {
    await Share.shareXFiles(
      [XFile(file.path, mimeType: mimeType)],
      subject: file.uri.pathSegments.last,
    );
  }

  static Future<void> _openOrShare(
    Uint8List bytes,
    String filename,
    String mimeType,
  ) async {
    try {
      final file = await _writeTemp(bytes, filename);
      try {
        final result = await OpenFilex.open(file.path, type: mimeType);
        if (result.type == ResultType.done) return;
      } catch (_) {
        // Fall through to the share sheet.
      }
      await _share(file, mimeType);
    } catch (_) {
      // Never crash the UI because of a failed hand-off to the system.
    }
  }

  static Future<void> openPdfBytes(
    Uint8List bytes, {
    String filename = 'document.pdf',
  }) =>
      _openOrShare(bytes, filename, 'application/pdf');

  static Future<void> printPdfBytes(
    Uint8List bytes, {
    String filename = 'document.pdf',
  }) =>
      _openOrShare(bytes, filename, 'application/pdf');

  static Future<bool> printHtml(
    String html, {
    String title = 'document',
  }) async =>
      false;

  static Future<void> downloadBytes(
    Uint8List bytes, {
    required String filename,
    String mimeType = 'application/octet-stream',
  }) async {
    final resolvedMime = _mimeFor(filename, mimeType);
    try {
      final file = await _writeTemp(bytes, filename);
      await _share(file, resolvedMime);
    } catch (_) {
      // Never crash the UI because of a failed hand-off to the system.
    }
  }
}
