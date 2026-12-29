import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../models/models.dart';
import '../../services/services.dart';
import '../../widgets/widgets.dart';
import 'cheque_dialogs.dart';

class ChequesScreen extends StatefulWidget {
  const ChequesScreen({
    super.key,
    required this.apiService,
    this.currentUser,
    this.initialChequeId,
    this.initialQuery = const {},
  });

  final int? initialChequeId;
  final Map<String, String> initialQuery;
  final ApiService apiService;
  final UserModel? currentUser;

  @override
  State<ChequesScreen> createState() => _ChequesScreenState();
}

class _ChequesScreenState extends State<ChequesScreen> {
  bool get _isReadOnly =>
      widget.currentUser?.isBoardMember == true ||
      widget.currentUser?.isSupervisor == true;
  String _statusFilter = '';
  int? _bankAccountIdFilter;
  String? _fromDueDate;
  String? _toDueDate;

  bool _loading = true;
  bool _hasLoaded = false;
  int _requestSeq = 0;
  int _page = 0;
  (String, int?, String?, String?)? _loadedFilters;
  static const _pageSize = 50;
  int? _pendingChequeId;
  String? _error;
  List<ChequeModel> _cheques = const [];
  List<BankAccountModel> _banks = const [];
  final Set<int> _submittingChequeIds = {};

