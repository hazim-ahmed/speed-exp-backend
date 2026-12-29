import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../../core/core.dart';
import '../../models/models.dart';
import '../../services/local_pdf_service.dart';
import '../../services/services.dart';
import '../../widgets/widgets.dart';
import '../projects/project_dialogs.dart';

Future<ContractorModel?> showContractorFormDialog(
  BuildContext context, {
  required ApiService apiService,
  ContractorModel? existing,
}) {
  return showDialog<ContractorModel>(
    context: context,
    barrierDismissible: false,
    builder: (_) =>
        _ContractorFormDialog(apiService: apiService, existing: existing),
  );
}

class _ContractorFormDialog extends StatefulWidget {
  const _ContractorFormDialog({required this.apiService, this.existing});

  final ApiService apiService;
  final ContractorModel? existing;

  @override
  State<_ContractorFormDialog> createState() => _ContractorFormDialogState();
}

class _ContractorFormDialogState extends State<_ContractorFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _refController;
  late bool _isActive;
  bool _submitting = false;
  String? _error;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.existing?.name ?? '');
    _phoneController = TextEditingController(
      text: widget.existing?.phone ?? '',
    );
    _refController = TextEditingController(
      text: widget.existing?.referenceNo ?? '',
    );
    _isActive = widget.existing?.isActive ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _refController.dispose();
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
          ? await widget.apiService.updateContractor(
              widget.existing!.id,
              name: _nameController.text.trim(),
              phone: _phoneController.text.trim(),
              referenceNo: _refController.text.trim(),
              isActive: _isActive,
            )
          : await widget.apiService.createContractor(
              name: _nameController.text.trim(),
              phone: _phoneController.text.trim().isEmpty
                  ? null
                  : _phoneController.text.trim(),
              referenceNo: _refController.text.trim().isEmpty
                  ? null
                  : _refController.text.trim(),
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
        title: Text(_isEdit ? 'تعديل بيانات المقاول' : 'إضافة مقاول جديد'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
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
                      labelText: 'اسم المقاول *',
                      hintText: 'مثال: علي حميد',
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'يرجى إدخال اسم المقاول'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _phoneController,
                    enabled: !_submitting,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                      labelText: 'رقم الجوال (اختياري)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _refController,
                    enabled: !_submitting,
                    decoration: const InputDecoration(
                      labelText: 'الرقم المرجعي / السجل (اختياري)',
                    ),
                  ),
                  if (_isEdit) ...[
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('حالة المقاول نشط'),
                      value: _isActive,
                      onChanged: _submitting
                          ? null
                          : (v) => setState(() => _isActive = v),
                    ),
                  ],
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
                : Text(_isEdit ? 'حفظ التعديلات' : 'إضافة المقاول'),
          ),
        ],
      ),
    );
  }
}

Future<ContractorProjectAccountModel?> showCreateContractorAccountDialog(
  BuildContext context, {
  required ApiService apiService,
  required ContractorModel contractor,
  required List<ProjectModel> projects,
  List<ExpenseCategoryModel> expenseCategories = const [],
}) {
  return showDialog<ContractorProjectAccountModel>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _CreateContractorAccountDialog(
      apiService: apiService,
      contractor: contractor,
      projects: projects,
      initialCategories: expenseCategories,
    ),
  );
}

class _CreateContractorAccountDialog extends StatefulWidget {
  const _CreateContractorAccountDialog({
    required this.apiService,
    required this.contractor,
    required this.projects,
    required this.initialCategories,
  });

  final ApiService apiService;
  final ContractorModel contractor;
  final List<ProjectModel> projects;
  final List<ExpenseCategoryModel> initialCategories;

  @override
  State<_CreateContractorAccountDialog> createState() =>
      _CreateContractorAccountDialogState();
}

