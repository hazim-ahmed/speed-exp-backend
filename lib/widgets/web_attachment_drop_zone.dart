import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../core/attachment_picker.dart';
import '../core/theme.dart';
import '../core/typography.dart';
import '../core/web_file_helper.dart';
import 'web_attachment_drop_zone_stub.dart'
    if (dart.library.js_interop) 'web_attachment_drop_zone_web.dart';

/// Unified attachment selector with Web HTML5 drag-and-drop, mobile camera
/// option, live image thumbnail / PDF preview, file size badge, and
/// replace/remove controls.
class WebAttachmentDropZone extends StatefulWidget {
  const WebAttachmentDropZone({
    super.key,
    required this.selectedFile,
    required this.onChanged,
    this.label = 'إرفاق مستند أو صورة إثبات (PDF / صورة)',
    this.hint = 'اسحب الملف وأفلته هنا بالماوس، أو اضغط لاختيار ملف (حتى 10 ميجابايت)',
    this.enabled = true,
    this.isRequired = false,
  });

  final PickedAttachmentData? selectedFile;
  final ValueChanged<PickedAttachmentData?> onChanged;
  final String label;
  final String hint;
  final bool enabled;
  final bool isRequired;

  @override
  State<WebAttachmentDropZone> createState() => _WebAttachmentDropZoneState();
}

class _WebAttachmentDropZoneState extends State<WebAttachmentDropZone> {
  late final WebDropBridge _bridge;
  bool _isDragging = false;
  String? _localError;

  @override
  void initState() {
    super.initState();
    _bridge = WebDropBridge(
      onFileDropped: (file) {
        if (!mounted || !widget.enabled) return;
        setState(() => _localError = null);
        widget.onChanged(file);
      },
      onDragStateChanged: (dragging) {
        if (!mounted || !widget.enabled) return;
        if (_isDragging != dragging) {
          setState(() => _isDragging = dragging);
        }
      },
      onRejectMessage: (msg) {
        if (!mounted) return;
        setState(() => _localError = msg);
      },
    );
    if (widget.enabled) {
      _bridge.attach();
    }
  }

  @override
  void didUpdateWidget(covariant WebAttachmentDropZone oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled != oldWidget.enabled) {
      if (widget.enabled) {
        _bridge.attach();
      } else {
        _bridge.detach();
      }
    }
  }

  @override
  void dispose() {
    _bridge.detach();
    super.dispose();
  }

  Future<void> _pickFile() async {
    if (!widget.enabled) return;
    final picked = await AttachmentPickerHelper.pickFromFiles();
    if (!mounted || picked == null) return;
    setState(() => _localError = null);
    widget.onChanged(picked);
  }

  Future<void> _pickCamera() async {
    if (!widget.enabled) return;
    final picked = await AttachmentPickerHelper.pickFromCamera();
    if (!mounted || picked == null) return;
    setState(() => _localError = null);
    widget.onChanged(picked);
  }

  void _previewFile(PickedAttachmentData file) {
    if (file.mimeType == 'application/pdf') {
      if (WebFileHelper.isSupported) {
        WebFileHelper.openPdfBytes(file.bytes, filename: file.filename);
      }
      return;
    }
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720, maxHeight: 680),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        file.filename,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      tooltip: 'إغلاق المعاينة',
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: InteractiveViewer(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Image.memory(file.bytes, fit: BoxFit.contain),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    final mb = kb / 1024;
    return '${mb.toStringAsFixed(2)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final file = widget.selectedFile;
    final isImage = file != null && file.mimeType.startsWith('image/');
    final isPdf = file != null && file.mimeType == 'application/pdf';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                widget.isRequired ? '${widget.label} *' : widget.label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (file == null)
          InkWell(
            onTap: widget.enabled ? _pickFile : null,
            borderRadius: BorderRadius.circular(12),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              decoration: BoxDecoration(
                color: _isDragging
                    ? primary.withValues(alpha: 0.08)
                    : AppTheme.surfaceBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _isDragging ? primary : AppTheme.borderStrong,
                  width: _isDragging ? 2 : 1.2,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _isDragging
                        ? Icons.file_download_outlined
                        : Icons.cloud_upload_outlined,
                    size: 28,
                    color: primary,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _isDragging
                        ? 'أفلت الملف هنا لإرفاقه فورًا'
                        : widget.hint,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight:
                          _isDragging ? FontWeight.w700 : FontWeight.w500,
                      color: _isDragging ? primary : AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: widget.enabled ? _pickFile : null,
                        icon: const Icon(Icons.attach_file, size: 18),
                        label: const Text('اختيار ملف'),
                      ),
                      if (!kIsWeb)
                        OutlinedButton.icon(
                          onPressed: widget.enabled ? _pickCamera : null,
                          icon: const Icon(Icons.camera_alt_outlined, size: 18),
                          label: const Text('التقاط بالكاميرا'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          )
        else
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: primary.withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                if (isImage)
                  InkWell(
                    onTap: () => _previewFile(file),
                    borderRadius: BorderRadius.circular(8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(
                        file.bytes,
                        width: 60,
                        height: 60,
                        fit: BoxFit.cover,
                      ),
                    ),
                  )
                else
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: AppTheme.negativeContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.picture_as_pdf_outlined,
                      color: AppTheme.negativeColor,
                      size: 28,
                    ),
                  ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        file.filename,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${isPdf ? "PDF" : "صورة"} • ${_formatSize(file.bytes.length)}',
                        style: AppTypography.tabular(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (isImage || (isPdf && WebFileHelper.isSupported))
                  IconButton(
                    tooltip: 'معاينة المرفق',
                    onPressed: () => _previewFile(file),
                    icon: const Icon(Icons.visibility_outlined),
                  ),
                IconButton(
                  tooltip: 'استبدال الملف',
                  onPressed: widget.enabled ? _pickFile : null,
                  icon: const Icon(Icons.swap_horiz_rounded),
                ),
                IconButton(
                  tooltip: 'إزالة الملف',
                  onPressed:
                      widget.enabled ? () => widget.onChanged(null) : null,
                  icon: const Icon(
                    Icons.delete_outline,
                    color: AppTheme.negativeColor,
                  ),
                ),
              ],
            ),
          ),
        if (_localError != null) ...[
          const SizedBox(height: 6),
          Text(
            _localError!,
            style: const TextStyle(
              fontSize: 12,
              color: AppTheme.negativeColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ],
    );
  }
}
