import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../models/models.dart';
import '../../services/services.dart';
import '../../widgets/widgets.dart';
import '../projects/project_dialogs.dart';

/// Shared helper to download/preview an attachment via authenticated `apiService.downloadAttachment`
/// and `WebFileHelper`.
Future<void> openOrDownloadAttachment(
  BuildContext context, {
  required ApiService apiService,
  required AttachmentModel attachment,
}) async {
  try {
    final downloaded = await apiService.downloadAttachment(attachment.id);
    final rawName = downloaded.filename?.trim();
    final filename = (rawName != null && rawName.isNotEmpty)
        ? rawName
        : attachment.originalName;
    final contentType = downloaded.contentType.isNotEmpty
        ? downloaded.contentType
        : attachment.mimeType;

    if (!WebFileHelper.isSupported) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم تحميل المرفق ($filename - ${downloaded.bytes.length} بايت). المعاينة المباشرة متاحة على متصفح الويب.',
          ),
        ),
      );
      return;
    }

    if (contentType.toLowerCase().contains('pdf') ||
        filename.toLowerCase().endsWith('.pdf')) {
      WebFileHelper.openPdfBytes(downloaded.bytes, filename: filename);
    } else {
      WebFileHelper.downloadBytes(
        downloaded.bytes,
        filename: filename,
        mimeType: contentType,
      );
    }
  } on ApiException catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('تعذر تحميل المرفق: ${e.message}')));
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          AppErrorMessages.friendly(e, fallback: 'تعذر فتح المرفق.'),
        ),
      ),
    );
  }
}

Future<BankCreateResult?> showCreateBankAccountDialog(
  BuildContext context, {
  required ApiService apiService,
}) {
  return showDialog<BankCreateResult>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _CreateBankAccountDialog(apiService: apiService),
  );
}

class _CreateBankAccountDialog extends StatefulWidget {
  const _CreateBankAccountDialog({required this.apiService});

  final ApiService apiService;

  @override
  State<_CreateBankAccountDialog> createState() =>
      _CreateBankAccountDialogState();
}

class _CreateBankAccountDialogState extends State<_CreateBankAccountDialog> {
  final _formKey = GlobalKey<FormState>();
  final _bankNameController = TextEditingController();
  final _labelController = TextEditingController();
  final _last4Controller = TextEditingController();
  final _openingBalanceController = TextEditingController(text: '0.00');
  String _openedOn = AppFormatters.todayIso();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _bankNameController.dispose();
    _labelController.dispose();
    _last4Controller.dispose();
    _openingBalanceController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final result = await widget.apiService.createBankAccount(
        bankName: _bankNameController.text.trim(),
        accountLabel: _labelController.text.trim(),
        accountLast4: _last4Controller.text.trim(),
        openedOn: _openedOn,
        openingBalance: _openingBalanceController.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _submitting = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = AppErrorMessages.friendly(e, fallback: 'حدث خطأ غير متوقع.');
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardDialogScope(
      onSubmit: _submit,
      onCancel: () => Navigator.of(context).pop(),
      isSubmitting: _submitting,
      child: AlertDialog(
        title: const Text('إضافة حساب بنكي جديد'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_error != null) ...[
                    ErrorBanner(
                      message: _error!,
                      onDismiss: () => setState(() => _error = null),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextFormField(
                    controller: _bankNameController,
                    enabled: !_submitting,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'اسم البنك *',
                      hintText: 'مثال: مصرف الراجحي / البنك الأهلي',
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'يرجى إدخال اسم البنك'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _labelController,
                    enabled: !_submitting,
                    decoration: const InputDecoration(
                      labelText: 'اسم / وصف الحساب *',
                      hintText: 'مثال: الحساب الجاري الرئيسي',
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'يرجى إدخال وصف الحساب'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  Builder(
                    builder: (context) {
                      final isNarrow = MediaQuery.sizeOf(context).width < 460;
                      final last4Field = TextFormField(
                        controller: _last4Controller,
                        enabled: !_submitting,
                        textDirection: TextDirection.ltr,
                        maxLength: 4,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'آخر 4 أرقام *',
                          hintText: '1234',
                          counterText: '',
                        ),
                        validator: (v) {
                          final t = (v ?? '').trim();
                          if (!RegExp(r'^\d{4}$').hasMatch(t)) {
                            return 'أدخل 4 أرقام بالضبط';
                          }
                          return null;
                        },
                      );
                      final dateField = DateField(
                        label: 'تاريخ الافتتاح *',
                        value: _openedOn,
                        enabled: !_submitting,
                        onChanged: (v) {
                          if (v != null) setState(() => _openedOn = v);
                        },
                      );
                      if (isNarrow) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            last4Field,
                            const SizedBox(height: 12),
                            dateField,
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: last4Field),
                          const SizedBox(width: 12),
                          Expanded(child: dateField),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _openingBalanceController,
                    enabled: !_submitting,
                    textDirection: TextDirection.ltr,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'الرصيد الافتتاحي *',
                      hintText: '0.00',
                    ),
                    validator: (v) =>
                        validatePositiveMoneyString(v, allowZero: true),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _submitting ? null : () => Navigator.of(context).pop(),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: _submitting ? null : _submit,
            child: _submitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('إنشاء الحساب'),
          ),
        ],
      ),
    );
  }
}
