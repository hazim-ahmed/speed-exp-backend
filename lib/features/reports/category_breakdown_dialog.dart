import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../models/models.dart';
import '../../services/services.dart';
import '../../widgets/widgets.dart';
import '../contractors/contractor_dialogs.dart';

String _textOrDash(String? value) {
  if (value == null) return '—';
  final trimmed = value.trim();
  return trimmed.isEmpty ? '—' : trimmed;
}

bool _hasPositiveId(int? id) => id != null && id > 0;

double _parsePercentRatio(String rawPercent) {
  final parsed = double.tryParse(rawPercent.trim()) ?? 0.0;
  return (parsed / 100.0).clamp(0.0, 1.0);
}

String _moneyStatusLabel(String status) {
  switch (status.trim().toLowerCase()) {
    case 'paid':
    case 'cleared':
    case 'settled':
      return 'مدفوع فعليًا';
    case 'pending':
    case 'pending_cheque':
    case 'delivered':
      return 'شيك مسلّم معلّق';
    case 'issued':
      return 'شيك صادر';
    case 'refunded':
      return 'مسترد / تصحيح';
    case 'bounced':
      return 'شيك مرتجع';
    case 'cancelled':
      return 'ملغى';
    case 'none':
      return 'غير محتسب بالتاريخ';
    default:
      return AppFormatters.chequeStatusLabel(status);
  }
}

Color _moneyStatusColor(String status) {
  switch (status.trim().toLowerCase()) {
    case 'paid':
    case 'cleared':
    case 'settled':
      return AppTheme.positiveColor;
    case 'pending':
    case 'pending_cheque':
    case 'delivered':
      return AppTheme.warningColor;
    case 'issued':
    case 'refunded':
      return AppTheme.infoColor;
    case 'bounced':
    case 'cancelled':
      return AppTheme.negativeColor;
    default:
      return AppTheme.textSecondary;
  }
}

String _extractStatusLabel(String status) {
  return ContractorExtractModel.statusLabel(status);
}

Color _extractStatusColor(String status) {
  switch (status) {
    case 'issued':
      return AppTheme.primaryColor;
    case 'partially_paid':
      return AppTheme.warningColor;
    case 'paid':
      return AppTheme.positiveColor;
    case 'rejected':
    case 'cancelled':
      return AppTheme.negativeColor;
    default:
      return AppTheme.textSecondary;
  }
}

String _disbursementOrderStatusLabel(String status) {
  switch (status) {
    case 'issued':
      return 'صادر (بانتظار الصرف)';
    case 'partially_paid':
      return 'مصروف جزئياً';
    case 'paid':
      return 'مصروف بالكامل';
    case 'rejected':
      return 'مرفوض';
    case 'cancelled':
      return 'ملغى';
    default:
      return status;
  }
}

Color _disbursementOrderStatusColor(String status) {
  switch (status) {
    case 'paid':
      return AppTheme.positiveColor;
    case 'partially_paid':
      return AppTheme.infoColor;
    case 'issued':
      return AppTheme.warningColor;
    case 'rejected':
    case 'cancelled':
      return AppTheme.negativeColor;
    default:
      return AppTheme.textSecondary;
  }
}

/// Opens the detailed category breakdown dialog showing KPIs and all underlying
/// vouchers, contractor contracts, extracts/cost entries, and disbursement orders.
Future<void> showProjectCategoryDetailDialog(
  BuildContext context, {
  required ApiService apiService,
  required int projectId,
  required ProjectCategoryBreakdown initialCategory,
  String? asOfDate,
  String? initialProjectCode,
  String? initialProjectName,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _ProjectCategoryDetailDialog(
      apiService: apiService,
      projectId: projectId,
      initialCategory: initialCategory,
      initialAsOfDate: asOfDate,
      initialProjectCode: initialProjectCode,
      initialProjectName: initialProjectName,
    ),
  );
}

class _ProjectCategoryDetailDialog extends StatefulWidget {
  const _ProjectCategoryDetailDialog({
    required this.apiService,
    required this.projectId,
    required this.initialCategory,
    this.initialAsOfDate,
    this.initialProjectCode,
    this.initialProjectName,
  });

  final ApiService apiService;
  final int projectId;
  final ProjectCategoryBreakdown initialCategory;
  final String? initialAsOfDate;
  final String? initialProjectCode;
  final String? initialProjectName;

  @override
  State<_ProjectCategoryDetailDialog> createState() =>
      _ProjectCategoryDetailDialogState();
}

