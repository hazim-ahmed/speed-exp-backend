import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../models/models.dart';
import '../../services/disbursement_order_api.dart';
import '../../services/services.dart';
import '../../widgets/widgets.dart';

class DisbursementOrdersScreen extends StatefulWidget {
  const DisbursementOrdersScreen({
    super.key,
    required this.apiService,
    this.currentUser,
  });

  final ApiService apiService;
  final UserModel? currentUser;

  @override
  State<DisbursementOrdersScreen> createState() =>
      _DisbursementOrdersScreenState();
}

class _DisbursementOrdersScreenState extends State<DisbursementOrdersScreen> {
  bool _isLoading = true;
  String? _errorMessage;
  String? _statusFilter;
  final TextEditingController _searchCtrl = TextEditingController();
  int _requestSeq = 0;

  List<DisbursementOrderModel> _orders = const [];
  List<ProjectModel> _projects = const [];
  List<ExpenseCategoryModel> _categories = const [];
  List<BankAccountModel> _bankAccounts = const [];

  bool get _canCreateOrder =>
      widget.currentUser?.canWriteDisbursementOrders ?? false;
  bool get _canPayOrReject =>
      (widget.currentUser?.isAdmin ?? false) ||
      (widget.currentUser?.isTreasury ?? false);

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    await Future.wait([_loadReferenceData(), _loadOrders()]);
  }

  Future<void> _loadReferenceData() async {
    final canReadBanks = _canPayOrReject;
    final results = await Future.wait([
      widget.apiService.listProjects().catchError((_) => <ProjectModel>[]),
      widget.apiService.listExpenseCategories().catchError(
        (_) => <ExpenseCategoryModel>[],
      ),
      canReadBanks
          ? widget.apiService.listBankAccounts().catchError(
              (_) => <BankAccountModel>[],
            )
          : Future.value(<BankAccountModel>[]),
    ]);
    if (!mounted) return;
    setState(() {
      _projects = results[0] as List<ProjectModel>;
      _categories = results[1] as List<ExpenseCategoryModel>;
      _bankAccounts = results[2] as List<BankAccountModel>;
    });
  }

  Future<void> _loadOrders() async {
    final seq = ++_requestSeq;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final list = await widget.apiService.listDisbursementOrders(
        status: _statusFilter,
        q: _searchCtrl.text.trim(),
      );
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _orders = list;
        _isLoading = false;
      });
    } on ApiException catch (e) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _errorMessage = e.message;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _errorMessage = 'تعذر تحميل أوامر الصرف. يرجى المحاولة لاحقًا.';
        _isLoading = false;
      });
    }
  }

  Future<void> _openCreateDialog() async {
    final created = await showDialog<DisbursementOrderModel>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CreateDisbursementOrderDialog(
        apiService: widget.apiService,
        projects: _projects,
        categories: _categories,
      ),
    );
    if (created != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم إصدار أمر الصرف ${created.orderNo} بنجاح')),
      );
      await _loadOrders();
    }
  }

  Future<void> _openPayDialog(DisbursementOrderModel selected) async {
    final DisbursementOrderModel order;
    try {
      order = await widget.apiService.getDisbursementOrder(selected.id);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تحديث التفاصيل. أعد المحاولة.')),
        );
      }
      return;
    }
    if (!mounted) return;
    final paid = await showDialog<DisbursementOrderModel>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PayDisbursementOrderDialog(
        apiService: widget.apiService,
        order: order,
        bankAccounts: _bankAccounts,
      ),
    );
    if (paid != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم صرف أمر الصرف ${paid.orderNo} بنجاح')),
      );
      await _loadOrders();
    }
  }

  Future<void> _openRejectDialog(DisbursementOrderModel order) async {
    final reasonCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => KeyboardDialogScope(
        onSubmit: () {
          if (reasonCtrl.text.trim().length >= 2) Navigator.of(ctx).pop(true);
        },
        onCancel: () => Navigator.of(ctx).pop(false),
        child: AlertDialog(
          title: Text(
            'رفض أمر الصرف ${order.orderNo}',
            style: AppTypography.code(fontSize: 17),
          ),
          content: TextField(
            controller: reasonCtrl,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'سبب الرفض',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.negativeColor,
              ),
              onPressed: () {
                if (reasonCtrl.text.trim().length < 2) return;
                Navigator.of(ctx).pop(true);
              },
              child: const Text('تأكيد الرفض'),
            ),
          ],
        ),
      ),
    );
    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (confirmed != true || reason.isEmpty || !mounted) return;

    try {
      await widget.apiService.rejectDisbursementOrder(order.id, reason: reason);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم رفض أمر الصرف ${order.orderNo}')),
      );
      await _loadOrders();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تعذر رفض أمر الصرف.')));
    }
  }

  Future<void> _confirmCancel(DisbursementOrderModel order) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إلغاء أمر الصرف'),
        content: Text('هل تريد إلغاء أمر الصرف ${order.orderNo}؟'),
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
      await widget.apiService.cancelDisbursementOrder(order.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم إلغاء أمر الصرف ${order.orderNo}')),
      );
      await _loadOrders();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تعذر إلغاء أمر الصرف.')));
    }
  }

  Color _statusColor(DisbursementOrderModel order) {
    if (order.isPaid) return AppTheme.positiveColor;
    if (order.isPartiallyPaid) return AppTheme.infoColor;
    if (order.isRejected || order.isCancelled) return AppTheme.negativeColor;
    return AppTheme.warningColor;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surfaceBg,
      body: RefreshIndicator(
        onRefresh: _loadOrders,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 12,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'أوامر الصرف',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'إصدار أوامر صرف لأي شخص أو مستفيد ومتابعة صرفها من الإدارة والصندوق',
                      style: TextStyle(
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
                    OutlinedButton.icon(
                      onPressed: _isLoading ? null : _loadOrders,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('تحديث'),
                    ),
                    if (_canCreateOrder)
                      FilledButton.icon(
                        onPressed: _openCreateDialog,
                        icon: const Icon(Icons.add_card_rounded, size: 18),
                        label: const Text('أمر صرف جديد'),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _searchCtrl,
              onSubmitted: (_) => _loadOrders(),
              decoration: InputDecoration(
                labelText: 'بحث في أوامر الصرف',
                hintText: 'رقم الأمر، اسم المستفيد، أو البيان...',
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.send_rounded, size: 18),
                  onPressed: _loadOrders,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in <String?, String>{
                  null: 'الكل',
                  'issued': 'صادر',
                  'partially_paid': 'مصروف جزئياً',
                  'paid': 'مصروف بالكامل',
                  'rejected': 'مرفوض',
                  'cancelled': 'ملغي',
                }.entries)
                  ChoiceChip(
                    label: Text(entry.value),
                    selected: _statusFilter == entry.key,
                    onSelected: (_) {
                      setState(() => _statusFilter = entry.key);
                      _loadOrders();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (_errorMessage != null) ...[
              ErrorBanner(message: _errorMessage!, onRetry: _loadOrders),
              const SizedBox(height: 12),
            ],
            if (_isLoading)
              const LoadingView(message: 'جاري تحميل أوامر الصرف...')
            else if (_orders.isEmpty)
              EmptyState(
                icon: Icons.payments_outlined,
                title: 'لا توجد أوامر صرف',
                subtitle: _canCreateOrder
                    ? 'اضغط على "أمر صرف جديد" لإصدار أمر صرف لشخص معين.'
                    : 'ستظهر هنا أوامر الصرف الصادرة.',
                action: _canCreateOrder
                    ? FilledButton.icon(
                        onPressed: _openCreateDialog,
                        icon: const Icon(Icons.add),
                        label: const Text('إنشاء أمر صرف'),
                      )
                    : null,
              )
            else
              for (final order in _orders) ...[
                _buildOrderCard(order),
                const SizedBox(height: 12),
              ],
          ],
        ),
      ),
    );
  }

  Widget _buildOrderCard(DisbursementOrderModel order) {
    final color = _statusColor(order);
    final isCreator =
        widget.currentUser != null &&
        order.createdByUserId == widget.currentUser!.id;
    final canCancel =
        order.isIssued &&
        order.paidAmountNum == 0 &&
        (_canPayOrReject || isCreator);
    final canReject =
        order.isIssued && order.paidAmountNum == 0 && _canPayOrReject;
    final canPay = (order.isIssued || order.isPartiallyPaid) && _canPayOrReject;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      order.orderNo,
                      style: AppTypography.code(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: color.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        order.statusLabel,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  'التاريخ: ${order.orderDate}',
                  style: AppTypography.tabular(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.person_outline,
                      size: 16,
                      color: AppTheme.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'المستفيد: ${order.beneficiaryName}${order.beneficiaryPhone != null ? ' (${order.beneficiaryPhone})' : ''}',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.apartment_outlined,
                      size: 16,
                      color: AppTheme.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      order.projectDisplayName,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ],
                ),
                if (order.expenseCategoryName != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.category_outlined,
                        size: 16,
                        color: AppTheme.textSecondary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        order.expenseCategoryName!,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.surfaceBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    order.purposeSummary,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 16,
                    runSpacing: 6,
                    children: [
                      Text(
                        'المبلغ المطلوب: ${AppFormatters.formatMoney(order.amount)}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                      Text(
                        'المصروف: ${AppFormatters.formatMoney(order.paidAmount)}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.positiveColor,
                        ),
                      ),
                      Text(
                        'المتبقي: ${AppFormatters.formatMoney(order.remainingAmount)}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.warningColor,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (order.creatorName != null || order.paidVoucherNo != null) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 14,
                runSpacing: 4,
                children: [
                  if (order.creatorName != null)
                    Text(
                      'صدر بواسطة: ${order.creatorName}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  if (order.paidVoucherNo != null)
                    Text(
                      'سند الصرف: ${order.paidVoucherNo}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.positiveColor,
                      ),
                    ),
                ],
              ),
            ],
            if (order.notes != null && order.notes!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'ملاحظات: ${order.notes}',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
            if (order.rejectReason != null &&
                order.rejectReason!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'السبب: ${order.rejectReason}',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.negativeColor,
                ),
              ),
            ],
            if (canPay || canReject || canCancel) ...[
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (canCancel)
                    TextButton.icon(
                      onPressed: () => _confirmCancel(order),
                      style: TextButton.styleFrom(
                        foregroundColor: AppTheme.negativeColor,
                      ),
                      icon: const Icon(Icons.cancel_outlined, size: 17),
                      label: const Text('إلغاء'),
                    ),
                  if (canReject)
                    OutlinedButton.icon(
                      onPressed: () => _openRejectDialog(order),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.negativeColor,
                        side: BorderSide(
                          color: AppTheme.negativeColor.withValues(alpha: 0.45),
                        ),
                      ),
                      icon: const Icon(Icons.block_outlined, size: 17),
                      label: const Text('رفض'),
                    ),
                  if (canPay)
                    FilledButton.icon(
                      onPressed: () => _openPayDialog(order),
                      icon: const Icon(Icons.payments_outlined, size: 17),
                      label: const Text('صرف المبلغ'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CreateDisbursementOrderDialog extends StatefulWidget {
  const _CreateDisbursementOrderDialog({
    required this.apiService,
    required this.projects,
    required this.categories,
  });

  final ApiService apiService;
  final List<ProjectModel> projects;
  final List<ExpenseCategoryModel> categories;

  @override
  State<_CreateDisbursementOrderDialog> createState() =>
      _CreateDisbursementOrderDialogState();
}

class _CreateDisbursementOrderDialogState
    extends State<_CreateDisbursementOrderDialog> {
  final _formKey = GlobalKey<FormState>();
  final _beneficiaryCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _purposeCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  String _orderDate = AppFormatters.todayIso();
  int? _projectId;
  int? _categoryId;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _beneficiaryCtrl.dispose();
    _phoneCtrl.dispose();
    _amountCtrl.dispose();
    _purposeCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final created = await widget.apiService.createDisbursementOrder(
        beneficiaryName: _beneficiaryCtrl.text,
        beneficiaryPhone: _phoneCtrl.text,
        projectId: _projectId,
        expenseCategoryId: _categoryId,
        orderDate: _orderDate,
        amount: _amountCtrl.text,
        purposeSummary: _purposeCtrl.text,
        notes: _notesCtrl.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop(created);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _submitting = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'تعذر إنشاء أمر الصرف.';
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardDialogScope(
      onSubmit: _submit,
      onCancel: () => Navigator.of(context).pop(),
      isSubmitting: _submitting,
      child: AlertDialog(
        title: const Text('أمر صرف جديد'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ActiveCompanyBanner(
                    client: widget.apiService.client,
                    compact: true,
                  ),
                  const SizedBox(height: 10),
                  if (_error != null) ...[
                    ErrorBanner(message: _error!),
                    const SizedBox(height: 10),
                  ],
                  TextFormField(
                    controller: _beneficiaryCtrl,
                    decoration: const InputDecoration(
                      labelText: 'اسم المستفيد / الشخص المصروف له *',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => v == null || v.trim().length < 2
                        ? 'اسم المستفيد مطلوب'
                        : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _phoneCtrl,
                    decoration: const InputDecoration(
                      labelText: 'رقم الهاتف (اختياري)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'المبلغ المطلوب *',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) {
                      final parsed = double.tryParse((v ?? '').trim());
                      if (parsed == null || parsed <= 0) {
                        return 'أدخل مبلغاً صحيحاً أكبر من صفر';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 10),
                  DateField(
                    label: 'تاريخ أمر الصرف',
                    value: _orderDate,
                    onChanged: (d) {
                      if (d != null && d.isNotEmpty) {
                        setState(() => _orderDate = d);
                      }
                    },
                  ),
                  if (widget.projects.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    DropdownButtonFormField<int?>(
                      isExpanded: true,
                      initialValue: _projectId,
                      decoration: const InputDecoration(
                        labelText: 'المشروع (اختياري)',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('مصروف عام (بدون مشروع)'),
                        ),
                        for (final p in widget.projects)
                          DropdownMenuItem<int?>(
                            value: p.id,
                            child: Text(
                              p.displayName,
                              style: AppTypography.code(),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() => _projectId = v),
                    ),
                  ],
                  if (_projectId != null || widget.categories.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    DropdownButtonFormField<int?>(
                      isExpanded: true,
                      initialValue: _categoryId,
                      decoration: InputDecoration(
                        labelText: _projectId == null
                            ? 'بند المصروف (اختياري)'
                            : 'بند المصروف *',
                        border: const OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('بدون بند محدد'),
                        ),
                        for (final c in widget.categories)
                          DropdownMenuItem<int?>(
                            value: c.id,
                            child: Text(c.name),
                          ),
                      ],
                      onChanged: (v) => setState(() => _categoryId = v),
                      validator: (v) => _projectId != null && v == null
                          ? 'يرجى اختيار بند المصروف للمشروع'
                          : null,
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _purposeCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'بيان الصرف / السبب *',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => v == null || v.trim().length < 2
                        ? 'بيان الصرف مطلوب'
                        : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _notesCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'ملاحظات إضافية (اختياري)',
                      border: OutlineInputBorder(),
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
            onPressed: _submitting ? null : _submit,
            child: Text(_submitting ? 'جاري الحفظ...' : 'إصدار أمر الصرف'),
          ),
        ],
      ),
    );
  }
}

class _PayDisbursementOrderDialog extends StatefulWidget {
  const _PayDisbursementOrderDialog({
    required this.apiService,
    required this.order,
    required this.bankAccounts,
  });

  final ApiService apiService;
  final DisbursementOrderModel order;
  final List<BankAccountModel> bankAccounts;

  @override
  State<_PayDisbursementOrderDialog> createState() =>
      _PayDisbursementOrderDialogState();
}

class _PayDisbursementOrderDialogState
    extends State<_PayDisbursementOrderDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountCtrl;
  PickedAttachmentData? _proof;
  final _bankRefCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  String _paymentMethod = 'cash';
  int? _bankAccountId;
  String _voucherDate = AppFormatters.todayIso();
  late final String _idempotencyKey;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _idempotencyKey =
        'dsb-pay-${widget.order.id}-${DateTime.now().microsecondsSinceEpoch}';
    _amountCtrl = TextEditingController(text: widget.order.remainingAmount);
    if (widget.bankAccounts.isNotEmpty) {
      _bankAccountId = widget.bankAccounts.first.id;
    }
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _bankRefCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!_formKey.currentState!.validate()) return;
    if (_paymentMethod == 'bank_transfer' && _proof == null) {
      setState(() => _error = 'أرفق إثبات التحويل البنكي');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final updated = await widget.apiService.payDisbursementOrder(
        widget.order.id,
        amount: _amountCtrl.text,
        paymentMethod: _paymentMethod,
        voucherDate: _voucherDate,
        bankAccountId: _paymentMethod == 'bank_transfer'
            ? _bankAccountId
            : null,
        bankReference: _paymentMethod == 'bank_transfer'
            ? _bankRefCtrl.text
            : null,
        notes: _notesCtrl.text,
        proof: _paymentMethod == 'bank_transfer' ? _proof : null,
        idempotencyKey: _idempotencyKey,
      );
      if (!mounted) return;
      Navigator.of(context).pop(updated);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _submitting = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'تعذر تنفيذ الصرف.';
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardDialogScope(
      onSubmit: _submit,
      onCancel: () => Navigator.of(context).pop(),
      isSubmitting: _submitting,
      child: AlertDialog(
        title: Text(
          'صرف أمر الصرف ${widget.order.orderNo}',
          style: AppTypography.code(fontSize: 17),
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ActiveCompanyBanner(
                    client: widget.apiService.client,
                    compact: true,
                  ),
                  const SizedBox(height: 10),
                  if (_error != null) ...[
                    ErrorBanner(message: _error!),
                    const SizedBox(height: 10),
                  ],
                  Text(
                    'المستفيد: ${widget.order.beneficiaryName}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText:
                          'المبلغ المصروف (المتبقي ${widget.order.remainingAmount}) *',
                      border: const OutlineInputBorder(),
                    ),
                    validator: (v) {
                      final parsed = double.tryParse((v ?? '').trim());
                      if (parsed == null || parsed <= 0) {
                        return 'أدخل مبلغاً صحيحاً';
                      }
                      if (parsed > widget.order.remainingAmountNum + 0.001) {
                        return 'المبلغ يتجاوز المتبقي';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _paymentMethod,
                    decoration: const InputDecoration(
                      labelText: 'طريقة الصرف',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'cash',
                        child: Text('نقداً من العهدة'),
                      ),
                      DropdownMenuItem(
                        value: 'bank_transfer',
                        child: Text('تحويل بنكي'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _paymentMethod = v);
                    },
                  ),
                  if (_paymentMethod == 'bank_transfer') ...[
                    const SizedBox(height: 10),
                    DropdownButtonFormField<int>(
                      isExpanded: true,
                      initialValue: _bankAccountId,
                      decoration: const InputDecoration(
                        labelText: 'الحساب البنكي *',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final b in widget.bankAccounts)
                          DropdownMenuItem(
                            value: b.id,
                            child: Text(b.displayName),
                          ),
                      ],
                      validator: (v) =>
                          _paymentMethod == 'bank_transfer' && v == null
                          ? 'اختر الحساب البنكي'
                          : null,
                      onChanged: (v) => setState(() => _bankAccountId = v),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _bankRefCtrl,
                      style: AppTypography.code(),
                      maxLength: 120,
                      validator: (v) =>
                          (v ?? '').trim().isEmpty ? 'أدخل مرجع التحويل' : null,
                      decoration: const InputDecoration(
                        labelText: 'مرجع التحويل',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    WebAttachmentDropZone(
                      label: 'إثبات التحويل البنكي',
                      isRequired: true,
                      enabled: !_submitting,
                      selectedFile: _proof,
                      onChanged: (file) => setState(() => _proof = file),
                    ),
                  ],
                  const SizedBox(height: 10),
                  DateField(
                    label: 'تاريخ الصرف',
                    value: _voucherDate,
                    onChanged: (d) {
                      if (d != null && d.isNotEmpty) {
                        setState(() => _voucherDate = d);
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _notesCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'ملاحظات السند (اختياري)',
                      border: OutlineInputBorder(),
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
            onPressed: _submitting ? null : _submit,
            child: Text(_submitting ? 'جاري الصرف...' : 'تأكيد الصرف'),
          ),
        ],
      ),
    );
  }
}
