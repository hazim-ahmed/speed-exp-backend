import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../models/models.dart';
import '../../services/services.dart';
import '../../widgets/widgets.dart';

class DailyJournalScreen extends StatefulWidget {
  const DailyJournalScreen({
    super.key,
    required this.apiService,
    this.initialQuery = const {},
  });

  final Map<String, String> initialQuery;
  final ApiService apiService;

  @override
  State<DailyJournalScreen> createState() => _DailyJournalScreenState();
}

class _DailyJournalScreenState extends State<DailyJournalScreen> {
  bool _isLoading = true;
  String? _errorMessage;
  DailyJournalModel? _journal;
  int _journalRequestSeq = 0;

  List<ProjectModel> _projects = const [];
  Map<int, ProjectModel> _projectMap = const {};

  // Filter state
  bool _useDateRange = false;
  String _selectedDate = AppFormatters.todayIso();
  String? _fromDate;
  String? _toDate;
  int? _selectedProjectId;
  String? _selectedPaymentMethod;
  String? _selectedDirection;

  @override
  void initState() {
    super.initState();
    final q = widget.initialQuery;
    _selectedDate = _validDate(q['date']) ?? AppFormatters.todayIso();
    _fromDate = _validDate(q['from']);
    _toDate = _validDate(q['to']);
    _useDateRange = _fromDate != null || _toDate != null;
    _selectedProjectId = int.tryParse(q['projectId'] ?? '');
    _selectedPaymentMethod = const {
      'bank_transfer',
      'cheque',
      'cash',
    }.lookup(q['paymentMethod']);
    _selectedDirection = const {
      'receipt',
      'disbursement',
    }.lookup(q['direction']);
    _loadInitial();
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

  void _syncUrl() {
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    final uri = router.routeInformationProvider.value.uri;
    if (uri.path != '/journal') return;
    final params = <String, String>{
      if (!_useDateRange) 'date': _selectedDate,
      if (_useDateRange && _fromDate != null) 'from': _fromDate!,
      if (_useDateRange && _toDate != null) 'to': _toDate!,
      if (_selectedProjectId != null) 'projectId': '$_selectedProjectId',
      'paymentMethod': ?_selectedPaymentMethod,
      'direction': ?_selectedDirection,
    };
    final next = Uri(
      path: '/journal',
      queryParameters: params.isEmpty ? null : params,
    );
    if (next != uri) {
      Router.neglect(context, () => router.go(next.toString()));
    }
  }

  Future<void> _loadInitial() async {
    await Future.wait([_loadProjects(), _loadJournal()]);
  }

  Future<void> _loadProjects() async {
    try {
      final list = await widget.apiService.listProjects();
      if (!mounted) return;
      setState(() {
        _projects = list;
        _projectMap = {for (final p in list) p.id: p};
      });
    } catch (_) {
      // Non-fatal: filter dropdown can remain empty if projects fail
    }
  }

  Future<void> _loadJournal() async {
    final requestSeq = ++_journalRequestSeq;
    if (requestSeq > 1) _syncUrl();
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final result = await widget.apiService.getDailyJournal(
        date: _useDateRange ? null : _selectedDate,
        fromDate: _useDateRange ? _fromDate : null,
        toDate: _useDateRange ? _toDate : null,
        projectId: _selectedProjectId,
        paymentMethod: _selectedPaymentMethod,
        direction: _selectedDirection,
      );
      if (!mounted || requestSeq != _journalRequestSeq) return;
      setState(() {
        _journal = result;
        _isLoading = false;
      });
    } on ApiException catch (e) {
      if (!mounted || requestSeq != _journalRequestSeq) return;
      setState(() {
        _errorMessage = e.message;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted || requestSeq != _journalRequestSeq) return;
      setState(() {
        _errorMessage = 'تعذر تحميل اليومية. يرجى المحاولة مرة أخرى.';
        _isLoading = false;
      });
    }
  }

  void _clearFilters() {
    setState(() {
      _useDateRange = false;
      _selectedDate = AppFormatters.todayIso();
      _fromDate = null;
      _toDate = null;
      _selectedProjectId = null;
      _selectedPaymentMethod = null;
      _selectedDirection = null;
    });
    _loadJournal();
  }

  Future<void> _openVoucherQuickView(int voucherId) async {
    showDialog<void>(
      context: context,
      builder: (ctx) => _VoucherQuickPreviewDialog(
        apiService: widget.apiService,
        voucherId: voucherId,
      ),
    );
  }

  Future<void> _openExpensesExcelDialog() async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _ExpensesExcelExportDialog(
        apiService: widget.apiService,
        projects: _projects,
        initialFromDate: _useDateRange ? _fromDate : _selectedDate,
        initialToDate: _useDateRange ? _toDate : _selectedDate,
        initialProjectId: _projectMap.containsKey(_selectedProjectId)
            ? _selectedProjectId
            : null,
        initialPaymentMethod: _selectedPaymentMethod,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surfaceBg,
      body: RefreshIndicator(
        onRefresh: _loadJournal,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _buildHeader(),
            const SizedBox(height: 16),
            _buildFilterCard(),
            const SizedBox(height: 16),
            if (_errorMessage != null) ...[
              ErrorBanner(message: _errorMessage!, onRetry: _loadJournal),
              const SizedBox(height: 16),
            ],
            SizedBox(
              height: 3,
              child: _isLoading && _journal != null
                  ? const LinearProgressIndicator(minHeight: 3)
                  : null,
            ),
            if (_isLoading && _journal == null)
              const LoadingView(message: 'جاري تحميل دفتر اليومية...')
            else if (_journal != null) ...[
              _buildKpiRow(_journal!),
              const SizedBox(height: 20),
              _buildVoucherSection(
                title: 'الحركات النقدية (العهدة)',
                subtitle: 'السندات النقدية المؤكدة خلال الفترة',
                icon: Icons.payments_outlined,
                accentColor: AppTheme.primaryColor,
                entries: _journal!.sections.cashMovements,
                showBankRef: false,
                showChequeCol: false,
              ),
              const SizedBox(height: 16),
              _buildVoucherSection(
                title: 'التحويلات البنكية',
                subtitle: 'التحويلات البنكية المؤكدة خلال الفترة',
                icon: Icons.account_balance_outlined,
                accentColor: AppTheme.secondaryColor,
                entries: _journal!.sections.bankTransfers,
                showBankRef: true,
                showChequeCol: false,
              ),
              const SizedBox(height: 16),
              _buildVoucherSection(
                title: 'الشيكات الصادرة والمستلمة',
                subtitle: 'سندات الشيكات المؤكدة خلال الفترة',
                icon: Icons.receipt_long_outlined,
                accentColor: AppTheme.infoColor,
                entries: _journal!.sections.cheques,
                showBankRef: false,
                showChequeCol: true,
              ),
              const SizedBox(height: 16),
              _buildChequeSettlementsSection(
                _journal!.sections.chequeSettlements,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final period = _journal?.period;
    final periodLabel = period == null
        ? 'عرض الحركات المالية اليومية وحركة العهدة والبنوك والشيكات'
        : period.fromDate == period.toDate
        ? 'الفترة: يوم ${period.fromDate}'
        : 'الفترة: من ${period.fromDate} إلى ${period.toDate}';

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 12,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'اليومية العامة',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              periodLabel,
              style: AppTypography.tabular(
                fontSize: 13.5,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.tonalIcon(
              onPressed: _openExpensesExcelDialog,
              icon: const Icon(Icons.table_view_outlined, size: 18),
              label: const Text('تصدير Excel للمصروفات'),
            ),
            OutlinedButton.icon(
              onPressed: _isLoading ? null : _loadJournal,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('تحديث'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFilterCard() {
    return SectionCard(
      title: 'تصفية اليومية',
      trailing: SegmentedButton<bool>(
        segments: const [
          ButtonSegment<bool>(
            value: false,
            label: Text('يوم محدد'),
            icon: Icon(Icons.today_outlined, size: 16),
          ),
          ButtonSegment<bool>(
            value: true,
            label: Text('نطاق تاريخ'),
            icon: Icon(Icons.date_range_outlined, size: 16),
          ),
        ],
        selected: {_useDateRange},
        onSelectionChanged: (selection) {
          setState(() {
            _useDateRange = selection.first;
            if (_useDateRange) {
              _fromDate ??= _selectedDate;
              _toDate ??= _selectedDate;
            }
          });
        },
      ),
      child: ResponsiveFormGrid(
        minColumnWidth: 220,
        fields: [
          if (!_useDateRange)
            DateField(
              label: 'التاريخ',
              value: _selectedDate,
              onChanged: (v) {
                if (v != null) {
                  setState(() => _selectedDate = v);
                }
              },
            )
          else ...[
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
          DropdownButtonFormField<int?>(
            initialValue: _projectMap.containsKey(_selectedProjectId)
                ? _selectedProjectId
                : null,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'المشروع / مركز التكلفة',
            ),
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
            onChanged: (v) => setState(() => _selectedProjectId = v),
          ),
          DropdownButtonFormField<String?>(
            initialValue: _selectedPaymentMethod,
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
            onChanged: (v) => setState(() => _selectedPaymentMethod = v),
          ),
          DropdownButtonFormField<String?>(
            initialValue: _selectedDirection,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'نوع الحركة'),
            items: const [
              DropdownMenuItem<String?>(value: null, child: Text('الكل')),
              DropdownMenuItem<String?>(
                value: 'receipt',
                child: Text('سند قبض'),
              ),
              DropdownMenuItem<String?>(
                value: 'disbursement',
                child: Text('سند صرف'),
              ),
            ],
            onChanged: (v) => setState(() => _selectedDirection = v),
          ),
        ],
        actions: [
          FilledButton.icon(
            onPressed: _isLoading ? null : _loadJournal,
            icon: const Icon(Icons.filter_alt_outlined, size: 18),
            label: const Text('تطبيق'),
          ),
          OutlinedButton.icon(
            onPressed: _isLoading ? null : _clearFilters,
            icon: const Icon(Icons.clear_all_rounded, size: 18),
            label: const Text('إعادة تعيين'),
          ),
        ],
      ),
    );
  }

  Widget _buildKpiRow(DailyJournalModel journal) {
    final summary = journal.cashCustodySummary;
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 900;
        final isMedium = constraints.maxWidth >= 560;
        final crossAxisCount = isWide ? 4 : (isMedium ? 2 : 1);
        final cardWidth =
            (constraints.maxWidth - (crossAxisCount - 1) * 12) / crossAxisCount;

        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _JournalKpiCard(
              width: cardWidth,
              title: 'رصيد أول اليوم',
              amount: summary.openingBalance,
              icon: Icons.account_balance_wallet_outlined,
              color: AppTheme.primaryColor,
            ),
            _JournalKpiCard(
              width: cardWidth,
              title: 'المقبوض النقدي',
              amount: summary.cashReceiptsTotal,
              icon: Icons.arrow_downward_rounded,
              color: AppTheme.positiveColor,
            ),
            _JournalKpiCard(
              width: cardWidth,
              title: 'المصروف النقدي',
              amount: summary.cashDisbursementsTotal,
              icon: Icons.arrow_upward_rounded,
              color: AppTheme.negativeColor,
            ),
            _JournalKpiCard(
              width: cardWidth,
              title: 'رصيد آخر اليوم',
              amount: summary.closingBalance,
              icon: Icons.savings_outlined,
              color: AppTheme.secondaryColor,
            ),
          ],
        );
      },
    );
  }

  Widget _buildVoucherSection({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
    required List<JournalVoucherEntry> entries,
    required bool showBankRef,
    required bool showChequeCol,
  }) {
    return SectionCard(
      title: title,
      subtitle: subtitle,
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: accentColor.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: accentColor),
            const SizedBox(width: 6),
            Text(
              '${entries.length} حركة',
              style: TextStyle(
                color: accentColor,
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
              ),
            ),
          ],
        ),
      ),
      padding: EdgeInsets.zero,
      child: entries.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: EmptyState(
                title: 'لا توجد حركات في هذا القسم',
                subtitle: 'جرّب تغيير التاريخ أو معايير التصفية',
                icon: Icons.receipt_outlined,
              ),
            )
          : _JournalTable(
              rows: entries,
              builder: (start, end) => WebDataTableScroll(
                minWidth: 880,
                child: DataTable(
                  columns: [
                    const DataColumn(label: Text('رقم السند')),
                    const DataColumn(label: Text('التاريخ')),
                    const DataColumn(label: Text('النوع')),
                    const DataColumn(label: Text('الغرض')),
                    const DataColumn(label: Text('الطرف')),
                    const DataColumn(label: Text('المشاريع')),
                    if (showBankRef)
                      const DataColumn(label: Text('المرجع البنكي')),
                    if (showChequeCol)
                      const DataColumn(label: Text('بيانات الشيك')),
                    const DataColumn(label: Text('المبلغ'), numeric: true),
                    const DataColumn(label: Text('التفاصيل')),
                  ],
                  rows: entries.getRange(start, end).map((entry) {
                    final projectLabels = entry.lines
                        .map((l) => l.projectId)
                        .whereType<int>()
                        .toSet()
                        .map((id) => _projectMap[id]?.costCenterCode ?? '#$id')
                        .join('، ');

                    return DataRow(
                      cells: [
                        DataCell(
                          Text(
                            entry.voucherNo ?? '#${entry.voucherId}',
                            style: AppTypography.code(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        DataCell(
                          Text(
                            entry.voucherDate,
                            style: AppTypography.tabular(),
                          ),
                        ),
                        DataCell(StatusBadge.direction(entry.direction)),
                        DataCell(
                          Text(
                            AppFormatters.voucherPurposeLabel(entry.purpose),
                          ),
                        ),
                        DataCell(Text(entry.partyName)),
                        DataCell(
                          Text(
                            projectLabels.isEmpty ? '-' : projectLabels,
                            style: AppTypography.code(
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ),
                        if (showBankRef)
                          DataCell(
                            Text(
                              entry.bankReference ?? '-',
                              style: AppTypography.code(),
                            ),
                          ),
                        if (showChequeCol)
                          DataCell(
                            entry.cheque == null
                                ? const Text('-')
                                : Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        '#${entry.cheque!.chequeNo}',
                                        style: AppTypography.code(),
                                      ),
                                      const SizedBox(width: 6),
                                      StatusBadge.chequeStatus(
                                        entry.cheque!.currentStatus,
                                      ),
                                    ],
                                  ),
                          ),
                        DataCell(
                          MoneyText(
                            entry.amount,
                            color: entry.direction == 'receipt'
                                ? AppTheme.positiveColor
                                : AppTheme.negativeColor,
                          ),
                        ),
                        DataCell(
                          IconButton(
                            tooltip: 'عرض تفاصيل السند',
                            icon: const Icon(
                              Icons.visibility_outlined,
                              size: 19,
                              color: AppTheme.primaryColor,
                            ),
                            onPressed: () =>
                                _openVoucherQuickView(entry.voucherId),
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
            ),
    );
  }

  Widget _buildChequeSettlementsSection(
    List<ChequeSettlementItem> settlements,
  ) {
    return SectionCard(
      title: 'تسويات الشيكات (الصرف البنكي الفعلي)',
      subtitle: 'الشيكات التي تمت تسويتها في البنك خلال الفترة مع ربطها بالسند الأصلي',
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: AppTheme.positiveColor.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.check_circle_outline_rounded,
              size: 15,
              color: AppTheme.positiveColor,
            ),
            const SizedBox(width: 6),
            Text(
              '${settlements.length} تسوية',
              style: const TextStyle(
                color: AppTheme.positiveColor,
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
              ),
            ),
          ],
        ),
      ),
      padding: EdgeInsets.zero,
      child: settlements.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: EmptyState(
                title: 'لا توجد تسويات شيكات خلال هذه الفترة',
                subtitle: 'تظهر هنا الشيكات التي تم تحصيلها أو صرفها من البنك',
                icon: Icons.fact_check_outlined,
              ),
            )
          : _JournalTable(
              rows: settlements,
              builder: (start, end) => WebDataTableScroll(
                minWidth: 880,
                child: DataTable(
                  columns: const [
                    DataColumn(label: Text('تاريخ التسوية')),
                    DataColumn(label: Text('رقم الشيك')),
                    DataColumn(label: Text('النوع')),
                    DataColumn(label: Text('الطرف')),
                    DataColumn(label: Text('الحساب البنكي')),
                    DataColumn(label: Text('السند الأصلي')),
                    DataColumn(label: Text('المبلغ'), numeric: true),
                  ],
                  rows: settlements.getRange(start, end).map((item) {
                    final bankLabel = item.bankAccount == null
                        ? '-'
                        : '${item.bankAccount!.bankName} - ${item.bankAccount!.accountLabel} (****${item.bankAccount!.accountLast4})';
                    final orig = item.originalVoucher;

                    return DataRow(
                      cells: [
                        DataCell(
                          Text(
                            item.settlementDate,
                            style: AppTypography.tabular(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        DataCell(
                          Text(
                            '#${item.chequeNo}',
                            style: AppTypography.code(),
                          ),
                        ),
                        DataCell(StatusBadge.direction(item.direction)),
                        DataCell(Text(item.partyName)),
                        DataCell(Text(bankLabel)),
                        DataCell(
                          orig == null
                              ? const Text('-')
                              : InkWell(
                                  onTap: () => _openVoucherQuickView(orig.id),
                                  borderRadius: BorderRadius.circular(6),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 4,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.link_rounded,
                                          size: 16,
                                          color: AppTheme.primaryColor,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          '${orig.voucherNo ?? '#${orig.id}'} (${orig.voucherDate})',
                                          style:
                                              AppTypography.code(
                                                color: AppTheme.primaryColor,
                                              ).copyWith(
                                                decoration:
                                                    TextDecoration.underline,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                        ),
                        DataCell(
                          MoneyText(
                            item.amount,
                            color: item.direction == 'receipt'
                                ? AppTheme.positiveColor
                                : AppTheme.negativeColor,
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
            ),
    );
  }
}

class _JournalKpiCard extends StatelessWidget {
  const _JournalKpiCard({
    required this.width,
    required this.title,
    required this.amount,
    required this.icon,
    required this.color,
  });

  final double width;
  final String title;
  final String amount;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    MoneyText(
                      amount,
                      color: color,
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VoucherQuickPreviewDialog extends StatefulWidget {
  const _VoucherQuickPreviewDialog({
    required this.apiService,
    required this.voucherId,
  });

  final ApiService apiService;
  final int voucherId;

  @override
  State<_VoucherQuickPreviewDialog> createState() =>
      _VoucherQuickPreviewDialogState();
}

class _VoucherQuickPreviewDialogState
    extends State<_VoucherQuickPreviewDialog> {
  bool _loading = true;
  String? _error;
  VoucherModel? _voucher;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final v = await widget.apiService.getVoucher(widget.voucherId);
      if (!mounted) return;
      setState(() {
        _voucher = v;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'تعذر تحميل تفاصيل السند.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.receipt_long_rounded,
                color: AppTheme.primaryColor,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _voucher?.voucherNo ?? 'تفاصيل السند #${widget.voucherId}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.code(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (_voucher != null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                StatusBadge.direction(_voucher!.direction),
                StatusBadge.voucherStatus(_voucher!.status),
              ],
            ),
          ],
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: _loading
            ? const SizedBox(
                height: 160,
                child: LoadingView(message: 'جاري تحميل السند...'),
              )
            : _error != null
            ? ErrorBanner(message: _error!)
            : _buildContent(_voucher!),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إغلاق'),
        ),
      ],
    );
  }

  Widget _buildContent(VoucherModel v) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 10,
            children: [
              _infoTile(
                'التاريخ',
                v.voucherDate,
                style: AppTypography.tabular(),
              ),
              _infoTile(
                'النوع',
                AppFormatters.voucherDirectionLabel(v.direction),
              ),
              _infoTile('الغرض', AppFormatters.voucherPurposeLabel(v.purpose)),
              _infoTile(
                'طريقة الدفع',
                AppFormatters.paymentMethodLabel(v.paymentMethod),
              ),
              _infoTile('الطرف', v.partyName),
              Column(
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
                  MoneyText(v.amount, fontSize: 15),
                ],
              ),
            ],
          ),
          if (v.description != null && v.description!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'البيان: ${v.description}',
              style: const TextStyle(fontSize: 13.5),
            ),
          ],
          if (v.lines.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 8),
            const Text(
              'بنود السند',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
            const SizedBox(height: 8),
            ...v.lines.map(
              (l) => ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  l.project?.displayName ??
                      (l.projectId != null
                          ? 'مشروع #${l.projectId}'
                          : 'بند عام'),
                  style: AppTypography.code(fontWeight: FontWeight.w600),
                ),
                subtitle: l.description != null && l.description!.isNotEmpty
                    ? Text(l.description!)
                    : null,
                trailing: MoneyText(l.amount),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _infoTile(String label, String value, {TextStyle? style}) {
    return SizedBox(
      width: 160,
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
}

class _ExpensesExcelExportDialog extends StatefulWidget {
  const _ExpensesExcelExportDialog({
    required this.apiService,
    required this.projects,
    this.initialFromDate,
    this.initialToDate,
    this.initialProjectId,
    this.initialPaymentMethod,
  });

  final ApiService apiService;
  final List<ProjectModel> projects;
  final String? initialFromDate;
  final String? initialToDate;
  final int? initialProjectId;
  final String? initialPaymentMethod;

  @override
  State<_ExpensesExcelExportDialog> createState() =>
      _ExpensesExcelExportDialogState();
}

class _ExpensesExcelExportDialogState
    extends State<_ExpensesExcelExportDialog> {
  String? _fromDate;
  String? _toDate;
  int? _projectId;
  int? _expenseCategoryId;
  String? _paymentMethod;
  bool _generalOnly = false;

  List<ExpenseCategoryModel> _categories = const [];
  bool _loadingCategories = true;
  bool _isExporting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fromDate = widget.initialFromDate;
    _toDate = widget.initialToDate;
    _projectId = widget.initialProjectId;
    _paymentMethod = widget.initialPaymentMethod;
    _loadCategories();
  }

  Future<void> _loadCategories() async {
    try {
      final list = await widget.apiService.listExpenseCategories();
      if (!mounted) return;
      setState(() {
        _categories = list;
        _loadingCategories = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingCategories = false);
    }
  }

  Future<void> _preview() async {
    if (_isExporting) return;
    setState(() {
      _isExporting = true;
      _error = null;
    });
    try {
      final summary = await widget.apiService.expensesSummary(
        fromDate: _fromDate,
        toDate: _toDate,
        projectId: _generalOnly ? null : _projectId,
        expenseCategoryId: _expenseCategoryId,
        paymentMethod: _paymentMethod,
        generalOnly: _generalOnly ? true : null,
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('ملخص المصروفات'),
          content: Text(
            "عدد العمليات ${summary['count']}\nإجمالي المدفوع ${summary['grossPaid']}\nالمرتجعات ${summary['totalRefunds']}\nصافي المدفوع ${summary['netPaid']}\nشيكات معلقة ${summary['pendingChequesTotal']}",
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إغلاق'),
            ),
          ],
        ),
      );
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر تحميل ملخص المصروفات');
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _export() async {
    if (_isExporting) return;
    setState(() {
      _isExporting = true;
      _error = null;
    });
    try {
      final file = await widget.apiService.downloadExpensesExcel(
        fromDate: _fromDate,
        toDate: _toDate,
        projectId: _generalOnly ? null : _projectId,
        expenseCategoryId: _expenseCategoryId,
        paymentMethod: _paymentMethod,
        generalOnly: _generalOnly ? true : null,
      );
      if (!mounted) return;
      final rawName = file.filename?.trim();
      final filename = (rawName != null && rawName.isNotEmpty)
          ? rawName
          : 'expenses_report.xlsx';
      if (!WebFileHelper.isSupported) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تم تجهيز ملف Excel ($filename). التنزيل المباشر متاح على متصفح الويب.',
            ),
          ),
        );
        return;
      }
      WebFileHelper.downloadBytes(
        file.bytes,
        filename: filename,
        mimeType: file.contentType.isNotEmpty ? file.contentType : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم تصدير تقرير المصروفات بنجاح: $filename')),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _isExporting = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = AppErrorMessages.friendly(
          e,
          fallback: 'تعذر تصدير تقرير المصروفات.',
        );
        _isExporting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('تصدير تقرير المصروفات (Excel)'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'اختر نطاق التصفية لتصدير المصروفات المؤكدة إلى ملف Excel (.xlsx).',
                style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
              ),
              const SizedBox(height: 12),
              if (_error != null) ...[
                ErrorBanner(
                  message: _error!,
                  onDismiss: () => setState(() => _error = null),
                ),
                const SizedBox(height: 12),
              ],
              Builder(
                builder: (context) {
                  final isNarrow = MediaQuery.sizeOf(context).width < 460;
                  final fromField = DateField(
                    label: 'من تاريخ',
                    value: _fromDate,
                    allowClear: true,
                    enabled: !_isExporting,
                    onChanged: (v) => setState(() => _fromDate = v),
                  );
                  final toField = DateField(
                    label: 'إلى تاريخ',
                    value: _toDate,
                    allowClear: true,
                    enabled: !_isExporting,
                    onChanged: (v) => setState(() => _toDate = v),
                  );
                  if (isNarrow) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        fromField,
                        const SizedBox(height: 12),
                        toField,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: fromField),
                      const SizedBox(width: 12),
                      Expanded(child: toField),
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _generalOnly,
                onChanged: _isExporting
                    ? null
                    : (v) {
                        setState(() {
                          _generalOnly = v ?? false;
                          if (_generalOnly) {
                            _projectId = null;
                          }
                        });
                      },
                title: const Text(
                  'مصاريف المكتب العامة فقط (غير مرتبطة بمشروع)',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<int?>(
                initialValue: _generalOnly ? null : _projectId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'المشروع / مركز التكلفة',
                ),
                items: [
                  const DropdownMenuItem<int?>(
                    value: null,
                    child: Text('جميع المشاريع'),
                  ),
                  ...widget.projects.map(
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
                onChanged: (_isExporting || _generalOnly)
                    ? null
                    : (v) => setState(() => _projectId = v),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int?>(
                initialValue: _expenseCategoryId,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: _loadingCategories
                      ? 'بند المصروف (جاري التحميل...)'
                      : 'بند المصروف (اختياري)',
                ),
                items: [
                  const DropdownMenuItem<int?>(
                    value: null,
                    child: Text('جميع بنود المصروف'),
                  ),
                  ..._categories.map(
                    (c) => DropdownMenuItem<int?>(
                      value: c.id,
                      child: Text(c.name, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ],
                onChanged: (_isExporting || _loadingCategories)
                    ? null
                    : (v) => setState(() => _expenseCategoryId = v),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                initialValue: _paymentMethod,
                decoration: const InputDecoration(
                  labelText: 'طريقة الدفع (اختياري)',
                ),
                items: const [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text('جميع طرق الدفع'),
                  ),
                  DropdownMenuItem<String?>(
                    value: 'cash',
                    child: Text('نقدي (عهدة)'),
                  ),
                  DropdownMenuItem<String?>(
                    value: 'bank_transfer',
                    child: Text('تحويل بنكي'),
                  ),
                  DropdownMenuItem<String?>(
                    value: 'cheque',
                    child: Text('شيك'),
                  ),
                ],
                onChanged: _isExporting
                    ? null
                    : (v) => setState(() => _paymentMethod = v),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isExporting ? null : _preview,
          child: const Text('معاينة الملخص'),
        ),
        TextButton(
          onPressed: _isExporting ? null : () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton.icon(
          onPressed: _isExporting ? null : _export,
          icon: _isExporting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.download_rounded, size: 18),
          label: Text(_isExporting ? 'جاري التصدير...' : 'تصدير Excel'),
        ),
      ],
    );
  }
}

class _JournalTable extends StatefulWidget {
  const _JournalTable({required this.rows, required this.builder});
  final List<Object> rows;
  int get count => rows.length;
  final Widget Function(int, int) builder;
  @override
  State<_JournalTable> createState() => _JournalTableState();
}

class _JournalTableState extends State<_JournalTable> {
  static const _pageSize = 50;
  int _page = 0;
  @override
  void didUpdateWidget(_JournalTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.rows, oldWidget.rows)) _page = 0;
  }

  @override
  Widget build(BuildContext context) {
    final start = _page * _pageSize;
    final end = (start + _pageSize).clamp(0, widget.count);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        widget.builder(start, end),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              OutlinedButton(
                onPressed: start == 0 ? null : () => setState(() => _page--),
                child: const Text('السابق'),
              ),
              Text(
                'عرض \u200e${start + 1}–$end من ${widget.count}',
                style: AppTypography.tabular(),
              ),
              OutlinedButton(
                onPressed: end >= widget.count
                    ? null
                    : () => setState(() => _page++),
                child: const Text('التالي'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
