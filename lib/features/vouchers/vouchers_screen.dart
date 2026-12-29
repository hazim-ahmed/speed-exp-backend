import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../models/models.dart';
import '../../services/local_pdf_service.dart';
import '../../services/offline_queue_service.dart';
import '../../services/services.dart';
import '../../widgets/widgets.dart';
import '../offline/offline_queue_dialog.dart';
import 'voucher_detail_dialog.dart';
import 'voucher_form_dialog.dart';

class VouchersScreen extends StatefulWidget {
  const VouchersScreen({
    super.key,
    required this.apiService,
    this.currentUser,
    this.initialVoucherId,
    this.openCreateOnInit = false,
    this.initialQuery = const {},
  });

  final int? initialVoucherId;
  final bool openCreateOnInit;
  final Map<String, String> initialQuery;
  final ApiService apiService;
  final UserModel? currentUser;

  @override
  State<VouchersScreen> createState() => _VouchersScreenState();
}

class _VouchersScreenState extends State<VouchersScreen> {
  bool get _isReadOnlyBoard => widget.currentUser?.isReadOnlyBoard ?? false;
  bool _hasLoaded = false;
  late final Future<void> _references;
  bool _isLoading = true;
  String? _errorMessage;
  List<VoucherModel> _vouchers = const [];
  int _vouchersRequestSeq = 0;

  // Reference lists for filters & dialogs
  List<ProjectModel> _projects = const [];
  List<BankAccountModel> _bankAccounts = const [];
  List<ExpenseCategoryModel> _expenseCategories = const [];
  List<ContractorModel> _contractors = const [];

  // Filters & pagination
  final TextEditingController _searchController = TextEditingController();
  String? _statusFilter;
  String? _directionFilter;
  String? _paymentMethodFilter;
  int? _projectIdFilter;
  String? _fromDate;
  String? _toDate;
  int _currentPage = 1;
  int _totalPages = 1;
  int _totalCount = 0;
  static const int _pageSize = 25;

  @override
  void initState() {
    super.initState();
    OfflineQueueService.forApi(widget.apiService).ensureLoaded();
    _readQuery();
    _references = _loadReferenceData();
    _loadVouchers();
    _openInitialDialog();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _readQuery() {
    final q = widget.initialQuery;
    _statusFilter = const {
      'draft',
      'confirmed',
      'cancelled',
    }.lookup(q['status']);
    _directionFilter = const {'receipt', 'disbursement'}.lookup(q['direction']);
    _paymentMethodFilter = const {
      'cash',
      'cheque',
      'bank_transfer',
    }.lookup(q['paymentMethod']);
    _projectIdFilter = int.tryParse(q['projectId'] ?? '');
    _fromDate = _validDate(q['from']);
    _toDate = _validDate(q['to']);
    _searchController.text = q['q'] ?? '';
    _currentPage = int.tryParse(q['page'] ?? '') ?? 1;
    if (_currentPage < 1) _currentPage = 1;
  }

  String? _validDate(String? value) {
    final date = AppFormatters.parseIsoDate(value);
    return date != null &&
            date.year >= 2020 &&
            date.year <= 2100 &&
            AppFormatters.formatIsoDate(date) == value
        ? value
        : null;
  }

  void _openInitialDialog() {
    final id = widget.initialVoucherId;
    if (id == null && (!widget.openCreateOnInit || _isReadOnlyBoard)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (id != null) {
        await _openVoucherDetail(id);
      } else {
        await _references;
        if (!mounted || _isReadOnlyBoard) return;
        await _openCreateDraft(refreshMissing: false);
      }
      if (mounted) _syncUrl(_currentPage, closeDialog: true);
    });
  }

