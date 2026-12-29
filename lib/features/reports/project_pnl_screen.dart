import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../models/models.dart';
import '../../services/services.dart';
import '../../widgets/widgets.dart';
import '../contractors/contractor_dialogs.dart';
import '../projects/project_dialogs.dart';
import 'category_breakdown_dialog.dart';

class ProjectPnlScreen extends StatefulWidget {
  const ProjectPnlScreen({
    super.key,
    required this.apiService,
    this.initialProjectId,
    this.initialAsOfDate,
  });

  final ApiService apiService;
  final int? initialProjectId;
  final String? initialAsOfDate;

  @override
  State<ProjectPnlScreen> createState() => _ProjectPnlScreenState();
}

class _ProjectPnlScreenState extends State<ProjectPnlScreen> {
  bool _loadingProjects = true;
  String? _projectsError;
  List<ProjectModel> _projects = const [];
  List<ExpenseCategoryModel> _categories = const [];
  ProjectModel? _selectedProject;

  String? _asOfDate;
  bool _loadingReport = false;
  bool _isExporting = false;
  String? _reportError;
  ProjectPnlReport? _report;
  int _requestSeq = 0;

  @override
  void initState() {
    super.initState();
    if (widget.initialAsOfDate != null) {
      _asOfDate = widget.initialAsOfDate;
    }
    _loadInitial();
  }

  @override
  void didUpdateWidget(covariant ProjectPnlScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    var shouldReload = false;
    if (widget.initialAsOfDate != oldWidget.initialAsOfDate &&
        widget.initialAsOfDate != null) {
      _asOfDate = widget.initialAsOfDate;
      shouldReload = true;
    }
    if (widget.initialProjectId != oldWidget.initialProjectId &&
        widget.initialProjectId != null &&
        _projects.isNotEmpty) {
      final match = _projects
          .where((p) => p.id == widget.initialProjectId)
          .firstOrNull;
      if (match != null && match.id != _selectedProject?.id) {
        _selectedProject = match;
        shouldReload = true;
      }
    }
    if (shouldReload && _selectedProject != null) {
      _loadReport(_selectedProject!.id);
    }
  }

