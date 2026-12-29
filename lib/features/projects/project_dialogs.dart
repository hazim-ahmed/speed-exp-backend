import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../models/models.dart';
import '../../services/services.dart';
import '../../widgets/widgets.dart';

/// Shared validator for positive decimal money strings (no `double` usage).
String? validatePositiveMoneyString(String? value, {bool allowZero = false}) {
  final trimmed = (value ?? '').trim();
  if (trimmed.isEmpty) return 'يرجى إدخال المبلغ';
  if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(trimmed)) {
    return 'صيغة المبلغ غير صحيحة (مثال: 1500 أو 1500.50)';
  }
  if (!allowZero && AppFormatters.isZeroAmount(trimmed)) {
    return 'يجب أن يكون المبلغ أكبر من صفر';
  }
  return null;
}

Future<ProjectModel?> showProjectFormDialog(
  BuildContext context, {
  required ApiService apiService,
  ProjectModel? existing,
}) {
  return showDialog<ProjectModel>(
    context: context,
    barrierDismissible: false,
    builder: (_) =>
        _ProjectFormDialog(apiService: apiService, existing: existing),
  );
}

class _ProjectFormDialog extends StatefulWidget {
  const _ProjectFormDialog({required this.apiService, this.existing});

  final ApiService apiService;
  final ProjectModel? existing;

  @override
  State<_ProjectFormDialog> createState() => _ProjectFormDialogState();
}

