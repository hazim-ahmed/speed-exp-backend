import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../models/models.dart';
import '../../services/services.dart';
import '../../widgets/widgets.dart';
import '../reports/category_breakdown_dialog.dart';
import 'project_dialogs.dart';

class ProjectsScreen extends StatefulWidget {
  const ProjectsScreen({
    super.key,
    required this.apiService,
    this.currentUser,
    this.initialProjectId,
  });

  final ApiService apiService;
  final UserModel? currentUser;
  final int? initialProjectId;

  @override
  State<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends State<ProjectsScreen>
    with SingleTickerProviderStateMixin {
  bool get _isReadOnly =>
      widget.currentUser?.isBoardMember == true ||
      widget.currentUser?.isSupervisor == true;
  late final TabController _mainTabController;
  final TextEditingController _searchController = TextEditingController();

  String _statusFilter = '';
  bool _loadingProjects = true;
  bool _loadingCategories = true;
  String? _projectsError;
  String? _categoriesError;

  List<ProjectModel> _projects = const [];
  List<ExpenseCategoryModel> _categories = const [];
  final Set<int> _togglingCategoryIds = {};

  ProjectModel? _selectedProject;
  bool _loadingProjectDetail = false;
  String? _detailError;
  List<ProjectRevenueModel> _revenues = const [];
  List<ProjectCostEntryModel> _costs = const [];
  List<ContractorAccountStatement> _projectContractors = const [];
  List<ProjectCategoryBreakdown> _categoryBreakdown = const [];
  ProjectPnlReport? _projectPnl;
  int _detailTabIndex = 0; // 0: revenues, 1: costs, 2: category breakdown

  int _requestSeq = 0;
  int _detailSeq = 0;
  int _categoriesSeq = 0;
  bool _projectsLoaded = false;
  bool _categoriesLoaded = false;
  int? _detailProjectId;

  @override
  void initState() {
    super.initState();
    _mainTabController = TabController(length: 2, vsync: this);
    _loadInitial();
  }

  @override
  void dispose() {
    _mainTabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    await Future.wait([_loadProjects(), _loadCategories()]);
  }

  Future<void> _loadProjects({int? keepSelectedId}) async {
    final seq = ++_requestSeq;
    setState(() {
      _loadingProjects = true;
      _projectsError = null;
    });
    try {
      final list = await widget.apiService.listProjects(
        status: _statusFilter.isEmpty ? null : _statusFilter,
        search: _searchController.text.trim().isEmpty
            ? null
            : _searchController.text.trim(),
      );
      if (!mounted || seq != _requestSeq) return;
      final targetId =
          keepSelectedId ??
          _selectedProject?.id ??
          (_projectsLoaded ? null : widget.initialProjectId);
      ProjectModel? nextSelected;
      if (targetId != null) {
        for (final p in list) {
          if (p.id == targetId) {
            nextSelected = p;
            break;
          }
        }
      }
      nextSelected ??= list.isNotEmpty ? list.first : null;
      setState(() {
        _projects = list;
        _selectedProject = nextSelected;
        _loadingProjects = false;
        _projectsLoaded = true;
      });
      if (nextSelected != null) {
        await _loadProjectDetail(nextSelected);
      } else {
        _detailSeq++;
        setState(() {
          _clearDetail();
          _loadingProjectDetail = false;
          _detailError = null;
        });
      }
    } catch (e) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _projectsError = AppErrorMessages.friendly(
          e,
          fallback: 'تعذر تحميل المشاريع.',
        );
        _loadingProjects = false;
      });
    }
  }

  Future<void> _loadCategories() async {
    final seq = ++_categoriesSeq;
    setState(() {
      _loadingCategories = true;
      _categoriesError = null;
    });
    try {
      final list = await widget.apiService.listExpenseCategories();
      if (!mounted || seq != _categoriesSeq) return;
      setState(() {
        _categories = list;
        _loadingCategories = false;
        _categoriesLoaded = true;
      });
    } catch (e) {
      if (!mounted || seq != _categoriesSeq) return;
      setState(() {
        _categoriesError = AppErrorMessages.friendly(
          e,
          fallback: 'تعذر تحميل بنود المصروف.',
        );
        _loadingCategories = false;
      });
    }
  }

  void _clearDetail() {
    _detailProjectId = null;
    _revenues = const [];
    _costs = const [];
    _projectContractors = const [];
    _categoryBreakdown = const [];
    _projectPnl = null;
  }

  Future<void> _loadProjectDetail(ProjectModel project) async {
    if (_selectedProject?.id != project.id) return;
    final seq = ++_detailSeq;
    setState(() {
      if (_detailProjectId != project.id) _clearDetail();
      _loadingProjectDetail = true;
      _detailError = null;
    });
    try {
      final results = await Future.wait([
        widget.apiService.listProjectRevenues(project.id),
        widget.apiService.listProjectCosts(project.id),
        widget.apiService.getProjectPnl(project.id),
      ]);
      if (!mounted || seq != _detailSeq) return;
      final pnl = results[2] as ProjectPnlReport;
      setState(() {
        _detailProjectId = project.id;
        _revenues = results[0] as List<ProjectRevenueModel>;
        _costs = results[1] as List<ProjectCostEntryModel>;
        _projectContractors = pnl.contractors;
        _categoryBreakdown = pnl.categoryBreakdown;
        _projectPnl = pnl;
        _loadingProjectDetail = false;
      });
    } catch (e) {
      if (!mounted || seq != _detailSeq) return;
      setState(() {
        _detailError = AppErrorMessages.friendly(
          e,
          fallback: 'تعذر تحميل تفاصيل المشروع.',
        );
        _loadingProjectDetail = false;
      });
    }
  }

  Future<void> _onCreateProject() async {
    final created = await showProjectFormDialog(
      context,
      apiService: widget.apiService,
    );
    if (created != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم إنشاء المشروع ${created.displayName}')),
      );
      await _loadProjects(keepSelectedId: created.id);
    }
  }

  Future<void> _onEditProject(ProjectModel project) async {
    final updated = await showProjectFormDialog(
      context,
      apiService: widget.apiService,
      existing: project,
    );
    if (updated != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم تحديث المشروع ${updated.displayName}')),
      );
      await _loadProjects(keepSelectedId: updated.id);
    }
  }

  Future<void> _onAddRevenue() async {
    final project = _selectedProject;
    if (project == null) return;
    final created = await showProjectRevenueDialog(
      context,
      apiService: widget.apiService,
      projectId: project.id,
      projectDisplayName: project.displayName,
    );
    if (created != null && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تم إثبات الإيراد بنجاح')));
      await _loadProjectDetail(project);
    }
  }

  Future<void> _onAddCost({String initialCostType = 'direct_expense'}) async {
    final project = _selectedProject;
    if (project == null) return;
    final created = await showProjectCostEntryDialog(
      context,
      apiService: widget.apiService,
      projectId: project.id,
      projectDisplayName: project.displayName,
      expenseCategories: _categories,
      projectContractors: _projectContractors,
      initialCostType: initialCostType,
    );
    if (created != null && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تم إثبات التكلفة بنجاح')));
      await _loadProjectDetail(project);
    }
  }

  Future<void> _onCreateOrEditCategory({ExpenseCategoryModel? existing}) async {
    final saved = await showExpenseCategoryDialog(
      context,
      apiService: widget.apiService,
      existing: existing,
    );
    if (saved != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            existing == null
                ? 'تم إضافة بند المصروف "${saved.name}"'
                : 'تم تعديل بند المصروف "${saved.name}"',
          ),
        ),
      );
      await _loadCategories();
    }
  }

  Future<void> _onToggleCategory(ExpenseCategoryModel cat, bool nextVal) async {
    if (_togglingCategoryIds.contains(cat.id)) return;
    setState(() => _togglingCategoryIds.add(cat.id));
    try {
      await widget.apiService.updateExpenseCategory(cat.id, isActive: nextVal);
      if (!mounted) return;
      await _loadCategories();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppErrorMessages.friendly(e, fallback: 'تعذر تحديث بند المصروف.'),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _togglingCategoryIds.remove(cat.id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TabBar(
            controller: _mainTabController,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.apartment_outlined, size: 18),
                    const SizedBox(width: 8),
                    Text('المشاريع ومراكز التكلفة (${_projects.length})'),
                  ],
                ),
              ),
              Tab(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.category_outlined, size: 18),
                    const SizedBox(width: 8),
                    Text('بنود المصروف (${_categories.length})'),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Divider(),
        Expanded(
          child: TabBarView(
            controller: _mainTabController,
            children: [_buildProjectsTab(), _buildCategoriesTab()],
          ),
        ),
      ],
    );
  }

  Widget _buildProjectsTab() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 1000;
        if (isWide) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 390,
                  child: _buildProjectsListPanel(scrollable: true),
                ),
                const SizedBox(width: 16),
                Expanded(child: _buildProjectDetailPanel(scrollable: true)),
              ],
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: () => _loadProjects(keepSelectedId: _selectedProject?.id),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildProjectsListPanel(scrollable: false),
                const SizedBox(height: 16),
                _buildProjectDetailPanel(scrollable: false),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildProjectsListPanel({required bool scrollable}) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: scrollable ? MainAxisSize.max : MainAxisSize.min,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            SizedBox(
              width: 210,
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'بحث برمز أو اسم المشروع...',
                  prefixIcon: const Icon(Icons.search, size: 18),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 16),
                          onPressed: () {
                            _searchController.clear();
                            _loadProjects();
                          },
                        )
                      : null,
                ),
                onSubmitted: (_) => _loadProjects(),
                onChanged: (_) => setState(() {}),
              ),
            ),
            SizedBox(
              width: 135,
              child: DropdownButtonFormField<String>(
                initialValue: _statusFilter,
                decoration: const InputDecoration(labelText: 'الحالة'),
                items: const [
                  DropdownMenuItem(value: '', child: Text('الكل')),
                  DropdownMenuItem(value: 'active', child: Text('نشط')),
                  DropdownMenuItem(value: 'completed', child: Text('مكتمل')),
                  DropdownMenuItem(
                    value: 'on_hold',
                    child: Text('متوقف مؤقتًا'),
                  ),
                ],
                onChanged: (v) {
                  setState(() => _statusFilter = v ?? '');
                  _loadProjects();
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _loadingProjects ? null : () => _loadProjects(),
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('تحديث'),
              ),
            ),
            if (!_isReadOnly) ...[
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _onCreateProject,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('مشروع جديد'),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        if (_loadingProjects && _projectsLoaded) ...[
          const LinearProgressIndicator(minHeight: 3),
          const SizedBox(height: 8),
        ],
        if (_projectsError != null) ...[
          ErrorBanner(message: _projectsError!, onRetry: () => _loadProjects()),
          const SizedBox(height: 8),
        ],
        if (_loadingProjects && !_projectsLoaded)
          const LoadingView(message: 'جاري تحميل المشاريع...')
        else if (!_projectsLoaded)
          const SizedBox.shrink()
        else if (_projects.isEmpty)
          EmptyState(
            title: 'لا توجد مشاريع مطابقة',
            subtitle: 'أنشئ مشروعًا جديدًا لبدء إثبات الإيرادات والتكاليف.',
            icon: Icons.apartment_outlined,
            action: _isReadOnly
                ? null
                : FilledButton.icon(
                    onPressed: _onCreateProject,
                    icon: const Icon(Icons.add),
                    label: const Text('إنشاء مشروع'),
                  ),
          )
        else if (scrollable)
          Expanded(
            child: ListView.separated(
              itemCount: _projects.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (_, i) => _buildProjectTile(_projects[i]),
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _projects.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (_, i) => _buildProjectTile(_projects[i]),
          ),
      ],
    );

    return SectionCard(
      title: 'قائمة المشاريع',
      subtitle: 'اختر مشروعًا لعرض إيراداته وتكاليفه المثبتة',
      child: scrollable ? SizedBox(height: 620, child: content) : content,
    );
  }

  Widget _buildProjectTile(ProjectModel project) {
    final isSelected = _selectedProject?.id == project.id;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () {
        if (_selectedProject?.id == project.id) return;
        setState(() => _selectedProject = project);
        _loadProjectDetail(project);
      },
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected
              ? AppTheme.primaryColor.withValues(alpha: 0.08)
              : AppTheme.surfaceBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? AppTheme.primaryColor : AppTheme.borderColor,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: isSelected ? AppTheme.primaryColor : Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppTheme.borderColor),
              ),
              child: Text(
                project.costCenterCode,
                style: AppTypography.code(
                  fontWeight: FontWeight.w800,
                  color: isSelected ? Colors.white : AppTheme.primaryColor,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    project.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  StatusBadge.projectStatus(project.status),
                ],
              ),
            ),
            if (!_isReadOnly)
              IconButton(
                tooltip: 'تعديل المشروع',
                icon: const Icon(Icons.edit_outlined, size: 19),
                onPressed: () => _onEditProject(project),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildProjectDetailPanel({required bool scrollable}) {
    final project = _selectedProject;
    if (project == null) {
      return const SectionCard(
        title: 'تفاصيل المشروع',
        child: EmptyState(
          title: 'اختر مشروعًا من القائمة',
          subtitle:
              'لعرض الإيرادات المثبتة والتكاليف وأعمال المقاولين المنفذة.',
          icon: Icons.touch_app_outlined,
        ),
      );
    }

    final hasDetail = _detailProjectId == project.id;

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SegmentedButton<int>(
                segments: [
                  ButtonSegment(
                    value: 0,
                    label: Text('الإيرادات المثبتة (${_revenues.length})'),
                    icon: const Icon(Icons.trending_up_rounded, size: 18),
                  ),
                  ButtonSegment(
                    value: 1,
                    label: Text('التكاليف وأعمال المقاولين (${_costs.length})'),
                    icon: const Icon(Icons.receipt_long_outlined, size: 18),
                  ),
                  ButtonSegment(
                    value: 2,
                    label: Text(
                      'الصرف والتكلفة حسب البند (${_categoryBreakdown.length})',
                    ),
                    icon: const Icon(Icons.pie_chart_outline_rounded, size: 18),
                  ),
                ],
                selected: {_detailTabIndex},
                onSelectionChanged: (s) =>
                    setState(() => _detailTabIndex = s.first),
              ),
            ),
            if (!_isReadOnly)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (_detailTabIndex == 0)
                    FilledButton.icon(
                      onPressed: hasDetail ? _onAddRevenue : null,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('إثبات إيراد جديد'),
                    )
                  else ...[
                    OutlinedButton.icon(
                      onPressed: hasDetail
                          ? () => _onAddCost(initialCostType: 'direct_expense')
                          : null,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('إثبات مصروف مباشر'),
                    ),
                    FilledButton.icon(
                      onPressed: hasDetail
                          ? () => _onAddCost(initialCostType: 'contractor_work')
                          : null,
                      icon: const Icon(Icons.engineering_outlined, size: 18),
                      label: const Text('إثبات عمل مقاول منفذ'),
                    ),
                  ],
                ],
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (_loadingProjectDetail && hasDetail) ...[
          const LinearProgressIndicator(minHeight: 3),
          const SizedBox(height: 8),
        ],
        if (_detailError != null) ...[
          ErrorBanner(
            message: _detailError!,
            onRetry: () => _loadProjectDetail(project),
          ),
          const SizedBox(height: 8),
        ],
        if (!hasDetail)
          _detailError != null
              ? const SizedBox.shrink()
              : const LoadingView(message: 'جاري تحميل الإيرادات والتكاليف...')
        else if (_detailTabIndex == 0)
          _buildRevenuesTable()
        else if (_detailTabIndex == 1)
          _buildCostsTable()
        else
          _buildCategoryBreakdownTab(project),
      ],
    );

    return SectionCard(
      title: project.displayName,
      subtitle:
          'المقاولون المرتبطون بالمشروع: ${_projectContractors.length} • إثبات الإيرادات والتكاليف المحاسبية للمشروع',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StatusBadge.projectStatus(project.status),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'تحديث التفاصيل',
            onPressed: () => _loadProjectDetail(project),
            icon: const Icon(Icons.refresh, size: 20),
          ),
          if (!_isReadOnly)
            IconButton(
              tooltip: 'تعديل المشروع',
              onPressed: () => _onEditProject(project),
              icon: const Icon(Icons.edit_outlined, size: 20),
            ),
        ],
      ),
      child: scrollable
          ? ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 540),
              child: SingleChildScrollView(child: body),
            )
          : body,
    );
  }

  Widget _buildRevenuesTable() {
    if (_revenues.isEmpty) {
      return EmptyState(
        title: 'لا توجد إيرادات مثبتة لهذا المشروع بعد',
        subtitle: 'قم بإثبات مستخلصات أو فواتير العملاء للمشروع.',
        icon: Icons.monetization_on_outlined,
        action: _isReadOnly
            ? null
            : FilledButton.icon(
                onPressed: _onAddRevenue,
                icon: const Icon(Icons.add),
                label: const Text('إثبات إيراد'),
              ),
      );
    }

    return WebDataTableScroll(
      child: DataTable(
        columns: const [
          DataColumn(label: Text('التاريخ')),
          DataColumn(label: Text('العميل')),
          DataColumn(label: Text('المبلغ')),
          DataColumn(label: Text('المرجع')),
          DataColumn(label: Text('البيان')),
          DataColumn(label: Text('الحالة')),
        ],
        rows: _revenues.map((r) {
          return DataRow(
            cells: [
              DataCell(Text(r.effectiveDate, style: AppTypography.tabular())),
              DataCell(
                Text(
                  r.clientName,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              DataCell(MoneyText(r.amount, color: AppTheme.positiveColor)),
              DataCell(Text(r.referenceNo ?? '—', style: AppTypography.code())),
              DataCell(
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 260),
                  child: Text(
                    r.description ?? '—',
                    overflow: TextOverflow.ellipsis,
                    maxLines: 2,
                  ),
                ),
              ),
              DataCell(StatusBadge.activeFlag(r.status == 'active')),
            ],
          );
        }).toList(),
      ),
    );
  }

  Widget _buildCostsTable() {
    if (_costs.isEmpty) {
      return EmptyState(
        title: 'لا توجد تكاليف مثبتة لهذا المشروع بعد',
        subtitle: 'يمكنك إثبات مصروف مباشر أو قيمة عمل مقاول منفذ.',
        icon: Icons.receipt_long_outlined,
        action: _isReadOnly
            ? null
            : Wrap(
                spacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () =>
                        _onAddCost(initialCostType: 'direct_expense'),
                    icon: const Icon(Icons.add),
                    label: const Text('مصروف مباشر'),
                  ),
                  FilledButton.icon(
                    onPressed: () =>
                        _onAddCost(initialCostType: 'contractor_work'),
                    icon: const Icon(Icons.engineering_outlined),
                    label: const Text('عمل مقاول منفذ'),
                  ),
                ],
              ),
      );
    }

    final contractorByAccountId = {
      for (final c in _projectContractors) c.accountId: c,
    };

    return WebDataTableScroll(
      child: DataTable(
        columns: const [
          DataColumn(label: Text('التاريخ')),
          DataColumn(label: Text('نوع التكلفة')),
          DataColumn(label: Text('البند / المقاول')),
          DataColumn(label: Text('المبلغ')),
          DataColumn(label: Text('المرجع')),
          DataColumn(label: Text('البيان')),
        ],
        rows: _costs.map((c) {
          final isContractor = c.costType == 'contractor_work';
          String targetLabel;
          if (isContractor) {
            final stmt = c.contractorAccountId != null
                ? contractorByAccountId[c.contractorAccountId!]
                : null;
            final catPrefix = c.expenseCategory?.name != null
                ? '[${c.expenseCategory!.name}] '
                : (stmt?.expenseCategoryName != null
                      ? '[${stmt!.expenseCategoryName}] '
                      : '');
            if (stmt != null) {
              targetLabel =
                  '$catPrefix${stmt.contractorName} — ${stmt.workDescription}';
            } else if (c.contractorAccount != null) {
              targetLabel = '$catPrefix${c.contractorAccount!.workDescription}';
            } else {
              targetLabel =
                  '$catPrefixحساب مقاول #${c.contractorAccountId ?? '-'}';
            }
          } else {
            targetLabel =
                c.expenseCategory?.name ??
                'بند مصروف #${c.expenseCategoryId ?? '-'}';
          }

          return DataRow(
            cells: [
              DataCell(Text(c.effectiveDate, style: AppTypography.tabular())),
              DataCell(
                StatusBadge(
                  label: AppFormatters.costTypeLabel(c.costType),
                  color: isContractor
                      ? AppTheme.primaryColor
                      : AppTheme.warningColor,
                ),
              ),
              DataCell(
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 240),
                  child: Text(
                    targetLabel,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              DataCell(MoneyText(c.amount, color: AppTheme.negativeColor)),
              DataCell(Text(c.referenceNo ?? '—', style: AppTypography.code())),
              DataCell(
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 240),
                  child: Text(
                    c.description ?? '—',
                    overflow: TextOverflow.ellipsis,
                    maxLines: 2,
                  ),
                ),
              ),
            ],
          );
        }).toList(),
      ),
    );
  }

  Widget _buildCategoryBreakdownTab(ProjectModel project) {
    final pnl = _projectPnl;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (pnl != null) ...[
          ResponsiveKpiGrid(
            minColumnWidth: 185,
            maxColumns: 4,
            spacing: 10,
            children: [
              _ProjectCategorySummaryTile(
                label: 'إجمالي ما صرفناه فعليًا',
                amount: pnl.cashFlowSummary.totalPaid,
                color: AppTheme.negativeColor,
                icon: Icons.payments_outlined,
                footnote:
                    'مباشر: ${AppFormatters.formatMoney(pnl.cashFlowSummary.totalDirectExpensesPaid)} • مقاولون: ${AppFormatters.formatMoney(pnl.cashFlowSummary.totalContractorsPaid)}',
              ),
              _ProjectCategorySummaryTile(
                label: 'إجمالي ما كلفنا فعليًا (المنفذ)',
                amount: pnl.profitAndLoss.totalRecognizedCosts,
                color: AppTheme.primaryColor,
                icon: Icons.fact_check_outlined,
                footnote:
                    'مقاولون: ${AppFormatters.formatMoney(pnl.profitAndLoss.contractorWorkCost)} • مباشر: ${AppFormatters.formatMoney(pnl.profitAndLoss.directExpenseCost)}',
              ),
              _ProjectCategorySummaryTile(
                label: 'شيكات صرف معلّقة',
                amount: pnl.cashFlowSummary.totalPendingCheques,
                color: AppTheme.warningColor,
                icon: Icons.pending_actions_outlined,
              ),
              _ProjectCategorySummaryTile(
                label: 'المستحق للمقاولين عن المنفذ',
                amount: pnl.cashFlowSummary.totalContractorsDueForExecutedWork,
                colorBySign: true,
                icon: Icons.account_balance_wallet_outlined,
              ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        ProjectCategoryBreakdownView(
          key: ValueKey('project-detail-cat-${project.id}'),
          categories: _categoryBreakdown,
          initialViewMode: 'cards',
          onSelectCategory: (cat) => showProjectCategoryDetailDialog(
            context,
            apiService: widget.apiService,
            projectId: project.id,
            initialCategory: cat,
            initialProjectCode: project.costCenterCode,
            initialProjectName: project.name,
          ),
        ),
      ],
    );
  }

  Widget _buildCategoriesTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: SectionCard(
        title: 'بنود المصروفات المباشرة',
        subtitle: 'تُستخدم عند إثبات التكاليف المباشرة على المشاريع أو سندات الصرف المباشر',
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'تحديث',
              onPressed: _loadCategories,
              icon: const Icon(Icons.refresh),
            ),
            if (!_isReadOnly) ...[
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () => _onCreateOrEditCategory(),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('بند مصروف جديد'),
              ),
            ],
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_loadingCategories && _categoriesLoaded) ...[
              const LinearProgressIndicator(minHeight: 3),
              const SizedBox(height: 8),
            ],
            if (_categoriesError != null && _categoriesLoaded) ...[
              ErrorBanner(message: _categoriesError!, onRetry: _loadCategories),
              const SizedBox(height: 8),
            ],
            !_categoriesLoaded
                ? _categoriesError != null
                      ? ErrorBanner(
                          message: _categoriesError!,
                          onRetry: _loadCategories,
                        )
                      : const LoadingView(message: 'جاري تحميل بنود المصروف...')
                : _categories.isEmpty
                ? EmptyState(
                    title: 'لا توجد بنود مصروف بعد',
                    subtitle: 'أضف بنودًا مثل: مواد بناء، نقل، إيجار معدات، عمالة يومية.',
                    icon: Icons.category_outlined,
                    action: _isReadOnly
                        ? null
                        : FilledButton.icon(
                            onPressed: () => _onCreateOrEditCategory(),
                            icon: const Icon(Icons.add),
                            label: const Text('إضافة بند مصروف'),
                          ),
                  )
                : WebDataTableScroll(
                    child: DataTable(
                      columns: [
                        const DataColumn(label: Text('#')),
                        const DataColumn(label: Text('اسم البند')),
                        const DataColumn(label: Text('الحالة')),
                        if (!_isReadOnly) ...[
                          const DataColumn(label: Text('تفعيل / تعطيل')),
                          const DataColumn(label: Text('إجراءات')),
                        ],
                      ],
                      rows: _categories.map((cat) {
                        final busy = _togglingCategoryIds.contains(cat.id);
                        return DataRow(
                          cells: [
                            DataCell(
                              Text('${cat.id}', style: AppTypography.tabular()),
                            ),
                            DataCell(
                              Text(
                                cat.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            DataCell(StatusBadge.activeFlag(cat.isActive)),
                            if (!_isReadOnly) ...[
                              DataCell(
                                Switch(
                                  value: cat.isActive,
                                  onChanged: busy
                                      ? null
                                      : (v) => _onToggleCategory(cat, v),
                                ),
                              ),
                              DataCell(
                                TextButton.icon(
                                  onPressed: busy
                                      ? null
                                      : () => _onCreateOrEditCategory(
                                          existing: cat,
                                        ),
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 17,
                                  ),
                                  label: const Text('تعديل الاسم'),
                                ),
                              ),
                            ],
                          ],
                        );
                      }).toList(),
                    ),
                  ),
          ],
        ),
      ),
    );
  }
}

class _ProjectCategorySummaryTile extends StatelessWidget {
  const _ProjectCategorySummaryTile({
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
        borderRadius: BorderRadius.circular(10),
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
            fontSize: 15.5,
            fontWeight: FontWeight.w800,
          ),
          if (footnote != null && footnote!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              footnote!,
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
