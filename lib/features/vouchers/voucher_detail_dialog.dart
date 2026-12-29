import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../../core/core.dart';
import '../../models/models.dart';
import '../../services/local_pdf_service.dart';
import '../../services/services.dart';
import '../../widgets/widgets.dart';
import 'contractor_account_summary_card.dart';
import 'money_math.dart';
import 'voucher_form_dialog.dart';

class VoucherDetailDialog extends StatefulWidget {
  const VoucherDetailDialog({
    super.key,
    required this.apiService,
    required this.voucherId,
    required this.projects,
    required this.bankAccounts,
    required this.expenseCategories,
    required this.contractors,
    this.currentUser,
  });

  final ApiService apiService;
  final int voucherId;
  final List<ProjectModel> projects;
  final List<BankAccountModel> bankAccounts;
  final List<ExpenseCategoryModel> expenseCategories;
  final List<ContractorModel> contractors;
  final UserModel? currentUser;

  @override
  State<VoucherDetailDialog> createState() => _VoucherDetailDialogState();
}

class _VoucherDetailDialogState extends State<VoucherDetailDialog> {
  bool _isLoading = true;
  bool _isConfirming = false;
  bool _isUploading = false;
  bool _isCancelling = false;
  bool _isPdfBusy = false;
  bool _didMutate = false;

  String? _errorMessage;
  String? _infoMessage;
  VoucherModel? _voucher;

  // Live contractor account statements keyed by contractorAccountId
  final Map<int, ContractorAccountStatement> _contractorStatements = {};

  @override
  void initState() {
    super.initState();
    _loadVoucher();
  }

