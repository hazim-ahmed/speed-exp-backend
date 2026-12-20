import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../models/models.dart';
import '../../services/services.dart';
import '../../widgets/widgets.dart';
import '../banks/bank_dialogs.dart';

class ChequeTransitionInput {
  const ChequeTransitionInput({
    required this.eventDate,
    this.note,
  });

  final String eventDate;
  final String? note;
}

String _inferMimeType(String filename) {
  final lower = filename.toLowerCase();
  if (lower.endsWith('.pdf')) return 'application/pdf';
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
  if (lower.endsWith('.webp')) return 'image/webp';
  return 'application/octet-stream';
}

Future<ChequeTransitionInput?> showChequeTransitionDialog(
  BuildContext context, {
  required ChequeModel cheque,
  required String actionTitle,
  required String actionDescription,
  required Color accentColor,
}) {
  return showDialog<ChequeTransitionInput>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ChequeTransitionDialog(
      cheque: cheque,
      actionTitle: actionTitle,
      actionDescription: actionDescription,
      accentColor: accentColor,
    ),
  );
}

class _ChequeTransitionDialog extends StatefulWidget {
  const _ChequeTransitionDialog({
    required this.cheque,
    required this.actionTitle,
    required this.actionDescription,
    required this.accentColor,
  });

  final ChequeModel cheque;
  final String actionTitle;
  final String actionDescription;
  final Color accentColor;

  @override
  State<_ChequeTransitionDialog> createState() =>
      _ChequeTransitionDialogState();
}

class _ChequeTransitionDialogState extends State<_ChequeTransitionDialog> {
  final _noteController = TextEditingController();
  String _eventDate = AppFormatters.todayIso();

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.actionTitle),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: widget.accentColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: widget.accentColor.withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'شيك رقم: ${widget.cheque.chequeNo}',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: widget.accentColor,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.actionDescription,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            DateField(
              label: 'تاريخ الحدث *',
              value: _eventDate,
              onChanged: (v) {
                if (v != null) setState(() => _eventDate = v);
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _noteController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'ملاحظة (اختياري)',
                hintText: 'مثال: تم التسليم للمستفيد أو تم الصرف من البنك',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('تراجع'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: widget.accentColor),
          onPressed: () {
            Navigator.of(context).pop(
              ChequeTransitionInput(
                eventDate: _eventDate,
                note: _noteController.text.trim().isEmpty
                    ? null
                    : _noteController.text.trim(),
              ),
            );
          },
          child: const Text('تأكيد التنفيذ'),
        ),
      ],
    );
  }
}

Future<void> showChequeDetailDialog(
  BuildContext context, {
  required ApiService apiService,
  required int chequeId,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _ChequeDetailDialog(
      apiService: apiService,
      chequeId: chequeId,
    ),
  );
}

class _ChequeDetailDialog extends StatefulWidget {
  const _ChequeDetailDialog({
    required this.apiService,
    required this.chequeId,
  });

  final ApiService apiService;
  final int chequeId;

  @override
  State<_ChequeDetailDialog> createState() => _ChequeDetailDialogState();
}

class _ChequeDetailDialogState extends State<_ChequeDetailDialog> {
  bool _loading = true;
  String? _error;
  ChequeModel? _cheque;
  final Set<int> _uploadingEventIds = {};
  final Set<int> _downloadingAttachmentIds = {};

  @override
  void initState() {
    super.initState();
    _loadCheque();
  }