class _ProjectCategoryDetailDialogState
    extends State<_ProjectCategoryDetailDialog>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  String? _asOfDate;
  bool _loading = true;
  String? _error;
  ProjectCategoryDetailReport? _report;
  int _requestSeq = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _asOfDate = widget.initialAsOfDate;
    _loadDetail();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadDetail() async {
    final seq = ++_requestSeq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final detail = await widget.apiService.getProjectCategoryDetail(
        widget.projectId,
        widget.initialCategory.expenseCategoryId,
        asOfDate: _asOfDate,
      );
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _report = detail;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _error = AppErrorMessages.friendly(
          e,
          fallback: 'تعذر تحميل الكشف التفصيلي للبند.',
        );
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final maxWidth = math.max(0.0, math.min(1080.0, size.width - 24));
    final maxHeight = size.height * 0.90;

    final cat = _report?.category ?? widget.initialCategory;
    final projectCode =
        _report?.project.costCenterCode ?? widget.initialProjectCode;
    final projectName = _report?.project.name ?? widget.initialProjectName;
    final projectStatus = _report?.project.status;

    final titleText = (projectCode != null && projectCode.trim().isNotEmpty)
        ? 'مشروع $projectCode — بند ${cat.expenseCategoryName}'
        : 'كشف تفصيلي لبند: ${cat.expenseCategoryName}';

    return KeyboardDialogScope(
      onCancel: () => Navigator.of(context).pop(),
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 12, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.analytics_outlined,
                        color: AppTheme.primaryColor,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                titleText,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                              if (projectCode != null &&
                                  projectCode.trim().isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.primaryContainer,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: AppTheme.primaryColor
                                          .withValues(alpha: 0.25),
                                    ),
                                  ),
                                  child: Text(
                                    projectCode.trim(),
                                    style: AppTypography.code(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.primaryColor,
                                    ),
                                  ),
                                ),
                              StatusBadge(
                                label:
                                    '${cat.shareOfPaidPercent}% من صرف المشروع',
                                color: AppTheme.primaryColor,
                                icon: Icons.pie_chart_outline_rounded,
                              ),
                              if (projectStatus != null &&
                                  projectStatus.isNotEmpty)
                                StatusBadge.projectStatus(projectStatus),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            [
                              if (projectName != null &&
                                  projectName.trim().isNotEmpty)
                                'اسم المشروع: $projectName',
                              if ((_report?.asOfDate ?? _asOfDate) != null)
                                'حتى تاريخ: ${_report?.asOfDate ?? _asOfDate}',
                              'تفصيل حركات الصرف الفعلي والتكلفة المنفذة والالتزامات على البند',
                            ].join(' • '),
                            style: AppTypography.tabular(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'إغلاق (Esc)',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              // Filter & Refresh Toolbar
              Container(
                color: AppTheme.surfaceBg,
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: 230,
                          child: DateField(
                            label: 'حتى تاريخ (اختياري)',
                            value: _asOfDate,
                            allowClear: true,
                            onChanged: (v) {
                              setState(() => _asOfDate = v);
                              _loadDetail();
                            },
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: _loading ? null : _loadDetail,
                          icon: const Icon(Icons.refresh, size: 18),
                          label: const Text('تحديث الكشف'),
                        ),
                      ],
                    ),
                    if (_loading && _report != null)
                      const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 8),
                          Text(
                            'جاري التحديث...',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              if (_loading && _report != null)
                const LinearProgressIndicator(minHeight: 3),
              // Body: KPI cards + Tabbed details
              Expanded(
                child: _buildBody(cat),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(ProjectCategoryBreakdown cat) {
    if (_error != null && _report == null) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildKpiSummary(cat),
            const SizedBox(height: 16),
            ErrorBanner(
              message: _error!,
              onRetry: _loadDetail,
            ),
          ],
        ),
      );
    }

    if (_loading && _report == null) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildKpiSummary(cat),
            const SizedBox(height: 24),
            const LoadingView(
              message: 'جاري تحميل حركات وسندات وعقود البند...',
            ),
          ],
        ),
      );
    }

    final report = _report!;
    return NestedScrollView(
      headerSliverBuilder: (context, innerBoxIsScrolled) => [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_error != null) ...[
                  ErrorBanner(
                    message: _error!,
                    onRetry: _loadDetail,
                    onDismiss: () => setState(() => _error = null),
                  ),
                  const SizedBox(height: 12),
                ],
                _buildKpiSummary(cat),
              ],
            ),
          ),
        ),
        SliverPersistentHeader(
          pinned: true,
          delegate: _PinnedTabBarDelegate(
            TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: AppTheme.primaryColor,
              unselectedLabelColor: AppTheme.textSecondary,
              labelStyle: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
              tabs: [
                Tab(
                  text:
                      'حركات الصرف والسندات (${report.vouchers.length})',
                ),
                Tab(
                  text:
                      'عقود المقاولين على البند (${report.contractorAccounts.length})',
                ),
                Tab(
                  text:
                      'المستخلصات والتكاليف المثبتة (${report.extracts.length + report.costEntries.length})',
                ),
                Tab(
                  text:
                      'أوامر الصرف (${report.disbursementOrders.length})',
                ),
              ],
            ),
          ),
        ),
      ],
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildVouchersTab(report.vouchers),
          _buildContractorsTab(report.contractorAccounts),
          _buildExtractsAndCostsTab(report.extracts, report.costEntries),
          _buildDisbursementOrdersTab(report.disbursementOrders),
        ],
      ),
    );
  }

  Widget _buildKpiSummary(ProjectCategoryBreakdown cat) {
    return ResponsiveKpiGrid(
      minColumnWidth: 190,
      maxColumns: 5,
      spacing: 10,
      children: [
        _CategoryKpiCard(
          label: 'كم صرفنا فعليًا (المدفوع)',
          amount: cat.paidAmount,
          color: AppTheme.negativeColor,
          icon: Icons.payments_outlined,
          footnote:
              'مباشر: ${AppFormatters.formatMoney(cat.directPaidAmount)} • مقاولون: ${AppFormatters.formatMoney(cat.contractorsPaidAmount)}',
        ),
        _CategoryKpiCard(
          label: 'كم كلفنا فعليًا (التكلفة المنفذة)',
          amount: cat.recognizedCost,
          color: AppTheme.primaryColor,
          icon: Icons.fact_check_outlined,
          footnote: 'المستخلصات المعتمدة + المصروف المباشر',
        ),
        _CategoryKpiCard(
          label: 'إجمالي عقود المقاولين',
          amount: cat.contractedAmount,
          color: AppTheme.infoColor,
          icon: Icons.engineering_outlined,
          footnote:
              'المتبقي من العقود: ${AppFormatters.formatMoney(cat.remainingContractAmount)} (${cat.contractorsCount} عقد)',
        ),
        _CategoryKpiCard(
          label: 'التزامات قيد الصرف',
          amount: cat.pendingCommitments,
          color: AppTheme.warningColor,
          icon: Icons.pending_actions_outlined,
          footnote:
              'شيكات: ${AppFormatters.formatMoney(cat.pendingCheques)} • أوامر صرف: ${AppFormatters.formatMoney(cat.openDisbursementOrders)}',
        ),
        _CategoryKpiCard(
          label: 'المستحق عن المنفذ',
          amount: cat.unpaidIncurred,
          colorBySign: true,
          icon: Icons.account_balance_wallet_outlined,
          footnote: 'التكلفة المنفذة ناقص إجمالي المدفوع',
        ),
      ],
    );
  }

  Widget _buildVouchersTab(List<CategoryVoucherLineItem> vouchers) {
    if (vouchers.isEmpty) {
      return const SingleChildScrollView(
        child: EmptyState(
          title: 'لا توجد حركات صرف أو سندات على هذا البند',
          subtitle:
              'تظهر هنا جميع السطور المؤكدة من سندات الصرف المباشر ودفعات المقاولين المرتبطة بالبند.',
          icon: Icons.receipt_long_outlined,
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: WebDataTableScroll(
        child: DataTable(
          columns: const [
            DataColumn(label: Text('رقم السند')),
            DataColumn(label: Text('التاريخ')),
            DataColumn(label: Text('النوع والغرض')),
            DataColumn(label: Text('الطرف / المستفيد')),
            DataColumn(label: Text('طريقة الدفع')),
            DataColumn(label: Text('المبلغ')),
            DataColumn(label: Text('حالة الصرف')),
            DataColumn(label: Text('البيان')),
          ],
          rows: vouchers.map((v) {
            return DataRow(
              cells: [
                DataCell(
                  Text(
                    _textOrDash(v.voucherNo),
                    style: AppTypography.code(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                DataCell(
                  Text(
                    _textOrDash(v.voucherDate),
                    style: AppTypography.tabular(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                DataCell(
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StatusBadge.direction(v.direction),
                      const SizedBox(width: 6),
                      Text(
                        AppFormatters.voucherPurposeLabel(v.purpose),
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                DataCell(
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 180),
                    child: Text(
                      _textOrDash(v.partyName),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                DataCell(
                  Text(AppFormatters.paymentMethodLabel(v.paymentMethod)),
                ),
                DataCell(
                  MoneyText(
                    v.amount,
                    color: v.direction == 'receipt'
                        ? AppTheme.positiveColor
                        : AppTheme.negativeColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                DataCell(
                  StatusBadge(
                    label: _moneyStatusLabel(v.moneyStatus),
                    color: _moneyStatusColor(v.moneyStatus),
                  ),
                ),
                DataCell(
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 240),
                    child: Text(
                      _textOrDash(v.description),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 2,
                    ),
                  ),
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildContractorsTab(List<ContractorAccountStatement> accounts) {
    if (accounts.isEmpty) {
      return const SingleChildScrollView(
        child: EmptyState(
          title: 'لا توجد عقود مقاولين مسجلة على هذا البند',
          subtitle:
              'عند فتح حساب مشروع لمقاول وربطه بهذا البند سيظهر ملخص عقده ومدفوعاته هنا.',
          icon: Icons.engineering_outlined,
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: WebDataTableScroll(
        child: DataTable(
          columns: const [
            DataColumn(label: Text('المقاول')),
            DataColumn(label: Text('وصف الأعمال')),
            DataColumn(label: Text('قيمة العقد الحالي')),
            DataColumn(label: Text('المنفذ المثبت')),
            DataColumn(label: Text('المدفوع فعليًا')),
            DataColumn(label: Text('شيكات معلقة')),
            DataColumn(label: Text('المتبقي من العقد')),
            DataColumn(label: Text('المستحق عن المنفذ')),
            DataColumn(label: Text('كشف الحساب')),
          ],
          rows: accounts.map((c) {
            final hasOpening = !AppFormatters.isZeroAmount(c.openingPaidAmount);
            return DataRow(
              cells: [
                DataCell(
                  Text(
                    c.contractorName,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                DataCell(
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 210),
                    child: Text(
                      c.workDescription,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 2,
                    ),
                  ),
                ),
                DataCell(
                  c.isOpenAgreement
                      ? const StatusBadge(
                          label: 'اتفاق مفتوح (بالمستخلصات)',
                          color: AppTheme.infoColor,
                        )
                      : MoneyText(
                          c.currentAgreedAmount,
                          color: AppTheme.primaryColor,
                        ),
                ),
                DataCell(MoneyText(c.executedWorkAmount)),
                DataCell(
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MoneyText(
                        c.netPaid,
                        color: AppTheme.positiveColor,
                        fontWeight: FontWeight.w700,
                      ),
                      if (hasOpening)
                        Text(
                          'يشمل افتتاحي: ${AppFormatters.formatMoney(c.openingPaidAmount)}',
                          style: AppTypography.tabular(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                DataCell(
                  MoneyText(
                    c.pendingCheques,
                    color: AppTheme.warningColor,
                  ),
                ),
                DataCell(
                  c.isOpenAgreement
                      ? const Text('—')
                      : MoneyText(
                          c.remainingFromAgreement,
                          fontWeight: FontWeight.w700,
                        ),
                ),
                DataCell(
                  MoneyText(
                    c.dueForExecutedWork,
                    colorBySign: true,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                DataCell(
                  IconButton(
                    tooltip: 'فتح كشف حساب المقاول',
                    icon: const Icon(Icons.description_outlined, size: 20),
                    onPressed: () => showContractorAccountStatementDialog(
                      context,
                      apiService: widget.apiService,
                      initialStatement: c,
                    ),
                  ),
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildExtractsAndCostsTab(
    List<CategoryExtractItem> extracts,
    List<CategoryCostEntryItem> costEntries,
  ) {
    if (extracts.isEmpty && costEntries.isEmpty) {
      return const SingleChildScrollView(
        child: EmptyState(
          title: 'لا توجد مستخلصات أو تكاليف مثبتة على هذا البند',
          subtitle:
              'تظهر هنا مستخلصات المقاولين وقيود التكاليف المباشرة وأعمال المقاولين المثبتة على البند.',
          icon: Icons.fact_check_outlined,
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Section 1: Extracts
          SectionCard(
            title: 'أولًا: المستخلصات المرتبطة بالبند (${extracts.length})',
            subtitle: 'مستخلصات الأعمال الصادرة لحسابات المقاولين على هذا البند',
            child: extracts.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'لا توجد مستخلصات مسجلة على هذا البند.',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  )
                : WebDataTableScroll(
                    child: DataTable(
                      columns: const [
                        DataColumn(label: Text('رقم المستخلص')),
                        DataColumn(label: Text('التاريخ')),
                        DataColumn(label: Text('المقاول')),
                        DataColumn(label: Text('ملخص الأعمال')),
                        DataColumn(label: Text('قيمة المستخلص')),
                        DataColumn(label: Text('المصروف منه')),
                        DataColumn(label: Text('الحالة')),
                      ],
                      rows: extracts.map((ext) {
                        return DataRow(
                          cells: [
                            DataCell(
                              Text(
                                _textOrDash(ext.extractNo),
                                style: AppTypography.code(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            DataCell(
                              Text(
                                _textOrDash(ext.extractDate),
                                style: AppTypography.tabular(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            DataCell(
                              Text(
                                _textOrDash(ext.contractorName),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            DataCell(
                              ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 250),
                                child: Text(
                                  _textOrDash(ext.workSummary),
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 2,
                                ),
                              ),
                            ),
                            DataCell(
                              MoneyText(
                                ext.amount,
                                color: AppTheme.primaryColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            DataCell(
                              MoneyText(
                                ext.paidAmount,
                                color: AppTheme.positiveColor,
                              ),
                            ),
                            DataCell(
                              StatusBadge(
                                label: _extractStatusLabel(ext.status),
                                color: _extractStatusColor(ext.status),
                              ),
                            ),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
          ),
          const SizedBox(height: 14),
          // Section 2: Recognized Cost Entries
          SectionCard(
            title: 'ثانيًا: قيود التكاليف المثبتة (${costEntries.length})',
            subtitle:
                'تشمل التكاليف المباشرة المثبتة وأعمال المقاولين المنفذة المحتسبة ضمن تكلفة المشروع',
            child: costEntries.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'لا توجد قيود تكاليف مثبتة على هذا البند.',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  )
                : WebDataTableScroll(
                    child: DataTable(
                      columns: const [
                        DataColumn(label: Text('التاريخ')),
                        DataColumn(label: Text('نوع التكلفة')),
                        DataColumn(label: Text('المبلغ المثبت')),
                        DataColumn(label: Text('المرجع')),
                        DataColumn(label: Text('البيان / الوصف')),
                      ],
                      rows: costEntries.map((ce) {
                        final isContractor = ce.costType == 'contractor_work';
                        final hasExtract = _hasPositiveId(ce.extractId);
                        return DataRow(
                          cells: [
                            DataCell(
                              Text(
                                _textOrDash(ce.effectiveDate),
                                style: AppTypography.tabular(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            DataCell(
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  StatusBadge(
                                    label:
                                        AppFormatters.costTypeLabel(ce.costType),
                                    color: isContractor
                                        ? AppTheme.primaryColor
                                        : AppTheme.warningColor,
                                  ),
                                  if (hasExtract) ...[
                                    const SizedBox(width: 6),
                                    const StatusBadge(
                                      label: 'من مستخلص',
                                      color: AppTheme.infoColor,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            DataCell(
                              MoneyText(
                                ce.amount,
                                color: AppTheme.negativeColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            DataCell(
                              Text(
                                _textOrDash(ce.referenceNo),
                                style: AppTypography.code(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ),
                            DataCell(
                              ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 280),
                                child: Text(
                                  _textOrDash(ce.description),
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 2,
                                ),
                              ),
                            ),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildDisbursementOrdersTab(
    List<CategoryDisbursementOrderItem> orders,
  ) {
    if (orders.isEmpty) {
      return const SingleChildScrollView(
        child: EmptyState(
          title: 'لا توجد أوامر صرف مسجلة على هذا البند',
          subtitle:
              'تظهر هنا أوامر الصرف الصادرة على هذا المشروع والمصنفة تحت هذا البند لمتابعة المسدد والمتبقي منها.',
          icon: Icons.assignment_outlined,
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: WebDataTableScroll(
        child: DataTable(
          columns: const [
            DataColumn(label: Text('رقم الأمر')),
            DataColumn(label: Text('التاريخ')),
            DataColumn(label: Text('المستفيد')),
            DataColumn(label: Text('الغرض / البيان')),
            DataColumn(label: Text('قيمة الأمر')),
            DataColumn(label: Text('المسدد')),
            DataColumn(label: Text('المتبقي')),
            DataColumn(label: Text('الحالة')),
          ],
          rows: orders.map((o) {
            return DataRow(
              cells: [
                DataCell(
                  Text(
                    _textOrDash(o.orderNo),
                    style: AppTypography.code(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                DataCell(
                  Text(
                    _textOrDash(o.orderDate),
                    style: AppTypography.tabular(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                DataCell(
                  Text(
                    _textOrDash(o.beneficiaryName),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                DataCell(
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 240),
                    child: Text(
                      _textOrDash(o.purposeSummary),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 2,
                    ),
                  ),
                ),
                DataCell(MoneyText(o.amount, fontWeight: FontWeight.w700)),
                DataCell(
                  MoneyText(
                    o.paidAmount,
                    color: AppTheme.positiveColor,
                  ),
                ),
                DataCell(
                  MoneyText(
                    o.remainingAmount,
                    color: AppFormatters.isZeroAmount(o.remainingAmount)
                        ? AppTheme.textSecondary
                        : AppTheme.warningColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                DataCell(
                  StatusBadge(
                    label: _disbursementOrderStatusLabel(o.status),
                    color: _disbursementOrderStatusColor(o.status),
                  ),
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }
}

class _PinnedTabBarDelegate extends SliverPersistentHeaderDelegate {
  const _PinnedTabBarDelegate(this.tabBar);

  final TabBar tabBar;

  @override
  double get minExtent => 48;

  @override
  double get maxExtent => 48;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      height: 48,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          top: BorderSide(color: AppTheme.borderColor),
          bottom: BorderSide(color: AppTheme.borderColor),
        ),
      ),
      alignment: AlignmentDirectional.centerStart,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: tabBar,
    );
  }

  @override
  bool shouldRebuild(_PinnedTabBarDelegate oldDelegate) =>
      oldDelegate.tabBar != tabBar;
}

class _CategoryKpiCard extends StatelessWidget {
  const _CategoryKpiCard({
    required this.label,
    required this.amount,
    this.color,
    this.colorBySign = false,
    this.icon,
    this.footnote,
  });

  final String label;
  final String amount;
  final Color? color;
  final bool colorBySign;
  final IconData? icon;
  final String? footnote;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surfaceBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: color ?? AppTheme.textSecondary),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          MoneyText(
            amount,
            color: color,
            colorBySign: colorBySign,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
          if (footnote != null && footnote!.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              footnote!,
              style: AppTypography.tabular(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Interactive category spending & cost breakdown view (search + view toggle
/// between interactive cards and comprehensive comparative table) shared across
/// Project P&L Reports and Projects Detail tabs.
class ProjectCategoryBreakdownView extends StatefulWidget {
  const ProjectCategoryBreakdownView({
    super.key,
    required this.categories,
    required this.onSelectCategory,
    this.initialViewMode = 'both',
  });

  final List<ProjectCategoryBreakdown> categories;
  final ValueChanged<ProjectCategoryBreakdown> onSelectCategory;
  final String initialViewMode; // 'cards' | 'table' | 'both'

  @override
  State<ProjectCategoryBreakdownView> createState() =>
      _ProjectCategoryBreakdownViewState();
}

class _ProjectCategoryBreakdownViewState
    extends State<ProjectCategoryBreakdownView> {
  final TextEditingController _searchController = TextEditingController();
  late String _viewMode;

  @override
  void initState() {
    super.initState();
    _viewMode = widget.initialViewMode;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<ProjectCategoryBreakdown> get _filteredCategories {
    final q = _searchController.text.trim().toLowerCase();
    if (q.isEmpty) return widget.categories;
    return widget.categories
        .where((c) => c.expenseCategoryName.toLowerCase().contains(q))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.categories.isEmpty) {
      return const EmptyState(
        title: 'لا توجد مصروفات أو تكاليف مصنفة حتى الآن',
        subtitle:
            'عند تسجيل عقود مقاولين أو مستخلصات أو سندات صرف مباشر ستظهر حسبة كل بند هنا.',
        icon: Icons.category_outlined,
      );
    }

    final filtered = _filteredCategories;
    final showCards = _viewMode == 'cards' || _viewMode == 'both';
    final showTable = _viewMode == 'table' || _viewMode == 'both';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Search & View Toggle Toolbar
        Wrap(
          spacing: 12,
          runSpacing: 10,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 300,
              child: TextField(
                controller: _searchController,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'بحث باسم البند (خرسانة، حديد، عمالة...)',
                  prefixIcon: const Icon(Icons.search, size: 18),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          tooltip: 'مسح البحث',
                          icon: const Icon(Icons.clear, size: 16),
                          onPressed: () {
                            _searchController.clear();
                            setState(() {});
                          },
                        )
                      : null,
                ),
              ),
            ),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (_searchController.text.trim().isNotEmpty)
                  Text(
                    'عرض ${filtered.length} من ${widget.categories.length} بند',
                    style: AppTypography.tabular(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(
                        value: 'cards',
                        label: Text('البطاقات التفاعلية'),
                        icon: Icon(Icons.grid_view_rounded, size: 17),
                      ),
                      ButtonSegment(
                        value: 'table',
                        label: Text('الجدول المقارن'),
                        icon: Icon(Icons.table_chart_outlined, size: 17),
                      ),
                      ButtonSegment(
                        value: 'both',
                        label: Text('عرض شامل'),
                        icon: Icon(Icons.view_agenda_outlined, size: 17),
                      ),
                    ],
                    selected: {_viewMode},
                    onSelectionChanged: (s) =>
                        setState(() => _viewMode = s.first),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (filtered.isEmpty)
          EmptyState(
            title: 'لا يوجد بند يطابق "${_searchController.text.trim()}"',
            subtitle: 'جرّب البحث بكلمة أخرى أو امسح مربع البحث لعرض جميع البنود.',
            icon: Icons.search_off_rounded,
            action: OutlinedButton.icon(
              onPressed: () {
                _searchController.clear();
                setState(() {});
              },
              icon: const Icon(Icons.clear_all, size: 18),
              label: const Text('إظهار كل البنود'),
            ),
          )
        else ...[
          if (showCards) _buildCardsGrid(filtered),
          if (showCards && showTable) ...[
            const SizedBox(height: 18),
            const Divider(),
            const SizedBox(height: 14),
            const Row(
              children: [
                Icon(
                  Icons.table_chart_outlined,
                  size: 18,
                  color: AppTheme.primaryColor,
                ),
                SizedBox(width: 8),
                Text(
                  'الجدول المقارن الشامل لبنود المشروع',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          if (showTable) _buildComparativeTable(filtered),
        ],
      ],
    );
  }

  Widget _buildCardsGrid(List<ProjectCategoryBreakdown> items) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        final int columns;
        if (maxWidth >= 1060) {
          columns = 3;
        } else if (maxWidth >= 620) {
          columns = 2;
        } else {
          columns = 1;
        }
        const spacing = 12.0;
        final cardWidth = (maxWidth - spacing * (columns - 1)) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: items
              .map(
                (cat) => SizedBox(
                  width: cardWidth,
                  child: _InteractiveCategoryCard(
                    category: cat,
                    onTap: () => widget.onSelectCategory(cat),
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }

  Widget _buildComparativeTable(List<ProjectCategoryBreakdown> items) {
    return WebDataTableScroll(
      child: DataTable(
        showCheckboxColumn: false,
        columns: const [
          DataColumn(label: Text('البند')),
          DataColumn(label: Text('نسبة الصرف')),
          DataColumn(label: Text('كم صرفنا فعليًا (المدفوع)')),
          DataColumn(label: Text('كم كلفنا فعليًا (المنفذ)')),
          DataColumn(label: Text('عقود المقاولين')),
          DataColumn(label: Text('التزامات قيد الصرف')),
          DataColumn(label: Text('المستحق عن المنفذ')),
          DataColumn(label: Text('التفاصيل')),
        ],
        rows: items.map((cat) {
          final ratio = _parsePercentRatio(cat.shareOfPaidPercent);
          return DataRow(
            onSelectChanged: (_) => widget.onSelectCategory(cat),
            cells: [
              DataCell(
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cat.expenseCategoryName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                    if (cat.contractorsCount > 0)
                      Text(
                        'عقود مقاولين: ${cat.contractorsCount}',
                        style: AppTypography.tabular(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              DataCell(
                SizedBox(
                  width: 115,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${cat.shareOfPaidPercent}%',
                        style: AppTypography.tabular(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 6,
                          backgroundColor: AppTheme.borderColor,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              DataCell(
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MoneyText(
                      cat.paidAmount,
                      color: AppTheme.negativeColor,
                      fontWeight: FontWeight.w800,
                    ),
                    Text(
                      'مباشر: ${AppFormatters.formatMoney(cat.directPaidAmount)} • مقاولون: ${AppFormatters.formatMoney(cat.contractorsPaidAmount)}',
                      style: AppTypography.tabular(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              DataCell(
                MoneyText(
                  cat.recognizedCost,
                  color: AppTheme.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              DataCell(
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MoneyText(
                      cat.contractedAmount,
                      color: AppTheme.infoColor,
                    ),
                    if (!AppFormatters.isZeroAmount(cat.contractedAmount) ||
                        cat.contractorsCount > 0)
                      Text(
                        'متبقي: ${AppFormatters.formatMoney(cat.remainingContractAmount)}',
                        style: AppTypography.tabular(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              DataCell(
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MoneyText(
                      cat.pendingCommitments,
                      color: AppFormatters.isZeroAmount(cat.pendingCommitments)
                          ? AppTheme.textSecondary
                          : AppTheme.warningColor,
                      fontWeight: FontWeight.w700,
                    ),
                    if (!AppFormatters.isZeroAmount(cat.pendingCommitments))
                      Text(
                        'شيكات: ${AppFormatters.formatMoney(cat.pendingCheques)} • أوامر: ${AppFormatters.formatMoney(cat.openDisbursementOrders)}',
                        style: AppTypography.tabular(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              DataCell(
                MoneyText(
                  cat.unpaidIncurred,
                  colorBySign: true,
                  fontWeight: FontWeight.w800,
                ),
              ),
              DataCell(
                TextButton.icon(
                  onPressed: () => widget.onSelectCategory(cat),
                  icon: const Icon(Icons.open_in_new_rounded, size: 16),
                  label: const Text('كشف البند'),
                ),
              ),
            ],
          );
        }).toList(),
      ),
    );
  }
}

class _InteractiveCategoryCard extends StatelessWidget {
  const _InteractiveCategoryCard({
    required this.category,
    required this.onTap,
  });

  final ProjectCategoryBreakdown category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ratio = _parsePercentRatio(category.shareOfPaidPercent);
    final hasCommitments =
        !AppFormatters.isZeroAmount(category.pendingCommitments);

    return Material(
      color: AppTheme.cardColor,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.borderStrong),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Card Title + Share Percentage Badge
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.category_outlined,
                      size: 18,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          category.expenseCategoryName,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          category.contractorsCount > 0
                              ? 'عقود مقاولين مرتبطة: ${category.contractorsCount}'
                              : 'مصروفات مباشرة / بدون عقود مقاولين',
                          style: AppTypography.tabular(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: AppTheme.primaryColor.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Text(
                      '${category.shareOfPaidPercent}%',
                      style: AppTypography.tabular(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // Visual Share Progress Bar
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: ratio,
                  minHeight: 7,
                  backgroundColor: AppTheme.surfaceSubtle,
                  color: AppTheme.primaryColor,
                ),
              ),
              const SizedBox(height: 12),
              // Primary Highlight Box: Paid vs Recognized Cost
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'كم صرفنا فعليًا (المدفوع):',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                        MoneyText(
                          category.paidAmount,
                          color: AppTheme.negativeColor,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'مباشر: ${AppFormatters.formatMoney(category.directPaidAmount)} • مقاولون: ${AppFormatters.formatMoney(category.contractorsPaidAmount)}',
                      style: AppTypography.tabular(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Divider(height: 1),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'كم كلفنا فعليًا (المنفذ):',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                        MoneyText(
                          category.recognizedCost,
                          color: AppTheme.primaryColor,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              // Secondary Rows: Contracts, Pending Commitments, Unpaid Incurred
              _MetricRow(
                label: 'عقود المقاولين:',
                value: MoneyText(
                  category.contractedAmount,
                  fontSize: 13,
                  color: AppTheme.infoColor,
                ),
                subLabel: (!AppFormatters.isZeroAmount(
                          category.contractedAmount,
                        ) ||
                        category.contractorsCount > 0)
                    ? 'المتبقي من العقود: ${AppFormatters.formatMoney(category.remainingContractAmount)}'
                    : null,
              ),
              const SizedBox(height: 6),
              _MetricRow(
                label: 'التزامات معلّقة قيد الصرف:',
                value: MoneyText(
                  category.pendingCommitments,
                  fontSize: 13,
                  color: hasCommitments
                      ? AppTheme.warningColor
                      : AppTheme.textSecondary,
                ),
                subLabel: hasCommitments
                    ? 'شيكات: ${AppFormatters.formatMoney(category.pendingCheques)} • أوامر صرف: ${AppFormatters.formatMoney(category.openDisbursementOrders)}'
                    : null,
              ),
              const SizedBox(height: 6),
              _MetricRow(
                label: 'المستحق عن المنفذ:',
                value: MoneyText(
                  category.unpaidIncurred,
                  fontSize: 13.5,
                  colorBySign: true,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              const Divider(height: 1),
              const SizedBox(height: 8),
              const Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    'عرض الكشف التفصيلي وحركات البند',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                  SizedBox(width: 4),
                  Icon(
                    Icons.open_in_new_rounded,
                    size: 15,
                    color: AppTheme.primaryColor,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow({
    required this.label,
    required this.value,
    this.subLabel,
  });

  final String label;
  final Widget value;
  final String? subLabel;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary,
              ),
            ),
            value,
          ],
        ),
        if (subLabel != null && subLabel!.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            subLabel!,
            style: AppTypography.tabular(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: AppTheme.textSecondary,
            ),
          ),
        ],
      ],
    );
  }
}