  Future<void> _loadInitial() async {
    setState(() {
      _loadingProjects = true;
      _projectsError = null;
    });
    try {
      final results = await Future.wait([
        widget.apiService.listProjects(),
        widget.apiService.listExpenseCategories(),
      ]);
      if (!mounted) return;
      final projects = results[0] as List<ProjectModel>;
      final categories = results[1] as List<ExpenseCategoryModel>;
      ProjectModel? nextSelected;
      if (_selectedProject != null) {
        nextSelected = projects
            .where((p) => p.id == _selectedProject!.id)
            .firstOrNull;
      }
      if (nextSelected == null && widget.initialProjectId != null) {
        nextSelected = projects
            .where((p) => p.id == widget.initialProjectId)
            .firstOrNull;
      }
      nextSelected ??= projects.isNotEmpty ? projects.first : null;
      setState(() {
        _projects = projects;
        _categories = categories;
        _selectedProject = nextSelected;
        _loadingProjects = false;
      });
      if (nextSelected != null) {
        await _loadReport(nextSelected.id);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _projectsError = AppErrorMessages.friendly(
          e,
          fallback: 'تعذر تحميل قائمة المشاريع. يرجى المحاولة مرة أخرى.',
        );
        _loadingProjects = false;
      });
    }
  }

  Future<void> _loadReport(int projectId) async {
    final seq = ++_requestSeq;
    setState(() {
      _loadingReport = true;
      _reportError = null;
    });
    try {
      final report = await widget.apiService.getProjectPnl(
        projectId,
        asOfDate: _asOfDate,
      );
      if (!mounted || seq != _requestSeq || _selectedProject?.id != projectId) {
        return;
      }
      setState(() {
        _report = report;
        _loadingReport = false;
      });
    } catch (e) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _reportError = AppErrorMessages.friendly(
          e,
          fallback: 'تعذر تحميل تقرير أرباح وخسائر المشروع.',
        );
        _loadingReport = false;
      });
    }
  }

  Future<void> _onExportExcel() async {
    final project = _selectedProject;
    if (project == null || _isExporting) return;
    setState(() => _isExporting = true);
    try {
      final file = await widget.apiService.downloadProjectPnlExcel(
        project.id,
        asOfDate: _asOfDate,
      );
      if (!mounted) return;
      final rawName = file.filename?.trim();
      final filename = (rawName != null && rawName.isNotEmpty)
          ? rawName
          : 'project-${project.costCenterCode}-pnl.xlsx';
      if (!WebFileHelper.isSupported) {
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
        mimeType: file.contentType.isNotEmpty
            ? file.contentType
            : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم تصدير ملف Excel بنجاح: $filename')),
      );
    } catch (e) {
      if (!mounted) return;
      final msg = AppErrorMessages.friendly(
        e,
        fallback: 'حدث خطأ أثناء تصدير ملف Excel.',
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg)),
      );
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  Future<void> _onQuickAddRevenue() async {
    final project = _selectedProject;
    if (project == null) return;
    final created = await showProjectRevenueDialog(
      context,
      apiService: widget.apiService,
      projectId: project.id,
      projectDisplayName: project.displayName,
    );
    if (created != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إثبات الإيراد وتحديث التقرير')),
      );
      await _loadReport(project.id);
    }
  }

  Future<void> _onQuickAddCost(String costType) async {
    final project = _selectedProject;
    if (project == null) return;
    final created = await showProjectCostEntryDialog(
      context,
      apiService: widget.apiService,
      projectId: project.id,
      projectDisplayName: project.displayName,
      expenseCategories: _categories,
      projectContractors: _report?.contractors ?? const [],
      initialCostType: costType,
    );
    if (created != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إثبات التكلفة وتحديث التقرير')),
      );
      await _loadReport(project.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_projectsError != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: ErrorBanner(message: _projectsError!, onRetry: _loadInitial),
      );
    }
    if (_loadingProjects) {
      return const LoadingView(message: 'جاري تحميل المشاريع...');
    }
    if (_projects.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: EmptyState(
          title: 'لا توجد مشاريع لعرض تقاريرها',
          subtitle: 'أنشئ مشروعًا أولًا من شاشة المشاريع ومراكز التكلفة.',
          icon: Icons.assessment_outlined,
        ),
      );
    }

    final selected = _selectedProject!;
    return RefreshIndicator(
      onRefresh: () => _loadReport(selected.id),
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
          SectionCard(
            title: 'تقرير أرباح وخسائر المشروع (P&L)',
            subtitle:
                'عرض مستقل لنتيجة المشروع المحاسبية عن ملخص السيولة والتحصيل والدفع',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 280,
                      child: DropdownButtonFormField<int>(
                        initialValue: selected.id,
                        isExpanded: true,
                        decoration:
                            const InputDecoration(labelText: 'اختر المشروع'),
                        items: _projects
                            .map(
                              (p) => DropdownMenuItem<int>(
                                value: p.id,
                                child: Text(
                                  p.displayName,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (id) {
                          if (id == null) return;
                          final next = _projects.firstWhere((p) => p.id == id);
                          setState(() => _selectedProject = next);
                          _loadReport(next.id);
                        },
                      ),
                    ),
                    SizedBox(
                      width: 220,
                      child: DateField(
                        label: 'حتى تاريخ (اختياري)',
                        value: _asOfDate,
                        allowClear: true,
                        onChanged: (v) {
                          setState(() => _asOfDate = v);
                          _loadReport(selected.id);
                        },
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed:
                          _loadingReport ? null : () => _loadReport(selected.id),
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('تحديث التقرير'),
                    ),
                    FilledButton.icon(
                      onPressed: _isExporting ? null : _onExportExcel,
                      icon: _isExporting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.table_view_outlined, size: 18),
                      label: Text(
                        _isExporting ? 'جاري التصدير...' : 'تصدير Excel',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Divider(),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text(
                      'إجراءات سريعة على المشروع:',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: _onQuickAddRevenue,
                      icon: const Icon(Icons.add_chart_rounded, size: 18),
                      label: const Text('إثبات إيراد'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _onQuickAddCost('direct_expense'),
                      icon: const Icon(Icons.receipt_long_outlined, size: 18),
                      label: const Text('إثبات مصروف مباشر'),
                    ),
                    FilledButton.icon(
                      onPressed: () => _onQuickAddCost('contractor_work'),
                      icon: const Icon(Icons.engineering_outlined, size: 18),
                      label: const Text('إثبات عمل مقاول منفذ'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (_loadingReport && _report != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: const LinearProgressIndicator(minHeight: 3),
            ),
            const SizedBox(height: 12),
          ],
          if (_reportError != null) ...[
            ErrorBanner(
              message: _reportError!,
              onRetry: () => _loadReport(selected.id),
              onDismiss: _report != null
                  ? () => setState(() => _reportError = null)
                  : null,
            ),
            if (_report != null) const SizedBox(height: 12),
          ],
          if (_report == null && _loadingReport)
            const LoadingView(message: 'جاري احتساب تقرير المشروع...')
          else if (_report != null) ...[
            _buildPnlSection(_report!),
            const SizedBox(height: 16),
            _buildCashFlowSection(_report!),
            const SizedBox(height: 16),
            _buildCategoryBreakdownSection(_report!),
            const SizedBox(height: 16),
            _buildContractorsTableSection(_report!),
          ],
        ],
      ),
      ),
    );
  }

  Widget _buildPnlSection(ProjectPnlReport report) {
    final pnl = report.profitAndLoss;
    final isProfit = pnl.resultType == 'profit';
    final isLoss = pnl.resultType == 'loss';
    final resultColor = isProfit
        ? AppTheme.positiveColor
        : isLoss
            ? AppTheme.negativeColor
            : AppTheme.textSecondary;

    final resultHeadline = isProfit
        ? 'صافي نتيجة المشروع: ربح'
        : isLoss
            ? 'صافي نتيجة المشروع: خسارة'
            : 'صافي نتيجة المشروع: تعادل';

    return SectionCard(
      title: '1) نتيجة المشروع (الربح / الخسارة)',
      subtitle:
          'تُحتسب على أساس الاستحقاق (الإيرادات المثبتة - التكاليف وأعمال المقاولين المنفذة المثبتة)',
      trailing: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (report.project.costCenterCode.trim().isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppTheme.primaryContainer,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AppTheme.primaryColor.withValues(alpha: 0.25),
                ),
              ),
              child: Text(
                report.project.costCenterCode,
                style: AppTypography.code(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primaryColor,
                ),
              ),
            ),
          StatusBadge.projectStatus(report.project.status),
          StatusBadge.pnlResult(pnl.resultType),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: resultColor.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: resultColor.withValues(alpha: 0.35),
                width: 1.5,
              ),
            ),
            child: Wrap(
              spacing: 16,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  children: [
                    Icon(
                      isProfit
                          ? Icons.trending_up_rounded
                          : isLoss
                              ? Icons.trending_down_rounded
                              : Icons.horizontal_rule_rounded,
                      color: resultColor,
                      size: 28,
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            resultHeadline,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: resultColor,
                            ),
                          ),
                          if (report.asOfDate != null)
                            Text(
                              'حتى تاريخ: ${report.asOfDate}',
                              style: AppTypography.tabular(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                MoneyText(
                  pnl.projectResult,
                  color: resultColor,
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _ReportKpiCard(
                label: 'صافي الإيرادات المثبتة',
                amount: pnl.netRecognizedRevenue,
                color: AppTheme.positiveColor,
                icon: Icons.monetization_on_outlined,
              ),
              _ReportKpiCard(
                label: 'تكلفة أعمال المقاولين المنفذة',
                amount: pnl.contractorWorkCost,
                color: AppTheme.primaryColor,
                icon: Icons.engineering_outlined,
              ),
              _ReportKpiCard(
                label: 'التكاليف المباشرة المثبتة',
                amount: pnl.directExpenseCost,
                color: AppTheme.warningColor,
                icon: Icons.receipt_long_outlined,
              ),
              _ReportKpiCard(
                label: 'إجمالي التكاليف المثبتة',
                amount: pnl.totalRecognizedCosts,
                color: AppTheme.negativeColor,
                icon: Icons.summarize_outlined,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCashFlowSection(ProjectPnlReport report) {
    final cf = report.cashFlowSummary;
    return SectionCard(
      title: '2) ملخص السيولة والتحصيل والدفع (مستقل عن النتيجة)',
      subtitle:
          'يعكس التدفقات النقدية الفعلية (المحصّل والمدفوع والشيكات المعلقة) ولا يغيّر الربح أو الخسارة المحاسبية',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _ReportKpiCard(
                label: 'إجمالي المحصّل من العملاء',
                amount: cf.totalCollected,
                color: AppTheme.positiveColor,
                icon: Icons.arrow_downward_rounded,
              ),
              _ReportKpiCard(
                label: 'المتبقي للتحصيل من العملاء',
                amount: cf.remainingToCollect,
                color: AppTheme.infoColor,
                icon: Icons.schedule_outlined,
              ),
              _ReportKpiCard(
                label: 'شيكات عملاء معلقة',
                amount: cf.pendingClientCheques,
                color: AppTheme.warningColor,
                icon: Icons.payments_outlined,
              ),
              _ReportKpiCard(
                label: 'إجمالي المدفوع فعليًا',
                amount: cf.totalPaid,
                color: AppTheme.negativeColor,
                icon: Icons.arrow_upward_rounded,
                footnote:
                    'مقاولون: ${AppFormatters.formatMoney(cf.totalContractorsPaid)} • مباشر: ${AppFormatters.formatMoney(cf.totalDirectExpensesPaid)}',
              ),
              _ReportKpiCard(
                label: 'الشيكات المعلقة (صرف)',
                amount: cf.totalPendingCheques,
                color: AppTheme.warningColor,
                icon: Icons.pending_actions_outlined,
              ),
              _ReportKpiCard(
                label: 'إجمالي المتبقي للمقاولين (من الاتفاقات)',
                amount: cf.totalContractorsRemainingFromAgreement,
                color: AppTheme.primaryColor,
                icon: Icons.account_balance_wallet_outlined,
              ),
              _ReportKpiCard(
                label: 'إجمالي المستحق للمقاولين عن المنفذ',
                amount: cf.totalContractorsDueForExecutedWork,
                colorBySign: true,
                icon: Icons.fact_check_outlined,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryBreakdownSection(ProjectPnlReport report) {
    return SectionCard(
      title:
          '3) حسبة الصرف والتكلفة حسب البند (${report.categoryBreakdown.length})',
      subtitle:
          'مقارنة شاملة لكل بند: كم صرفنا فعليًا، كم كلفنا فعليًا، عقود المقاولين، والالتزامات قيد الصرف — اضغط على أي بند لعرض كشف حركاته التفصيلي',
      trailing: Wrap(
        spacing: 10,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: AppTheme.negativeContainer,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: AppTheme.negativeColor.withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'إجمالي الصرف: ',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textSecondary,
                  ),
                ),
                MoneyText(
                  report.cashFlowSummary.totalPaid,
                  color: AppTheme.negativeColor,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: AppTheme.primaryContainer,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: AppTheme.primaryColor.withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'إجمالي التكلفة: ',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textSecondary,
                  ),
                ),
                MoneyText(
                  report.profitAndLoss.totalRecognizedCosts,
                  color: AppTheme.primaryColor,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ],
            ),
          ),
        ],
      ),
      child: ProjectCategoryBreakdownView(
        key: ValueKey('pnl-cat-${report.project.id}'),
        categories: report.categoryBreakdown,
        initialViewMode: 'both',
        onSelectCategory: (cat) => showProjectCategoryDetailDialog(
          context,
          apiService: widget.apiService,
          projectId: report.project.id,
          initialCategory: cat,
          asOfDate: _asOfDate,
          initialProjectCode: report.project.costCenterCode,
          initialProjectName: report.project.name,
        ),
      ),
    );
  }

  Widget _buildContractorsTableSection(ProjectPnlReport report) {
    return SectionCard(
      title: '4) جدول المقاولين داخل المشروع (${report.contractors.length})',
      subtitle:
          'تفاصيل الاتفاق الحالي، العمل المنفذ، المدفوع، الشيكات المعلقة، المتبقي من الاتفاق، والمستحق عن العمل المنفذ',
      child: report.contractors.isEmpty
          ? const EmptyState(
              title: 'لا يوجد مقاولون مسجلون على هذا المشروع بعد',
              subtitle:
                  'افتح حساب مشروع للمقاول من شاشة المقاولين ليظهر هنا.',
              icon: Icons.engineering_outlined,
            )
          : WebDataTableScroll(
              child: DataTable(
                columns: const [
                  DataColumn(label: Text('المقاول')),
                  DataColumn(label: Text('وصف الأعمال')),
                  DataColumn(label: Text('الاتفاق الحالي')),
                  DataColumn(label: Text('العمل المنفذ')),
                  DataColumn(label: Text('المدفوع فعليًا')),
                  DataColumn(label: Text('الشيكات المعلقة')),
                  DataColumn(label: Text('المتبقي من الاتفاق')),
                  DataColumn(label: Text('المستحق عن المنفذ')),
                  DataColumn(label: Text('كشف الحساب')),
                ],
                rows: report.contractors.map((c) {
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
                          constraints: const BoxConstraints(maxWidth: 200),
                          child: Text(
                            c.workDescription,
                            overflow: TextOverflow.ellipsis,
                            maxLines: 2,
                          ),
                        ),
                      ),
                      DataCell(
                        MoneyText(
                          c.currentAgreedAmount,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                      DataCell(MoneyText(c.executedWorkAmount)),
                      DataCell(
                        MoneyText(
                          c.netPaid,
                          color: AppTheme.positiveColor,
                        ),
                      ),
                      DataCell(
                        MoneyText(
                          c.pendingCheques,
                          color: AppTheme.warningColor,
                        ),
                      ),
                      DataCell(
                        MoneyText(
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
                          tooltip: 'عرض كشف حساب المقاول الكامل',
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
}

class _ReportKpiCard extends StatelessWidget {
  const _ReportKpiCard({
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
      width: 245,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 17, color: color ?? AppTheme.textSecondary),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppTheme.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          MoneyText(
            amount,
            color: color,
            colorBySign: colorBySign,
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
          if (footnote != null && footnote!.isNotEmpty) ...[
            const SizedBox(height: 6),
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