  void _syncUrl(int page, {bool closeDialog = false}) {
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    final uri = router.routeInformationProvider.value.uri;
    if (uri.path != '/vouchers' &&
        !(closeDialog && uri.path.startsWith('/vouchers/'))) {
      return;
    }
    final params = <String, String>{
      'status': ?_statusFilter,
      'direction': ?_directionFilter,
      'paymentMethod': ?_paymentMethodFilter,
      if (_projectIdFilter != null) 'projectId': '$_projectIdFilter',
      'from': ?_fromDate,
      'to': ?_toDate,
      if (_searchController.text.trim().isNotEmpty)
        'q': _searchController.text.trim(),
      if (page > 1) 'page': '$page',
    };
    final next = Uri(
      path: '/vouchers',
      queryParameters: params.isEmpty ? null : params,
    );
    if (next != uri) {
      Router.neglect(context, () => router.go(next.toString()));
    }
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

  Future<void> _loadVouchers({int? page}) async {
    final targetPage = page ?? _currentPage;
    final requestSeq = ++_vouchersRequestSeq;
    // Keep the deep-link key stable until all chained dialogs close.
    if (requestSeq > 1 &&
        widget.initialVoucherId == null &&
        !widget.openCreateOnInit) {
      _syncUrl(targetPage);
    }
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final result = await widget.apiService.listVouchersPage(
        status: _statusFilter,
        direction: _directionFilter,
        paymentMethod: _paymentMethodFilter,
        projectId: _projectIdFilter,
        fromDate: _fromDate,
        toDate: _toDate,
        q: _searchController.text.trim(),
        page: targetPage,
        limit: _pageSize,
      );
      if (!mounted || requestSeq != _vouchersRequestSeq) return;
      setState(() {
        _hasLoaded = true;
        _vouchers = result.items;
        _currentPage = result.page;
        _totalPages = result.totalPages;
        _totalCount = result.total;
        _isLoading = false;
      });
    } on ApiException catch (e) {
      if (!mounted || requestSeq != _vouchersRequestSeq) return;
      setState(() {
        _errorMessage = e.message;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted || requestSeq != _vouchersRequestSeq) return;
      setState(() {
        _errorMessage = 'تعذر تحميل قائمة السندات. يرجى المحاولة مرة أخرى.';
        _isLoading = false;
      });
    }
  }

  void _resetFilters() {
    _searchController.clear();
    setState(() {
      _statusFilter = null;
      _directionFilter = null;
      _paymentMethodFilter = null;
      _projectIdFilter = null;
      _fromDate = null;
      _toDate = null;
      _currentPage = 1;
    });
    _loadVouchers(page: 1);
  }

  Future<void> _openCreateDraft({bool refreshMissing = true}) async {
    if (_isReadOnlyBoard) return;
    final isSupervisor = widget.currentUser?.isSupervisor ?? false;
    // Refresh reference data if any required list is empty
    if (refreshMissing &&
        (_projects.isEmpty ||
            _expenseCategories.isEmpty ||
            (!isSupervisor && _contractors.isEmpty))) {
      await _loadReferenceData();
      if (!mounted) return;
    }

    final created = await showDialog<VoucherModel>(
      context: context,
      barrierDismissible: false,
      builder: (_) => VoucherFormDialog(
        apiService: widget.apiService,
        projects: _projects,
        bankAccounts: _bankAccounts,
        expenseCategories: _expenseCategories,
        contractors: _contractors,
        isSupervisor: widget.currentUser?.isSupervisor ?? false,
        isAdmin: widget.currentUser?.isAdmin ?? false,
      ),
    );

    if (created != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم حفظ مسودة السند #${created.id} بنجاح')),
      );
      await _loadVouchers();
      if (!mounted) return;
      // Open detail dialog immediately so user can review & confirm
      await _openVoucherDetail(created.id);
    }
  }

