import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../models/models.dart';
import '../../services/services.dart';
import '../../widgets/widgets.dart';

class ExecutiveOverviewScreen extends StatefulWidget {
  const ExecutiveOverviewScreen({
    super.key,
    required this.apiService,
  });

  final ApiService apiService;

  @override
  State<ExecutiveOverviewScreen> createState() =>
      _ExecutiveOverviewScreenState();
}

class _ExecutiveOverviewScreenState extends State<ExecutiveOverviewScreen> {
  bool _isLoading = true;
  String? _errorMessage;
  String? _asOfDate;
  ExecutiveOverviewReport? _report;
  int _requestSeq = 0;

  @override
  void initState() {
    super.initState();
    _loadOverview();
  }

  Future<void> _loadOverview() async {
    final seq = ++_requestSeq;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final report = await widget.apiService.getExecutiveOverview(
        asOfDate: _asOfDate,
      );
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _report = report;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _errorMessage = AppErrorMessages.friendly(
          e,
          fallback: 'تعذر تحميل ملخص الإدارة. يرجى المحاولة مرة أخرى.',
        );
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surfaceBg,
      body: RefreshIndicator(
        onRefresh: _loadOverview,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            _buildHeader(),
            const SizedBox(height: 16),
            if (_isLoading && _report != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: const LinearProgressIndicator(minHeight: 3),
              ),
              const SizedBox(height: 12),
            ],
            if (_errorMessage != null) ...[
              ErrorBanner(
                message: _errorMessage!,
                onRetry: _loadOverview,
                onDismiss: _report != null
                    ? () => setState(() => _errorMessage = null)
                    : null,
              ),
              const SizedBox(height: 16),
            ],
            if (_isLoading && _report == null)
              const LoadingView(message: 'جاري تحميل ملخص الإدارة...')
            else if (_report != null) ...[
              _buildTreasurySection(_report!.treasurySummary),
              const SizedBox(height: 16),
              _buildSupervisorsSection(_report!.supervisorsSummary),
              const SizedBox(height: 16),
              _buildProjectsAndContractorsSection(
                _report!.projectsSummary,
                _report!.contractorsSummary,
              ),
            ],
          ],
        ),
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
              'ملخص الإدارة',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
            ),
            SizedBox(height: 4),
            Text(
              'نظرة تنفيذية شاملة على الصندوق وعهد المشرفين والمشاريع والمقاولين',
              style: TextStyle(
                fontSize: 13.5,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 190,
              child: DateField(
                label: 'حتى تاريخ',
                value: _asOfDate,
                onChanged: (v) {
                  setState(() => _asOfDate = v);
                  _loadOverview();
                },
              ),
            ),
            if (_asOfDate != null)
              TextButton.icon(
                onPressed: () {
                  setState(() => _asOfDate = null);
                  _loadOverview();
                },
                icon: const Icon(Icons.clear_rounded, size: 17),
                label: const Text('الكل'),
              ),
            OutlinedButton.icon(
              onPressed: _isLoading ? null : _loadOverview,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('تحديث'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTreasurySection(TreasurySummaryModel treasury) {
    return SectionCard(
      title: 'ملخص الصندوق',
      subtitle: 'إجمالي أرصدة وحركات الصندوق والإدارة المالية',
      child: _buildKpiWrap([
        _OverviewMetricTile(
          label: 'الرصيد الحالي للصندوق',
          amount: treasury.balance,
          icon: Icons.account_balance_wallet_rounded,
          color: AppTheme.primaryColor,
        ),
        _OverviewMetricTile(
          label: 'إجمالي التمويل والوارد',
          amount: treasury.totalInflow,
          icon: Icons.arrow_downward_rounded,
          color: AppTheme.positiveColor,
        ),
        _OverviewMetricTile(
          label: 'إجمالي المنصرف',
          amount: treasury.totalOutflow,
          icon: Icons.arrow_upward_rounded,
          color: AppTheme.negativeColor,
        ),
      ]),
    );
  }

  Widget _buildSupervisorsSection(
    List<SupervisorCustodySummaryModel> supervisors,
  ) {
    return SectionCard(
      title: 'مصروفات وعهد المشرفين',
      subtitle: 'تفاصيل التمويل والمصروف والرصيد المتبقي لكل مشرف مشاريع',
      child: supervisors.isEmpty
          ? const EmptyState(
              icon: Icons.engineering_outlined,
              title: 'لا توجد عهد مشرفين مسجلة',
              subtitle: 'ستظهر هنا عهد المشرفين بمجرد إنشائها.',
            )
          : LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth < 720) {
                  return Column(
                    children: supervisors
                        .map((s) => Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: _buildSupervisorMobileCard(s),
                            ))
                        .toList(),
                  );
                }
                return WebDataTableScroll(
                  minWidth: constraints.maxWidth,
                  child: DataTable(
                    headingRowColor: WidgetStateProperty.all(
                      AppTheme.surfaceBg,
                    ),
                    columns: const [
                      DataColumn(label: Text('المشرف')),
                      DataColumn(label: Text('اسم الدخول')),
                      DataColumn(label: Text('الرصيد الحالي')),
                      DataColumn(label: Text('إجمالي التمويل')),
                      DataColumn(label: Text('إجمالي المصروف')),
                    ],
                    rows: supervisors.map((s) {
                      return DataRow(
                        cells: [
                          DataCell(
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  s.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (s.supervisorCode != null &&
                                    s.supervisorCode!.isNotEmpty) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppTheme.primaryColor
                                          .withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '#${s.supervisorCode}',
                                      style: AppTypography.code(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.primaryColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          DataCell(
                            Text(
                              s.loginName,
                              style: AppTypography.code(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ),
                          DataCell(
                            MoneyText(
                              s.currentBalance,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primaryColor,
                            ),
                          ),
                          DataCell(
                            MoneyText(
                              s.totalFunded,
                              color: AppTheme.positiveColor,
                            ),
                          ),
                          DataCell(
                            MoneyText(
                              s.totalSpent,
                              color: AppTheme.negativeColor,
                            ),
                          ),
                        ],
                      );
                    }).toList(),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildSupervisorMobileCard(SupervisorCustodySummaryModel s) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      s.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    if (s.supervisorCode != null &&
                        s.supervisorCode!.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '#${s.supervisorCode}',
                          style: AppTypography.code(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Text(
                s.loginName,
                style: AppTypography.code(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _CompactAmountColumn(
                  label: 'الرصيد الحالي',
                  amount: s.currentBalance,
                  color: AppTheme.primaryColor,
                ),
              ),
              Expanded(
                child: _CompactAmountColumn(
                  label: 'إجمالي التمويل',
                  amount: s.totalFunded,
                  color: AppTheme.positiveColor,
                ),
              ),
              Expanded(
                child: _CompactAmountColumn(
                  label: 'إجمالي المصروف',
                  amount: s.totalSpent,
                  color: AppTheme.negativeColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildProjectsAndContractorsSection(
    ExecutiveProjectsSummaryModel projects,
    ExecutiveContractorsSummaryModel contractors,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionCard(
          title: 'ملخص المشاريع',
          subtitle: 'عدد المشاريع المسجلة: ${projects.count}',
          trailing: _report?.asOfDate != null
              ? Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'حتى: ${_report!.asOfDate}',
                    style: AppTypography.tabular(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                )
              : null,
          child: _buildKpiWrap([
            _OverviewMetricTile(
              label: 'صافي الإيرادات',
              amount: projects.totalNetRevenue,
              icon: Icons.trending_up_rounded,
              color: AppTheme.positiveColor,
            ),
            _OverviewMetricTile(
              label: 'التكاليف المعترف بها',
              amount: projects.totalRecognizedCosts,
              icon: Icons.receipt_long_outlined,
              color: AppTheme.warningColor,
            ),
            _OverviewMetricTile(
              label: 'إجمالي المدفوعات',
              amount: projects.totalPaid,
              icon: Icons.payments_outlined,
              color: AppTheme.primaryColor,
            ),
          ]),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: 'ملخص المقاولين',
          subtitle: 'إجمالي العقود والمدفوعات والشيكات المعلقة والمتبقي',
          child: _buildKpiWrap([
            _OverviewMetricTile(
              label: 'إجمالي المتفق عليه',
              amount: contractors.totalAgreed,
              icon: Icons.handshake_outlined,
              color: AppTheme.textPrimary,
            ),
            _OverviewMetricTile(
              label: 'صافي المدفوع',
              amount: contractors.totalNetPaid,
              icon: Icons.check_circle_outline,
              color: AppTheme.positiveColor,
            ),
            _OverviewMetricTile(
              label: 'شيكات قيد التحصيل/الصرف',
              amount: contractors.totalPendingCheques,
              icon: Icons.schedule_outlined,
              color: AppTheme.warningColor,
            ),
            _OverviewMetricTile(
              label: 'المتبقي للمقاولين',
              amount: contractors.totalRemaining,
              icon: Icons.account_balance_outlined,
              color: AppTheme.negativeColor,
            ),
          ]),
        ),
      ],
    );
  }

  Widget _buildKpiWrap(List<Widget> items) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final cols = width >= 900
            ? items.length.clamp(1, 4)
            : (width >= 520 ? 2 : 1);
        final itemWidth = (width - (cols - 1) * 12) / cols;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: items
              .map((w) => SizedBox(width: itemWidth, child: w))
              .toList(),
        );
      },
    );
  }
}

class _OverviewMetricTile extends StatelessWidget {
  const _OverviewMetricTile({
    required this.label,
    required this.amount,
    required this.icon,
    required this.color,
  });

  final String label;
  final String amount;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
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
                const SizedBox(height: 4),
                MoneyText(
                  amount,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactAmountColumn extends StatelessWidget {
  const _CompactAmountColumn({
    required this.label,
    required this.amount,
    required this.color,
  });

  final String label;
  final String amount;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: AppTheme.textSecondary,
          ),
        ),
        const SizedBox(height: 2),
        MoneyText(
          amount,
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ],
    );
  }
}