class _CreateContractorAccountDialogState
    extends State<_CreateContractorAccountDialog> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _openingPaidController = TextEditingController();
  final _workDescController = TextEditingController();
  final _refController = TextEditingController();

  late List<ExpenseCategoryModel> _categories;
  int? _selectedProjectId;
  int? _selectedCategoryId;
  String _agreementMode = 'fixed';
  String _agreedOn = AppFormatters.todayIso();
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _categories = List<ExpenseCategoryModel>.from(widget.initialCategories);
    _selectedCategoryId = _categories.where((c) => c.isActive).firstOrNull?.id;
    if (widget.projects.isNotEmpty) {
      _selectedProjectId = widget.projects.first.id;
    }
    if (_categories.isEmpty) {
      _reloadCategories();
    }
  }

  Future<void> _reloadCategories() async {
    try {
      final list = await widget.apiService.listExpenseCategories();
      if (!mounted) return;
      setState(() {
        _categories = list;
        _selectedCategoryId ??= list.where((c) => c.isActive).firstOrNull?.id;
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
        _selectedCategoryId = created.id;
      });
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _openingPaidController.dispose();
    _workDescController.dispose();
    _refController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !(_formKey.currentState?.validate() ?? false)) return;
    if (_selectedProjectId == null) {
      setState(() => _error = 'يرجى اختيار المشروع');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final openingPaid = _openingPaidController.text.trim();
      final account = await widget.apiService.createContractorAccount(
        contractorId: widget.contractor.id,
        projectId: _selectedProjectId!,
        expenseCategoryId: _selectedCategoryId,
        agreementMode: _agreementMode,
        originalAgreedAmount: _agreementMode == 'open'
            ? '0.00'
            : _amountController.text.trim(),
        openingPaidAmount: openingPaid.isEmpty ? null : openingPaid,
        agreedOn: _agreedOn,
        workDescription: _workDescController.text.trim(),
        agreementReference: _refController.text.trim().isEmpty
            ? null
            : _refController.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(account);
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
      onSubmit: widget.projects.isEmpty ? null : _submit,
      onCancel: () => Navigator.of(context).pop(),
      child: Focus(
        autofocus: true,
        skipTraversal: true,
        child: AlertDialog(
          title: const Text('فتح حساب مشروع جديد للمقاول'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: SingleChildScrollView(
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ActiveCompanyBanner(
                      client: widget.apiService.client,
                      actionLabel: 'بطاقة المقاول مشتركة بين الشركات، أما هذا الحساب المالي فيخص الشركة النشطة فقط',
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'المقاول: ${widget.contractor.name}',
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
                    if (widget.projects.isEmpty)
                      const ErrorBanner(
                        message: 'لا توجد مشاريع مسجلة. يرجى إنشاء مشروع أولًا من شاشة المشاريع.',
                      )
                    else
                      DropdownButtonFormField<int>(
                        initialValue: _selectedProjectId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'المشروع *',
                        ),
                        items: widget.projects
                            .map(
                              (p) => DropdownMenuItem<int>(
                                value: p.id,
                                child: Text(p.displayName),
                              ),
                            )
                            .toList(),
                        onChanged: _submitting
                            ? null
                            : (v) => setState(() => _selectedProjectId = v),
                        validator: (v) =>
                            v == null ? 'يرجى اختيار المشروع' : null,
                      ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<int?>(
                            initialValue:
                                _categories.any(
                                  (c) => c.id == _selectedCategoryId,
                                )
                                ? _selectedCategoryId
                                : null,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'بند المصروف / تصنيف الأعمال *',
                              helperText: 'اختر البند لفتح أكثر من عقد منفصل لنفس المقاول في المشروع',
                            ),
                            items: [
                              ..._categories
                                  .where((c) => c.isActive)
                                  .map(
                                    (c) => DropdownMenuItem<int?>(
                                      value: c.id,
                                      child: Text(
                                        c.name,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                            ],
                            onChanged: _submitting
                                ? null
                                : (v) =>
                                      setState(() => _selectedCategoryId = v),
                            validator: (v) =>
                                v == null ? 'يرجى اختيار بند المصروف' : null,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: IconButton.outlined(
                            tooltip: 'إضافة بند جديد',
                            onPressed: _submitting ? null : _onQuickAddCategory,
                            icon: const Icon(Icons.add_rounded),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment<String>(
                          value: 'fixed',
                          label: Text('اتفاق بمبلغ محدد'),
                          icon: Icon(Icons.assignment_outlined, size: 18),
                        ),
                        ButtonSegment<String>(
                          value: 'open',
                          label: Text('بدون اتفاق (حساب مفتوح)'),
                          icon: Icon(Icons.all_inclusive_rounded, size: 18),
                        ),
                      ],
                      selected: {_agreementMode},
                      onSelectionChanged: _submitting
                          ? null
                          : (selection) {
                              final next = selection.first;
                              setState(() {
                                _agreementMode = next;
                                if (next == 'open') {
                                  _amountController.clear();
                                }
                              });
                            },
                    ),
                    const SizedBox(height: 12),
                    Builder(
                      builder: (context) {
                        final isNarrow = MediaQuery.sizeOf(context).width < 480;
                        final dateField = DateField(
                          label: 'تاريخ الاتفاق *',
                          value: _agreedOn,
                          enabled: !_submitting,
                          onChanged: (v) {
                            if (v != null) setState(() => _agreedOn = v);
                          },
                        );
                        if (_agreementMode == 'open') {
                          return dateField;
                        }
                        final amountField = TextFormField(
                          controller: _amountController,
                          enabled: !_submitting,
                          textDirection: TextDirection.ltr,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'قيمة الاتفاق الأصلي *',
                            hintText: '0.00',
                          ),
                          validator: validatePositiveMoneyString,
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
                      controller: _workDescController,
                      enabled: !_submitting,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'وصف الأعمال المتفق عليها *',
                        hintText: 'مثال: أعمال لياسة ودهانات للدور الأرضي',
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'يرجى إدخال وصف الأعمال'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _openingPaidController,
                      enabled: !_submitting,
                      textDirection: TextDirection.ltr,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'المدفوع السابق قبل النظام (اختياري)',
                        hintText: '0.00',
                        helperText: 'يُخصم من المتبقي في العقد دون التأثير على رصيد العهدة الحالية',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _refController,
                      enabled: !_submitting,
                      decoration: const InputDecoration(
                        labelText: 'رقم العقد / مرجع الاتفاق (اختياري)',
                      ),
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
              onPressed: _submitting || widget.projects.isEmpty
                  ? null
                  : _submit,
              child: _submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('فتح الحساب'),
            ),
          ],
        ),
      ),
    );
  }
}

Future<AdjustmentResult?> showContractorAdjustmentDialog(
  BuildContext context, {
  required ApiService apiService,
  required ContractorAccountStatement account,
}) {
  return showDialog<AdjustmentResult>(
    context: context,
    barrierDismissible: false,
    builder: (_) =>
        _ContractorAdjustmentDialog(apiService: apiService, account: account),
  );
}

class _ContractorAdjustmentDialog extends StatefulWidget {
  const _ContractorAdjustmentDialog({
    required this.apiService,
    required this.account,
  });

  final ApiService apiService;
  final ContractorAccountStatement account;

  @override
  State<_ContractorAdjustmentDialog> createState() =>
      _ContractorAdjustmentDialogState();
}

class _ContractorAdjustmentDialogState
    extends State<_ContractorAdjustmentDialog> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _reasonController = TextEditingController();
  String _adjustmentType = 'increase';
  String _effectiveDate = AppFormatters.todayIso();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _amountController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final result = await widget.apiService.addContractorAccountAdjustment(
        widget.account.accountId,
        adjustmentType: _adjustmentType,
        amount: _amountController.text.trim(),
        effectiveDate: _effectiveDate,
        reason: _reasonController.text.trim(),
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
      child: Focus(
        autofocus: true,
        skipTraversal: true,
        child: AlertDialog(
          title: const Text('تعديل قيمة اتفاق المقاول'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ActiveCompanyBanner(
                      client: widget.apiService.client,
                      actionLabel: 'الأمر التغييري يخص حساب المقاول لدى الشركة النشطة فقط',
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceBg,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppTheme.borderColor),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${widget.account.contractorName} — ${widget.account.costCenterCode} ${widget.account.projectName}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Text(
                                'الاتفاق الحالي: ',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                              MoneyText(
                                widget.account.currentAgreedAmount,
                                fontSize: 13,
                              ),
                            ],
                          ),
                        ],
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
                          value: 'increase',
                          label: Text(
                            'زيادة (+)',
                            overflow: TextOverflow.ellipsis,
                          ),
                          icon: Icon(Icons.add_circle_outline, size: 18),
                        ),
                        ButtonSegment(
                          value: 'decrease',
                          label: Text(
                            'تخفيض (-)',
                            overflow: TextOverflow.ellipsis,
                          ),
                          icon: Icon(Icons.remove_circle_outline, size: 18),
                        ),
                      ],
                      selected: {_adjustmentType},
                      onSelectionChanged: _submitting
                          ? null
                          : (s) => setState(() => _adjustmentType = s.first),
                    ),
                    const SizedBox(height: 12),
                    Builder(
                      builder: (context) {
                        final isNarrow = MediaQuery.sizeOf(context).width < 480;
                        final amountField = TextFormField(
                          controller: _amountController,
                          enabled: !_submitting,
                          textDirection: TextDirection.ltr,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'مبلغ التعديل *',
                            hintText: '0.00',
                          ),
                          validator: validatePositiveMoneyString,
                        );
                        final dateField = DateField(
                          label: 'تاريخ التعديل *',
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
                      controller: _reasonController,
                      enabled: !_submitting,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'سبب التعديل *',
                        hintText:
                            'مثال: أعمال إضافية معتمدة / خصم بنود غير منفذة',
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'يرجى إدخال سبب التعديل'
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
                  : const Text('اعتماد التعديل'),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showContractorAccountStatementDialog(
  BuildContext context, {
  required ApiService apiService,
  required ContractorAccountStatement initialStatement,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _ContractorAccountStatementDialog(
      apiService: apiService,
      initialStatement: initialStatement,
    ),
  );
}

class _ContractorAccountStatementDialog extends StatefulWidget {
  const _ContractorAccountStatementDialog({
    required this.apiService,
    required this.initialStatement,
  });

  final ApiService apiService;
  final ContractorAccountStatement initialStatement;

  @override
  State<_ContractorAccountStatementDialog> createState() =>
      _ContractorAccountStatementDialogState();
}

class _ContractorAccountStatementDialogState
    extends State<_ContractorAccountStatementDialog> {
  late ContractorAccountStatement _statement;
  String? _asOfDate;
  bool _loading = false;
  bool _exportingPdf = false;
  String? _error;
  String? _loadError;
  int _requestSeq = 0;

  @override
  void initState() {
    super.initState();
    _statement = widget.initialStatement;
    _refreshStatement();
  }

  Future<void> _refreshStatement() async {
    final seq = ++_requestSeq;
    setState(() {
      _loading = true;
      _error = null;
      _loadError = null;
    });
    try {
      final fresh = await widget.apiService.getContractorAccountStatement(
        _statement.accountId,
        asOfDate: _asOfDate,
      );
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _statement = fresh;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _loadError = AppErrorMessages.friendly(
          e,
          fallback: 'تعذر تحميل كشف الحساب.',
        );
        _loading = false;
      });
    }
  }

  Future<void> _exportPdf() async {
    if (_exportingPdf) return;
    setState(() {
      _exportingPdf = true;
      _error = null;
    });
    try {
      if (kIsWeb) {
        final html = await widget.apiService.downloadContractorAccountHtml(
          _statement.accountId,
          asOfDate: _asOfDate,
        );
        final printed = await WebFileHelper.printHtml(
          html,
          title: 'كشف حساب ${_statement.contractorName}',
        );
        if (printed) return;
      }
      final bytes = await LocalPdfService.generateContractorStatementPdf(
        _statement,
        asOfDate: _asOfDate,
      );
      if (!mounted) return;
      final name = 'contractor-account-${_statement.accountId}.pdf';
      if (kIsWeb) {
        WebFileHelper.openPdfBytes(bytes, filename: name);
      } else {
        await Printing.sharePdf(bytes: bytes, filename: name);
      }
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _error = AppErrorMessages.friendly(
          e,
          fallback: 'تعذر تصدير PDF لكشف الحساب.',
        ),
      );
    } finally {
      if (mounted) setState(() => _exportingPdf = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _statement;
    return KeyboardDialogScope(
      onCancel: () => Navigator.of(context).pop(),
      child: Focus(
        autofocus: true,
        skipTraversal: true,
        child: Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 20,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820, maxHeight: 740),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'كشف حساب المقاول: ${s.contractorName}',
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text.rich(
                              TextSpan(
                                text: 'المشروع: ',
                                children: [
                                  TextSpan(
                                    text: s.costCenterCode,
                                    style: AppTypography.code(
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                  TextSpan(
                                    text:
                                        ' - ${s.projectName} • ${s.workDescription}',
                                  ),
                                ],
                              ),
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'إغلاق',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 240),
                        child: DateField(
                          label: 'حتى تاريخ (اختياري)',
                          value: _asOfDate,
                          allowClear: true,
                          onChanged: (v) {
                            setState(() => _asOfDate = v);
                            _refreshStatement();
                          },
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: _loading ? null : _refreshStatement,
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text('تحديث الكشف'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed:
                            _loading || _exportingPdf || _loadError != null
                            ? null
                            : _exportPdf,
                        icon: _exportingPdf
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(
                                Icons.picture_as_pdf_outlined,
                                size: 18,
                              ),
                        label: Text(
                          _exportingPdf ? 'جاري التجهيز...' : 'مشاركة / PDF',
                        ),
                      ),
                      if (s.agreementReference != null &&
                          s.agreementReference!.isNotEmpty)
                        Chip(
                          label: Text('مرجع العقد: ${s.agreementReference}'),
                        ),
                      Chip(
                        label: Text(
                          'تاريخ الاتفاق: ${s.agreedOn}',
                          style: AppTypography.tabular(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_loading) const LinearProgressIndicator(minHeight: 3),
                if (_loadError != null || _error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: ErrorBanner(
                      message: _loadError != null
                          ? '$_loadError الأرقام المعروضة من آخر تحميل ناجح.'
                          : _error!,
                      onRetry: _refreshStatement,
                    ),
                  ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ActiveCompanyBanner(
                          client: widget.apiService.client,
                          actionLabel: 'بطاقة المقاول مشتركة بين الشركات، وهذا الكشف يخص حسابه لدى الشركة النشطة فقط',
                        ),
                        const SizedBox(height: 12),
                        _StatementGroupCard(
                          title: '1) ملخص الاتفاق والتعديلات',
                          rows: [
                            _StatementRow(
                              label: 'الاتفاق الأصلي',
                              amount: s.originalAgreedAmount,
                            ),
                            _StatementRow(
                              label: 'إجمالي الزيادات (+)',
                              amount: s.totalIncreases,
                              color: AppTheme.positiveColor,
                            ),
                            _StatementRow(
                              label: 'إجمالي التخفيضات (-)',
                              amount: s.totalDecreases,
                              color: AppTheme.negativeColor,
                            ),
                            _StatementRow(
                              label: 'الاتفاق الحالي المعتمد',
                              amount: s.currentAgreedAmount,
                              highlight: true,
                              color: AppTheme.primaryColor,
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        _StatementGroupCard(
                          title: '2) المدفوع فعليًا وتفصيل طرق الدفع',
                          rows: [
                            _StatementRow(
                              label: 'مدفوع نقدًا (عهدة)',
                              amount: s.paidCash,
                            ),
                            _StatementRow(
                              label: 'مدفوع تحويل بنكي',
                              amount: s.paidBankTransfer,
                            ),
                            _StatementRow(
                              label: 'شيكات مصروفة / مسوّاة',
                              amount: s.paidChequesCleared,
                            ),
                            _StatementRow(
                              label: 'مبالغ مسترجعة (-)',
                              amount: s.refundedAmount,
                              color: AppTheme.warningColor,
                            ),
                            _StatementRow(
                              label: 'صافي المدفوع فعليًا',
                              amount: s.netPaid,
                              highlight: true,
                              color: AppTheme.positiveColor,
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        _StatementGroupCard(
                          title:
                              '3) المتبقي من الاتفاق والالتزامات والعمل المنفذ',
                          rows: [
                            _StatementRow(
                              label: 'المتبقي من الاتفاق',
                              amount: s.remainingFromAgreement,
                              highlight: true,
                            ),
                            _StatementRow(
                              label: 'الشيكات المعلقة (صادرة / مسلّمة)',
                              amount: s.pendingCheques,
                              color: AppTheme.warningColor,
                            ),
                            _StatementRow(
                              label:
                                  'المتاح للدفع الآن (بعد خصم الشيكات المعلقة)',
                              amount: s.availableToPay,
                              color: AppTheme.infoColor,
                            ),
                            _StatementRow(
                              label: 'قيمة العمل المنفذ المثبت',
                              amount: s.executedWorkAmount,
                              color: AppTheme.primaryColor,
                            ),
                            _StatementRow(
                              label:
                                  'المستحق عن العمل المنفذ (المنفذ - المدفوع)',
                              amount: s.dueForExecutedWork,
                              highlight: true,
                              colorBySign: true,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      FilledButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('إغلاق'),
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

class _StatementGroupCard extends StatelessWidget {
  const _StatementGroupCard({required this.title, required this.rows});

  final String title;
  final List<_StatementRow> rows;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: title,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(),
            rows[i],
          ],
        ],
      ),
    );
  }
}

class _StatementRow extends StatelessWidget {
  const _StatementRow({
    required this.label,
    required this.amount,
    this.highlight = false,
    this.color,
    this.colorBySign = false,
  });

  final String label;
  final String amount;
  final bool highlight;
  final Color? color;
  final bool colorBySign;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      decoration: highlight
          ? BoxDecoration(
              color: AppTheme.surfaceBg,
              borderRadius: BorderRadius.circular(8),
            )
          : null,
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: highlight ? FontWeight.w800 : FontWeight.w500,
                fontSize: highlight ? 14 : 13.5,
                color: AppTheme.textPrimary,
              ),
            ),
          ),
          MoneyText(
            amount,
            color: color,
            colorBySign: colorBySign,
            fontWeight: highlight ? FontWeight.w800 : FontWeight.w600,
            fontSize: highlight ? 15 : 13.5,
          ),
        ],
      ),
    );
  }
}
