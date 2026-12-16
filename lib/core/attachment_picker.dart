import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';

class PickedAttachmentData {
  const PickedAttachmentData({
    required this.bytes,
    required this.filename,
    required this.mimeType,
  });

  final Uint8List bytes;
  final String filename;
  final String mimeType;
}

class AttachmentPickerHelper {
  const AttachmentPickerHelper._();

  static final ImagePicker _imagePicker = ImagePicker();

  static String guessMimeType(String filename) {
    final lower = filename.toLowerCase();
    if (lower.endsWith('.pdf')) return 'application/pdf';
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  static Future<PickedAttachmentData?> pickFromCamera() async {
    final xfile = await _imagePicker.pickImage(
      source: ImageSource.camera,
      imageQuality: 82,
      maxWidth: 1920,
    );
    if (xfile == null) return null;
    final bytes = await xfile.readAsBytes();
    final rawName = xfile.name.trim();
    final filename = rawName.isEmpty
        ? 'camera_${DateTime.now().millisecondsSinceEpoch}.jpg'
        : (rawName.contains('.') ? rawName : '$rawName.jpg');
    return PickedAttachmentData(
      bytes: bytes,
      filename: filename,
      mimeType: guessMimeType(filename),
    );
  }

  static Future<PickedAttachmentData?> pickFromFiles() async {
    final result = await FilePicker.platform.pickFiles(
      withData: true,
      type: FileType.custom,
      allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg', 'webp'],
    );
    if (result == null || result.files.isEmpty) return null;
    final file = result.files.first;
    final bytes = file.bytes;
    if (bytes == null) return null;
    return PickedAttachmentData(
      bytes: bytes,
      filename: file.name,
      mimeType: guessMimeType(file.name),
    );
  }
}
