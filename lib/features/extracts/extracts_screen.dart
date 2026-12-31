import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../../core/core.dart';
import '../../models/models.dart';
import '../../services/local_pdf_service.dart';
import '../../services/services.dart';
import '../../widgets/widgets.dart';
import '../vouchers/money_math.dart';
import '../vouchers/voucher_detail_dialog.dart';
import '../vouchers/voucher_form_dialog.dart';
import 'extract_print_details_form.dart';

class ExtractsScreen extends StatefulWidget {
  const ExtractsScreen({super.key, required this.apiService, this.currentUser});

  final ApiService apiService;
  final UserModel? currentUser;

  @override
  State<ExtractsScreen> createState() => _ExtractsScreenState();
}

class _ExtractsScreenState extends State<ExtractsScreen> {
  final TextEditingController _searchController = TextEditingController();

  bool _isLoading = true;
  bool _hasLoaded = false;
  int _requestSeq = 0;
  String? _errorMessage;
  String? _statusFilter;
  List<ContractorExtractModel> _extracts = const [];
  final Set<int> _downloadingAttachmentIds = {};
  final Set<int> _printingExtractIds = {};
  final Set<int> _payingExtractIds = {};

  // Reference lists for Create Extract & Pay Extract (VoucherFormDialog)
  List<ProjectModel> _projects = const [];
  List<BankAccountModel> _bankAccounts = const [];
  List<ExpenseCategoryModel> _expenseCategories = const [];
  List<ContractorModel> _contractors = const [];

  bool get _canCreateExtract => widget.currentUser?.canWriteVouchers ?? false;

  bool get _canPayExtract {
    final user = widget.currentUser;
    if (user == null) return false;
    return user.isAdmin || user.isTreasury;
  }

  bool _canCancelExtract(ContractorExtractModel ext) {
    if (!ext.isIssued || ext.paidAmountNum > 0) return false;
    final user = widget.currentUser;
    if (user == null) return false;
    if (user.isAdmin || user.isTreasury) return true;
    if (user.isSupervisor && ext.supervisorUserId == user.id) return true;
    return false;
  }

  bool _canRejectExtract(ContractorExtractModel ext) {
    return _canPayExtract && ext.isIssued && ext.paidAmountNum == 0;
  }

