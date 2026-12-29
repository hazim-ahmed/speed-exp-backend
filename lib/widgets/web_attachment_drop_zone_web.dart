import 'dart:js_interop';

import 'package:web/web.dart' as web;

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

  static bool get isSupported => true;
  static const int _maxBytes = 10 * 1024 * 1024;
  static const Set<String> _allowedExts = {
    'pdf',
    'png',
    'jpg',
    'jpeg',
    'webp',
  };

  static final List<WebDropBridge> _activeStack = <WebDropBridge>[];
  static bool _listenersInstalled = false;
  static int _dragDepth = 0;

  static JSFunction? _onDragEnter;
  static JSFunction? _onDragOver;
  static JSFunction? _onDragLeave;
  static JSFunction? _onDrop;

  static WebDropBridge? get _top =>
      _activeStack.isEmpty ? null : _activeStack.last;

  static void _installListenersIfNeeded() {
    if (_listenersInstalled) return;
    _listenersInstalled = true;

    _onDragEnter = ((web.Event event) {
      final top = _top;
      if (top == null) return;
      event.preventDefault();
      _dragDepth++;
      top.onDragStateChanged(true);
    }).toJS;

    _onDragOver = ((web.Event event) {
      final top = _top;
      if (top == null) return;
      event.preventDefault();
    }).toJS;

    _onDragLeave = ((web.Event event) {
      final top = _top;
      if (top == null) return;
      event.preventDefault();
      _dragDepth = (_dragDepth - 1).clamp(0, 100);
      if (_dragDepth == 0) {
        top.onDragStateChanged(false);
      }
    }).toJS;

    _onDrop = ((web.Event rawEvent) {
      final top = _top;
      if (top == null) return;
      rawEvent.preventDefault();
      _dragDepth = 0;
      top.onDragStateChanged(false);

      final dragEvent = rawEvent as web.DragEvent;
      final files = dragEvent.dataTransfer?.files;
      if (files == null || files.length == 0) return;
      final file = files.item(0);
      if (file == null) return;
      top._processDroppedFile(file);
    }).toJS;

    web.window.addEventListener('dragenter', _onDragEnter);
    web.window.addEventListener('dragover', _onDragOver);
    web.window.addEventListener('dragleave', _onDragLeave);
    web.window.addEventListener('drop', _onDrop);
  }

  static void _uninstallListeners() {
    if (!_listenersInstalled) return;
    web.window.removeEventListener('dragenter', _onDragEnter);
    web.window.removeEventListener('dragover', _onDragOver);
    web.window.removeEventListener('dragleave', _onDragLeave);
    web.window.removeEventListener('drop', _onDrop);
    _onDragEnter = null;
    _onDragOver = null;
    _onDragLeave = null;
    _onDrop = null;
    _listenersInstalled = false;
    _dragDepth = 0;
  }

  Future<void> _processDroppedFile(web.File file) async {
    final name = file.name.trim();
    final dotIdx = name.lastIndexOf('.');
    final ext = dotIdx >= 0 ? name.substring(dotIdx + 1).toLowerCase() : '';
    if (!_allowedExts.contains(ext)) {
      onRejectMessage?.call(
        'صيغة الملف غير مدعومة. الصيغ المسموحة: PDF, PNG, JPG, WEBP.',
      );
      return;
    }
    if (file.size > _maxBytes) {
      onRejectMessage?.call(
        'حجم الملف يتجاوز الحد الأقصى المسموح به (10 ميجابايت).',
      );
      return;
    }
    try {
      final buffer = await file.arrayBuffer().toDart;
      final bytes = buffer.toDart.asUint8List();
      if (bytes.isEmpty) {
        onRejectMessage?.call('الملف المختار فارغ.');
        return;
      }
      onFileDropped(
        PickedAttachmentData(
          bytes: bytes,
          filename: name,
          mimeType: AttachmentPickerHelper.guessMimeType(name),
        ),
      );
    } catch (_) {
      onRejectMessage?.call('تعذر قراءة الملف المسحوب. جرّب اختياره يدويًا.');
    }
  }

  void attach() {
    _installListenersIfNeeded();
    _activeStack.remove(this);
    _activeStack.add(this);
  }

  void detach() {
    _activeStack.remove(this);
    if (_activeStack.isEmpty) {
      _uninstallListeners();
    }
  }
}