class _ProjectFormDialogState extends State<_ProjectFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _codeController;
  late final TextEditingController _nameController;
  late String _status;
  bool _submitting = false;
  String? _error;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    _codeController = TextEditingController(
      text: widget.existing?.costCenterCode ?? '',
    );
    _nameController = TextEditingController(text: widget.existing?.name ?? '');
    _status = widget.existing?.status ?? 'active';
  }

  @override
  void dispose() {
    _codeController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final ProjectModel result;
      if (_isEdit) {
        result = await widget.apiService.updateProject(
          widget.existing!.id,
          name: _nameController.text.trim(),
          status: _status,
        );
      } else {
        result = await widget.apiService.createProject(
          costCenterCode: _codeController.text.trim(),
          name: _nameController.text.trim(),
          status: _status,
        );
      }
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
        _error = AppErrorMessages.friendly(e);
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardDialogScope(
      isSubmitting: _submitting,
      onSubmit: _submit,
      onCancel: () => Navigator.of(context).pop(),
      child: Focus(
        autofocus: true,
        skipTraversal: true,
        child: AlertDialog(
          title: Text(_isEdit ? 'تعديل بيانات المشروع' : 'إنشاء مشروع جديد'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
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
                      if (_error != null) ...[
                        ErrorBanner(
                          message: _error!,
                          onDismiss: () => setState(() => _error = null),
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextFormField(
                        controller: _codeController,
                        enabled: !_isEdit && !_submitting,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          labelText: 'رمز مركز التكلفة *',
                          hintText: 'مثال: 111',
                        ),
                        validator: (v) {
                          if (_isEdit) return null;
                          if (v == null || v.trim().isEmpty) {
                            return 'يرجى إدخال رمز مركز التكلفة';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _nameController,
                        enabled: !_submitting,
                        decoration: const InputDecoration(
                          labelText: 'اسم المشروع *',
                          hintText: 'مثال: مشروع 111',
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'يرجى إدخال اسم المشروع'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: _status,
                        decoration: const InputDecoration(
                          labelText: 'حالة المشروع',
                        ),
                        items: const [
                          DropdownMenuItem(value: 'active', child: Text('نشط')),
                          DropdownMenuItem(
                            value: 'completed',
                            child: Text('مكتمل'),
                          ),
                          DropdownMenuItem(
                            value: 'on_hold',
                            child: Text('متوقف مؤقتًا'),
                          ),
                        ],
                        onChanged: _submitting
                            ? null
                            : (v) {
                                if (v != null) setState(() => _status = v);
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
                  : Text(_isEdit ? 'حفظ التعديلات' : 'إنشاء المشروع'),
            ),
          ],
        ),
      ),
    );
  }
}

Future<ExpenseCategoryModel?> showExpenseCategoryDialog(
  BuildContext context, {
  required ApiService apiService,
  ExpenseCategoryModel? existing,
}) {
  return showDialog<ExpenseCategoryModel>(
    context: context,
    barrierDismissible: false,
    builder: (_) =>
        _ExpenseCategoryDialog(apiService: apiService, existing: existing),
  );
}

class _ExpenseCategoryDialog extends StatefulWidget {
  const _ExpenseCategoryDialog({required this.apiService, this.existing});

  final ApiService apiService;
  final ExpenseCategoryModel? existing;

  @override
  State<_ExpenseCategoryDialog> createState() => _ExpenseCategoryDialogState();
}

class _ExpenseCategoryDialogState extends State<_ExpenseCategoryDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  bool _submitting = false;
  String? _error;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.existing?.name ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final result = _isEdit
          ? await widget.apiService.updateExpenseCategory(
              widget.existing!.id,
              name: _nameController.text.trim(),
            )
          : await widget.apiService.createExpenseCategory(
              name: _nameController.text.trim(),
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
        _error = AppErrorMessages.friendly(e);
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardDialogScope(
      isSubmitting: _submitting,
      onSubmit: _submit,
      onCancel: () => Navigator.of(context).pop(),
      child: AlertDialog(
        title: Text(_isEdit ? 'تعديل بند المصروف' : 'إضافة بند مصروف جديد'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: SizedBox(
            width: double.maxFinite,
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
                    controller: _nameController,
                    enabled: !_submitting,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'اسم البند *',
                      hintText: 'مثال: مواد بناء / نقل / عمالة يومية',
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'يرجى إدخال اسم البند'
                        : null,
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
                : Text(_isEdit ? 'حفظ' : 'إضافة'),
          ),
        ],
      ),
    );
  }
}

Future<ProjectRevenueModel?> showProjectRevenueDialog(
  BuildContext context, {
  required ApiService apiService,
  required int projectId,
  required String projectDisplayName,
}) {
  return showDialog<ProjectRevenueModel>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ProjectRevenueDialog(
      apiService: apiService,
      projectId: projectId,
      projectDisplayName: projectDisplayName,
    ),
  );
}

class _ProjectRevenueDialog extends StatefulWidget {
  const _ProjectRevenueDialog({
    required this.apiService,
    required this.projectId,
    required this.projectDisplayName,
  });

  final ApiService apiService;
  final int projectId;
  final String projectDisplayName;

  @override
  State<_ProjectRevenueDialog> createState() => _ProjectRevenueDialogState();
}

class _ProjectRevenueDialogState extends State<_ProjectRevenueDialog> {
  final _formKey = GlobalKey<FormState>();
  final _clientController = TextEditingController();
  final _amountController = TextEditingController();
  final _refController = TextEditingController();
  final _descController = TextEditingController();
  String _effectiveDate = AppFormatters.todayIso();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _clientController.dispose();
    _amountController.dispose();
    _refController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final created = await widget.apiService.createProjectRevenue(
        widget.projectId,
        clientName: _clientController.text.trim(),
        amount: _amountController.text.trim(),
        effectiveDate: _effectiveDate,
        referenceNo: _refController.text.trim().isEmpty
            ? null
            : _refController.text.trim(),
        description: _descController.text.trim().isEmpty
            ? null
            : _descController.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(created);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _submitting = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = AppErrorMessages.friendly(e);
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardDialogScope(
      isSubmitting: _submitting,
      onSubmit: _submit,
      onCancel: () => Navigator.of(context).pop(),
      child: Focus(
        autofocus: true,
        skipTraversal: true,
        child: AlertDialog(
          title: const Text('إثبات إيراد مشروع جديد'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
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
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryColor.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'المشروع: ${widget.projectDisplayName}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (_error != null) ...[
                        ErrorBanner(
                          message: _error!,
                          onDismiss: () => setState(() => _error = null),
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextFormField(
                        controller: _clientController,
                        enabled: !_submitting,
                        decoration: const InputDecoration(
                          labelText: 'اسم العميل / الجهة المالكة *',
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'يرجى إدخال اسم العميل'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      Builder(
                        builder: (context) {
                          final isNarrow =
                              MediaQuery.sizeOf(context).width < 460;
                          final amountField = TextFormField(
                            controller: _amountController,
                            enabled: !_submitting,
                            textDirection: TextDirection.ltr,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'المبلغ المثبت *',
                              hintText: '0.00',
                            ),
                            validator: validatePositiveMoneyString,
                          );
                          final dateField = DateField(
                            label: 'تاريخ الإثبات *',
                            value: _effectiveDate,
                            enabled: !_submitting,
                            onChanged: (v) {
                              if (v != null) setState(() => _effectiveDate = v);
                            },
                          );
                          if (isNarrow) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                amountField,
                                const SizedBox(height: 12),
                                dateField,
                              ],
                            );
                          }
                          return Row(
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
                        controller: _refController,
                        enabled: !_submitting,
                        decoration: const InputDecoration(
                          labelText: 'رقم المرجع / المستخلص (اختياري)',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _descController,
                        enabled: !_submitting,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'البيان / الوصف (اختياري)',
                        ),
                      ),
                    ],
                  ),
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
                  : const Text('إثبات الإيراد'),
            ),
          ],
        ),
      ),
    );
  }
}