  bool _canAttachToExtract(ContractorExtractModel ext) {
    final user = widget.currentUser;
    if (user == null) return false;
    if (user.isAdmin || user.isTreasury) return true;
    if (user.isSupervisor && ext.supervisorUserId == user.id) return true;
    return false;
  }

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    await Future.wait([_loadReferenceData(), _loadExtracts()]);
  }

  Future<void> _loadReferenceData() async {
    final isSupervisor = widget.currentUser?.isSupervisor ?? false;
    final projectsFuture = widget.apiService.listProjects().catchError(
      (_) => <ProjectModel>[],
    );
    final bankAccountsFuture = isSupervisor
        ? Future.value(<BankAccountModel>[])
        : widget.apiService.listBankAccounts().catchError(
            (_) => <BankAccountModel>[],
          );
    final categoriesFuture = widget.apiService
        .listExpenseCategories()
        .catchError((_) => <ExpenseCategoryModel>[]);
    final contractorsFuture = widget.apiService.listContractors().catchError(
      (_) => <ContractorModel>[],
    );

    final results = await Future.wait([
      projectsFuture,
      bankAccountsFuture,
      categoriesFuture,
      contractorsFuture,
    ]);
    if (!mounted) return;
    setState(() {
      _projects = results[0] as List<ProjectModel>;
      _bankAccounts = results[1] as List<BankAccountModel>;
      _expenseCategories = results[2] as List<ExpenseCategoryModel>;
      _contractors = results[3] as List<ContractorModel>;
    });
  }

  Future<void> _loadExtracts() async {
    final seq = ++_requestSeq;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final list = await widget.apiService.listExtracts(
        status: _statusFilter,
        q: _searchController.text.trim(),
      );
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _extracts = list;
        _isLoading = false;
        _hasLoaded = true;
      });
    } catch (e) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _errorMessage = AppErrorMessages.friendly(
          e,
          fallback: 'تعذر تحميل قائمة المستخلصات.',
        );
        _isLoading = false;
      });
    }
  }

  Future<void> _openCreateDialog() async {
    if (_contractors.isEmpty) {
      await _loadReferenceData();
    }
    if (!mounted) return;
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CreateExtractDialog(
        apiService: widget.apiService,
        contractors: _contractors,
      ),
    );
    if (created == true && mounted) {
      await _loadExtracts();
    }
  }

  Future<void> _openPayVoucherDialog(ContractorExtractModel selected) async {
    // A second tap while the first is still fetching would open two forms.
    if (!_payingExtractIds.add(selected.id)) return;
    setState(() {});
    try {
      await _payExtract(selected);
    } finally {
      _payingExtractIds.remove(selected.id);
      if (mounted) setState(() {});
    }
  }

  Future<void> _openDraftVoucher(int voucherId) async {
    if (_projects.isEmpty ||
        _contractors.isEmpty ||
        _expenseCategories.isEmpty) {
      await _loadReferenceData();
    }
    if (!mounted) return;
    await showDialog<bool>(
      context: context,
      builder: (_) => VoucherDetailDialog(
        apiService: widget.apiService,
        voucherId: voucherId,
        projects: _projects,
        bankAccounts: _bankAccounts,
        expenseCategories: _expenseCategories,
        contractors: _contractors,
        currentUser: widget.currentUser,
      ),
    );
    // Reload even on barrier dismiss, which loses the "mutated" result.
    if (mounted) await _loadExtracts();
  }

  void _showPendingDraftBlocked(ExtractPendingDraftVoucher draft) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'لا يمكن رفض أو إلغاء المستخلص مع وجود مسودة صرف #${draft.id}. ألغِ المسودة أولاً.',
        ),
      ),
    );
  }

  Future<void> _payExtract(ContractorExtractModel selected) async {
    final ContractorExtractModel extract;
    try {
      extract = await widget.apiService.getExtract(selected.id);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تحديث التفاصيل. أعد المحاولة.')),
        );
      }
      return;
    }
    if (!mounted) return;
    final draft = extract.pendingDraftVoucher;
    if (draft != null) {
      await _openDraftVoucher(draft.id);
      return;
    }
    if (_projects.isEmpty ||
        _contractors.isEmpty ||
        _expenseCategories.isEmpty) {
      await _loadReferenceData();
    }
    if (!mounted) return;
    final saved = await showDialog<VoucherModel>(
      context: context,
      barrierDismissible: false,
      builder: (_) => VoucherFormDialog(
        apiService: widget.apiService,
        initialExtract: extract,
        projects: _projects,
        bankAccounts: _bankAccounts,
        expenseCategories: _expenseCategories,
        contractors: _contractors,
        isSupervisor: false,
        isAdmin: widget.currentUser?.isAdmin ?? false,
      ),
    );
    if (!mounted) return;
    if (saved != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم حفظ مسودة سند الصرف #${saved.id} للمستخلص ${extract.extractNo}',
          ),
        ),
      );
    }
    // Also on close without saving: a conflict means the card is stale.
    await _loadExtracts();
    if (saved != null && mounted) {
      await _openDraftVoucher(saved.id);
    }
  }

  Future<void> _printExtract(ContractorExtractModel extract) async {
    if (_printingExtractIds.contains(extract.id)) return;
    setState(() => _printingExtractIds.add(extract.id));
    try {
      if (kIsWeb) {
        final html = await widget.apiService.downloadExtractHtml(extract.id);
        final printed = await WebFileHelper.printHtml(
          html,
          title: 'مستخلص ${extract.extractNo}',
        );
        if (printed) return;
      }
      final bytes = await LocalPdfService.generateExtractPdf(extract);
      await Printing.layoutPdf(
        onLayout: (_) async => bytes,
        name: '${extract.extractNo}.pdf',
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تعذر طباعة المستخلص')));
    } finally {
      if (mounted) {
        setState(() => _printingExtractIds.remove(extract.id));
      }
    }
  }

  Future<void> _downloadPdf(ContractorExtractModel extract) async {
    if (_printingExtractIds.contains(extract.id)) return;
    setState(() => _printingExtractIds.add(extract.id));
    try {
      final bytes = await LocalPdfService.generateExtractPdf(extract);
      final filename = '${extract.extractNo}.pdf';
      if (kIsWeb) {
        WebFileHelper.openPdfBytes(bytes, filename: filename);
      } else {
        await Printing.sharePdf(bytes: bytes, filename: filename);
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر توليد أو مشاركة ملف PDF للمستخلص')),
      );
    } finally {
      if (mounted) {
        setState(() => _printingExtractIds.remove(extract.id));
      }
    }
  }

  Future<void> _confirmCancel(ContractorExtractModel extract) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إلغاء المستخلص'),
        content: Text(
          'هل أنت متأكد من إلغاء المستخلص رقم ${extract.extractNo}؟ لا يمكن التراجع عن الإلغاء.',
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
    );
    if (confirmed != true || !mounted) return;

    try {
      await widget.apiService.cancelExtract(extract.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم إلغاء المستخلص ${extract.extractNo}')),
      );
      await _loadExtracts();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppErrorMessages.friendly(e, fallback: 'تعذر إلغاء المستخلص.'),
          ),
        ),
      );
    }
  }

  Future<void> _openRejectDialog(ContractorExtractModel extract) async {
    final rejected = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          _RejectExtractDialog(apiService: widget.apiService, extract: extract),
    );
    if (rejected == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم رفض المستخلص ${extract.extractNo} وإشعار المشرف'),
        ),
      );
      await _loadExtracts();
    }
  }

  Future<void> _openAttachmentDialog(ContractorExtractModel extract) async {
    final filename = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ExtractAttachmentDialog(
        apiService: widget.apiService,
        extract: extract,
      ),
    );
    if (filename == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('تم إرفاق "$filename" بالمستخلص ${extract.extractNo}'),
      ),
    );
    await _loadExtracts();
  }

  Future<void> _openExtractAttachment(AttachmentModel att) async {
    if (_downloadingAttachmentIds.contains(att.id)) return;
    setState(() => _downloadingAttachmentIds.add(att.id));
    try {
      final file = await widget.apiService.downloadAttachment(att.id);
      final filename = att.originalName.isNotEmpty
          ? att.originalName
          : (file.filename ?? 'extract-attachment-${att.id}');
      final mimeType = att.mimeType.isNotEmpty
          ? att.mimeType
          : file.contentType;
      final isPdf =
          mimeType.toLowerCase().contains('pdf') ||
          filename.toLowerCase().endsWith('.pdf');
      if (isPdf) {
        WebFileHelper.openPdfBytes(file.bytes, filename: filename);
      } else {
        WebFileHelper.downloadBytes(
          file.bytes,
          filename: filename,
          mimeType: mimeType,
        );
      }
    } on UnsupportedError catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message ?? 'معاينة الملف غير مدعومة على هذه المنصة'),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تعذر تنزيل أو فتح المرفق')));
    } finally {
      if (mounted) {
        setState(() => _downloadingAttachmentIds.remove(att.id));
      }
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'issued':
        return AppTheme.primaryColor;
      case 'partially_paid':
        return AppTheme.warningColor;
      case 'paid':
        return AppTheme.positiveColor;
      case 'rejected':
        return AppTheme.negativeColor;
      case 'cancelled':
        return AppTheme.negativeColor;
      default:
        return AppTheme.textSecondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Top Header + Search + Status Filter Chips
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 10,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'مستخلصات المقاولين',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'إصدار ومتابعة وصرف مستخلصات الأعمال المعتمدة',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  if (_canCreateExtract)
                    FilledButton.icon(
                      onPressed: _openCreateDialog,
                      icon: const Icon(Icons.add_rounded, size: 19),
                      label: const Text('إنشاء مستخلص جديد'),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _loadExtracts(),
                      decoration: InputDecoration(
                        hintText:
                            'بحث برقم المستخلص (M-01-...) أو ملخص الأعمال...',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _searchController.text.isNotEmpty
                            ? IconButton(
                                tooltip: 'مسح البحث',
                                onPressed: () {
                                  _searchController.clear();
                                  _loadExtracts();
                                },
                                icon: const Icon(Icons.clear_rounded, size: 18),
                              )
                            : null,
                        isDense: true,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: _loadExtracts,
                    icon: const Icon(Icons.search_rounded, size: 18),
                    label: const Text('بحث'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _buildFilterChip(label: 'الكل', value: null),
                    const SizedBox(width: 8),
                    _buildFilterChip(label: 'جاهز للصرف', value: 'issued'),
                    const SizedBox(width: 8),
                    _buildFilterChip(
                      label: 'مصروف جزئياً',
                      value: 'partially_paid',
                    ),
                    const SizedBox(width: 8),
                    _buildFilterChip(label: 'تم الصرف', value: 'paid'),
                    const SizedBox(width: 8),
                    _buildFilterChip(label: 'مرفوض', value: 'rejected'),
                    const SizedBox(width: 8),
                    _buildFilterChip(label: 'ملغى', value: 'cancelled'),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),

        if (_isLoading && _hasLoaded)
          const LinearProgressIndicator(minHeight: 3),

        // Body
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadExtracts,
            child: _buildBody(),
          ),
        ),
      ],
    );
  }

  Widget _buildFilterChip({required String label, required String? value}) {
    final selected = _statusFilter == value;
    return FilterChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) {
        setState(() => _statusFilter = value);
        _loadExtracts();
      },
      selectedColor: AppTheme.primaryColor.withValues(alpha: 0.14),
      checkmarkColor: AppTheme.primaryColor,
      labelStyle: TextStyle(
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        color: selected ? AppTheme.primaryColor : AppTheme.textPrimary,
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading && !_hasLoaded) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 120),
          LoadingView(message: 'جاري تحميل المستخلصات...'),
        ],
      );
    }

    if (_errorMessage != null && _extracts.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          ErrorBanner(message: _errorMessage!, onRetry: _loadExtracts),
        ],
      );
    }

    if (_extracts.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 80),
          EmptyState(
            icon: Icons.assignment_outlined,
            title: 'لا توجد مستخلصات',
            subtitle: _statusFilter != null || _searchController.text.isNotEmpty
                ? 'لا توجد مستخلصات مطابقة لمعايير التصفية الحالية.'
                : 'لم يتم إصدار أي مستخلصات مقاولين بعد.',
            action: _canCreateExtract
                ? FilledButton.icon(
                    onPressed: _openCreateDialog,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('إنشاء مستخلص جديد'),
                  )
                : null,
          ),
        ],
      );
    }

    final list = ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 90),
      itemCount: _extracts.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) => _buildExtractCard(_extracts[index]),
    );
    if (_errorMessage == null) return list;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: ErrorBanner(message: _errorMessage!, onRetry: _loadExtracts),
        ),
        Expanded(child: list),
      ],
    );
  }

  Widget _buildExtractCard(ContractorExtractModel ext) {
    final acc = ext.contractorAccount;
    final contractorName =
        acc?.contractor?.name ?? 'مقاول #${acc?.contractorId ?? '-'}';
    final projectLabel = acc?.project != null
        ? '${acc!.project!.costCenterCode} - ${acc.project!.name}'
        : 'مشروع #${acc?.projectId ?? '-'}';
    final categoryName = acc?.expenseCategory?.name;
    final supervisorName =
        ext.supervisor?.fullName ?? 'مشرف #${ext.supervisorUserId}';
    final supervisorCode = ext.supervisor?.supervisorCode;
    final statusColor = _statusColor(ext.status);
    final remaining = ext.remainingAmount;
    final draft = ext.pendingDraftVoucher;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppTheme.borderColor),
      ),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header: extractNo + supervisor badge + status badge
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: AppTheme.primaryColor.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Text(
                        ext.extractNo,
                        style: AppTypography.code(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                    ),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 230),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceBg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppTheme.borderColor),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.engineering_outlined,
                              size: 14,
                              color: AppTheme.textSecondary,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                supervisorCode != null &&
                                        supervisorCode.isNotEmpty
                                    ? '$supervisorName ($supervisorCode)'
                                    : supervisorName,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                StatusBadge(
                  label: ContractorExtractModel.statusLabel(ext.status),
                  color: statusColor,
                  icon: ext.isRejected ? Icons.block_outlined : null,
                ),
              ],
            ),
            if (ext.needsReview) ...[
              const SizedBox(height: 8),
              const Align(
                alignment: AlignmentDirectional.centerStart,
                child: StatusBadge(
                  label: 'يحتاج مراجعة (عقد مفتوح)',
                  color: AppTheme.warningColor,
                  icon: Icons.warning_amber_rounded,
                ),
              ),
            ],
            if (draft != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.warningColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppTheme.warningColor.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.pending_actions_rounded,
                      size: 18,
                      color: AppTheme.warningColor,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'مسودة صرف قائمة #${draft.id} بمبلغ ${AppFormatters.formatMoney(draft.amount)}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.warningColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (ext.isRejected &&
                ext.rejectReason != null &&
                ext.rejectReason!.trim().isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.negativeColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppTheme.negativeColor.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      size: 18,
                      color: AppTheme.negativeColor,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'سبب الرفض: ${ext.rejectReason}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.negativeColor,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),

            // Contractor + Project + Category + Date
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        contractorName,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Text(
                            projectLabel,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          if (categoryName != null && categoryName.isNotEmpty)
                            Text(
                              '• $categoryName',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                Text(
                  ext.extractDate,
                  style: AppTypography.tabular(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Work summary
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.surfaceBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ext.workSummary,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppTheme.textPrimary,
                      height: 1.4,
                    ),
                  ),
                  if (ext.notes != null && ext.notes!.trim().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      'ملاحظات: ${ext.notes}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Amounts strip
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: statusColor.withValues(alpha: 0.18)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _AmountColumn(
                      label: 'قيمة المستخلص',
                      value: AppFormatters.formatMoney(ext.amount),
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  Expanded(
                    child: _AmountColumn(
                      label: 'المصروف',
                      value: AppFormatters.formatMoney(ext.paidAmount),
                      color: AppTheme.positiveColor,
                    ),
                  ),
                  Expanded(
                    child: _AmountColumn(
                      label: 'المتبقي للصرف',
                      value: AppFormatters.formatMoney(remaining),
                      color: ext.canPay
                          ? AppTheme.warningColor
                          : AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Attachments list / chips (when present)
            if (ext.attachments.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'المرفقات (${ext.attachments.length})',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: ext.attachments.map((att) {
                        final isDownloading = _downloadingAttachmentIds
                            .contains(att.id);
                        final isPdf =
                            att.mimeType.toLowerCase().contains('pdf') ||
                            att.originalName.toLowerCase().endsWith('.pdf');
                        return ActionChip(
                          avatar: isDownloading
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Icon(
                                  isPdf
                                      ? Icons.picture_as_pdf_outlined
                                      : Icons.image_outlined,
                                  size: 16,
                                  color: AppTheme.primaryColor,
                                ),
                          label: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 210),
                            child: Text(
                              att.originalName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          tooltip: 'فتح / تنزيل المرفق',
                          onPressed: isDownloading
                              ? null
                              : () => _openExtractAttachment(att),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            // Actions
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: [
                if (_canAttachToExtract(ext))
                  OutlinedButton.icon(
                    onPressed: () => _openAttachmentDialog(ext),
                    icon: const Icon(Icons.attach_file_rounded, size: 18),
                    label: const Text('إرفاق مستند / صورة'),
                  ),
                OutlinedButton.icon(
                  onPressed: _printingExtractIds.contains(ext.id)
                      ? null
                      : () => _printExtract(ext),
                  icon: _printingExtractIds.contains(ext.id)
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.print_outlined, size: 18),
                  label: Text(
                    _printingExtractIds.contains(ext.id)
                        ? 'جاري التجهيز...'
                        : 'طباعة',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _printingExtractIds.contains(ext.id)
                      ? null
                      : () => _downloadPdf(ext),
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                  label: const Text('مشاركة / PDF'),
                ),
                if (_canRejectExtract(ext))
                  OutlinedButton.icon(
                    onPressed: () => draft != null
                        ? _showPendingDraftBlocked(draft)
                        : _openRejectDialog(ext),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.negativeColor,
                      side: BorderSide(
                        color: AppTheme.negativeColor.withValues(alpha: 0.45),
                      ),
                    ),
                    icon: const Icon(Icons.block_outlined, size: 18),
                    label: const Text('رفض'),
                  ),
                if (_canCancelExtract(ext))
                  TextButton.icon(
                    onPressed: () => draft != null
                        ? _showPendingDraftBlocked(draft)
                        : _confirmCancel(ext),
                    style: TextButton.styleFrom(
                      foregroundColor: AppTheme.negativeColor,
                    ),
                    icon: const Icon(Icons.cancel_outlined, size: 18),
                    label: const Text('إلغاء'),
                  ),
                if (_canPayExtract && (ext.canPay || draft != null))
                  FilledButton.icon(
                    onPressed: _payingExtractIds.contains(ext.id)
                        ? null
                        : () => _openPayVoucherDialog(ext),
                    icon: Icon(
                      draft != null
                          ? Icons.edit_note_rounded
                          : Icons.payments_outlined,
                      size: 18,
                    ),
                    label: Text(
                      draft != null
                          ? 'فتح مسودة الصرف #${draft.id}'
                          : 'صرف المستخلص',
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AmountColumn extends StatelessWidget {
  const _AmountColumn({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: AppTypography.tabular(
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _RejectExtractDialog extends StatefulWidget {
  const _RejectExtractDialog({required this.apiService, required this.extract});

  final ApiService apiService;
  final ContractorExtractModel extract;

  @override
  State<_RejectExtractDialog> createState() => _RejectExtractDialogState();
}

class _RejectExtractDialogState extends State<_RejectExtractDialog> {
  final _formKey = GlobalKey<FormState>();
  final _reasonController = TextEditingController();
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      await widget.apiService.rejectExtract(
        widget.extract.id,
        reason: _reasonController.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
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
        _errorMessage = 'تعذر رفض المستخلص. يرجى المحاولة مرة أخرى.';
        _isSubmitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardDialogScope(
      isSubmitting: _isSubmitting,
      onSubmit: _submit,
      onCancel: () => Navigator.of(context).pop(false),
      child: AlertDialog(
        title: Text('رفض المستخلص ${widget.extract.extractNo}'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ActiveCompanyBanner(client: widget.apiService.client),
                    const SizedBox(height: 12),
                    const Text(
                      'سيتم تغيير حالة المستخلص إلى "مرفوض" ومنع صرفه وإشعار المشرف بسبب الرفض.',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    if (_errorMessage != null) ...[
                      const SizedBox(height: 12),
                      ErrorBanner(
                        message: _errorMessage!,
                        onDismiss: () => setState(() => _errorMessage = null),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _reasonController,
                      enabled: !_isSubmitting,
                      autofocus: true,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'سبب الرفض *',
                        hintText:
                            'وضح سبب رفض المستخلص ليتمكن المشرف من معالجته...',
                      ),
                      validator: (val) {
                        if (val == null || val.trim().length < 2) {
                          return 'يرجى إدخال سبب الرفض (حرفان على الأقل)';
                        }
                        return null;
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _isSubmitting
                ? null
                : () => Navigator.of(context).pop(false),
            child: const Text('تراجع'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.negativeColor,
            ),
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
                : const Icon(Icons.block_outlined, size: 18),
            label: Text(_isSubmitting ? 'جاري الرفض...' : 'تأكيد الرفض'),
          ),
        ],
      ),
    );
  }
}

class _CreateExtractDialog extends StatefulWidget {
  const _CreateExtractDialog({
    required this.apiService,
    required this.contractors,
  });

  final ApiService apiService;
  final List<ContractorModel> contractors;

  @override
  State<_CreateExtractDialog> createState() => _CreateExtractDialogState();
}

class _CreateExtractDialogState extends State<_CreateExtractDialog> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _workSummaryController = TextEditingController();
  final _notesController = TextEditingController();
  final _printDetailsController = ExtractPrintDetailsController();

  int? _contractorId;
  int? _contractorAccountId;
  String _extractDate = AppFormatters.todayIso();

  bool _loadingAccounts = false;
  bool _isSaving = false;
  String? _errorMessage;
  ContractorDetailModel? _contractorDetail;
  PickedAttachmentData? _attachment;
  int _accountsSeq = 0;

  @override
  void dispose() {
    _amountController.dispose();
    _workSummaryController.dispose();
    _notesController.dispose();
    _printDetailsController.dispose();
    super.dispose();
  }

  Future<void> _loadContractorAccounts(int contractorId) async {
    final seq = ++_accountsSeq;
    setState(() {
      _loadingAccounts = true;
      _contractorAccountId = null;
      _contractorDetail = null;
      _errorMessage = null;
    });
    try {
      final detail = await widget.apiService.getContractorDetail(contractorId);
      if (!mounted || seq != _accountsSeq) return;
      setState(() {
        _contractorDetail = detail;
        _loadingAccounts = false;
      });
    } catch (e) {
      if (!mounted || seq != _accountsSeq) return;
      setState(() {
        _errorMessage = AppErrorMessages.friendly(
          e,
          fallback: 'تعذر تحميل حسابات المقاول.',
        );
        _loadingAccounts = false;
      });
    }
  }

  Future<void> _pickDate() async {
    final initial = AppFormatters.parseIsoDate(_extractDate) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() => _extractDate = AppFormatters.formatIsoDate(picked));
    }
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    final invalid = _formKey.currentState?.validateGranularly();
    if (invalid == null) return;
    if (invalid.isNotEmpty) {
      Scrollable.ensureVisible(invalid.first.context, alignment: 0.1);
      return;
    }
    if (_contractorAccountId == null) {
      setState(() => _errorMessage = 'يرجى اختيار حساب المشروع للمقاول.');
      return;
    }
    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });
    try {
      final created = await widget.apiService.createExtract(
        contractorAccountId: _contractorAccountId!,
        amount: _amountController.text.trim(),
        extractDate: _extractDate,
        workSummary: _workSummaryController.text.trim(),
        notes: _notesController.text.trim(),
        printDetails: _printDetailsController.value,
      );
      // The extract exists from here on: a failed upload must not re-submit it.
      final attachment = _attachment;
      String? uploadWarning;
      if (attachment != null) {
        try {
          await widget.apiService.uploadAttachment(
            bytes: attachment.bytes,
            filename: attachment.filename,
            mimeType: attachment.mimeType,
            attachmentType: 'extract_document',
            extractId: created.id,
          );
        } catch (e) {
          uploadWarning =
              'تم إصدار المستخلص ${created.extractNo} لكن تعذر رفع المرفق. أرفقه من بطاقة المستخلص.';
        }
      }
      if (!mounted) return;
      if (uploadWarning != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(uploadWarning)));
      }
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = MoneyMath.friendlyErrorMessage(
          e.code,
          e.message,
          details: e.details,
        );
        _isSaving = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = AppErrorMessages.friendly(
          e,
          fallback: 'تعذر إنشاء المستخلص.',
        );
        _isSaving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts =
        _contractorDetail?.projectAccounts
            .where((a) => a.status == 'active')
            .toList() ??
        const <ContractorAccountStatement>[];
    final selectedAcc = _contractorAccountId != null
        ? accounts.where((a) => a.accountId == _contractorAccountId).firstOrNull
        : null;

    return KeyboardDialogScope(
      isSubmitting: _isSaving,
      onSubmit: _submit,
      onCancel: () => Navigator.of(context).pop(false),
      child: Focus(
        autofocus: true,
        skipTraversal: true,
        child: Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 20,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.assignment_add,
                        color: AppTheme.primaryColor,
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'إنشاء مستخلص مقاول جديد',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: _isSaving
                            ? null
                            : () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ActiveCompanyBanner(client: widget.apiService.client),
                          const SizedBox(height: 14),
                          if (_errorMessage != null) ...[
                            ErrorBanner(
                              message: _errorMessage!,
                              onDismiss: () =>
                                  setState(() => _errorMessage = null),
                            ),
                            const SizedBox(height: 14),
                          ],
                          DropdownButtonFormField<int?>(
                            initialValue: _contractorId,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'المقاول *',
                            ),
                            items: widget.contractors
                                .where((c) => c.isActive)
                                .map(
                                  (c) => DropdownMenuItem<int?>(
                                    value: c.id,
                                    child: Text(
                                      c.name,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: _isSaving
                                ? null
                                : (val) {
                                    setState(() => _contractorId = val);
                                    if (val != null) {
                                      _loadContractorAccounts(val);
                                    } else {
                                      setState(() {
                                        _contractorDetail = null;
                                        _contractorAccountId = null;
                                      });
                                    }
                                  },
                            validator: (val) =>
                                val == null ? 'يرجى اختيار المقاول' : null,
                          ),
                          const SizedBox(height: 12),
                          if (_loadingAccounts)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 10),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                  SizedBox(width: 8),
                                  Text('جاري تحميل عقود المقاول...'),
                                ],
                              ),
                            )
                          else
                            DropdownButtonFormField<int?>(
                              initialValue:
                                  accounts.any(
                                    (a) => a.accountId == _contractorAccountId,
                                  )
                                  ? _contractorAccountId
                                  : null,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'حساب المشروع / العقد *',
                              ),
                              items: accounts
                                  .map(
                                    (a) => DropdownMenuItem<int?>(
                                      value: a.accountId,
                                      child: Text(
                                        '${a.costCenterCode} - ${a.projectName} • ${a.expenseCategoryName ?? a.workDescription} ${a.isOpenAgreement ? '(حساب مفتوح)' : '(المتاح: ${AppFormatters.formatMoney(a.availableToPay)})'}',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: _isSaving || _contractorId == null
                                  ? null
                                  : (val) => setState(
                                      () => _contractorAccountId = val,
                                    ),
                              validator: (val) => val == null
                                  ? 'يرجى اختيار حساب المشروع'
                                  : null,
                            ),
                          if (selectedAcc != null) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppTheme.primaryColor.withValues(
                                  alpha: 0.06,
                                ),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: AppTheme.primaryColor.withValues(
                                    alpha: 0.2,
                                  ),
                                ),
                              ),
                              child: Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  Text(
                                    selectedAcc.isOpenAgreement
                                        ? 'نوع الحساب:'
                                        : 'المتاح للصرف بالعقد:',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    selectedAcc.isOpenAgreement
                                        ? 'حساب مفتوح (بدون اتفاق)'
                                        : AppFormatters.formatMoney(
                                            selectedAcc.availableToPay,
                                            showCurrency: true,
                                          ),
                                    style: AppTypography.tabular(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.primaryColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          Builder(
                            builder: (context) {
                              final isNarrow =
                                  MediaQuery.sizeOf(context).width < 460;
                              final amountField = TextFormField(
                                controller: _amountController,
                                textDirection: TextDirection.ltr,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                decoration: const InputDecoration(
                                  labelText: 'قيمة المستخلص (إدخال يدوي) *',
                                  hintText: '0.00',
                                  helperText:
                                      'المبلغ المعتمد كما يحدده المشرف',
                                  helperMaxLines: 2,
                                ),
                                validator: (val) {
                                  final v = val?.trim() ?? '';
                                  if (!MoneyMath.isPositive(v)) {
                                    return 'أدخل مبلغاً موجباً صحيحاً';
                                  }
                                  return null;
                                },
                              );
                              final dateField = InkWell(
                                onTap: _isSaving ? null : _pickDate,
                                child: InputDecorator(
                                  decoration: const InputDecoration(
                                    labelText: 'تاريخ المستخلص *',
                                    suffixIcon: Icon(
                                      Icons.calendar_today_outlined,
                                      size: 18,
                                    ),
                                  ),
                                  child: Text(
                                    _extractDate,
                                    style: AppTypography.tabular(fontSize: 14),
                                  ),
                                ),
                              );
                              if (isNarrow) {
                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    amountField,
                                    const SizedBox(height: 12),
                                    dateField,
                                  ],
                                );
                              }
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: amountField),
                                  const SizedBox(width: 12),
                                  Expanded(child: dateField),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _workSummaryController,
                            maxLines: 3,
                            decoration: const InputDecoration(
                              labelText: 'ملخص الأعمال المنجزة *',
                              hintText: 'وصف الأعمال التي يشملها المستخلص...',
                            ),
                            validator: (val) =>
                                (val == null || val.trim().isEmpty)
                                ? 'يرجى إدخال ملخص الأعمال'
                                : null,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _notesController,
                            maxLines: 2,
                            decoration: const InputDecoration(
                              labelText: 'ملاحظات (اختياري)',
                            ),
                          ),
                          ExtractPrintDetailsForm(
                            controller: _printDetailsController,
                            enabled: !_isSaving,
                          ),
                          const SizedBox(height: 12),
                          WebAttachmentDropZone(
                            label: 'مرفق المستخلص (اختياري)',
                            selectedFile: _attachment,
                            enabled: !_isSaving,
                            onChanged: (file) =>
                                setState(() => _attachment = file),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: _isSaving
                            ? null
                            : () => Navigator.of(context).pop(false),
                        child: const Text('إلغاء'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: _isSaving ? null : _submit,
                        icon: _isSaving
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.check_rounded, size: 18),
                        label: Text(
                          _isSaving ? 'جاري الحفظ...' : 'إصدار المستخلص',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ExtractAttachmentDialog extends StatefulWidget {
  const _ExtractAttachmentDialog({
    required this.apiService,
    required this.extract,
  });

  final ApiService apiService;
  final ContractorExtractModel extract;

  @override
  State<_ExtractAttachmentDialog> createState() =>
      _ExtractAttachmentDialogState();
}

class _ExtractAttachmentDialogState extends State<_ExtractAttachmentDialog> {
  PickedAttachmentData? _file;
  bool _isUploading = false;
  String? _errorMessage;

  Future<void> _upload() async {
    final file = _file;
    if (file == null || _isUploading) return;
    setState(() {
      _isUploading = true;
      _errorMessage = null;
    });
    try {
      await widget.apiService.uploadAttachment(
        bytes: file.bytes,
        filename: file.filename,
        mimeType: file.mimeType,
        attachmentType: 'extract_document',
        extractId: widget.extract.id,
      );
      if (!mounted) return;
      Navigator.of(context).pop(file.filename);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = AppErrorMessages.friendly(
          e,
          fallback: 'تعذر رفع المرفق. يرجى المحاولة مرة أخرى.',
        );
        _isUploading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardDialogScope(
      isSubmitting: _isUploading,
      onSubmit: _upload,
      onCancel: () => Navigator.of(context).pop(),
      child: Focus(
        autofocus: true,
        skipTraversal: true,
        child: AlertDialog(
          title: Text('إرفاق مستند للمستخلص ${widget.extract.extractNo}'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_errorMessage != null) ...[
                      ErrorBanner(
                        message: _errorMessage!,
                        onDismiss: () => setState(() => _errorMessage = null),
                      ),
                      const SizedBox(height: 12),
                    ],
                    WebAttachmentDropZone(
                      selectedFile: _file,
                      enabled: !_isUploading,
                      onChanged: (file) => setState(() => _file = file),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: _isUploading
                  ? null
                  : () => Navigator.of(context).pop(),
              child: const Text('إلغاء'),
            ),
            FilledButton.icon(
              onPressed: _isUploading || _file == null ? null : _upload,
              icon: _isUploading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.upload_rounded, size: 18),
              label: Text(_isUploading ? 'جاري الرفع...' : 'رفع المرفق'),
            ),
          ],
        ),
      ),
    );
  }
}
