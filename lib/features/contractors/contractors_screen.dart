import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../models/models.dart';
import '../../services/services.dart';
import '../../widgets/widgets.dart';
import 'contractor_dialogs.dart';

class ContractorsScreen extends StatefulWidget {
  const ContractorsScreen({
    super.key,
    required this.apiService,
    this.currentUser,
    this.initialContractorId,
  });

  final ApiService apiService;
  final UserModel? currentUser;
  final int? initialContractorId;

  @override
  State<ContractorsScreen> createState() => _ContractorsScreenState();
}

class _ContractorsScreenState extends State<ContractorsScreen> {
  bool get _isReadOnly =>
      widget.currentUser?.isBoardMember == true ||
      widget.currentUser?.isSupervisor == true;
  final TextEditingController _searchController = TextEditingController();

  bool _loadingList = true;
  String? _listError;
  List<ContractorModel> _contractors = const [];
  List<ProjectModel> _projects = const [];
  List<ExpenseCategoryModel> _expenseCategories = const [];

  ContractorModel? _selectedContractor;
  bool _mobileShowingDetail = false;
  bool _loadingDetail = false;
  String? _detailError;
  ContractorDetailModel? _detail;
  int _requestSeq = 0;
  int _detailSeq = 0;
  bool _listLoaded = false;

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

