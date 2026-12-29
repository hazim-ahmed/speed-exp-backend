import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../models/models.dart';
import '../../services/services.dart';
import '../../widgets/widgets.dart';
import '../vouchers/voucher_detail_dialog.dart';
import '../vouchers/voucher_form_dialog.dart';

class CustodyScreen extends StatefulWidget {
  const CustodyScreen({super.key, required this.apiService, this.currentUser});

  final ApiService apiService;
  final UserModel? currentUser;

  @override
  State<CustodyScreen> createState() => _CustodyScreenState();
}

class _CustodyScreenState extends State<CustodyScreen> {
  static final RegExp _nonNegativeMoneyRegex = RegExp(r'^\d+(\.\d{1,2})?$');

  bool get _isSupervisor => widget.currentUser?.isSupervisor ?? false;
  bool get _isReadOnlyBoard => widget.currentUser?.isReadOnlyBoard ?? false;
  bool get _canViewAllCustodies => widget.currentUser != null && !_isSupervisor;

  bool _isLoading = true;
  bool _isLoadingStatement = false;
  bool _custodyNotFound = false;
  String? _errorMessage;

  List<CustodyOverviewModel> _allCustodies = const [];
  int? _selectedCustodyId;
  CustodyOverviewModel? _overview;
  CustodyStatementModel? _statement;

  // Date-range filters
  String? _fromDate;
  String? _toDate;

  // Inline setup form state
  final _setupFormKey = GlobalKey<FormState>();
  final _nameController = TextEditingController(
    text: 'العهدة النقدية الرئيسية',
  );
  final _openingBalanceController = TextEditingController(text: '0.00');
  String _openedOn = AppFormatters.todayIso();
  bool _isCreating = false;
  String? _setupError;

  @override
  void initState() {
    super.initState();
    _loadCustody();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _openingBalanceController.dispose();
    super.dispose();
  }