  @override
  void initState() {
    super.initState();
    _pendingChequeId = widget.initialChequeId;
    final q = widget.initialQuery;
    _statusFilter =
        const {
          'issued',
          'delivered',
          'cleared',
          'bounced',
          'cancelled',
        }.lookup(q['status']) ??
        '';
    _bankAccountIdFilter = int.tryParse(q['bankAccountId'] ?? '');
    _fromDueDate = _validDate(q['fromDueDate']);
    _toDueDate = _validDate(q['toDueDate']);
    _loadBanks();
    _loadCheques();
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

  Future<void> _loadBanks() async {
    try {
      final banks = await widget.apiService.listBankAccounts();
      if (mounted) setState(() => _banks = banks);
    } catch (_) {
      /* The cheque list remains available without bank labels. */
    }
  }

  void _syncUrl({bool closeDialog = false}) {
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    final uri = router.routeInformationProvider.value.uri;
    if (uri.path != '/cheques' &&
        !(closeDialog && uri.path.startsWith('/cheques/'))) {
      return;
    }
    final params = <String, String>{
      if (_statusFilter.isNotEmpty) 'status': _statusFilter,
      if (_bankAccountIdFilter != null)
        'bankAccountId': '$_bankAccountIdFilter',
      'fromDueDate': ?_fromDueDate,
      'toDueDate': ?_toDueDate,
    };
    final next = Uri(
      path: '/cheques',
      queryParameters: params.isEmpty ? null : params,
    );
    if (next != uri) {
      Router.neglect(context, () => router.go(next.toString()));
    }
  }

  Future<void> _loadCheques() async {
    final filters = (
      _statusFilter,
      _bankAccountIdFilter,
      _fromDueDate,
      _toDueDate,
    );
    final seq = ++_requestSeq;
    if (seq > 1 && widget.initialChequeId == null) _syncUrl();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.apiService.listCheques(
        status: _statusFilter.isEmpty ? null : _statusFilter,
        bankAccountId: _bankAccountIdFilter,
        fromDueDate: _fromDueDate,
        toDueDate: _toDueDate,
      );
      if (!mounted || seq != _requestSeq) return;
      final id = _pendingChequeId;
      _pendingChequeId = null;
      if (id != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!mounted) return;
          await showChequeDetailDialog(
            context,
            apiService: widget.apiService,
            chequeId: id,
          );
          if (mounted) _syncUrl(closeDialog: true);
        });
      }
      setState(() {
        _hasLoaded = true;
        _page = filters == _loadedFilters && list.isNotEmpty
            ? _page.clamp(0, (list.length - 1) ~/ _pageSize)
            : 0;
        _loadedFilters = filters;
        _cheques = list;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _error = AppErrorMessages.friendly(e, fallback: 'تعذر تحميل الشيكات.');
        _loading = false;
      });
    }
  }

  Future<void> _performAction(
    ChequeModel cheque, {
    required String action,
    required String title,
    required String description,
    required Color accentColor,
  }) async {
    if (_submittingChequeIds.contains(cheque.id)) return;
    final input = await showChequeTransitionDialog(
      context,
      apiService: widget.apiService,
      cheque: cheque,
      actionTitle: title,
      actionDescription: description,
      accentColor: accentColor,
    );
    if (input == null || !mounted) return;

    setState(() => _submittingChequeIds.add(cheque.id));
    try {
      ChequeActionResult result;
      switch (action) {
        case 'deliver':
          result = await widget.apiService.deliverCheque(
            cheque.id,
            eventDate: input.eventDate,
            note: input.note,
          );
          break;
        case 'clear':
          result = await widget.apiService.clearCheque(
            cheque.id,
            eventDate: input.eventDate,
            note: input.note,
          );
          break;
        case 'bounce':
          result = await widget.apiService.bounceCheque(
            cheque.id,
            eventDate: input.eventDate,
            note: input.note,
          );
          break;
        case 'cancel':
          result = await widget.apiService.cancelCheque(
            cheque.id,
            eventDate: input.eventDate,
            note: input.note,
          );
          break;
        default:
          return;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.idempotent
                ? 'الحالة محدثة مسبقًا للشيك ${cheque.chequeNo}'
                : 'تم تحديث حالة الشيك ${cheque.chequeNo} إلى "${AppFormatters.chequeStatusLabel(result.cheque.currentStatus)}"',
          ),
        ),
      );
      await _loadCheques();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppErrorMessages.friendly(e, fallback: 'تعذر تنفيذ الإجراء.'),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _submittingChequeIds.remove(cheque.id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final start = _page * _pageSize;
    final end = (start + _pageSize).clamp(0, _cheques.length);
    final issuedCount = _cheques
        .where((c) => c.currentStatus == 'issued')
        .length;
    final deliveredCount = _cheques
        .where((c) => c.currentStatus == 'delivered')
        .length;
    final clearedCount = _cheques
        .where((c) => c.currentStatus == 'cleared')
        .length;
    final bouncedCount = _cheques
        .where((c) => c.currentStatus == 'bounced')
        .length;
    final cancelledCount = _cheques
        .where((c) => c.currentStatus == 'cancelled')
        .length;

    return RefreshIndicator(
      onRefresh: _loadCheques,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionCard(
              title: 'تصفية الشيكات',
              trailing: OutlinedButton.icon(
                onPressed: _loading ? null : _loadCheques,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('تحديث'),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 190,
                        child: DropdownButtonFormField<String>(
                          initialValue: _statusFilter,
                          decoration: const InputDecoration(
                            labelText: 'الحالة',
                          ),
                          items: const [
                            DropdownMenuItem(value: '', child: Text('الكل')),
                            DropdownMenuItem(
                              value: 'issued',
                              child: Text('صادر'),
                            ),
                            DropdownMenuItem(
                              value: 'delivered',
                              child: Text('مسلّم (معلّق)'),
                            ),
                            DropdownMenuItem(
                              value: 'cleared',
                              child: Text('مصروف / مسوّى'),
                            ),
                            DropdownMenuItem(
                              value: 'bounced',
                              child: Text('مرتجع'),
                            ),
                            DropdownMenuItem(
                              value: 'cancelled',
                              child: Text('ملغى'),
                            ),
                          ],
                          onChanged: (v) {
                            setState(() => _statusFilter = v ?? '');
                            _loadCheques();
                          },
                        ),
                      ),
                      SizedBox(
                        width: 240,
                        child: DropdownButtonFormField<int?>(
                          initialValue:
                              _banks.any((b) => b.id == _bankAccountIdFilter)
                              ? _bankAccountIdFilter
                              : null,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'الحساب البنكي',
                          ),
                          items: [
                            const DropdownMenuItem<int?>(
                              value: null,
                              child: Text('جميع الحسابات البنكية'),
                            ),
                            ..._banks.map(
                              (b) => DropdownMenuItem<int?>(
                                value: b.id,
                                child: Text(
                                  b.displayName,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ],
                          onChanged: (v) {
                            setState(() => _bankAccountIdFilter = v);
                            _loadCheques();
                          },
                        ),
                      ),
                      SizedBox(
                        width: 190,
                        child: DateField(
                          label: 'الاستحقاق من',
                          value: _fromDueDate,
                          allowClear: true,
                          onChanged: (v) => setState(() => _fromDueDate = v),
                        ),
                      ),
                      SizedBox(
                        width: 190,
                        child: DateField(
                          label: 'الاستحقاق إلى',
                          value: _toDueDate,
                          allowClear: true,
                          onChanged: (v) => setState(() => _toDueDate = v),
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: _loading ? null : _loadCheques,
                        icon: const Icon(Icons.search, size: 18),
                        label: const Text('تطبيق'),
                      ),
                      if (_statusFilter.isNotEmpty ||
                          _bankAccountIdFilter != null ||
                          _fromDueDate != null ||
                          _toDueDate != null)
                        TextButton.icon(
                          onPressed: _loading
                              ? null
                              : () {
                                  setState(() {
                                    _statusFilter = '';
                                    _bankAccountIdFilter = null;
                                    _fromDueDate = null;
                                    _toDueDate = null;
                                  });
                                  _loadCheques();
                                },
                          icon: const Icon(Icons.clear, size: 17),
                          label: const Text('مسح الكل'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      StatusBadge(
                        label: 'صادر: $issuedCount',
                        color: AppTheme.infoColor,
                      ),
                      StatusBadge(
                        label: 'مسلّم (معلّق): $deliveredCount',
                        color: AppTheme.warningColor,
                      ),
                      StatusBadge(
                        label: 'مصروف / مسوّى: $clearedCount',
                        color: AppTheme.positiveColor,
                      ),
                      StatusBadge(
                        label: 'مرتجع: $bouncedCount',
                        color: AppTheme.negativeColor,
                      ),
                      StatusBadge(
                        label: 'ملغى: $cancelledCount',
                        color: AppTheme.textSecondary,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SectionCard(
              title: 'سجل الشيكات (${_cheques.length})',
              subtitle: 'إدارة دورة حياة الشيك: صادر ← مسلّم ← مصروف/مرتجع/ملغى مع أرشفة إثباتات كل حدث',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 3,
                    child: _loading && _hasLoaded
                        ? const LinearProgressIndicator(minHeight: 3)
                        : null,
                  ),
                  _error != null
                      ? ErrorBanner(message: _error!, onRetry: _loadCheques)
                      : _loading && !_hasLoaded
                      ? const LoadingView(message: 'جاري تحميل الشيكات...')
                      : _cheques.isEmpty
                      ? const EmptyState(
                          title: 'لا توجد شيكات مطابقة للتصفية',
                          subtitle: 'تُنشأ الشيكات تلقائيًا عند تأكيد سندات الصرف أو القبض بطريقة دفع "شيك".',
                          icon: Icons.payments_outlined,
                        )
                      : WebDataTableScroll(
                          child: DataTable(
                            dataRowMinHeight: 54,
                            dataRowMaxHeight: 68,
                            columns: [
                              const DataColumn(label: Text('رقم الشيك')),
                              const DataColumn(label: Text('البنك')),
                              const DataColumn(label: Text('المستفيد / السند')),
                              const DataColumn(label: Text('المبلغ')),
                              const DataColumn(label: Text('الإصدار')),
                              const DataColumn(label: Text('الاستحقاق')),
                              const DataColumn(label: Text('الحالة')),
                              if (!_isReadOnly)
                                const DataColumn(label: Text('إجراءات الحالة')),
                              const DataColumn(label: Text('التفاصيل')),
                            ],
                            rows: _cheques
                                .getRange(start, end)
                                .map(_buildChequeRow)
                                .toList(),
                          ),
                        ),
                  if (_cheques.isNotEmpty && _error == null)
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      children: [
                        OutlinedButton(
                          onPressed: _loading || start == 0
                              ? null
                              : () => setState(() => _page--),
                          child: const Text('السابق'),
                        ),
                        Text(
                          'عرض \u200e${start + 1}–$end من ${_cheques.length}',
                          style: AppTypography.tabular(),
                        ),
                        OutlinedButton(
                          onPressed: _loading || end >= _cheques.length
                              ? null
                              : () => setState(() => _page++),
                          child: const Text('التالي'),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  DataRow _buildChequeRow(ChequeModel cheque) {
    final busy = _submittingChequeIds.contains(cheque.id);
    final partyText = cheque.voucher != null
        ? '${cheque.voucher!.partyName} (${cheque.voucher!.voucherNo ?? '#${cheque.voucher!.id}'})'
        : 'سند #${cheque.voucherId}';

    return DataRow(
      cells: [
        DataCell(
          Text(
            cheque.chequeNo,
            style: AppTypography.code(fontWeight: FontWeight.w800),
          ),
        ),
        DataCell(
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 190),
            child: Text(
              cheque.bankAccount?.displayName ??
                  'حساب #${cheque.bankAccountId}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        DataCell(
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 210),
            child: Text(
              partyText,
              style: AppTypography.code(),
              overflow: TextOverflow.ellipsis,
              maxLines: 2,
            ),
          ),
        ),
        DataCell(
          MoneyText(cheque.effectiveAmount, color: AppTheme.primaryColor),
        ),
        DataCell(Text(cheque.issuedOn, style: AppTypography.tabular())),
        DataCell(Text(cheque.dueOn, style: AppTypography.tabular())),
        DataCell(StatusBadge.chequeStatus(cheque.currentStatus)),
        if (!_isReadOnly) DataCell(_buildTransitionActions(cheque, busy)),
        DataCell(
          IconButton(
            tooltip: 'تفاصيل الشيك والسجل الزمني والمرفقات',
            icon: const Icon(Icons.visibility_outlined),
            onPressed: () => showChequeDetailDialog(
              context,
              apiService: widget.apiService,
              chequeId: cheque.id,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTransitionActions(ChequeModel cheque, bool busy) {
    if (busy) {
      return const SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }

    if (cheque.currentStatus == 'issued') {
      return Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          FilledButton.tonal(
            onPressed: () => _performAction(
              cheque,
              action: 'deliver',
              title: 'تسليم الشيك',
              description: 'سيتم تحويل حالة الشيك إلى "مسلّم (معلّق)" وتسجيل حدث التسليم.',
              accentColor: AppTheme.warningColor,
            ),
            child: const Text('تسليم الشيك'),
          ),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.negativeColor,
            ),
            onPressed: () => _performAction(
              cheque,
              action: 'cancel',
              title: 'إلغاء الشيك',
              description: 'سيتم إلغاء الشيك نهائيًا ولن يؤثر على رصيد البنك.',
              accentColor: AppTheme.negativeColor,
            ),
            child: const Text('إلغاء'),
          ),
        ],
      );
    }

    if (cheque.currentStatus == 'delivered') {
      return Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.positiveColor,
            ),
            onPressed: () => _performAction(
              cheque,
              action: 'clear',
              title: 'تسوية / صرف الشيك',
              description: 'سيتم اعتماد صرف الشيك وتسجيل حركة بنكية فعلية وتحديث رصيد الحساب.',
              accentColor: AppTheme.positiveColor,
            ),
            child: const Text('تسوية / صرف'),
          ),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.negativeColor,
            ),
            onPressed: () => _performAction(
              cheque,
              action: 'bounce',
              title: 'تسجيل ارتداد الشيك',
              description:
                  'سيتم تحويل الشيك إلى حالة "مرتجع" دون خصم من رصيد البنك.',
              accentColor: AppTheme.negativeColor,
            ),
            child: const Text('ارتداد'),
          ),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.textSecondary,
            ),
            onPressed: () => _performAction(
              cheque,
              action: 'cancel',
              title: 'إلغاء الشيك',
              description:
                  'سيتم إلغاء الشيك نهائيًا وإخراجه من الشيكات المعلقة.',
              accentColor: AppTheme.negativeColor,
            ),
            child: const Text('إلغاء'),
          ),
        ],
      );
    }

    // Terminal statuses: cleared, bounced, cancelled
    return const Text(
      'حالة نهائية',
      style: TextStyle(
        fontSize: 12,
        color: AppTheme.textSecondary,
        fontStyle: FontStyle.italic,
      ),
    );
  }
}