  Future<void> _openEditDraft(VoucherModel draft) async {
    final isSupervisor = widget.currentUser?.isSupervisor ?? false;
    if (_projects.isEmpty ||
        _expenseCategories.isEmpty ||
        (!isSupervisor && _contractors.isEmpty)) {
      await _loadReferenceData();
      if (!mounted) return;
    }
    final updated = await showDialog<VoucherModel>(
      context: context,
      barrierDismissible: false,
      builder: (_) => VoucherFormDialog(
        apiService: widget.apiService,
        existingDraft: draft,
        projects: _projects,
        bankAccounts: _bankAccounts,
        expenseCategories: _expenseCategories,
        contractors: _contractors,
        isSupervisor: isSupervisor,
        isAdmin: widget.currentUser?.isAdmin ?? false,
      ),
    );
    if (updated != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم تحديث مسودة السند #${updated.id}')),
      );
      await _loadVouchers();
    }
  }

  Future<void> _openVoucherDetail(int voucherId) async {
    final mutated = await showDialog<bool>(
      context: context,
      builder: (_) => FutureBuilder<void>(
        future: _references,
        builder: (_, _) => VoucherDetailDialog(
          apiService: widget.apiService,
          voucherId: voucherId,
          projects: _projects,
          bankAccounts: _bankAccounts,
          expenseCategories: _expenseCategories,
          contractors: _contractors,
          currentUser: widget.currentUser,
        ),
      ),
    );
    if (mutated == true && mounted) {
      await _loadVouchers();
    }
  }

  Future<void> _quickPreviewCashPdf(VoucherModel voucher) async {
    try {
      if (kIsWeb) {
        final html = await widget.apiService.downloadCashVoucherHtml(
          voucher.id,
        );
        final printed = await WebFileHelper.printHtml(
          html,
          title: 'سند ${voucher.voucherNo ?? voucher.id}',
        );
        if (printed) return;
      }
      final full = await widget.apiService.getVoucher(voucher.id);
      final bytes = await LocalPdfService.generateCashVoucherPdf(full);
      WebFileHelper.openPdfBytes(
        bytes,
        filename: '${voucher.voucherNo ?? 'voucher-${voucher.id}'}.pdf',
      );
    } on UnsupportedError catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message ?? 'معاينة PDF متاحة على الويب فقط')),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تعذر فتح ملف PDF للسند')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final draftCount = _vouchers.where((v) => v.isDraft).length;
    final confirmedCount = _vouchers.where((v) => v.isConfirmed).length;
    final cancelledCount = _vouchers.where((v) => v.isCancelled).length;

    return Scaffold(
      backgroundColor: AppTheme.surfaceBg,
      body: RefreshIndicator(
        onRefresh: _loadVouchers,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _buildHeader(),
            const SizedBox(height: 16),
            _buildFiltersCard(),
            const SizedBox(height: 12),
            _buildQuickStatusChips(
              total: _vouchers.length,
              draftCount: draftCount,
              confirmedCount: confirmedCount,
              cancelledCount: cancelledCount,
            ),
            const SizedBox(height: 14),
            if (_errorMessage != null) ...[
              ErrorBanner(message: _errorMessage!, onRetry: _loadVouchers),
              const SizedBox(height: 14),
            ],
            SizedBox(
              height: 3,
              child: _isLoading && _hasLoaded
                  ? const LinearProgressIndicator(minHeight: 3)
                  : null,
            ),
            if (_isLoading && !_hasLoaded)
              const LoadingView(message: 'جاري تحميل السندات...')
            else ...[
              _buildVouchersTable(),
              if (_totalPages > 1) ...[
                const SizedBox(height: 12),
                _buildPaginationBar(),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPaginationBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          Text(
            'صفحة $_currentPage من $_totalPages (إجمالي $_totalCount سند)',
            style: AppTypography.tabular(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppTheme.textSecondary,
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              OutlinedButton.icon(
                onPressed: _currentPage > 1 && !_isLoading
                    ? () => _loadVouchers(page: _currentPage - 1)
                    : null,
                icon: const Icon(Icons.chevron_right_rounded, size: 18),
                label: const Text('السابق'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _currentPage < _totalPages && !_isLoading
                    ? () => _loadVouchers(page: _currentPage + 1)
                    : null,
                icon: const Icon(Icons.chevron_left_rounded, size: 18),
                label: const Text('التالي'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 12,
      children: [
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'السندات (القبض والصرف)',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
            ),
            SizedBox(height: 4),
            Text(
              'إنشاء مسودات السندات النقدية والبنكية والشيكات، مراجعة أرصدة المقاولين، التأكيد، والطباعة',
              style: TextStyle(fontSize: 13.5, color: AppTheme.textSecondary),
            ),
          ],
        ),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            ListenableBuilder(
              listenable: OfflineQueueService.forApi(widget.apiService),
              builder: (context, _) {
                final count = OfflineQueueService.forApi(widget.apiService)
                    .pendingCount;
                if (count == 0) return const SizedBox.shrink();
                return OutlinedButton.icon(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => OfflineQueueDialog(
                      apiService: widget.apiService,
                      onSynced: () => _loadVouchers(page: 1),
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.warningColor,
                    side: const BorderSide(color: AppTheme.warningColor),
                  ),
                  icon: const Icon(Icons.cloud_off_rounded, size: 18),
                  label: Text('مسودات أوفلاين ($count)'),
                );
              },
            ),
            OutlinedButton.icon(
              onPressed: _isLoading
                  ? null
                  : () => _loadVouchers(page: _currentPage),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('تحديث'),
            ),
            if (!_isReadOnlyBoard)
              FilledButton.icon(
                onPressed: _openCreateDraft,
                icon: const Icon(Icons.add_rounded, size: 20),
                label: const Text('سند جديد (مسودة)'),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildFiltersCard() {
    return SectionCard(
      title: 'تصفية وبحث السندات',
      child: ResponsiveFormGrid(
        minColumnWidth: 200,
        fields: [
          TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _loadVouchers(page: 1),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'بحث سريع',
              hintText: 'رقم السند، الطرف، البيان، أو المرجع...',
              prefixIcon: const Icon(Icons.search_rounded, size: 18),
              suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 16),
                      onPressed: () {
                        _searchController.clear();
                        _loadVouchers(page: 1);
                      },
                    )
                  : null,
            ),
          ),
          DropdownButtonFormField<String?>(
            initialValue: _statusFilter,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'الحالة'),
            items: const [
              DropdownMenuItem<String?>(value: null, child: Text('الكل')),
              DropdownMenuItem<String?>(value: 'draft', child: Text('مسودة')),
              DropdownMenuItem<String?>(
                value: 'confirmed',
                child: Text('مؤكد'),
              ),
              DropdownMenuItem<String?>(
                value: 'cancelled',
                child: Text('ملغى'),
              ),
            ],
            onChanged: (v) => setState(() => _statusFilter = v),
          ),
          DropdownButtonFormField<String?>(
            initialValue: _directionFilter,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'النوع'),
            items: const [
              DropdownMenuItem<String?>(value: null, child: Text('الكل')),
              DropdownMenuItem<String?>(
                value: 'disbursement',
                child: Text('سند صرف'),
              ),
              DropdownMenuItem<String?>(
                value: 'receipt',
                child: Text('سند قبض'),
              ),
            ],
            onChanged: (v) => setState(() => _directionFilter = v),
          ),
          DropdownButtonFormField<String?>(
            initialValue: _paymentMethodFilter,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'طريقة الدفع'),
            items: const [
              DropdownMenuItem<String?>(value: null, child: Text('الكل')),
              DropdownMenuItem<String?>(
                value: 'cash',
                child: Text('نقدي (عهدة)'),
              ),
              DropdownMenuItem<String?>(
                value: 'bank_transfer',
                child: Text('تحويل بنكي'),
              ),
              DropdownMenuItem<String?>(value: 'cheque', child: Text('شيك')),
            ],
            onChanged: (v) => setState(() => _paymentMethodFilter = v),
          ),
          DropdownButtonFormField<int?>(
            initialValue: _projects.any((p) => p.id == _projectIdFilter)
                ? _projectIdFilter
                : null,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'المشروع'),
            items: [
              const DropdownMenuItem<int?>(
                value: null,
                child: Text('جميع المشاريع'),
              ),
              ..._projects.map(
                (p) => DropdownMenuItem<int?>(
                  value: p.id,
                  child: Text(
                    p.displayName,
                    style: AppTypography.code(),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
            onChanged: (v) => setState(() => _projectIdFilter = v),
          ),
          DateField(
            label: 'من تاريخ',
            value: _fromDate,
            allowClear: true,
            onChanged: (v) => setState(() => _fromDate = v),
          ),
          DateField(
            label: 'إلى تاريخ',
            value: _toDate,
            allowClear: true,
            onChanged: (v) => setState(() => _toDate = v),
          ),
        ],
        actions: [
          FilledButton.icon(
            onPressed: _isLoading ? null : () => _loadVouchers(page: 1),
            icon: const Icon(Icons.search_rounded, size: 18),
            label: const Text('تطبيق'),
          ),
          OutlinedButton.icon(
            onPressed: _isLoading ? null : _resetFilters,
            icon: const Icon(Icons.clear_all_rounded, size: 18),
            label: const Text('إعادة تعيين'),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickStatusChips({
    required int total,
    required int draftCount,
    required int confirmedCount,
    required int cancelledCount,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilterChip(
          selected: _statusFilter == null,
          label: Text('الكل ($total)'),
          onSelected: (_) {
            setState(() => _statusFilter = null);
            _loadVouchers(page: 1);
          },
        ),
        FilterChip(
          selected: _statusFilter == 'draft',
          label: Text('مسودات ($draftCount)'),
          onSelected: (_) {
            setState(() => _statusFilter = 'draft');
            _loadVouchers(page: 1);
          },
        ),
        FilterChip(
          selected: _statusFilter == 'confirmed',
          label: Text('مؤكدة ($confirmedCount)'),
          onSelected: (_) {
            setState(() => _statusFilter = 'confirmed');
            _loadVouchers(page: 1);
          },
        ),
        FilterChip(
          selected: _statusFilter == 'cancelled',
          label: Text('ملغاة ($cancelledCount)'),
          onSelected: (_) {
            setState(() => _statusFilter = 'cancelled');
            _loadVouchers(page: 1);
          },
        ),
      ],
    );
  }

  Widget _buildVouchersTable() {
    return SectionCard(
      title: 'قائمة السندات',
      subtitle: 'المعروض: ${_vouchers.length} من أصل $_totalCount سند',
      padding: EdgeInsets.zero,
      child: _vouchers.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: EmptyState(
                title: 'لا توجد سندات مطابقة للتصفية',
                subtitle:
                    'ابدأ بإنشاء مسودة سند جديدة أو قم بتعديل معايير البحث',
                icon: Icons.receipt_long_outlined,
                action: _isReadOnlyBoard
                    ? null
                    : FilledButton.icon(
                        onPressed: _openCreateDraft,
                        icon: const Icon(Icons.add),
                        label: const Text('إنشاء مسودة سند'),
                      ),
              ),
            )
          : LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth < 720) {
                  return ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(12),
                    itemCount: _vouchers.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, idx) =>
                        _buildVoucherMobileCard(_vouchers[idx]),
                  );
                }
                return WebDataTableScroll(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 1020),
                    child: DataTable(
                      columns: const [
                        DataColumn(label: Text('رقم السند')),
                        DataColumn(label: Text('التاريخ')),
                        DataColumn(label: Text('الحالة')),
                        DataColumn(label: Text('النوع')),
                        DataColumn(label: Text('الغرض')),
                        DataColumn(label: Text('طريقة الدفع')),
                        DataColumn(label: Text('الطرف')),
                        DataColumn(label: Text('المبلغ'), numeric: true),
                        DataColumn(label: Text('إجراءات')),
                      ],
                      rows: _vouchers.map((v) {
                        return DataRow(
                          cells: [
                            DataCell(
                              InkWell(
                                onTap: () => _openVoucherDetail(v.id),
                                child: Text(
                                  v.voucherNo ?? 'مسودة #${v.id}',
                                  style: AppTypography.code(
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.primaryColor,
                                  ),
                                ),
                              ),
                            ),
                            DataCell(
                              Text(
                                v.voucherDate,
                                style: AppTypography.tabular(),
                              ),
                            ),
                            DataCell(StatusBadge.voucherStatus(v.status)),
                            DataCell(StatusBadge.direction(v.direction)),
                            DataCell(
                              Text(
                                AppFormatters.voucherPurposeLabel(v.purpose),
                              ),
                            ),
                            DataCell(
                              Text(
                                AppFormatters.paymentMethodLabel(
                                  v.paymentMethod,
                                ),
                              ),
                            ),
                            DataCell(
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 190,
                                ),
                                child: Text(
                                  v.partyName,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                            DataCell(
                              MoneyText(
                                v.amount,
                                color: v.direction == 'receipt'
                                    ? AppTheme.positiveColor
                                    : AppTheme.negativeColor,
                              ),
                            ),
                            DataCell(
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: _isReadOnlyBoard
                                        ? 'التفاصيل'
                                        : 'التفاصيل / التأكيد',
                                    icon: const Icon(
                                      Icons.visibility_outlined,
                                      size: 19,
                                      color: AppTheme.primaryColor,
                                    ),
                                    onPressed: () => _openVoucherDetail(v.id),
                                  ),
                                  if (v.isDraft && !_isReadOnlyBoard)
                                    IconButton(
                                      tooltip: 'تعديل المسودة',
                                      icon: const Icon(
                                        Icons.edit_outlined,
                                        size: 19,
                                        color: AppTheme.warningColor,
                                      ),
                                      onPressed: () => _openEditDraft(v),
                                    ),
                                  if (v.isConfirmed && v.isCash)
                                    IconButton(
                                      tooltip: 'معاينة PDF للسند النقدي',
                                      icon: const Icon(
                                        Icons.picture_as_pdf_outlined,
                                        size: 19,
                                        color: AppTheme.secondaryColor,
                                      ),
                                      onPressed: () => _quickPreviewCashPdf(v),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildVoucherMobileCard(VoucherModel v) {
    final isReceipt = v.direction == 'receipt';
    final amountColor = isReceipt
        ? AppTheme.positiveColor
        : AppTheme.negativeColor;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => _openVoucherDetail(v.id),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.surfaceBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.borderColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    v.voucherNo ?? 'مسودة #${v.id}',
                    style: AppTypography.code(
                      fontWeight: FontWeight.w800,
                      fontSize: 14.5,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                ),
                StatusBadge.voucherStatus(v.status),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    v.partyName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                MoneyText(
                  v.amount,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: amountColor,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                StatusBadge.direction(v.direction),
                Text(
                  '${v.voucherDate} • ${AppFormatters.voucherPurposeLabel(v.purpose)} • ${AppFormatters.paymentMethodLabel(v.paymentMethod)}',
                  style: AppTypography.tabular(
                    fontSize: 12,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Divider(),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 4,
              runSpacing: 4,
              children: [
                TextButton.icon(
                  onPressed: () => _openVoucherDetail(v.id),
                  icon: const Icon(Icons.visibility_outlined, size: 17),
                  label: const Text('التفاصيل'),
                ),
                if (v.isDraft && !_isReadOnlyBoard)
                  TextButton.icon(
                    onPressed: () => _openEditDraft(v),
                    style: TextButton.styleFrom(
                      foregroundColor: AppTheme.warningColor,
                    ),
                    icon: const Icon(Icons.edit_outlined, size: 17),
                    label: const Text('تعديل'),
                  ),
                if (v.isConfirmed && v.isCash)
                  TextButton.icon(
                    onPressed: () => _quickPreviewCashPdf(v),
                    style: TextButton.styleFrom(
                      foregroundColor: AppTheme.secondaryColor,
                    ),
                    icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
                    label: const Text('PDF'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