  Future<void> _loadCheque() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.apiService.getCheque(widget.chequeId);
      if (!mounted) return;
      setState(() {
        _cheque = data;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'تعذر تحميل تفاصيل الشيك: $e';
        _loading = false;
      });
    }
  }

  Future<void> _uploadEventProof(ChequeEventModel event) async {
    if (_uploadingEventIds.contains(event.id)) return;
    final picked = await FilePicker.platform.pickFiles(
      withData: true,
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'png', 'jpg', 'jpeg', 'webp'],
    );
    if (picked == null || picked.files.isEmpty) return;
    final file = picked.files.first;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر قراءة محتوى الملف المختار.')),
      );
      return;
    }

    setState(() => _uploadingEventIds.add(event.id));
    try {
      await widget.apiService.uploadAttachment(
        bytes: bytes,
        filename: file.name,
        mimeType: _inferMimeType(file.name),
        attachmentType: 'cheque_${event.status}',
        chequeEventId: event.id,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم رفع المرفق "${file.name}" بنجاح')),
      );
      await _loadCheque();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('فشل رفع المرفق: ${e.message}')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('حدث خطأ أثناء رفع المرفق: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _uploadingEventIds.remove(event.id));
      }
    }
  }

  Future<void> _downloadProof(AttachmentModel att) async {
    if (_downloadingAttachmentIds.contains(att.id)) return;
    setState(() => _downloadingAttachmentIds.add(att.id));
    try {
      await openOrDownloadAttachment(
        context,
        apiService: widget.apiService,
        attachment: att,
      );
    } finally {
      if (mounted) {
        setState(() => _downloadingAttachmentIds.remove(att.id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _cheque;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780, maxHeight: 720),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c != null
                              ? 'تفاصيل الشيك رقم ${c.chequeNo}'
                              : 'تفاصيل الشيك #${widget.chequeId}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (c != null) ...[
                          const SizedBox(height: 4),
                          StatusBadge.chequeStatus(c.currentStatus),
                        ],
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'تحديث',
                    visualDensity: VisualDensity.compact,
                    onPressed: _loading ? null : _loadCheque,
                    icon: const Icon(Icons.refresh),
                  ),
                  IconButton(
                    tooltip: 'إغلاق',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(),
            Expanded(
              child: _error != null
                  ? Padding(
                      padding: const EdgeInsets.all(20),
                      child: ErrorBanner(
                        message: _error!,
                        onRetry: _loadCheque,
                      ),
                    )
                  : _loading || c == null
                      ? const LoadingView(message: 'جاري تحميل تفاصيل الشيك...')
                      : SingleChildScrollView(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildInfoSummary(c),
                              const SizedBox(height: 16),
                              SectionCard(
                                title:
                                    'السجل الزمني لأحداث الشيك والمرفقات (${c.events.length})',
                                subtitle:
                                    'يمكنك رفع صورة الشيك أو إشعار التسليم/الصرف على أي حدث',
                                child: c.events.isEmpty
                                    ? const EmptyState(
                                        title: 'لا توجد أحداث مسجلة',
                                        icon: Icons.timeline_outlined,
                                      )
                                    : Column(
                                        children: [
                                          for (var i = 0;
                                              i < c.events.length;
                                              i++) ...[
                                            if (i > 0)
                                              const SizedBox(height: 12),
                                            _buildEventCard(c.events[i]),
                                          ],
                                        ],
                                      ),
                              ),
                            ],
                          ),
                        ),
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('إغلاق'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoSummary(ChequeModel c) {
    return SectionCard(
      title: 'بيانات الشيك والسند المرتبط',
      child: Wrap(
        spacing: 20,
        runSpacing: 12,
        children: [
          _InfoItem(
            label: 'المبلغ',
            valueWidget: MoneyText(
              c.effectiveAmount,
              color: AppTheme.primaryColor,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          _InfoItem(
            label: 'الحساب البنكي',
            value: c.bankAccount?.displayName ?? 'حساب #${c.bankAccountId}',
          ),
          _InfoItem(
            label: 'تاريخ الإصدار',
            value: c.issuedOn,
          ),
          _InfoItem(
            label: 'تاريخ الاستحقاق',
            value: c.dueOn,
          ),
          _InfoItem(
            label: 'السند المرتبط',
            value: c.voucher != null
                ? '${c.voucher!.voucherNo ?? '#${c.voucher!.id}'} (${AppFormatters.voucherDirectionLabel(c.voucher!.direction)})'
                : 'سند #${c.voucherId}',
          ),
          if (c.voucher != null)
            _InfoItem(
              label: 'الطرف / المستفيد',
              value: c.voucher!.partyName,
            ),
        ],
      ),
    );
  }

  Widget _buildEventCard(ChequeEventModel event) {
    final uploading = _uploadingEventIds.contains(event.id);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  StatusBadge.chequeStatus(event.status),
                  Text(
                    'تاريخ الحدث: ${event.eventDate}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                ],
              ),
              OutlinedButton.icon(
                onPressed: uploading ? null : () => _uploadEventProof(event),
                icon: uploading
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.upload_file_outlined, size: 17),
                label: const Text('رفع إثبات'),
              ),
            ],
          ),
          if (event.recordedBy != null) ...[
            const SizedBox(height: 6),
            Text(
              'بواسطة: ${event.recordedBy!.fullName}',
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
          if (event.note != null && event.note!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'ملاحظة: ${event.note}',
              style: const TextStyle(fontSize: 13),
            ),
          ],
          if (event.attachments.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: event.attachments.map((att) {
                final busy = _downloadingAttachmentIds.contains(att.id);
                return ActionChip(
                  avatar: busy
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.attach_file_rounded, size: 16),
                  label: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 210),
                    child: Text(
                      att.originalName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textDirection: TextDirection.ltr,
                    ),
                  ),
                  onPressed: busy ? null : () => _downloadProof(att),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoItem extends StatelessWidget {
  const _InfoItem({
    required this.label,
    this.value,
    this.valueWidget,
  });

  final String label;
  final String? value;
  final Widget? valueWidget;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 210,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 3),
          valueWidget ??
              Text(
                value ?? '—',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
        ],
      ),
    );
  }
}