  Future<void> _loadCustody() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _custodyNotFound = false;
    });

    try {
      if (_canViewAllCustodies) {
        List<CustodyOverviewModel> allCustodies = const [];
        try {
          allCustodies = await widget.apiService.listCustodies();
        } catch (_) {
          // Fall back to personal custody if listCustodies is unavailable.
        }

        CustodyOverviewModel? myCustody;
        try {
          myCustody = await widget.apiService.getMyCustody();
        } on ApiException catch (e) {
          if (!e.isNotFound && e.code != 'CUSTODY_NOT_FOUND') rethrow;
        }

        if (!mounted) return;
        CustodyOverviewModel? selected;
        if (_selectedCustodyId != null) {
          for (final item in allCustodies) {
            if (item.custody.id == _selectedCustodyId) {
              selected = item;
              break;
            }
          }
        }
        selected ??=
            myCustody ?? (allCustodies.isNotEmpty ? allCustodies.first : null);

        if (selected == null) {
          setState(() {
            _allCustodies = allCustodies;
            _custodyNotFound = true;
            _overview = null;
            _statement = null;
            _isLoading = false;
          });
          return;
        }

        setState(() {
          _allCustodies = allCustodies;
          _selectedCustodyId = selected!.custody.id;
          _overview = selected;
          _custodyNotFound = false;
        });
        await _loadStatement(selected.custody.id);
        return;
      }

      final overview = await widget.apiService.getMyCustody();
      if (!mounted) return;
      setState(() {
        _overview = overview;
        _selectedCustodyId = overview.custody.id;
        _custodyNotFound = false;
      });
      await _loadStatement(overview.custody.id);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.isNotFound || e.code == 'CUSTODY_NOT_FOUND') {
        setState(() {
          _custodyNotFound = true;
          _overview = null;
          _statement = null;
          _isLoading = false;
        });
      } else {
        setState(() {
          _errorMessage = e.message;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            'تعذر تحميل بيانات العهدة النقدية. يرجى المحاولة لاحقًا.';
        _isLoading = false;
      });
    }
  }

  Future<void> _loadStatement(int custodyId) async {
    setState(() {
      _isLoadingStatement = true;
      _errorMessage = null;
    });

    try {
      final statement = await widget.apiService.getCustodyStatement(
        custodyId,
        fromDate: _fromDate,
        toDate: _toDate,
      );
      if (!mounted) return;
      setState(() {
        _statement = statement;
        _isLoading = false;
        _isLoadingStatement = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.message;
        _isLoading = false;
        _isLoadingStatement = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'تعذر تحميل كشف حركة العهدة.';
        _isLoading = false;
        _isLoadingStatement = false;
      });
    }
  }

  Future<void> _createCustody() async {
    if (_isCreating) return;
    if (!(_setupFormKey.currentState?.validate() ?? false)) return;

    setState(() {
      _isCreating = true;
      _setupError = null;
    });

    try {
      final created = await widget.apiService.createCustody(
        name: _nameController.text.trim(),
        openedOn: _openedOn,
        openingBalance: _openingBalanceController.text.trim().isEmpty
            ? '0.00'
            : _openingBalanceController.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _overview = created;
        _custodyNotFound = false;
        _isCreating = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إنشاء العهدة النقدية بنجاح')),
      );
      await _loadStatement(created.custody.id);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _setupError = e.message;
        _isCreating = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _setupError = 'تعذر إنشاء العهدة النقدية. يرجى المحاولة مرة أخرى.';
        _isCreating = false;
      });
    }
  }

  void _clearDateFilter() {
    setState(() {
      _fromDate = null;
      _toDate = null;
    });
    if (_overview != null) {
      _loadStatement(_overview!.custody.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surfaceBg,
      body: RefreshIndicator(
        onRefresh: _loadCustody,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _buildHeader(),
            const SizedBox(height: 16),
            if (_errorMessage != null) ...[
              ErrorBanner(message: _errorMessage!, onRetry: _loadCustody),
              const SizedBox(height: 16),
            ],
            if (_isLoading)
              const LoadingView(message: 'جاري تحميل بيانات العهدة النقدية...')
            else if (_custodyNotFound)
              (_isReadOnlyBoard
                  ? const EmptyState(
                      icon: Icons.account_balance_wallet_outlined,
                      title: 'لا توجد عهد نقدية مسجلة',
                      subtitle: 'لم يتم إنشاء أي عهدة نقدية حتى الآن.',
                    )
                  : _buildInlineSetupForm())
            else if (_overview != null) ...[
              if (_canViewAllCustodies && _allCustodies.isNotEmpty) ...[
                _buildCustodySwitcher(),
                const SizedBox(height: 16),
              ],
              _buildCurrentBalanceHero(_overview!),
              const SizedBox(height: 16),
              _buildDateFilterCard(),
              const SizedBox(height: 16),
              if (_isLoadingStatement)
                const LoadingView(message: 'جاري تحديث كشف العهدة...')
              else if (_statement != null) ...[
                _buildStatementKpis(_statement!),
                const SizedBox(height: 16),
                _buildMovementsTable(_statement!),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _openFundOwnCustodyDialog() async {
    List<BankAccountModel> banks = const [];
    try {
      banks = await widget.apiService.listBankAccounts();
    } catch (_) {
      // Non-fatal: custody_funding works even without bank accounts.
    }
    if (!mounted) return;
    final saved = await showDialog<VoucherModel>(
      context: context,
      barrierDismissible: false,
      builder: (_) => VoucherFormDialog(
        apiService: widget.apiService,
        initialDirection: 'receipt',
        initialPurpose: 'custody_funding',
        projects: const [],
        bankAccounts: banks,
        expenseCategories: const [],
        contractors: const [],
        isSupervisor: false,
        isAdmin: widget.currentUser?.isAdmin ?? false,
      ),
    );
    if (saved != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم حفظ مسودة سند التغذية #${saved.id} — قم بتأكيد السند لتحديث رصيد العهدة',
          ),
        ),
      );
      await showDialog<bool>(
        context: context,
        builder: (_) => VoucherDetailDialog(
          apiService: widget.apiService,
          voucherId: saved.id,
          projects: const [],
          bankAccounts: banks,
          expenseCategories: const [],
          contractors: const [],
          currentUser: widget.currentUser,
        ),
      );
      if (mounted) {
        await _loadCustody();
      }
    }
  }

  Future<void> _openTransferToSupervisorDialog() async {
    final currentUserId = widget.currentUser?.id;
    final targets = _allCustodies.where((c) {
      if (currentUserId != null) {
        return c.custody.holderUserId != currentUserId;
      }
      return c.custody.id != _overview?.custody.id;
    }).toList();
    if (targets.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('لا توجد عهد مشرفين أخرى مسجلة لتحويل التغذية إليها.'),
        ),
      );
      return;
    }

    final transferred = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _TransferCustodyDialog(
        apiService: widget.apiService,
        targets: targets,
      ),
    );

    if (transferred == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تمت تغذية عهدة المشرف بنجاح')),
      );
      await _loadCustody();
    }
  }

  Widget _buildHeader() {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 12,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _isSupervisor ? 'عهدة مصاريف المشرف' : 'العهدة النقدية',
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _isSupervisor
                  ? 'متابعة رصيد عهدة مصاريف المشرف وكشف الحركات الواردة والصادرة'
                  : 'متابعة رصيد العهدة النقدية وكشف الحركات الواردة والصادرة والرصيد التراكمي',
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
            if (widget.currentUser?.isAdmin == true ||
                widget.currentUser?.isTreasury == true)
              FilledButton.icon(
                onPressed: _isLoading ? null : _openFundOwnCustodyDialog,
                icon: const Icon(Icons.add_card_rounded, size: 18),
                label: const Text('تغذية العهدة (سند قبض)'),
              ),
            if ((widget.currentUser?.isAdmin == true ||
                    widget.currentUser?.isTreasury == true) &&
                _overview != null)
              OutlinedButton.icon(
                onPressed: _isLoading ? null : _openTransferToSupervisorDialog,
                icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                label: const Text('تغذية عهدة مشرف'),
              ),
            OutlinedButton.icon(
              onPressed: _isLoading ? null : _loadCustody,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('تحديث'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCustodySwitcher() {
    final currentUserId = widget.currentUser?.id;
    return SectionCard(
      title: 'العهد المسجلة (${_allCustodies.length})',
      subtitle: 'اختر العهدة لعرض رصيدها وكشف حركاتها',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: _allCustodies.map((item) {
          final isSelected = item.custody.id == _overview?.custody.id;
          final holder = item.custody.holder;
          final isMine =
              currentUserId != null &&
              item.custody.holderUserId == currentUserId;
          final holderLabel = holder != null
              ? '${holder.fullName} (${userRoleLabel(holder.role)})'
              : item.custody.name;
          return ChoiceChip(
            selected: isSelected,
            onSelected: (selected) {
              if (!selected || isSelected) return;
              setState(() {
                _selectedCustodyId = item.custody.id;
                _overview = item;
              });
              _loadStatement(item.custody.id);
            },
            label: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    isMine ? '$holderLabel • عهدتي' : holderLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: isSelected
                          ? FontWeight.w700
                          : FontWeight.w500,
                      fontSize: 12.5,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                MoneyText(
                  item.currentBalance,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: isSelected
                      ? AppTheme.primaryColor
                      : AppTheme.textSecondary,
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildInlineSetupForm() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SectionCard(
          title: 'إعداد العهدة النقدية لأول مرة',
          subtitle: 'لا توجد عهدة نقدية مرتبطة بحسابك حاليًا. أدخل البيانات التالية لفتح العهدة وبدء تسجيل السندات النقدية.',
          child: Form(
            key: _setupFormKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_setupError != null) ...[
                  ErrorBanner(
                    message: _setupError!,
                    onDismiss: () => setState(() => _setupError = null),
                  ),
                  const SizedBox(height: 14),
                ],
                TextFormField(
                  controller: _nameController,
                  enabled: !_isCreating,
                  decoration: const InputDecoration(
                    labelText: 'اسم العهدة *',
                    hintText: 'مثال: العهدة النقدية الرئيسية',
                    prefixIcon: Icon(Icons.account_balance_wallet_outlined),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) {
                      return 'يرجى إدخال اسم العهدة';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                DateField(
                  label: 'تاريخ فتح العهدة *',
                  value: _openedOn,
                  enabled: !_isCreating,
                  onChanged: (v) {
                    if (v != null) setState(() => _openedOn = v);
                  },
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) {
                      return 'يرجى اختيار تاريخ فتح العهدة';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _openingBalanceController,
                  enabled: !_isCreating,
                  textDirection: TextDirection.ltr,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'الرصيد الافتتاحي *',
                    hintText: '0.00',
                    suffixText: AppConfig.defaultCurrency,
                    prefixIcon: Icon(Icons.payments_outlined),
                  ),
                  validator: (v) {
                    final raw = v?.trim() ?? '';
                    if (raw.isEmpty) {
                      return 'يرجى إدخال الرصيد الافتتاحي (أو 0.00)';
                    }
                    if (!_nonNegativeMoneyRegex.hasMatch(raw)) {
                      return 'أدخل مبلغًا صحيحًا غير سالب (بحد أقصى منزلتين عشريتين)';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 20),
                SizedBox(
                  height: 46,
                  child: FilledButton.icon(
                    onPressed: _isCreating ? null : _createCustody,
                    icon: _isCreating
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.add_circle_outline_rounded),
                    label: Text(
                      _isCreating
                          ? 'جاري إنشاء العهدة...'
                          : 'إنشاء العهدة النقدية',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCurrentBalanceHero(CustodyOverviewModel overview) {
    final custody = overview.custody;
    return Card(
      color: AppTheme.primaryColor,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          runSpacing: 16,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.account_balance_wallet_rounded,
                    color: Colors.white,
                    size: 30,
                  ),
                ),
                const SizedBox(width: 16),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        custody.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'تاريخ الفتح: ${custody.openedOn}${custody.holder != null ? '  •  أمين العهدة: ${custody.holder!.fullName}' : ''}',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'الرصيد الحالي المتاح في العهدة',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  MoneyText(
                    overview.currentBalance,
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDateFilterCard() {
    return SectionCard(
      title: 'تصفية كشف الحركة حسب التاريخ',
      child: ResponsiveFormGrid(
        minColumnWidth: 220,
        fields: [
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
        actions: [
          FilledButton.icon(
            onPressed: _isLoadingStatement || _overview == null
                ? null
                : () => _loadStatement(_overview!.custody.id),
            icon: const Icon(Icons.filter_alt_outlined, size: 18),
            label: const Text('عرض الكشف'),
          ),
          if (_fromDate != null || _toDate != null)
            OutlinedButton.icon(
              onPressed: _isLoadingStatement ? null : _clearDateFilter,
              icon: const Icon(Icons.clear_all_rounded, size: 18),
              label: const Text('مسح التصفية'),
            ),
        ],
      ),
    );
  }

  Widget _buildStatementKpis(CustodyStatementModel statement) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 900;
        final isMedium = constraints.maxWidth >= 560;
        final cols = isWide ? 4 : (isMedium ? 2 : 1);
        final cardWidth = (constraints.maxWidth - (cols - 1) * 12) / cols;

        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _CustodyKpiCard(
              width: cardWidth,
              title: 'رصيد أول الفترة',
              amount: statement.openingBalance,
              icon: Icons.flag_outlined,
              color: AppTheme.primaryColor,
            ),
            _CustodyKpiCard(
              width: cardWidth,
              title: 'إجمالي الوارد (القبض والتمويل)',
              amount: statement.totalInflows,
              icon: Icons.arrow_downward_rounded,
              color: AppTheme.positiveColor,
            ),
            _CustodyKpiCard(
              width: cardWidth,
              title: 'إجمالي الصادر (الصرف)',
              amount: statement.totalOutflows,
              icon: Icons.arrow_upward_rounded,
              color: AppTheme.negativeColor,
            ),
            _CustodyKpiCard(
              width: cardWidth,
              title: 'رصيد آخر الفترة',
              amount: statement.closingBalance,
              icon: Icons.account_balance_outlined,
              color: AppTheme.secondaryColor,
            ),
          ],
        );
      },
    );
  }

  Widget _buildMovementsTable(CustodyStatementModel statement) {
    final movements = statement.movements;
    return SectionCard(
      title: 'كشف حركات العهدة النقدية',
      subtitle: 'عدد الحركات: ${movements.length}',
      padding: EdgeInsets.zero,
      child: movements.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: EmptyState(
                title: 'لا توجد حركات خلال الفترة المحددة',
                subtitle: 'تظهر هنا جميع السندات النقدية المؤكدة وتمويل وإرجاع العهدة',
                icon: Icons.swap_vert_rounded,
              ),
            )
          : LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth < 720) {
                  return ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(12),
                    itemCount: movements.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, idx) =>
                        _buildMovementMobileCard(movements[idx]),
                  );
                }
                return WebDataTableScroll(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 920),
                    child: DataTable(
                      columns: const [
                        DataColumn(label: Text('التاريخ')),
                        DataColumn(label: Text('نوع الحركة')),
                        DataColumn(label: Text('رقم السند')),
                        DataColumn(label: Text('الطرف')),
                        DataColumn(label: Text('البيان / الملاحظة')),
                        DataColumn(label: Text('المبلغ'), numeric: true),
                        DataColumn(
                          label: Text('الرصيد التراكمي'),
                          numeric: true,
                        ),
                      ],
                      rows: movements.map((m) {
                        final isOutflow = m.movementType == 'outflow';
                        final isInflow = m.movementType == 'inflow';
                        final badgeColor = isInflow
                            ? AppTheme.positiveColor
                            : isOutflow
                            ? AppTheme.negativeColor
                            : AppTheme.infoColor;

                        return DataRow(
                          cells: [
                            DataCell(
                              Text(
                                m.effectiveDate,
                                style: AppTypography.tabular(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            DataCell(
                              StatusBadge(
                                label: AppFormatters.movementTypeLabel(
                                  m.movementType,
                                ),
                                color: badgeColor,
                              ),
                            ),
                            DataCell(
                              Text(
                                m.voucher?.voucherNo ??
                                    (m.voucher != null
                                        ? '#${m.voucher!.id}'
                                        : '-'),
                                style: AppTypography.code(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            DataCell(Text(m.voucher?.partyName ?? '-')),
                            DataCell(
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 260,
                                ),
                                child: Text(
                                  m.note ??
                                      (m.voucher != null
                                          ? AppFormatters.voucherPurposeLabel(
                                              m.voucher!.purpose,
                                            )
                                          : '-'),
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 2,
                                ),
                              ),
                            ),
                            DataCell(MoneyText(m.amount, color: badgeColor)),
                            DataCell(
                              MoneyText(
                                m.runningBalance,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildMovementMobileCard(CustodyMovementItem m) {
    final isOutflow = m.movementType == 'outflow';
    final isInflow = m.movementType == 'inflow';
    final badgeColor = isInflow
        ? AppTheme.positiveColor
        : isOutflow
        ? AppTheme.negativeColor
        : AppTheme.infoColor;

    final voucherLabel =
        m.voucher?.voucherNo ??
        (m.voucher != null ? '#${m.voucher!.id}' : null);
    final noteText =
        m.note ??
        (m.voucher != null
            ? AppFormatters.voucherPurposeLabel(m.voucher!.purpose)
            : '-');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              StatusBadge(
                label: AppFormatters.movementTypeLabel(m.movementType),
                color: badgeColor,
              ),
              const SizedBox(width: 8),
              if (voucherLabel != null)
                Text(
                  voucherLabel,
                  style: AppTypography.code(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                    color: AppTheme.primaryColor,
                  ),
                ),
              const Spacer(),
              Text(
                m.effectiveDate,
                style: AppTypography.tabular(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (m.voucher?.partyName != null &&
                        m.voucher!.partyName.isNotEmpty)
                      Text(
                        m.voucher!.partyName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    Text(
                      noteText,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  MoneyText(
                    m.amount,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: badgeColor,
                  ),
                  const SizedBox(height: 2),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'الرصيد: ',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      MoneyText(
                        m.runningBalance,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CustodyKpiCard extends StatelessWidget {
  const _CustodyKpiCard({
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

class _TransferCustodyDialog extends StatefulWidget {
  const _TransferCustodyDialog({
    required this.apiService,
    required this.targets,
  });

  final ApiService apiService;
  final List<CustodyOverviewModel> targets;

  @override
  State<_TransferCustodyDialog> createState() => _TransferCustodyDialogState();
}

class _TransferCustodyDialogState extends State<_TransferCustodyDialog> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  late int _selectedTargetId;
  String _effectiveDate = AppFormatters.todayIso();
  bool _submitting = false;
  String? _dialogError;

  @override
  void initState() {
    super.initState();
    _selectedTargetId = widget.targets.first.custody.id;
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _dialogError = null;
    });
    try {
      await widget.apiService.transferCustody(
        targetCustodyId: _selectedTargetId,
        amount: _amountCtrl.text.trim(),
        effectiveDate: _effectiveDate,
        note: _noteCtrl.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _dialogError = e.message;
        _submitting = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _dialogError = AppErrorMessages.friendly(
          e,
          fallback: 'تعذر تنفيذ التحويل.',
        );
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
        title: const Text('تغذية عهدة مشرف من الصندوق'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ActiveCompanyBanner(
                    client: widget.apiService.client,
                    compact: true,
                  ),
                  const SizedBox(height: 10),
                  if (_dialogError != null) ...[
                    ErrorBanner(
                      message: _dialogError!,
                      onDismiss: () => setState(() => _dialogError = null),
                    ),
                    const SizedBox(height: 12),
                  ],
                  DropdownButtonFormField<int>(
                    initialValue: _selectedTargetId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'العهدة المستلمة *',
                    ),
                    items: widget.targets.map((item) {
                      final holder = item.custody.holder;
                      final label = holder != null
                          ? '${holder.fullName} (${item.custody.name})'
                          : item.custody.name;
                      return DropdownMenuItem<int>(
                        value: item.custody.id,
                        child: Text(label, overflow: TextOverflow.ellipsis),
                      );
                    }).toList(),
                    onChanged: _submitting
                        ? null
                        : (v) {
                            if (v != null) {
                              setState(() => _selectedTargetId = v);
                            }
                          },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _amountCtrl,
                    enabled: !_submitting,
                    textDirection: TextDirection.ltr,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'مبلغ التغذية *',
                      hintText: '0.00',
                      suffixText: AppConfig.defaultCurrency,
                    ),
                    validator: (v) {
                      final parsed = double.tryParse((v ?? '').trim());
                      if (parsed == null || parsed <= 0) {
                        return 'يرجى إدخال مبلغ موجب';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  DateField(
                    label: 'تاريخ التحويل *',
                    value: _effectiveDate,
                    enabled: !_submitting,
                    onChanged: (v) {
                      if (v != null) {
                        setState(() => _effectiveDate = v);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _noteCtrl,
                    enabled: !_submitting,
                    decoration: const InputDecoration(
                      labelText: 'ملاحظة (اختياري)',
                      hintText: 'مثال: عهدة مصاريف مشروع الفلل',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _submitting
                ? null
                : () => Navigator.of(context).pop(false),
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
                : const Text('تحويل التغذية'),
          ),
        ],
      ),
    );
  }
}