  Future<void> _loadInitial({int? keepSelectedId}) async {
    final seq = ++_requestSeq;
    setState(() {
      _loadingList = true;
      _listError = null;
    });
    try {
      final results = await Future.wait([
        widget.apiService.listContractors(),
        widget.apiService.listProjects(),
        widget.apiService.listExpenseCategories(),
      ]);
      if (!mounted || seq != _requestSeq) return;
      final list = results[0] as List<ContractorModel>;
      final projects = results[1] as List<ProjectModel>;
      final categories = results[2] as List<ExpenseCategoryModel>;
      final initialId = _listLoaded ? null : widget.initialContractorId;
      final targetId = keepSelectedId ?? _selectedContractor?.id ?? initialId;
      ContractorModel? nextSelected;
      if (targetId != null) {
        for (final c in list) {
          if (c.id == targetId) {
            nextSelected = c;
            break;
          }
        }
      }
      nextSelected ??= list.isNotEmpty ? list.first : null;
      setState(() {
        _contractors = list;
        _projects = projects;
        _expenseCategories = categories;
        _selectedContractor = nextSelected;
        _loadingList = false;
        _listLoaded = true;
        if (initialId != null && nextSelected?.id == initialId) {
          _mobileShowingDetail = true;
        }
      });
      if (nextSelected != null) {
        await _loadContractorDetail(nextSelected.id);
      } else {
        _detailSeq++;
        setState(() {
          _detail = null;
          _loadingDetail = false;
          _detailError = null;
        });
      }
    } catch (e) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _listError = AppErrorMessages.friendly(
          e,
          fallback: 'تعذر تحميل قائمة المقاولين.',
        );
        _loadingList = false;
      });
    }
  }

  Future<void> _loadContractorDetail(int contractorId) async {
    if (_selectedContractor?.id != contractorId) return;
    final seq = ++_detailSeq;
    setState(() {
      if (_detail?.contractor.id != contractorId) _detail = null;
      _loadingDetail = true;
      _detailError = null;
    });
    try {
      final detail = await widget.apiService.getContractorDetail(contractorId);
      if (!mounted || seq != _detailSeq) return;
      setState(() {
        _detail = detail;
        _loadingDetail = false;
      });
    } catch (e) {
      if (!mounted || seq != _detailSeq) return;
      setState(() {
        _detailError = AppErrorMessages.friendly(
          e,
          fallback: 'تعذر تحميل تفاصيل المقاول.',
        );
        _loadingDetail = false;
      });
    }
  }

  List<ContractorModel> get _filteredContractors {
    final q = _searchController.text.trim().toLowerCase();
    if (q.isEmpty) return _contractors;
    return _contractors.where((c) {
      return c.name.toLowerCase().contains(q) ||
          (c.phone?.toLowerCase().contains(q) ?? false) ||
          (c.referenceNo?.toLowerCase().contains(q) ?? false);
    }).toList();
  }

  Future<void> _onCreateContractor() async {
    final created = await showContractorFormDialog(
      context,
      apiService: widget.apiService,
    );
    if (created != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم إضافة المقاول "${created.name}"')),
      );
      await _loadInitial(keepSelectedId: created.id);
    }
  }

  Future<void> _onEditContractor(ContractorModel contractor) async {
    final updated = await showContractorFormDialog(
      context,
      apiService: widget.apiService,
      existing: contractor,
    );
    if (updated != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم تحديث بيانات "${updated.name}"')),
      );
      await _loadInitial(keepSelectedId: updated.id);
    }
  }

  Future<void> _onOpenProjectAccount() async {
    final contractor = _selectedContractor;
    if (contractor == null) return;
    final created = await showCreateContractorAccountDialog(
      context,
      apiService: widget.apiService,
      contractor: contractor,
      projects: _projects,
      expenseCategories: _expenseCategories,
    );
    if (created != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم فتح حساب المقاول على المشروع بنجاح')),
      );
      await _loadContractorDetail(contractor.id);
    }
  }

  Future<void> _onAddAdjustment(ContractorAccountStatement account) async {
    final result = await showContractorAdjustmentDialog(
      context,
      apiService: widget.apiService,
      account: account,
    );
    if (result != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تسجيل تعديل الاتفاق بنجاح')),
      );
      final selected = _selectedContractor;
      if (selected != null) {
        await _loadContractorDetail(selected.id);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 1040;
        if (isWide) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 350,
                  child: _buildContractorsList(scrollable: true),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: SingleChildScrollView(child: _buildDetailPanel()),
                ),
              ],
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: () =>
              _loadInitial(keepSelectedId: _selectedContractor?.id),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(14),
            child: _mobileShowingDetail && _selectedContractor != null
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton.icon(
                          onPressed: () =>
                              setState(() => _mobileShowingDetail = false),
                          icon: const Icon(Icons.arrow_back_rounded, size: 18),
                          label: const Text('العودة لقائمة المقاولين'),
                        ),
                      ),
                      const SizedBox(height: 4),
                      _buildDetailPanel(),
                    ],
                  )
                : _buildContractorsList(scrollable: false),
          ),
        );
      },
    );
  }

  Widget _buildContractorsList({required bool scrollable}) {
    final filtered = _filteredContractors;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: scrollable ? MainAxisSize.max : MainAxisSize.min,
      children: [
        TextField(
          controller: _searchController,
          decoration: InputDecoration(
            hintText: 'بحث باسم المقاول أو الجوال...',
            prefixIcon: const Icon(Icons.search, size: 18),
            suffixIcon: _searchController.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear, size: 16),
                    onPressed: () {
                      _searchController.clear();
                      setState(() {});
                    },
                  )
                : null,
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _loadingList ? null : () => _loadInitial(),
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('تحديث'),
              ),
            ),
            if (!_isReadOnly) ...[
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _onCreateContractor,
                  icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                  label: const Text('مقاول جديد'),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        if (_loadingList && _listLoaded) ...[
          const LinearProgressIndicator(minHeight: 3),
          const SizedBox(height: 8),
        ],
        if (_listError != null) ...[
          ErrorBanner(message: _listError!, onRetry: () => _loadInitial()),
          const SizedBox(height: 8),
        ],
        if (_loadingList && !_listLoaded)
          const LoadingView(message: 'جاري تحميل المقاولين...')
        else if (!_listLoaded)
          const SizedBox.shrink()
        else if (filtered.isEmpty)
          EmptyState(
            title: 'لا يوجد مقاولون',
            subtitle: 'أضف مقاولًا جديدًا لفتح حسابات مشاريع له.',
            icon: Icons.engineering_outlined,
            action: _isReadOnly
                ? null
                : FilledButton.icon(
                    onPressed: _onCreateContractor,
                    icon: const Icon(Icons.add),
                    label: const Text('إضافة مقاول'),
                  ),
          )
        else if (scrollable)
          Expanded(
            child: ListView.separated(
              itemCount: filtered.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (_, i) => _buildContractorTile(filtered[i]),
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: filtered.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (_, i) => _buildContractorTile(filtered[i]),
          ),
      ],
    );

    return SectionCard(
      title: 'قائمة المقاولين (${_contractors.length})',
      subtitle: 'اختر مقاولًا لعرض حساباته وكشوفاته',
      child: scrollable ? SizedBox(height: 640, child: content) : content,
    );
  }

  Widget _buildContractorTile(ContractorModel c) {
    final isSelected = _selectedContractor?.id == c.id;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () {
        final alreadySelected = _selectedContractor?.id == c.id;
        setState(() {
          _selectedContractor = c;
          _mobileShowingDetail = true;
        });
        if (!alreadySelected) {
          _loadContractorDetail(c.id);
        }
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
            CircleAvatar(
              backgroundColor: isSelected
                  ? AppTheme.primaryColor
                  : AppTheme.primaryColor.withValues(alpha: 0.12),
              foregroundColor: isSelected
                  ? Colors.white
                  : AppTheme.primaryColor,
              child: const Icon(Icons.engineering_outlined, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  if (c.phone != null && c.phone!.isNotEmpty)
                    Text(
                      c.phone!,
                      style: AppTypography.tabular(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  if (c.referenceNo != null && c.referenceNo!.isNotEmpty)
                    Text(
                      c.referenceNo!,
                      style: AppTypography.code(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
            StatusBadge.activeFlag(c.isActive),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailPanel() {
    final selected = _selectedContractor;
    if (selected == null) {
      return const SectionCard(
        title: 'ملف المقاول وحسابات المشاريع',
        child: EmptyState(
          title: 'اختر مقاولًا من القائمة',
          subtitle:
              'لعرض إجمالي الاتفاقات، المدفوعات، الشيكات المعلقة، وكشف الحساب.',
          icon: Icons.engineering_outlined,
        ),
      );
    }

    if (_detail == null || _detail!.contractor.id != selected.id) {
      return SectionCard(
        title: selected.name,
        child: _detailError != null
            ? ErrorBanner(
                message: _detailError!,
                onRetry: () => _loadContractorDetail(selected.id),
              )
            : const LoadingView(message: 'جاري تحميل بيانات المقاول...'),
      );
    }

    final detail = _detail!;
    final contractor = detail.contractor;
    final summary = detail.summary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_loadingDetail) ...[
          const LinearProgressIndicator(minHeight: 3),
          const SizedBox(height: 8),
        ],
        if (_detailError != null) ...[
          ErrorBanner(
            message: _detailError!,
            onRetry: () => _loadContractorDetail(selected.id),
          ),
          const SizedBox(height: 8),
        ],
        SectionCard(
          title: contractor.name,
          subtitle: [
            if (contractor.phone != null && contractor.phone!.isNotEmpty)
              'جوال: ${contractor.phone}',
            'عدد حسابات المشاريع: ${detail.projectAccounts.length}',
          ].join(' • '),
          trailing: _isReadOnly
              ? null
              : Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _onEditContractor(contractor),
                      icon: const Icon(Icons.edit_outlined, size: 17),
                      label: const Text('تعديل البيانات'),
                    ),
                    FilledButton.icon(
                      onPressed: _onOpenProjectAccount,
                      icon: const Icon(Icons.add_business_outlined, size: 18),
                      label: const Text('فتح حساب مشروع جديد'),
                    ),
                  ],
                ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (contractor.referenceNo != null &&
                  contractor.referenceNo!.isNotEmpty) ...[
                SelectionArea(
                  child: Text.rich(
                    TextSpan(
                      text: 'الرقم المرجعي: ',
                      children: [
                        TextSpan(
                          text: contractor.referenceNo,
                          style: AppTypography.code(),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              ResponsiveKpiGrid(
                spacing: 10,
                minColumnWidth: 195,
                children: [
                  _KpiTile(
                    label: 'إجمالي الاتفاقات الحالية',
                    amount: summary.totalAgreedAmount,
                    color: AppTheme.primaryColor,
                  ),
                  _KpiTile(
                    label: 'إجمالي المدفوع فعليًا',
                    amount: summary.totalNetPaid,
                    color: AppTheme.positiveColor,
                  ),
                  _KpiTile(
                    label: 'المتبقي من الاتفاقات',
                    amount: summary.totalRemainingFromAgreement,
                  ),
                  _KpiTile(
                    label: 'الشيكات المعلقة',
                    amount: summary.totalPendingCheques,
                    color: AppTheme.warningColor,
                  ),
                  _KpiTile(
                    label: 'المتاح للدفع',
                    amount: summary.totalAvailableToPay,
                    color: AppTheme.infoColor,
                  ),
                  _KpiTile(
                    label: 'إجمالي العمل المنفذ',
                    amount: summary.totalExecutedWorkAmount,
                    color: AppTheme.secondaryColor,
                  ),
                  _KpiTile(
                    label: 'المستحق عن العمل المنفذ',
                    amount: summary.totalDueForExecutedWork,
                    colorBySign: true,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: 'حسابات المقاول حسب المشروع',
          subtitle: 'لكل مشروع حساب مستقل يوضح الاتفاق، التعديلات، المدفوعات، الشيكات المعلقة، والعمل المنفذ',
          child: detail.projectAccounts.isEmpty
              ? EmptyState(
                  title: 'لا توجد حسابات مشاريع مفتوحة لهذا المقاول',
                  subtitle:
                      'افتح حسابًا للمقاول على مشروع لتسجيل الاتفاق والدفعات.',
                  icon: Icons.assignment_outlined,
                  action: _isReadOnly
                      ? null
                      : FilledButton.icon(
                          onPressed: _onOpenProjectAccount,
                          icon: const Icon(Icons.add),
                          label: const Text('فتح حساب مشروع'),
                        ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < detail.projectAccounts.length; i++) ...[
                      if (i > 0) const SizedBox(height: 12),
                      _buildAccountCard(detail.projectAccounts[i]),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildAccountCard(ContractorAccountStatement acc) {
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
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      acc.costCenterCode,
                      style: AppTypography.code(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              acc.projectName,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                            if (acc.isOpenAgreement)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.infoColor.withValues(
                                    alpha: 0.12,
                                  ),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'حساب مفتوح (بدون اتفاق)',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.infoColor,
                                  ),
                                ),
                              ),
                            if (acc.expenseCategoryName != null &&
                                acc.expenseCategoryName!.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.primaryColor.withValues(
                                    alpha: 0.10,
                                  ),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'بند: ${acc.expenseCategoryName}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.primaryColor,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (acc.workDescription.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            acc.workDescription,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (!_isReadOnly)
                    OutlinedButton.icon(
                      onPressed: () => _onAddAdjustment(acc),
                      icon: const Icon(Icons.tune_rounded, size: 17),
                      label: const Text('تعديل الاتفاق'),
                    ),
                  FilledButton.tonalIcon(
                    onPressed: () => showContractorAccountStatementDialog(
                      context,
                      apiService: widget.apiService,
                      initialStatement: acc,
                    ),
                    icon: const Icon(Icons.description_outlined, size: 17),
                    label: const Text('كشف الحساب الكامل'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(),
          const SizedBox(height: 10),
          ResponsiveKpiGrid(
            spacing: 10,
            minColumnWidth: 150,
            maxColumns: 5,
            children: [
              if (!acc.isOpenAgreement) ...[
                _MiniMetric(
                  label: 'الاتفاق الأصلي',
                  amount: acc.originalAgreedAmount,
                ),
                _MiniMetric(
                  label: 'الاتفاق الحالي',
                  amount: acc.currentAgreedAmount,
                  color: AppTheme.primaryColor,
                ),
              ],
              _MiniMetric(
                label: 'المدفوع فعليًا',
                amount: acc.netPaid,
                color: AppTheme.positiveColor,
              ),
              if (!acc.isOpenAgreement)
                _MiniMetric(
                  label: 'المتبقي من الاتفاق',
                  amount: acc.remainingFromAgreement,
                ),
              _MiniMetric(
                label: 'الشيكات المعلقة',
                amount: acc.pendingCheques,
                color: AppTheme.warningColor,
              ),
              if (!acc.isOpenAgreement)
                _MiniMetric(
                  label: 'المتاح للدفع',
                  amount: acc.availableToPay,
                  color: AppTheme.infoColor,
                ),
              _MiniMetric(
                label: 'العمل المنفذ',
                amount: acc.executedWorkAmount,
              ),
              _MiniMetric(
                label: 'المستحق عن المنفذ',
                amount: acc.dueForExecutedWork,
                colorBySign: true,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.label,
    required this.amount,
    this.color,
    this.colorBySign = false,
  });

  final String label;
  final String amount;
  final Color? color;
  final bool colorBySign;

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
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              color: AppTheme.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          MoneyText(
            amount,
            color: color,
            colorBySign: colorBySign,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ],
      ),
    );
  }
}

class _MiniMetric extends StatelessWidget {
  const _MiniMetric({
    required this.label,
    required this.amount,
    this.color,
    this.colorBySign = false,
  });

  final String label;
  final String amount;
  final Color? color;
  final bool colorBySign;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
        ),
        const SizedBox(height: 2),
        MoneyText(
          amount,
          color: color,
          colorBySign: colorBySign,
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
        ),
      ],
    );
  }
}
