import '../core/attachment_picker.dart';

typedef WebFileDropCallback = void Function(PickedAttachmentData file);
typedef WebDragStateCallback = void Function(bool isDragging);

class WebDropBridge {
  WebDropBridge({
    required this.onFileDropped,
    required this.onDragStateChanged,
    this.onRejectMessage,
  });

  final WebFileDropCallback onFileDropped;
  final WebDragStateCallback onDragStateChanged;
  final void Function(String message)? onRejectMessage;

  static bool get isSupported => false;

  void attach() {}

  void detach() {}
}
