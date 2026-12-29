import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../models/models.dart';
import '../../services/offline_queue_service.dart';
import '../../services/order_api.dart';
import '../../services/services.dart';
import '../../widgets/widgets.dart';
import '../offline/offline_queue_dialog.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key, required this.apiService, this.currentUser});

  final ApiService apiService;
  final UserModel? currentUser;

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  bool _isLoading = true;
  bool _hasLoaded = false;
  int _requestSeq = 0;
  String? _errorMessage;
  String? _statusFilter;
  final TextEditingController _searchCtrl = TextEditingController();
  List<ContractorOrderModel> _orders = const [];
  List<ProjectModel> _projects = const [];
  List<ContractorModel> _contractors = const [];

  bool get _isContractor => widget.currentUser?.isContractor ?? false;
  bool get _isSupervisor => widget.currentUser?.isSupervisor ?? false;
  bool get _isGuard => widget.currentUser?.isGuard ?? false;
  bool get _isProcurement => widget.currentUser?.isProcurement ?? false;
  bool get _isAdminOrTreasury =>
      (widget.currentUser?.isAdmin ?? false) ||
      (widget.currentUser?.isTreasury ?? false);
  bool get _canCreateOrder => _isContractor || _isAdminOrTreasury;
  bool get _canReviewOrder => _isSupervisor || _isAdminOrTreasury;
  bool get _canDeliverOrder => _isGuard || _isSupervisor || _isAdminOrTreasury;
  bool get _canManageProcurement => _isProcurement || _isAdminOrTreasury;
  String? _procurementFilter;

  @override
  void initState() {
    super.initState();
    OfflineQueueService.forApi(widget.apiService).ensureLoaded();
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
    try {
      if (_isContractor) {
        final myProjects = await widget.apiService.listMyContractorProjects();
        if (!mounted) return;
        setState(() => _projects = myProjects);
      } else if (_isAdminOrTreasury) {
        final results = await Future.wait([
          widget.apiService.listProjects().catchError((_) => <ProjectModel>[]),
          widget.apiService.listContractors().catchError(
            (_) => <ContractorModel>[],
          ),
        ]);
        if (!mounted) return;
        setState(() {
          _projects = results[0] as List<ProjectModel>;
          _contractors = results[1] as List<ContractorModel>;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadOrders() async {
    final seq = ++_requestSeq;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final list = await widget.apiService.listOrders(
        status: _statusFilter,
        procurementStatus: _procurementFilter,
      );
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _orders = list;
        _isLoading = false;
        _hasLoaded = true;
      });
    } catch (e) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _errorMessage = AppErrorMessages.friendly(
          e,
          fallback: 'تعذر تحميل قائمة الطلبيات. يرجى المحاولة لاحقًا.',
        );
        _isLoading = false;
      });
    }
  }

  Future<void> _openCreateOrderDialog() async {
    if (_projects.isEmpty) {
      await _loadReferenceData();
    }
    if (!mounted) return;
    if (_isContractor && _projects.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('لا توجد مشاريع نشطة مرتبطة بحسابك حالياً.'),
        ),
      );
      return;
    }
    final created = await showDialog<ContractorOrderModel>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CreateOrderDialog(
        apiService: widget.apiService,
        isContractor: _isContractor,
        projects: _projects,
        contractors: _contractors,
      ),
    );
    if (created != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم إرسال الطلبية ${created.orderNo} بنجاح')),
      );
      await _loadOrders();
    }
  }

  Future<void> _quickApprove(ContractorOrderModel order) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد الموافقة على الطلبية'),
        content: Text(
          'هل تريد الموافقة على الطلبية ${order.orderNo} (${order.contractorName ?? ''}) لمشروع ${order.projectDisplayName}؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('تراجع'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('موافقة'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await widget.apiService.approveOrder(order.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تمت الموافقة على الطلبية ${order.orderNo}')),
      );
      await _loadOrders();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تعذر اعتماد الطلبية.')));
    }
  }

  Future<void> _openEditReviewDialog(ContractorOrderModel order) async {
    final updated = await showDialog<ContractorOrderModel>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          _ReviewOrderDialog(apiService: widget.apiService, order: order),
    );
    if (updated != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            updated.isApproved
                ? 'تم تعديل والموافقة على الطلبية ${updated.orderNo}'
                : 'تم حفظ تعديلات الطلبية ${updated.orderNo}',
          ),
        ),
      );
      await _loadOrders();
    }
  }

  Future<void> _openRejectDialog(ContractorOrderModel order) async {
    var reasonText = '';
    final formKey = GlobalKey<FormState>();
    final reason = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => KeyboardDialogScope(
        onSubmit: () {
          if (formKey.currentState?.validate() ?? false) {
            Navigator.of(ctx).pop(reasonText.trim());
          }
        },
        onCancel: () => Navigator.of(ctx).pop(),
        child: AlertDialog(
          title: Text('رفض الطلبية ${order.orderNo}'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ActiveCompanyBanner(client: widget.apiService.client),
                      const SizedBox(height: 12),
                      TextFormField(
                        autofocus: true,
                        maxLines: 3,
                        onChanged: (v) => reasonText = v,
                        decoration: const InputDecoration(
                          labelText: 'سبب الرفض *',
                          hintText: 'اكتب سبب رفض الطلبية ليصل للمقاول',
                        ),
                        validator: (v) {
                          if (v == null || v.trim().length < 2) {
                            return 'يرجى كتابة سبب الرفض';
                          }
                          return null;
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
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('تراجع'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.negativeColor,
              ),
              onPressed: () {
                if (formKey.currentState?.validate() ?? false) {
                  Navigator.of(ctx).pop(reasonText.trim());
                }
              },
              child: const Text('تأكيد الرفض'),
            ),
          ],
        ),
      ),
    );
    if (reason == null || !mounted) return;

    try {
      await widget.apiService.rejectOrder(order.id, reason: reason);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم رفض الطلبية ${order.orderNo}')),
      );
      await _loadOrders();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تعذر رفض الطلبية.')));
    }
  }

  Future<void> _confirmCancel(ContractorOrderModel order) async {
    var reason = '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => KeyboardDialogScope(
        onSubmit: () => Navigator.of(ctx).pop(true),
        onCancel: () => Navigator.of(ctx).pop(false),
        child: AlertDialog(
          title: const Text('إلغاء الطلبية'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('هل تريد إلغاء الطلبية ${order.orderNo}؟'),
              TextField(
                autofocus: true,
                maxLength: 1000,
                decoration: const InputDecoration(
                  labelText: 'سبب الإلغاء (اختياري)',
                ),
                onChanged: (value) => reason = value,
              ),
            ],
          ),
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
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await widget.apiService.cancelOrder(order.id, reason: reason);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم إلغاء الطلبية ${order.orderNo}')),
      );
      await _loadOrders();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تعذر إلغاء الطلبية.')));
    }
  }

  Future<void> _openDeliverDialog(ContractorOrderModel selected) async {
    final ContractorOrderModel order;
    try {
      order = await widget.apiService.getOrder(selected.id);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر تحديث التفاصيل. أعد المحاولة.')),
        );
      }
      return;
    }
    if (!mounted) return;
    final updated = await showDialog<ContractorOrderModel>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) =>
          _DeliverOrderDialog(apiService: widget.apiService, order: order),
    );
    if (updated != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم تأكيد استلام مواد الطلبية ${updated.orderNo}'),
        ),
      );
      await _loadOrders();
    }
  }

  Future<void> _openProcurementDialog(
    ContractorOrderModel order,
    String targetStatus,
  ) async {
    var note = order.procurementNote ?? '';
    final statusLabel = switch (targetStatus) {
      'available' => 'متوفر',
      'unavailable' => 'غير متوفر',
      'provided' => 'تم التوفير',
      _ => targetStatus,
    };

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => KeyboardDialogScope(
        onSubmit: () => Navigator.of(ctx).pop(true),
        onCancel: () => Navigator.of(ctx).pop(false),
        child: AlertDialog(
          title: Text('تحديث حالة المشتريات (${order.orderNo})'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ActiveCompanyBanner(client: widget.apiService.client),
                    const SizedBox(height: 12),
                    Text(
                      'سيتم تعيين حالة الطلبية إلى: $statusLabel',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      initialValue: note,
                      autofocus: true,
                      maxLines: 3,
                      onChanged: (v) => note = v,
                      decoration: InputDecoration(
                        labelText: targetStatus == 'unavailable'
                            ? 'سبب عدم التوفر / ملاحظة المشتريات'
                            : 'ملاحظة المشتريات (اختياري)',
                        hintText: targetStatus == 'provided'
                            ? 'مثال: تم الشراء والتوجيه للموقع عبر المندوب'
                            : 'أضف تفاصيل التوفر أو المورد...',
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text('تأكيد ($statusLabel)'),
            ),
          ],
        ),
      ),
    );
    final noteText = note.trim();
    if (confirmed != true || !mounted) return;

    try {
      await widget.apiService.updateOrderProcurement(
        order.id,
        procurementStatus: targetStatus,
        procurementNote: noteText.isEmpty ? null : noteText,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم تحديث حالة المشتريات للطلبية ${order.orderNo} إلى "$statusLabel"',
          ),
        ),
      );
      await _loadOrders();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر تحديث حالة المشتريات.')),
      );
    }
  }

  Color _statusColor(ContractorOrderModel order) {
    if (order.isDelivered) return AppTheme.infoColor;
    if (order.isApproved) return AppTheme.positiveColor;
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
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'إدارة طلبيات المقاولين',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _isContractor
                          ? 'إرسال طلبات المواد والمستلزمات للمشاريع ومتابعة اعتماد المشرف'
                          : _isGuard
                          ? 'متابعة الطلبيات المعتمدة وتأكيد استلام المواد في الموقع'
                          : _isProcurement
                          ? 'الاطلاع على جميع طلبيات المقاولين وتحديد توفر المواد والعمل على توفيرها'
                          : 'استقبال طلبيات المقاولين ومراجعتها والموافقة عليها أو تعديلها أو رفضها',
                      style: const TextStyle(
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
                    ListenableBuilder(
                      listenable: OfflineQueueService.forApi(widget.apiService),
                      builder: (context, _) {
                        final count = OfflineQueueService.forApi(
                          widget.apiService,
                        ).pendingCount;
                        if (count == 0) return const SizedBox.shrink();
                        return OutlinedButton.icon(
                          onPressed: () => showDialog<void>(
                            context: context,
                            builder: (_) => OfflineQueueDialog(
                              apiService: widget.apiService,
                              onSynced: _loadOrders,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.warningColor,
                            side: const BorderSide(
                              color: AppTheme.warningColor,
                            ),
                          ),
                          icon: const Icon(Icons.cloud_off_rounded, size: 18),
                          label: Text('مسودات أوفلاين ($count)'),
                        );
                      },
                    ),
                    OutlinedButton.icon(
                      onPressed: _isLoading ? null : _loadOrders,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('تحديث'),
                    ),
                    if (_canCreateOrder)
                      FilledButton.icon(
                        onPressed: _openCreateOrderDialog,
                        icon: const Icon(
                          Icons.add_shopping_cart_rounded,
                          size: 18,
                        ),
                        label: const Text('طلبية جديدة'),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'بحث سريع في الطلبيات',
                hintText: 'رقم الطلبية، المشروع، المقاول، أو اسم الصنف...',
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 16),
                        onPressed: () => setState(() => _searchCtrl.clear()),
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in <String?, String>{
                  null: 'الكل',
                  'pending': 'قيد المراجعة',
                  'approved': 'موافق عليها',
                  'delivered': 'تم الاستلام',
                  'rejected': 'مرفوضة',
                  'cancelled': 'ملغاة',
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
            if (_canManageProcurement) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final entry in <String?, String>{
                    null: 'كل حالات التوفر',
                    'pending': 'بانتظار فحص المشتريات',
                    'available': 'متوفر',
                    'unavailable': 'غير متوفر',
                    'provided': 'تم التوفير',
                  }.entries)
                    ChoiceChip(
                      label: Text(entry.value),
                      selected: _procurementFilter == entry.key,
                      onSelected: (_) {
                        setState(() => _procurementFilter = entry.key);
                        _loadOrders();
                      },
                    ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            if (_isLoading && _hasLoaded) ...[
              const LinearProgressIndicator(minHeight: 3),
              const SizedBox(height: 12),
            ],
            if (_errorMessage != null) ...[
              ErrorBanner(message: _errorMessage!, onRetry: _loadOrders),
              const SizedBox(height: 12),
            ],
            if (_isLoading && !_hasLoaded)
              const LoadingView(message: 'جاري تحميل الطلبيات...')
            else if (!_hasLoaded)
              const SizedBox.shrink()
            else if (_orders.isEmpty)
              EmptyState(
                icon: Icons.inventory_2_outlined,
                title: 'لا توجد طلبيات',
                subtitle: _isContractor
                    ? 'اضغط على "طلبية جديدة" لإرسال طلب مواد أو مستلزمات للمشرف.'
                    : 'ستظهر هنا طلبيات المقاولين المرتبطة بالمشاريع.',
                action: _canCreateOrder
                    ? FilledButton.icon(
                        onPressed: _openCreateOrderDialog,
                        icon: const Icon(Icons.add),
                        label: const Text('إنشاء طلبية'),
                      )
                    : null,
              )
            else
              for (final order in _filteredOrders) ...[
                _buildOrderCard(order),
                const SizedBox(height: 12),
              ],
          ],
        ),
      ),
    );
  }

  List<ContractorOrderModel> get _filteredOrders {
    final q = _searchCtrl.text.trim().toLowerCase();
    if (q.isEmpty) return _orders;
    return _orders.where((o) {
      if (o.orderNo.toLowerCase().contains(q)) return true;
      if (o.projectDisplayName.toLowerCase().contains(q)) return true;
      if ((o.contractorName ?? '').toLowerCase().contains(q)) return true;
      if (o.items.any((i) => i.itemName.toLowerCase().contains(q))) return true;
      return false;
    }).toList();
  }

  Widget _buildOrderCard(ContractorOrderModel order) {
    final color = _statusColor(order);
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
                    if (order.procurementStatus != null) ...[
                      Builder(
                        builder: (context) {
                          final pColor = order.isProcurementProvided
                              ? AppTheme.infoColor
                              : order.isProcurementAvailable
                              ? AppTheme.positiveColor
                              : AppTheme.negativeColor;
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: pColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: pColor.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Text(
                              'المشتريات: ${order.procurementStatusLabel}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: pColor,
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
                if (order.neededByDate != null)
                  Text(
                    'مطلوبة بتاريخ: ${order.neededByDate}',
                    style: AppTypography.tabular(
                      fontSize: 12,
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
                if (order.contractorName != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.engineering_outlined,
                        size: 16,
                        color: AppTheme.textSecondary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        order.contractorName!,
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
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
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
                  Text(
                    'الأصناف المطلوبة (${order.items.length})',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (var i = 0; i < order.items.length; i++) ...[
                    if (i > 0) const Divider(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 22,
                          height: 22,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppTheme.primaryColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${i + 1}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primaryColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                order.items[i].itemName,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (order.items[i].notes != null &&
                                  order.items[i].notes!.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    order.items[i].notes!,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: AppTheme.borderColor),
                              ),
                              child: Text(
                                '${order.items[i].quantity} ${order.items[i].unit}',
                                style: AppTypography.tabular(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.primaryColor,
                                ),
                              ),
                            ),
                            if (order.items[i].receivedQuantity != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  'المستلم: ${order.items[i].receivedQuantity} ${order.items[i].unit}',
                                  style: AppTypography.tabular(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.infoColor,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            if (order.notes != null && order.notes!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'ملاحظات المقاول: ${order.notes}',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
            if (order.supervisorNote != null &&
                order.supervisorNote!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'ملاحظة المشرف: ${order.supervisorNote}',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.infoColor,
                ),
              ),
            ],
            if (order.rejectReason != null &&
                order.rejectReason!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'سبب الرفض: ${order.rejectReason}',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.negativeColor,
                ),
              ),
            ],
            if (order.isDelivered) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.infoColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppTheme.infoColor.withValues(alpha: 0.3),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'تم الاستلام في الموقع${order.receiverName != null ? ' بواسطة: ${order.receiverName}' : ''}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.infoColor,
                      ),
                    ),
                    if (order.deliveryNote != null &&
                        order.deliveryNote!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'ملاحظة الاستلام: ${order.deliveryNote}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (order.procurementStatus != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color:
                      (order.isProcurementUnavailable
                              ? AppTheme.negativeColor
                              : order.isProcurementProvided
                              ? AppTheme.infoColor
                              : AppTheme.positiveColor)
                          .withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color:
                        (order.isProcurementUnavailable
                                ? AppTheme.negativeColor
                                : order.isProcurementProvided
                                ? AppTheme.infoColor
                                : AppTheme.positiveColor)
                            .withValues(alpha: 0.3),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'حالة المشتريات: ${order.procurementStatusLabel}${order.procurementUserName != null ? ' • بواسطة: ${order.procurementUserName}' : ''}',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: order.isProcurementUnavailable
                            ? AppTheme.negativeColor
                            : order.isProcurementProvided
                            ? AppTheme.infoColor
                            : AppTheme.positiveColor,
                      ),
                    ),
                    if (order.procurementNote != null &&
                        order.procurementNote!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'ملاحظة المشتريات: ${order.procurementNote}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (order.isApproved && _canDeliverOrder) ...[
              const SizedBox(height: 12),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FilledButton.icon(
                  onPressed: () => _openDeliverDialog(order),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.infoColor,
                  ),
                  icon: const Icon(Icons.inventory_rounded, size: 18),
                  label: const Text('تأكيد استلام المواد'),
                ),
              ),
            ],
            if (_canManageProcurement &&
                (order.isPending || order.isApproved)) ...[
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () =>
                        _openProcurementDialog(order, 'unavailable'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.negativeColor,
                      side: BorderSide(
                        color: AppTheme.negativeColor.withValues(alpha: 0.45),
                      ),
                    ),
                    icon: const Icon(Icons.cancel_outlined, size: 17),
                    label: const Text('غير متوفر'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _openProcurementDialog(order, 'available'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.positiveColor,
                      side: BorderSide(
                        color: AppTheme.positiveColor.withValues(alpha: 0.45),
                      ),
                    ),
                    icon: const Icon(Icons.check_circle_outline, size: 17),
                    label: const Text('متوفر'),
                  ),
                  FilledButton.icon(
                    onPressed: () => _openProcurementDialog(order, 'provided'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.infoColor,
                    ),
                    icon: const Icon(Icons.local_shipping_outlined, size: 17),
                    label: const Text('تم التوفير'),
                  ),
                ],
              ),
            ],
            if (order.isPending && (_canReviewOrder || _canCreateOrder)) ...[
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (_canReviewOrder) ...[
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
                    OutlinedButton.icon(
                      onPressed: () => _openEditReviewDialog(order),
                      icon: const Icon(Icons.edit_outlined, size: 17),
                      label: const Text('تعديل'),
                    ),
                    FilledButton.icon(
                      onPressed: () => _quickApprove(order),
                      icon: const Icon(Icons.check_circle_outline, size: 17),
                      label: const Text('موافقة'),
                    ),
                  ],
                  if (_isContractor || _isAdminOrTreasury)
                    TextButton.icon(
                      onPressed: () => _confirmCancel(order),
                      style: TextButton.styleFrom(
                        foregroundColor: AppTheme.negativeColor,
                      ),
                      icon: const Icon(Icons.cancel_outlined, size: 17),
                      label: const Text('إلغاء الطلبية'),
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

class _DraftItemControllers {
  _DraftItemControllers({
    String itemName = '',
    String quantity = '',
    String unit = 'وحدة',
    String notes = '',
  }) : itemNameCtrl = TextEditingController(text: itemName),
       quantityCtrl = TextEditingController(text: quantity),
       unitCtrl = TextEditingController(text: unit),
       notesCtrl = TextEditingController(text: notes);

  final TextEditingController itemNameCtrl;
  final TextEditingController quantityCtrl;
  final TextEditingController unitCtrl;
  final TextEditingController notesCtrl;

  void dispose() {
    itemNameCtrl.dispose();
    quantityCtrl.dispose();
    unitCtrl.dispose();
    notesCtrl.dispose();
  }

  Map<String, dynamic> toJson() {
    return {
      'itemName': itemNameCtrl.text.trim(),
      'quantity': quantityCtrl.text.trim(),
      'unit': unitCtrl.text.trim().isEmpty ? 'وحدة' : unitCtrl.text.trim(),
      if (notesCtrl.text.trim().isNotEmpty) 'notes': notesCtrl.text.trim(),
    };
  }
}

class _CreateOrderDialog extends StatefulWidget {
  const _CreateOrderDialog({
    required this.apiService,
    required this.isContractor,
    required this.projects,
    required this.contractors,
  });

  final ApiService apiService;
  final bool isContractor;
  final List<ProjectModel> projects;
  final List<ContractorModel> contractors;

  @override
  State<_CreateOrderDialog> createState() => _CreateOrderDialogState();
}

class _CreateOrderDialogState extends State<_CreateOrderDialog> {
  final _formKey = GlobalKey<FormState>();
  final _notesCtrl = TextEditingController();
  final List<_DraftItemControllers> _items = [_DraftItemControllers()];

  int? _projectId;
  int? _contractorId;
  String? _neededByDate;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.projects.length == 1) {
      _projectId = widget.projects.first.id;
    }
    if (!widget.isContractor && widget.contractors.length == 1) {
      _contractorId = widget.contractors.first.id;
    }
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    for (final item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _error = null;
    });

    final queue = OfflineQueueService.forApi(widget.apiService);
    final projectId = _projectId!;
    final contractorId = widget.isContractor ? null : _contractorId;
    final notes = _notesCtrl.text.trim();
    final neededBy = _neededByDate;
    final items = _items.map((i) => i.toJson()).toList();
    final draftId = OfflineQueueService.newId();
    try {
      final created = await widget.apiService.createOrder(
        idempotencyKey: OfflineQueueService.keyFor('order', draftId),
        projectId: projectId,
        contractorId: contractorId,
        neededByDate: neededBy,
        notes: notes,
        items: items,
      );
      if (mounted) Navigator.of(context).pop(created);
    } on ApiException catch (e) {
      if (e.code == 'NETWORK_ERROR') {
        final persisted = await queue.enqueue(
          id: draftId,
          type: 'order',
          title: 'طلبية مشروع #$projectId (${items.length} أصناف)',
          payload: {
            'projectId': projectId,
            'contractorId': ?contractorId,
            'neededByDate': ?neededBy,
            if (notes.isNotEmpty) 'notes': notes,
            'items': items,
          },
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              persisted
                  ? 'لا يوجد اتصال بالإنترنت — تم حفظ الطلبية محلياً للمزامنة لاحقاً.'
                  : 'تعذر الحفظ الدائم. المسودة في الذاكرة فقط، زامنها قبل إغلاق التطبيق.',
            ),
          ),
        );
        Navigator.of(context).pop();
        return;
      }
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _submitting = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error =
            'تعذر التحقق من حفظ الطلبية. تحقق من القائمة قبل إعادة المحاولة.';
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
        child: Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 20,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640, maxHeight: 740),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.add_shopping_cart_rounded,
                        color: AppTheme.primaryColor,
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'إرسال طلبية جديدة',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: _submitting
                            ? null
                            : () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                const Divider(),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Form(
                      key: _formKey,
                      child: Column(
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
                          if (!widget.isContractor) ...[
                            DropdownButtonFormField<int?>(
                              initialValue: _contractorId,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'المقاول *',
                              ),
                              items: widget.contractors
                                  .map(
                                    (c) => DropdownMenuItem<int?>(
                                      value: c.id,
                                      child: Text(
                                        c.name,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: _submitting
                                  ? null
                                  : (v) => setState(() => _contractorId = v),
                              validator: (v) =>
                                  v == null ? 'يرجى اختيار المقاول' : null,
                            ),
                            const SizedBox(height: 12),
                          ],
                          DropdownButtonFormField<int?>(
                            initialValue: _projectId,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'المشروع *',
                            ),
                            items: widget.projects
                                .map(
                                  (p) => DropdownMenuItem<int?>(
                                    value: p.id,
                                    child: Text(
                                      p.displayName,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: _submitting
                                ? null
                                : (v) => setState(() => _projectId = v),
                            validator: (v) =>
                                v == null ? 'يرجى اختيار المشروع' : null,
                          ),
                          const SizedBox(height: 12),
                          DateField(
                            label: 'تاريخ الحاجة (اختياري)',
                            value: _neededByDate,
                            enabled: !_submitting,
                            onChanged: (v) => setState(() => _neededByDate = v),
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              Text(
                                'الأصناف المطلوبة (${_items.length})',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed: _submitting
                                    ? null
                                    : () => setState(
                                        () =>
                                            _items.add(_DraftItemControllers()),
                                      ),
                                icon: const Icon(Icons.add, size: 17),
                                label: const Text('إضافة صنف'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          for (var i = 0; i < _items.length; i++) ...[
                            _ItemEditorCard(
                              index: i,
                              item: _items[i],
                              enabled: !_submitting,
                              canRemove: _items.length > 1,
                              onRemove: () {
                                final removed = _items.removeAt(i);
                                removed.dispose();
                                setState(() {});
                              },
                            ),
                            const SizedBox(height: 10),
                          ],
                          TextFormField(
                            controller: _notesCtrl,
                            enabled: !_submitting,
                            maxLines: 2,
                            decoration: const InputDecoration(
                              labelText: 'ملاحظات عامة (اختياري)',
                              hintText: 'أي تفاصيل إضافية للمشرف',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: _submitting
                            ? null
                            : () => Navigator.of(context).pop(),
                        child: const Text('إلغاء'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: _submitting ? null : _submit,
                        icon: _submitting
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.send_rounded, size: 17),
                        label: Text(
                          _submitting ? 'جاري الإرسال...' : 'إرسال الطلبية',
                        ),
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

class _ReviewOrderDialog extends StatefulWidget {
  const _ReviewOrderDialog({required this.apiService, required this.order});

  final ApiService apiService;
  final ContractorOrderModel order;

  @override
  State<_ReviewOrderDialog> createState() => _ReviewOrderDialogState();
}

class _ReviewOrderDialogState extends State<_ReviewOrderDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _supervisorNoteCtrl;
  late final List<_DraftItemControllers> _items;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _supervisorNoteCtrl = TextEditingController(
      text: widget.order.supervisorNote ?? '',
    );
    _items = widget.order.items
        .map(
          (i) => _DraftItemControllers(
            itemName: i.itemName,
            quantity: i.quantity,
            unit: i.unit,
            notes: i.notes ?? '',
          ),
        )
        .toList();
    if (_items.isEmpty) {
      _items.add(_DraftItemControllers());
    }
  }

  @override
  void dispose() {
    _supervisorNoteCtrl.dispose();
    for (final i in _items) {
      i.dispose();
    }
    super.dispose();
  }

  Future<void> _save({required bool approve}) async {
    if (_submitting || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final itemPayloads = _items.map((i) => i.toJson()).toList();
      final result = approve
          ? await widget.apiService.approveOrder(
              widget.order.id,
              supervisorNote: _supervisorNoteCtrl.text.trim(),
              items: itemPayloads,
            )
          : await widget.apiService.updateOrder(
              widget.order.id,
              supervisorNote: _supervisorNoteCtrl.text.trim(),
              items: itemPayloads,
            );
      if (mounted) Navigator.of(context).pop(result);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _submitting = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'تعذر حفظ التعديلات.';
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardDialogScope(
      isSubmitting: _submitting,
      onSubmit: () => _save(approve: false),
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
            constraints: const BoxConstraints(maxWidth: 640, maxHeight: 740),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.edit_note_rounded,
                        color: AppTheme.primaryColor,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'تعديل ومراجعة ${widget.order.orderNo}',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: _submitting
                            ? null
                            : () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                const Divider(),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Form(
                      key: _formKey,
                      child: Column(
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
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              Text(
                                'الأصناف (${_items.length})',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed: _submitting
                                    ? null
                                    : () => setState(
                                        () =>
                                            _items.add(_DraftItemControllers()),
                                      ),
                                icon: const Icon(Icons.add, size: 17),
                                label: const Text('إضافة صنف'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          for (var i = 0; i < _items.length; i++) ...[
                            _ItemEditorCard(
                              index: i,
                              item: _items[i],
                              enabled: !_submitting,
                              canRemove: _items.length > 1,
                              onRemove: () {
                                final removed = _items.removeAt(i);
                                removed.dispose();
                                setState(() {});
                              },
                            ),
                            const SizedBox(height: 10),
                          ],
                          TextFormField(
                            controller: _supervisorNoteCtrl,
                            enabled: !_submitting,
                            maxLines: 2,
                            decoration: const InputDecoration(
                              labelText: 'ملاحظة المشرف (اختياري)',
                              hintText: 'سبب التعديل أو توجيهات للمقاول',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      TextButton(
                        onPressed: _submitting
                            ? null
                            : () => Navigator.of(context).pop(),
                        child: const Text('إلغاء'),
                      ),
                      OutlinedButton(
                        onPressed: _submitting
                            ? null
                            : () => _save(approve: false),
                        child: const Text('حفظ التعديل فقط'),
                      ),
                      FilledButton.icon(
                        onPressed: _submitting
                            ? null
                            : () => _save(approve: true),
                        icon: const Icon(Icons.check_circle_outline, size: 17),
                        label: Text(
                          _submitting ? 'جاري الحفظ...' : 'حفظ والموافقة',
                        ),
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

class _ItemEditorCard extends StatelessWidget {
  const _ItemEditorCard({
    required this.index,
    required this.item,
    required this.enabled,
    required this.canRemove,
    required this.onRemove,
  });

  final int index;
  final _DraftItemControllers item;
  final bool enabled;
  final bool canRemove;
  final VoidCallback onRemove;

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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'صنف #${index + 1}',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: AppTheme.primaryColor,
                ),
              ),
              const Spacer(),
              if (canRemove)
                IconButton(
                  tooltip: 'حذف الصنف',
                  onPressed: enabled ? onRemove : null,
                  icon: const Icon(
                    Icons.delete_outline,
                    size: 18,
                    color: AppTheme.negativeColor,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: item.itemNameCtrl,
            enabled: enabled,
            decoration: const InputDecoration(
              labelText: 'اسم الصنف / المادة *',
              hintText: 'مثال: أسمنت مقاوم / حديد 16 مم',
            ),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'اسم الصنف مطلوب' : null,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: item.quantityCtrl,
                  enabled: enabled,
                  textDirection: TextDirection.ltr,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'الكمية *',
                    hintText: '10',
                  ),
                  validator: (v) {
                    final parsed = double.tryParse((v ?? '').trim());
                    if (parsed == null || parsed <= 0) {
                      return 'كمية غير صالحة';
                    }
                    return null;
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: item.unitCtrl,
                  enabled: enabled,
                  decoration: const InputDecoration(
                    labelText: 'الوحدة *',
                    hintText: 'كيس / طن / متر',
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'مطلوبة' : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: item.notesCtrl,
            enabled: enabled,
            decoration: const InputDecoration(
              labelText: 'ملاحظة الصنف (اختياري)',
            ),
          ),
        ],
      ),
    );
  }
}

class _DeliverOrderDialog extends StatefulWidget {
  const _DeliverOrderDialog({required this.apiService, required this.order});

  final ApiService apiService;
  final ContractorOrderModel order;

  @override
  State<_DeliverOrderDialog> createState() => _DeliverOrderDialogState();
}

class _DeliverOrderDialogState extends State<_DeliverOrderDialog> {
  final _formKey = GlobalKey<FormState>();
  final _noteCtrl = TextEditingController();
  late final List<TextEditingController> _qtyCtrls;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _qtyCtrls = widget.order.items
        .map((item) => TextEditingController(text: item.quantity))
        .toList();
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    for (final c in _qtyCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final itemsPayload = <Map<String, dynamic>>[];
      for (var i = 0; i < widget.order.items.length; i++) {
        itemsPayload.add({
          'id': widget.order.items[i].id,
          'receivedQuantity': _qtyCtrls[i].text.trim(),
        });
      }
      final updated = await widget.apiService.deliverOrder(
        widget.order.id,
        deliveryNote: _noteCtrl.text.trim(),
        items: itemsPayload,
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
        _error = 'تعذر تأكيد استلام المواد. يرجى المحاولة لاحقًا.';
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
          title: Text('تأكيد استلام مواد ${widget.order.orderNo}'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SizedBox(
              width: double.maxFinite,
              child: Form(
                key: _formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ActiveCompanyBanner(client: widget.apiService.client),
                      const SizedBox(height: 12),
                      Text(
                        'المشروع: ${widget.order.projectDisplayName}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      for (var i = 0; i < widget.order.items.length; i++) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 2,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      widget.order.items[i].itemName,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      'المطلوب: ${widget.order.items[i].quantity} ${widget.order.items[i].unit}',
                                      style: AppTypography.tabular(
                                        fontSize: 12,
                                        color: AppTheme.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextFormField(
                                  controller: _qtyCtrls[i],
                                  enabled: !_submitting,
                                  textDirection: TextDirection.ltr,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  decoration: InputDecoration(
                                    labelText: 'الكمية المستلمة',
                                    suffixText: widget.order.items[i].unit,
                                  ),
                                  validator: (v) {
                                    final parsed = double.tryParse(
                                      (v ?? '').trim(),
                                    );
                                    if (parsed == null || parsed < 0) {
                                      return 'غير صالحة';
                                    }
                                    return null;
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _noteCtrl,
                        enabled: !_submitting,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'ملاحظة الاستلام (اختياري)',
                          hintText:
                              'مثال: تم الاستلام بالكامل أو يوجد نقص في صنف...',
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          _error!,
                          style: const TextStyle(
                            color: AppTheme.negativeColor,
                            fontSize: 13,
                          ),
                        ),
                      ],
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
            FilledButton.icon(
              onPressed: _submitting ? null : _submit,
              icon: _submitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_rounded, size: 18),
              label: const Text('تأكيد الاستلام'),
            ),
          ],
        ),
      ),
    );
  }
}
