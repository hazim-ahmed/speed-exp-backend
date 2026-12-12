import 'dart:io';
import 'dart:typed_data';

import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

/// Mobile/Desktop implementation for PDF preview, binary file download, and opening.
class WebFileHelper {
  const WebFileHelper._();

  static bool get isSupported => true;

  static Future<void> _saveAndOpen(Uint8List bytes, String filename) async {
    final dir = await getTemporaryDirectory();
    final safeName = filename.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final file = File('${dir.path}${Platform.pathSeparator}$safeName');
    await file.writeAsBytes(bytes, flush: true);
    await OpenFilex.open(file.path);
  }

  static void openPdfBytes(Uint8List bytes, {String filename = 'document.pdf'}) {
    _saveAndOpen(bytes, filename);
  }

  static void printPdfBytes(Uint8List bytes, {String filename = 'document.pdf'}) {
    _saveAndOpen(bytes, filename);
  }

  static void downloadBytes(
    Uint8List bytes, {
    required String filename,
    String mimeType = 'application/octet-stream',
  }) {
    _saveAndOpen(bytes, filename);
  }
}