Future<ProjectCostEntryModel?> showProjectCostEntryDialog(
  BuildContext context, {
  required ApiService apiService,
  required int projectId,
  required String projectDisplayName,
  required List<ExpenseCategoryModel> expenseCategories,
  required List<ContractorAccountStatement> projectContractors,
  String initialCostType = 'direct_expense',
}) {
  return showDialog<ProjectCostEntryModel>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ProjectCostEntryDialog(
      apiService: apiService,
      projectId: projectId,
      projectDisplayName: projectDisplayName,
      expenseCategories: expenseCategories,
      projectContractors: projectContractors,
      initialCostType: initialCostType,
    ),
  );
}

class _ProjectCostEntryDialog extends StatefulWidget {
  const _ProjectCostEntryDialog({
    required this.apiService,
    required this.projectId,
    required this.projectDisplayName,
    required this.expenseCategories,
    required this.projectContractors,
    required this.initialCostType,
  });

  final ApiService apiService;
  final int projectId;
  final String projectDisplayName;
  final List<ExpenseCategoryModel> expenseCategories;
  final List<ContractorAccountStatement> projectContractors;
  final String initialCostType;

  @override
  State<_ProjectCostEntryDialog> createState() =>
      _ProjectCostEntryDialogState();
}

class _ProjectCostEntryDialogState extends State<_ProjectCostEntryDialog> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _refController = TextEditingController();
  final _descController = TextEditingController();

  late List<ExpenseCategoryModel> _categories;
  late String _costType;
  int? _selectedCategoryId;
  int? _contractorCategoryId;
  int? _selectedContractorAccountId;
  String _effectiveDate = AppFormatters.todayIso();
  bool _submitting = false;
  String? _error;

  List<ExpenseCategoryModel> get _activeCategories =>
      _categories.where((c) => c.isActive).toList();

  ContractorAccountStatement? get _selectedContractor {
    if (_selectedContractorAccountId == null) return null;
    for (final c in widget.projectContractors) {
      if (c.accountId == _selectedContractorAccountId) return c;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _categories = List<ExpenseCategoryModel>.from(widget.expenseCategories);
    _costType = widget.initialCostType;
    final active = _activeCategories;
    if (active.length == 1) {
      _selectedCategoryId = active.first.id;
    }
    if (widget.projectContractors.isNotEmpty) {
      final firstContractor = widget.projectContractors.first;
      _selectedContractorAccountId = firstContractor.accountId;
      _contractorCategoryId = firstContractor.expenseCategoryId;
    }
    if (_categories.isEmpty) {
      _reloadCategories();
    }
  }

  Future<void> _reloadCategories() async {
    try {
      final fetched = await widget.apiService.listExpenseCategories();
      if (!mounted) return;
      setState(() {
        _categories = fetched;
        if (_selectedCategoryId == null) {
          final active = _activeCategories;
          if (active.length == 1) {
            _selectedCategoryId = active.first.id;
          }
        }
      });
    } catch (_) {}
  }

  Future<void> _onQuickAddCategory() async {
    final created = await showExpenseCategoryDialog(
      context,
      apiService: widget.apiService,
    );
    if (created != null && mounted) {
      setState(() {
        _categories = [..._categories, created];
        if (_costType == 'direct_expense') {
          _selectedCategoryId = created.id;
        } else {
          _contractorCategoryId = created.id;
        }
        _error = null;
      });
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _refController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !(_formKey.currentState?.validate() ?? false)) return;

    if (_costType == 'contractor_work' &&
        _selectedContractorAccountId == null) {
      setState(() => _error = 'لا يوجد حساب مقاول مفتوح على هذا المشروع');
      return;
    }

    final int? resolvedCategoryId = _costType == 'direct_expense'
        ? _selectedCategoryId
        : (_contractorCategoryId ?? _selectedContractor?.expenseCategoryId);

    if (resolvedCategoryId == null) {
      setState(
        () => _error =
            'يرجى اختيار بند المصروف المرتبط بالتكلفة (اختيار البند إلزامي)',
      );
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final created = await widget.apiService.createProjectCostEntry(
        widget.projectId,
        costType: _costType,
        expenseCategoryId: resolvedCategoryId,
        contractorAccountId: _costType == 'contractor_work'
            ? _selectedContractorAccountId
            : null,
        amount: _amountController.text.trim(),
        effectiveDate: _effectiveDate,
        referenceNo: _refController.text.trim().isEmpty
            ? null
            : _refController.text.trim(),
        description: _descController.text.trim().isEmpty
            ? null
            : _descController.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(created);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _submitting = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = AppErrorMessages.friendly(e);
        _submitting = false;
      });
    }
  }

  List<DropdownMenuItem<int>> _buildCategoryDropdownItems({
    int? ensureIncludedId,
    String? fallbackName,
  }) {
    final items = <DropdownMenuItem<int>>[];
    final includedIds = <int>{};
    for (final c in _activeCategories) {
      includedIds.add(c.id);
      items.add(
        DropdownMenuItem<int>(
          value: c.id,
          child: Text(c.name, overflow: TextOverflow.ellipsis),
        ),
      );
    }
    if (ensureIncludedId != null && !includedIds.contains(ensureIncludedId)) {
      ExpenseCategoryModel? existing;
      for (final c in _categories) {
        if (c.id == ensureIncludedId) {
          existing = c;
          break;
        }
      }
      final label =
          existing?.name ??
          (fallbackName != null && fallbackName.trim().isNotEmpty
              ? fallbackName.trim()
              : 'بند #$ensureIncludedId');
      items.insert(
        0,
        DropdownMenuItem<int>(
          value: ensureIncludedId,
          child: Text(label, overflow: TextOverflow.ellipsis),
        ),
      );
    }
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final activeCats = _activeCategories;
    final selectedContractor = _selectedContractor;
    final derivedFromContractor =
        selectedContractor?.expenseCategoryId != null &&
        _contractorCategoryId == selectedContractor?.expenseCategoryId;

    final contractorCatItems = _buildCategoryDropdownItems(
      ensureIncludedId: _contractorCategoryId,
      fallbackName: selectedContractor?.expenseCategoryName,
    );

    return KeyboardDialogScope(
      isSubmitting: _submitting,
      onSubmit:
          _costType == 'contractor_work' && widget.projectContractors.isEmpty
          ? null
          : _submit,
      onCancel: () => Navigator.of(context).pop(),
      child: Focus(
        autofocus: true,
        skipTraversal: true,
        child: AlertDialog(
          title: const Text('إثبات تكلفة مشروع / عمل مقاول منفذ'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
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
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryColor.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'المشروع: ${widget.projectDisplayName}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (_error != null) ...[
                        ErrorBanner(
                          message: _error!,
                          onDismiss: () => setState(() => _error = null),
                        ),
                        const SizedBox(height: 12),
                      ],
                      SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(
                            value: 'direct_expense',
                            label: Text('مصروف مباشر'),
                            icon: Icon(Icons.receipt_long_outlined, size: 18),
                          ),
                          ButtonSegment(
                            value: 'contractor_work',
                            label: Text('عمل مقاول منفذ'),
                            icon: Icon(Icons.engineering_outlined, size: 18),
                          ),
                        ],
                        selected: {_costType},
                        onSelectionChanged: _submitting
                            ? null
                            : (selection) {
                                setState(() {
                                  _costType = selection.first;
                                  _error = null;
                                });
                              },
                      ),
                      const SizedBox(height: 14),
                      if (_costType == 'direct_expense') ...[
                        if (activeCats.isEmpty)
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const ErrorBanner(
                                message: 'لا توجد بنود مصروف نشطة حاليًا. أضف بند مصروف لتصنيف هذه التكلفة.',
                              ),
                              const SizedBox(height: 8),
                              Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: OutlinedButton.icon(
                                  onPressed: _submitting
                                      ? null
                                      : _onQuickAddCategory,
                                  icon: const Icon(Icons.add, size: 18),
                                  label: const Text('إضافة بند مصروف جديد'),
                                ),
                              ),
                            ],
                          )
                        else
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: DropdownButtonFormField<int>(
                                  key: ValueKey(
                                    'direct-cat-$_selectedCategoryId',
                                  ),
                                  initialValue: _selectedCategoryId,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                    labelText: 'بند المصروف *',
                                    hintText: 'اختر بند المصروف (إلزامي)...',
                                  ),
                                  items: _buildCategoryDropdownItems(
                                    ensureIncludedId: _selectedCategoryId,
                                  ),
                                  onChanged: _submitting
                                      ? null
                                      : (v) => setState(() {
                                          _selectedCategoryId = v;
                                          _error = null;
                                        }),
                                  validator: (v) => v == null
                                      ? 'يرجى اختيار بند المصروف'
                                      : null,
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton.outlined(
                                tooltip: 'إضافة بند مصروف جديد',
                                onPressed: _submitting
                                    ? null
                                    : _onQuickAddCategory,
                                icon: const Icon(Icons.add),
                              ),
                            ],
                          ),
                      ] else ...[
                        if (widget.projectContractors.isEmpty)
                          const ErrorBanner(
                            message: 'لا يوجد مقاولون لديهم حساب اتفاق مفتوح على هذا المشروع. افتح حساب مقاول للمشروع من شاشة المقاولين أولًا.',
                          )
                        else ...[
                          DropdownButtonFormField<int>(
                            initialValue: _selectedContractorAccountId,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'حساب المقاول على المشروع *',
                            ),
                            items: widget.projectContractors
                                .map(
                                  (c) => DropdownMenuItem<int>(
                                    value: c.accountId,
                                    child: Text(
                                      '${c.contractorName} — ${c.expenseCategoryName != null ? "[${c.expenseCategoryName}] " : ""}${c.workDescription} (اتفاق: ${AppFormatters.formatMoney(c.currentAgreedAmount)})',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: _submitting
                                ? null
                                : (v) {
                                    ContractorAccountStatement? nextStmt;
                                    for (final c in widget.projectContractors) {
                                      if (c.accountId == v) {
                                        nextStmt = c;
                                        break;
                                      }
                                    }
                                    setState(() {
                                      _selectedContractorAccountId = v;
                                      _contractorCategoryId =
                                          nextStmt?.expenseCategoryId;
                                      _error = null;
                                    });
                                  },
                            validator: (v) =>
                                v == null ? 'يرجى اختيار حساب المقاول' : null,
                          ),
                          const SizedBox(height: 12),
                          if (contractorCatItems.isEmpty)
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const ErrorBanner(
                                  message: 'حساب المقاول غير مرتبط ببند مصروف ولا توجد بنود نشطة. يرجى إضافة بند مصروف أولًا.',
                                ),
                                const SizedBox(height: 8),
                                Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: OutlinedButton.icon(
                                    onPressed: _submitting
                                        ? null
                                        : _onQuickAddCategory,
                                    icon: const Icon(Icons.add, size: 18),
                                    label: const Text('إضافة بند مصروف جديد'),
                                  ),
                                ),
                              ],
                            )
                          else
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: DropdownButtonFormField<int>(
                                    key: ValueKey(
                                      'contractor-cat-$_selectedContractorAccountId-$_contractorCategoryId',
                                    ),
                                    initialValue: _contractorCategoryId,
                                    isExpanded: true,
                                    decoration: InputDecoration(
                                      labelText: 'بند المصروف للعمل المنفذ *',
                                      hintText: 'اختر بند المصروف (إلزامي)...',
                                      helperText: derivedFromContractor
                                          ? 'مُشتق تلقائيًا من بند عقد المقاول (${selectedContractor?.expenseCategoryName ?? "بند محدد"})'
                                          : (selectedContractor != null &&
                                                    selectedContractor
                                                            .expenseCategoryId ==
                                                        null
                                                ? 'حساب المقاول غير مرتبط ببند افتراضي — يجب اختيار البند'
                                                : null),
                                      helperMaxLines: 2,
                                    ),
                                    items: contractorCatItems,
                                    onChanged: _submitting
                                        ? null
                                        : (v) => setState(() {
                                            _contractorCategoryId = v;
                                            _error = null;
                                          }),
                                    validator: (v) => v == null
                                        ? 'يرجى اختيار بند المصروف المرتبط بعمل المقاول'
                                        : null,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                IconButton.outlined(
                                  tooltip: 'إضافة بند مصروف جديد',
                                  onPressed: _submitting
                                      ? null
                                      : _onQuickAddCategory,
                                  icon: const Icon(Icons.add),
                                ),
                              ],
                            ),
                        ],
                      ],
                      const SizedBox(height: 12),
                      Builder(
                        builder: (context) {
                          final isNarrow =
                              MediaQuery.sizeOf(context).width < 460;
                          final amountField = TextFormField(
                            controller: _amountController,
                            enabled: !_submitting,
                            textDirection: TextDirection.ltr,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'قيمة التكلفة المثبتة *',
                              hintText: '0.00',
                            ),
                            validator: validatePositiveMoneyString,
                          );
                          final dateField = DateField(
                            label: 'تاريخ الإثبات *',
                            value: _effectiveDate,
                            enabled: !_submitting,
                            onChanged: (v) {
                              if (v != null) setState(() => _effectiveDate = v);
                            },
                          );
                          if (isNarrow) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                amountField,
                                const SizedBox(height: 12),
                                dateField,
                              ],
                            );
                          }
                          return Row(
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
                        controller: _refController,
                        enabled: !_submitting,
                        decoration: const InputDecoration(
                          labelText:
                              'رقم المرجع / الفاتورة / المستخلص (اختياري)',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _descController,
                        enabled: !_submitting,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'البيان / الوصف (اختياري)',
                        ),
                      ),
                    ],
                  ),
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
                  : const Text('إثبات التكلفة'),
            ),
          ],
        ),
      ),
    );
  }
}