  Future<void> _loadVoucher() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final v = await widget.apiService.getVoucher(widget.voucherId);
      if (!mounted) return;
      setState(() {
        _voucher = v;
        _isLoading = false;
      });
      await _loadContractorStatements(v);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = MoneyMath.friendlyErrorMessage(
          e.code,
          e.message,
          details: e.details,
        );
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'تعذر تحميل تفاصيل السند.';
        _isLoading = false;
      });
    }
  }

  Future<void> _loadContractorStatements(VoucherModel v) async {
    if (v.purpose != 'contractor_payment') return;
    final accountIds = v.lines
        .map((l) => l.contractorAccountId)
        .whereType<int>()
        .toSet();
    for (final accId in accountIds) {
      try {
        final st = await widget.apiService.getContractorAccountStatement(accId);
        if (!mounted) return;
        setState(() {
          _contractorStatements[accId] = st;
        });
      } catch (_) {
        // Non-fatal
      }
    }
  }

  /// Double-click & network-drop safe confirmation.
  Future<void> _confirmVoucher() async {
    final v = _voucher;
    if (v == null || !v.isDraft || _isConfirming) return;

    setState(() {
      _isConfirming = true;
      _errorMessage = null;
      _infoMessage = null;
    });

    try {
      final result = await widget.apiService.confirmVoucher(v.id);
      if (!mounted) return;
      setState(() {
        _voucher = result.voucher;
        _isConfirming = false;
        _didMutate = true;
        _infoMessage = result.idempotent
            ? 'السند مؤكد مسبقًا (رقم السند: ${result.voucher.voucherNo ?? '#${result.voucher.id}'}).'
            : 'تم تأكيد السند بنجاح (رقم السند: ${result.voucher.voucherNo ?? '#${result.voucher.id}'}).';
      });
      await _loadContractorStatements(result.voucher);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'NETWORK_ERROR' || e.statusCode == null) {
        await _recoverAfterNetworkDrop(v.id);
      } else {
        setState(() {
          _errorMessage = MoneyMath.friendlyErrorMessage(
            e.code,
            e.message,
            details: e.details,
          );
          _isConfirming = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      await _recoverAfterNetworkDrop(v.id);
    }
  }

  /// Re-fetches server state after a network/connection drop during confirmation
  /// before allowing another confirmation attempt.
  Future<void> _recoverAfterNetworkDrop(int voucherId) async {
    try {
      final refreshed = await widget.apiService.getVoucher(voucherId);
      if (!mounted) return;
      if (refreshed.isConfirmed) {
        setState(() {
          _voucher = refreshed;
          _isConfirming = false;
          _didMutate = true;
          _infoMessage =
              'انقطع الاتصال أثناء التأكيد، ولكن تم التحقق من الخادم وتأكد السند بالفعل برقم ${refreshed.voucherNo ?? '#${refreshed.id}'}.';
        });
        await _loadContractorStatements(refreshed);
      } else {
        setState(() {
          _voucher = refreshed;
          _isConfirming = false;
          _errorMessage = 'انقطع الاتصال بالخادم أثناء التأكيد. تم التحقق من حالة السند ولا يزال مسودة؛ يمكنك إعادة المحاولة بأمان.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isConfirming = false;
        _errorMessage = 'تعذر الاتصال بالخادم للتحقق من حالة السند. يرجى الضغط على "تحديث" قبل إعادة محاولة التأكيد.';
      });
    }
  }

  Future<void> _uploadAttachment({bool fromCamera = false}) async {
    final v = _voucher;
    if (v == null || _isUploading) return;

    try {
      final picked = fromCamera
          ? await AttachmentPickerHelper.pickFromCamera()
          : await AttachmentPickerHelper.pickFromFiles();
      if (picked == null) return;

      setState(() {
        _isUploading = true;
        _errorMessage = null;
        _infoMessage = null;
      });

      final attachmentType = v.paymentMethod == 'bank_transfer'
          ? 'transfer_proof'
          : 'supporting_doc';

      await widget.apiService.uploadAttachment(
        bytes: picked.bytes,
        filename: picked.filename,
        mimeType: picked.mimeType,
        attachmentType: attachmentType,
        voucherId: v.id,
      );

      final refreshed = await widget.apiService.getVoucher(v.id);
      if (!mounted) return;
      setState(() {
        _voucher = refreshed;
        _isUploading = false;
        _didMutate = true;
        _infoMessage = 'تم رفع المرفق "${picked.filename}" بنجاح.';
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = MoneyMath.friendlyErrorMessage(
          e.code,
          e.message,
          details: e.details,
        );
        _isUploading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'تعذر رفع المرفق. يرجى المحاولة مجددًا.';
        _isUploading = false;
      });
    }
  }

  Future<void> _downloadAttachment(AttachmentModel att) async {
    try {
      final file = await widget.apiService.downloadAttachment(att.id);
      WebFileHelper.downloadBytes(
        file.bytes,
        filename: att.originalName.isNotEmpty
            ? att.originalName
            : (file.filename ?? 'attachment-${att.id}'),
        mimeType: att.mimeType.isNotEmpty ? att.mimeType : file.contentType,
      );
    } on UnsupportedError catch (e) {
      if (!mounted) return;
      setState(
        () => _errorMessage = e.message ?? 'التنزيل متاح على الويب فقط.',
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _errorMessage = 'تعذر تنزيل المرفق.');
    }
  }

  Future<void> _handleCashPdf(String mode) async {
    final v = _voucher;
    if (v == null || !v.isConfirmed || !v.isCash || _isPdfBusy) return;

    setState(() {
      _isPdfBusy = true;
      _errorMessage = null;
    });

    try {
      final safeName = '${v.voucherNo ?? 'voucher-${v.id}'}.pdf';
      if (kIsWeb && (mode == 'print' || mode == 'preview')) {
        final html = await widget.apiService.downloadCashVoucherHtml(v.id);
        final printed = await WebFileHelper.printHtml(
          html,
          title: 'سند ${v.voucherNo ?? v.id}',
        );
        if (printed) {
          if (!mounted) return;
          setState(() => _isPdfBusy = false);
          return;
        }
      }
      final bytes = await LocalPdfService.generateCashVoucherPdf(v);
      if (kIsWeb) {
        if (mode == 'download') {
          WebFileHelper.downloadBytes(
            bytes,
            filename: safeName,
            mimeType: 'application/pdf',
          );
        } else {
          WebFileHelper.openPdfBytes(bytes, filename: safeName);
        }
      } else if (mode == 'print') {
        await Printing.layoutPdf(onLayout: (_) async => bytes, name: safeName);
      } else if (mode == 'preview') {
        WebFileHelper.openPdfBytes(bytes, filename: safeName);
      } else {
        await Printing.sharePdf(bytes: bytes, filename: safeName);
      }
      if (!mounted) return;
      setState(() => _isPdfBusy = false);
    } on UnsupportedError catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.message ?? 'هذه الميزة متاحة على متصفح الويب.';
        _isPdfBusy = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.message;
        _isPdfBusy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'تعذر تحميل ملف PDF للسند النقدي.';
        _isPdfBusy = false;
      });
    }
  }

  bool get _isSupervisor => widget.currentUser?.isSupervisor ?? false;
  bool get _isReadOnlyBoard => widget.currentUser?.isReadOnlyBoard ?? false;

  Future<void> _editDraft() async {
    final v = _voucher;
    if (v == null || !v.isDraft) return;
    final updated = await showDialog<VoucherModel>(
      context: context,
      barrierDismissible: false,
      builder: (_) => VoucherFormDialog(
        apiService: widget.apiService,
        existingDraft: v,
        projects: widget.projects,
        bankAccounts: widget.bankAccounts,
        expenseCategories: widget.expenseCategories,
        contractors: widget.contractors,
        isSupervisor: _isSupervisor,
        isAdmin: widget.currentUser?.isAdmin ?? false,
      ),
    );
    if (updated != null && mounted) {
      setState(() {
        _voucher = updated;
        _didMutate = true;
        _infoMessage = 'تم تحديث مسودة السند بنجاح.';
      });
      await _loadVoucher();
    }
  }

  Future<void> _cancelDraft() async {
    final v = _voucher;
    if (v == null || !v.isDraft || _isCancelling) return;

    final reasonController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => KeyboardDialogScope(
        onSubmit: () => Navigator.of(ctx).pop(true),
        onCancel: () => Navigator.of(ctx).pop(false),
        child: AlertDialog(
          scrollable: true,
          title: const Text('إلغاء مسودة السند'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'هل أنت متأكد من إلغاء هذه المسودة؟ لا يمكن التراجع بعد الإلغاء.',
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: reasonController,
                  decoration: const InputDecoration(
                    labelText: 'سبب الإلغاء (اختياري)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('تراجع'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.negativeColor,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('تأكيد الإلغاء'),
            ),
          ],
        ),
      ),
    );

    final reason = reasonController.text.trim();
    reasonController.dispose();

    if (confirmed != true || !mounted) return;

    setState(() {
      _isCancelling = true;
      _errorMessage = null;
    });

    try {
      final cancelled = await widget.apiService.cancelDraftVoucher(
        v.id,
        reason: reason.isEmpty ? null : reason,
      );
      if (!mounted) return;
      setState(() {
        _voucher = cancelled;
        _isCancelling = false;
        _didMutate = true;
        _infoMessage = 'تم إلغاء المسودة بنجاح.';
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.message;
        _isCancelling = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'تعذر إلغاء المسودة.';
        _isCancelling = false;
      });
    }
  }

  Future<void> _openCorrectionDialog() async {
    final v = _voucher;
    if (v == null || !v.isConfirmed) return;

    final result = await showDialog<CorrectVoucherResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CorrectionVoucherDialog(
        apiService: widget.apiService,
        originalVoucher: v,
        bankAccounts: widget.bankAccounts,
      ),
    );

    if (result != null && mounted) {
      setState(() {
        _didMutate = true;
        _infoMessage = result.confirmed
            ? 'تم إنشاء وتأكيد سند التصحيح / الاسترجاع برقم ${result.correctionVoucher.voucherNo ?? '#${result.correctionVoucher.id}'}.'
            : 'تم إنشاء مسودة سند التصحيح #${result.correctionVoucher.id}. يرجى إرفاق إثبات التحويل وتأكيده.';
      });
      await _loadVoucher();
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = _voucher;
    final hasTransferProof =
        v?.attachments.any((a) => a.attachmentType == 'transfer_proof') ??
        false;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860, maxHeight: 780),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ActiveCompanyBanner(
              client: widget.apiService.client,
              compact: true,
            ),
            const SizedBox(height: 10),
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.receipt_long_rounded,
                        color: AppTheme.primaryColor,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          v == null
                              ? 'تفاصيل السند #${widget.voucherId}'
                              : (v.voucherNo ?? 'مسودة سند #${v.id}'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.code(
                            fontSize: 17.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'تحديث',
                        visualDensity: VisualDensity.compact,
                        onPressed: _isLoading ? null : _loadVoucher,
                        icon: const Icon(Icons.refresh_rounded, size: 20),
                      ),
                      IconButton(
                        tooltip: 'إغلاق',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => Navigator.of(context).pop(_didMutate),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  if (v != null) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        StatusBadge.direction(v.direction),
                        StatusBadge.voucherStatus(v.status),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const Divider(),

            // Body
            Flexible(
              child: _isLoading
                  ? const SizedBox(
                      height: 220,
                      child: LoadingView(message: 'جاري تحميل تفاصيل السند...'),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_errorMessage != null) ...[
                            ErrorBanner(
                              message: _errorMessage!,
                              onDismiss: () =>
                                  setState(() => _errorMessage = null),
                            ),
                            const SizedBox(height: 14),
                          ],
                          if (_infoMessage != null) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.positiveColor.withValues(
                                  alpha: 0.1,
                                ),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: AppTheme.positiveColor.withValues(
                                    alpha: 0.35,
                                  ),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.check_circle_outline_rounded,
                                    color: AppTheme.positiveColor,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      _infoMessage!,
                                      style: const TextStyle(
                                        color: AppTheme.positiveColor,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                          ],
                          if (v != null) ...[
                            // Bank proof warning for draft bank_transfer
                            if (v.isDraft &&
                                v.paymentMethod == 'bank_transfer' &&
                                !hasTransferProof) ...[
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppTheme.warningColor.withValues(
                                    alpha: 0.1,
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: AppTheme.warningColor.withValues(
                                      alpha: 0.4,
                                    ),
                                  ),
                                ),
                                child: const Row(
                                  children: [
                                    Icon(
                                      Icons.warning_amber_rounded,
                                      color: AppTheme.warningColor,
                                    ),
                                    SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        'هذا السند تحويل بنكي ولا يحتوي بعد على مرفق إثبات التحويل. يرجى رفع إثبات التحويل قبل التأكيد.',
                                        style: TextStyle(
                                          color: AppTheme.warningColor,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                            ],

                            _buildHeaderInfo(v),
                            const SizedBox(height: 16),

                            // Confirmed Cash Voucher PDF Toolbar
                            if (v.isConfirmed && v.isCash) ...[
                              _buildCashPdfBar(),
                              const SizedBox(height: 16),
                            ],

                            // Lines Section
                            _buildLinesSection(v),
                            const SizedBox(height: 16),

                            // Attachments Section
                            _buildAttachmentsSection(v),
                          ],
                        ],
                      ),
                    ),
            ),

            const Divider(),
            // Footer Actions
            if (v != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (v.isDraft && !_isReadOnlyBoard) ...[
                          OutlinedButton.icon(
                            onPressed: _isConfirming || _isCancelling
                                ? null
                                : _editDraft,
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            label: const Text('تعديل المسودة'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _isConfirming || _isCancelling
                                ? null
                                : _cancelDraft,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppTheme.negativeColor,
                              side: BorderSide(
                                color: AppTheme.negativeColor.withValues(
                                  alpha: 0.4,
                                ),
                              ),
                            ),
                            icon: const Icon(Icons.cancel_outlined, size: 18),
                            label: Text(
                              _isCancelling
                                  ? 'جاري الإلغاء...'
                                  : 'إلغاء المسودة',
                            ),
                          ),
                        ],
                        if (v.isConfirmed &&
                            v.purpose != 'correction' &&
                            !_isSupervisor &&
                            !_isReadOnlyBoard)
                          OutlinedButton.icon(
                            onPressed: _openCorrectionDialog,
                            icon: const Icon(Icons.undo_rounded, size: 18),
                            label: const Text('سند تصحيح / استرجاع'),
                          ),
                      ],
                    ),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        if (v.isDraft && !_isReadOnlyBoard)
                          FilledButton.icon(
                            onPressed: _isConfirming ? null : _confirmVoucher,
                            style: FilledButton.styleFrom(
                              backgroundColor: AppTheme.positiveColor,
                            ),
                            icon: _isConfirming
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(
                                    Icons.check_circle_outline,
                                    size: 18,
                                  ),
                            label: Text(
                              _isConfirming
                                  ? 'جاري تأكيد السند...'
                                  : 'تأكيد السند نهائيًا',
                            ),
                          ),
                        OutlinedButton(
                          onPressed: () =>
                              Navigator.of(context).pop(_didMutate),
                          child: const Text('إغلاق'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderInfo(VoucherModel v) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 20,
            runSpacing: 12,
            children: [
              _detailField(
                'تاريخ السند',
                v.voucherDate,
                style: AppTypography.tabular(),
              ),
              _detailField(
                'الغرض',
                AppFormatters.voucherPurposeLabel(v.purpose),
              ),
              _detailField(
                'طريقة الدفع',
                AppFormatters.paymentMethodLabel(v.paymentMethod),
              ),
              _detailField('الطرف', v.partyName),
              SizedBox(
                width: 180,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'المبلغ الإجمالي',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    MoneyText(
                      v.amount,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: v.direction == 'receipt'
                          ? AppTheme.positiveColor
                          : AppTheme.negativeColor,
                    ),
                  ],
                ),
              ),
              if (v.bankAccount != null)
                _detailField('الحساب البنكي', v.bankAccount!.displayName),
              if (v.bankReference != null && v.bankReference!.isNotEmpty)
                _detailField(
                  'المرجع البنكي',
                  v.bankReference!,
                  style: AppTypography.code(),
                ),
              if (v.bankExecutionDate != null &&
                  v.bankExecutionDate!.isNotEmpty)
                _detailField(
                  'تاريخ تنفيذ التحويل',
                  v.bankExecutionDate!,
                  style: AppTypography.tabular(),
                ),
              if (v.cheque != null) ...[
                _detailField(
                  'رقم الشيك',
                  '#${v.cheque!.chequeNo}',
                  style: AppTypography.code(),
                ),
                _detailField(
                  'تاريخ إصدار الشيك',
                  v.cheque!.issuedOn,
                  style: AppTypography.tabular(),
                ),
                _detailField(
                  'تاريخ استحقاق الشيك',
                  v.cheque!.dueOn,
                  style: AppTypography.tabular(),
                ),
                SizedBox(
                  width: 170,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'حالة الشيك',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      StatusBadge.chequeStatus(v.cheque!.currentStatus),
                    ],
                  ),
                ),
              ] else if (v.draftChequeNo != null &&
                  v.draftChequeNo!.isNotEmpty) ...[
                _detailField(
                  'رقم الشيك (مسودة)',
                  '#${v.draftChequeNo}',
                  style: AppTypography.code(),
                ),
                if (v.draftChequeIssuedOn != null)
                  _detailField(
                    'تاريخ الإصدار',
                    v.draftChequeIssuedOn!,
                    style: AppTypography.tabular(),
                  ),
                if (v.draftChequeDueOn != null)
                  _detailField(
                    'تاريخ الاستحقاق',
                    v.draftChequeDueOn!,
                    style: AppTypography.tabular(),
                  ),
              ],
              if (v.creator != null)
                _detailField('أُنشئ بواسطة', v.creator!.fullName),
              if (v.confirmer != null)
                _detailField('أُكد بواسطة', v.confirmer!.fullName),
            ],
          ),
          if (v.description != null && v.description!.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Divider(),
            const SizedBox(height: 8),
            Text(
              'البيان: ${v.description}',
              style: const TextStyle(fontSize: 13.5),
            ),
          ],
        ],
      ),
    );
  }

  Widget _detailField(String label, String value, {TextStyle? style}) {
    return SizedBox(
      width: 180,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style:
                style ??
                const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildCashPdfBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.primaryColor.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: AppTheme.primaryColor.withValues(alpha: 0.25),
        ),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          const Row(
            children: [
              Icon(Icons.picture_as_pdf_outlined, color: AppTheme.primaryColor),
              SizedBox(width: 8),
              Flexible(
                child: Text(
                  'سند نقدي مؤكد — نسخة PDF للطباعة والحفظ',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primaryColor,
                  ),
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _isPdfBusy ? null : () => _handleCashPdf('preview'),
                icon: const Icon(Icons.visibility_outlined, size: 17),
                label: const Text('معاينة PDF'),
              ),
              OutlinedButton.icon(
                onPressed: _isPdfBusy ? null : () => _handleCashPdf('download'),
                icon: const Icon(Icons.download_outlined, size: 17),
                label: const Text('تنزيل PDF'),
              ),
              FilledButton.icon(
                onPressed: _isPdfBusy ? null : () => _handleCashPdf('print'),
                icon: _isPdfBusy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.print_outlined, size: 17),
                label: const Text('طباعة'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLinesSection(VoucherModel v) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'بنود السند (${v.lines.length})',
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: AppTheme.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        ...v.lines.asMap().entries.map((entry) {
          final idx = entry.key;
          final line = entry.value;
          final contractorSt = line.contractorAccountId != null
              ? _contractorStatements[line.contractorAccountId!]
              : null;

          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'بند #${idx + 1}: ${line.project?.displayName ?? (line.projectId != null ? 'مشروع #${line.projectId}' : 'بند عام')}',
                          style: AppTypography.code(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                      MoneyText(
                        line.amount,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ],
                  ),
                  if (line.expenseCategory != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      'التصنيف: ${line.expenseCategory!.name}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                  if (line.costEntryId != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      'مرتبط بقيد مصروف #${line.costEntryId}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.infoColor,
                      ),
                    ),
                  ],
                  if (line.revenueEntryId != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      'مرتبط بقيد إيراد #${line.revenueEntryId}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.positiveColor,
                      ),
                    ),
                  ],
                  if (line.description != null &&
                      line.description!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      line.description!,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ],
                  if (contractorSt != null) ...[
                    const SizedBox(height: 10),
                    ContractorAccountSummaryCard(
                      statement: contractorSt,
                      compact: true,
                    ),
                  ],
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildAttachmentsSection(VoucherModel v) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            Text(
              'المرفقات وإثباتات الدفع (${v.attachments.length})',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            if (v.isDraft)
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  OutlinedButton.icon(
                    onPressed: _isUploading ? null : () => _uploadAttachment(),
                    icon: _isUploading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.upload_file_outlined, size: 18),
                    label: Text(
                      _isUploading
                          ? 'جاري الرفع...'
                          : (v.paymentMethod == 'bank_transfer'
                                ? 'رفع إثبات التحويل'
                                : 'إرفاق مستند'),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _isUploading
                        ? null
                        : () => _uploadAttachment(fromCamera: true),
                    icon: const Icon(Icons.camera_alt_outlined, size: 18),
                    label: const Text('تصوير'),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (v.attachments.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.surfaceBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.borderColor),
            ),
            child: const Text(
              'لا توجد مرفقات لهذا السند.',
              style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
            ),
          )
        else
          ...v.attachments.map(
            (att) => Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                dense: true,
                leading: const Icon(
                  Icons.attach_file_rounded,
                  color: AppTheme.primaryColor,
                ),
                title: Text(
                  att.originalName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  '${AppFormatters.attachmentTypeLabel(att.attachmentType)} • ${AppFormatters.attachmentMimeLabel(att.mimeType)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: IconButton(
                  tooltip: 'تنزيل المرفق',
                  onPressed: () => _downloadAttachment(att),
                  icon: const Icon(
                    Icons.download_outlined,
                    color: AppTheme.primaryColor,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _CorrectionVoucherDialog extends StatefulWidget {
  const _CorrectionVoucherDialog({
    required this.apiService,
    required this.originalVoucher,
    required this.bankAccounts,
  });

  final ApiService apiService;
  final VoucherModel originalVoucher;
  final List<BankAccountModel> bankAccounts;

  @override
  State<_CorrectionVoucherDialog> createState() =>
      _CorrectionVoucherDialogState();
}

class _CorrectionVoucherDialogState extends State<_CorrectionVoucherDialog> {
  final _formKey = GlobalKey<FormState>();
  final _reasonController = TextEditingController();
  final _bankRefController = TextEditingController();

  late String _voucherDate;
  late String _paymentMethod;
  int? _bankAccountId;
  String? _bankExecutionDate;

  final Map<int, bool> _selectedLines = {};
  final Map<int, TextEditingController> _amountControllers = {};

  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _voucherDate = AppFormatters.todayIso();
    _paymentMethod = widget.originalVoucher.paymentMethod == 'bank_transfer'
        ? 'bank_transfer'
        : 'cash';
    _bankAccountId = widget.originalVoucher.bankAccountId;

    for (final line in widget.originalVoucher.lines) {
      _selectedLines[line.id] = true;
      _amountControllers[line.id] = TextEditingController(text: line.amount);
    }
  }

  @override
  void dispose() {
    _reasonController.dispose();
    _bankRefController.dispose();
    for (final c in _amountControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    setState(() => _errorMessage = null);

    if (!(_formKey.currentState?.validate() ?? false)) return;

    final chosenLines = <CorrectVoucherLineInput>[];
    for (final line in widget.originalVoucher.lines) {
      if (_selectedLines[line.id] != true) continue;
      final amt = _amountControllers[line.id]?.text.trim() ?? '';
      if (!MoneyMath.isPositive(amt)) {
        setState(() {
          _errorMessage = 'يرجى إدخال مبلغ تصحيح موجب وصحيح لكل بند محدد.';
        });
        return;
      }
      chosenLines.add(
        CorrectVoucherLineInput(relatedLineId: line.id, amount: amt),
      );
    }

    if (chosenLines.isEmpty) {
      setState(() {
        _errorMessage = 'يرجى اختيار بند واحد على الأقل للتصحيح أو الاسترجاع.';
      });
      return;
    }

    if (_paymentMethod == 'bank_transfer' && _bankAccountId == null) {
      setState(() {
        _errorMessage = 'يرجى اختيار الحساب البنكي للتحويل.';
      });
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final res = await widget.apiService.correctVoucher(
        widget.originalVoucher.id,
        CorrectVoucherInput(
          paymentMethod: _paymentMethod,
          voucherDate: _voucherDate,
          reason: _reasonController.text.trim(),
          bankAccountId: _paymentMethod == 'bank_transfer'
              ? _bankAccountId
              : null,
          bankReference: _paymentMethod == 'bank_transfer'
              ? _bankRefController.text.trim()
              : null,
          bankExecutionDate: _paymentMethod == 'bank_transfer'
              ? _bankExecutionDate
              : null,
          lines: chosenLines,
        ),
      );
      if (!mounted) return;
      Navigator.of(context).pop(res);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = MoneyMath.friendlyErrorMessage(
          e.code,
          e.message,
          details: e.details,
        );
        _isSubmitting = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'تعذر إنشاء سند التصحيح / الاسترجاع.';
        _isSubmitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardDialogScope(
      onSubmit: _submit,
      onCancel: () => Navigator.of(context).pop(),
      isSubmitting: _isSubmitting,
      child: AlertDialog(
        title: Text(
          'سند تصحيح / استرجاع للسند ${widget.originalVoucher.voucherNo ?? '#${widget.originalVoucher.id}'}',
          style: AppTypography.code(
            fontSize: 16.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ActiveCompanyBanner(
                    client: widget.apiService.client,
                    compact: true,
                  ),
                  const SizedBox(height: 10),
                  if (_errorMessage != null) ...[
                    ErrorBanner(message: _errorMessage!),
                    const SizedBox(height: 12),
                  ],
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      SizedBox(
                        width: 220,
                        child: DateField(
                          label: 'تاريخ التصحيح *',
                          value: _voucherDate,
                          enabled: !_isSubmitting,
                          onChanged: (v) {
                            if (v != null) setState(() => _voucherDate = v);
                          },
                        ),
                      ),
                      SizedBox(
                        width: 220,
                        child: DropdownButtonFormField<String>(
                          initialValue: _paymentMethod,
                          decoration: const InputDecoration(
                            labelText: 'طريقة الدفع *',
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'cash',
                              child: Text('نقدي (عهدة)'),
                            ),
                            DropdownMenuItem(
                              value: 'bank_transfer',
                              child: Text('تحويل بنكي'),
                            ),
                          ],
                          onChanged: _isSubmitting
                              ? null
                              : (v) {
                                  if (v != null) {
                                    setState(() => _paymentMethod = v);
                                  }
                                },
                        ),
                      ),
                    ],
                  ),
                  if (_paymentMethod == 'bank_transfer') ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int?>(
                      initialValue: _bankAccountId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'الحساب البنكي *',
                      ),
                      items: widget.bankAccounts
                          .map(
                            (b) => DropdownMenuItem<int?>(
                              value: b.id,
                              child: Text(b.displayName),
                            ),
                          )
                          .toList(),
                      onChanged: _isSubmitting
                          ? null
                          : (v) => setState(() => _bankAccountId = v),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      children: [
                        SizedBox(
                          width: 240,
                          child: TextFormField(
                            controller: _bankRefController,
                            style: AppTypography.code(),
                            enabled: !_isSubmitting,
                            decoration: const InputDecoration(
                              labelText: 'المرجع البنكي (اختياري)',
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 220,
                          child: DateField(
                            label: 'تاريخ تنفيذ التحويل',
                            value: _bankExecutionDate,
                            allowClear: true,
                            enabled: !_isSubmitting,
                            onChanged: (v) =>
                                setState(() => _bankExecutionDate = v),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _reasonController,
                    enabled: !_isSubmitting,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'سبب التصحيح / الاسترجاع *',
                      hintText: 'مثال: استرجاع مبلغ زائد من المقاول',
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'يرجى إدخال سبب التصحيح'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'البنود المشمولة بالتصحيح / الاسترجاع:',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...widget.originalVoucher.lines.map((line) {
                    final checked = _selectedLines[line.id] == true;
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Builder(
                          builder: (context) {
                            final isNarrow =
                                MediaQuery.sizeOf(context).width < 540;
                            final amountField = SizedBox(
                              width: isNarrow ? double.infinity : 150,
                              child: TextFormField(
                                controller: _amountControllers[line.id],
                                enabled: !_isSubmitting && checked,
                                textDirection: TextDirection.ltr,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                decoration: const InputDecoration(
                                  labelText: 'مبلغ التصحيح',
                                  isDense: true,
                                ),
                              ),
                            );
                            final infoRow = Row(
                              children: [
                                Checkbox(
                                  value: checked,
                                  onChanged: _isSubmitting
                                      ? null
                                      : (val) {
                                          setState(() {
                                            _selectedLines[line.id] =
                                                val ?? false;
                                          });
                                        },
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        line.project?.displayName ??
                                            'بند #${line.id}',
                                        style: AppTypography.code(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                        ),
                                      ),
                                      Text(
                                        'الأصل: ${AppFormatters.formatMoney(line.amount, showCurrency: true)}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppTheme.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (!isNarrow) ...[
                                  const SizedBox(width: 8),
                                  amountField,
                                ],
                              ],
                            );
                            if (!isNarrow) return infoRow;
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                infoRow,
                                const SizedBox(height: 8),
                                amountField,
                              ],
                            );
                          },
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
            child: const Text('إلغاء'),
          ),
          FilledButton.icon(
            onPressed: _isSubmitting ? null : _submit,
            icon: _isSubmitting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.check, size: 18),
            label: Text(_isSubmitting ? 'جاري التنفيذ...' : 'تنفيذ التصحيح'),
          ),
        ],
      ),
    );
  }
}
