import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../models/models.dart';
import '../../services/services.dart';
import '../../widgets/widgets.dart';
import 'bank_dialogs.dart';

class BanksScreen extends StatefulWidget {
  const BanksScreen({
    super.key,
    required this.apiService,
    this.currentUser,
  });

  final ApiService apiService;
  final UserModel? currentUser;

  @override
  State<BanksScreen> createState() => _BanksScreenState();
}

class _BanksScreenState extends State<BanksScreen> {
  bool get _isReadOnly =>
      widget.currentUser?.isBoardMember == true ||
      widget.currentUser?.isSupervisor == true;
  bool _loadingAccounts = true;
  String? _accountsError;
  List<BankAccountModel> _accounts = const [];
  BankAccountModel? _selectedAccount;

  String? _fromDate;
  String? _toDate;
  bool _loadingStatement = false;
  String? _statementError;
  BankStatementModel? _statement;
  int _statementRequestSeq = 0;

  final Set<int> _downloadingAttachmentIds = {};

  @override
  void initState() {
    super.initState();
    _loadAccounts();
  }

  Future<void> _loadAccounts({int? keepSelectedId}) async {
    setState(() {
      _loadingAccounts = true;
      _accountsError = null;
    });
    try {
      final list = await widget.apiService.listBankAccounts();
      if (!mounted) return;
      final targetId = keepSelectedId ?? _selectedAccount?.id;
      BankAccountModel? nextSelected;
      if (targetId != null) {
        for (final acc in list) {
          if (acc.id == targetId) {
            nextSelected = acc;
            break;
          }
        }
      }
      nextSelected ??= list.isNotEmpty ? list.first : null;
      setState(() {
        _accounts = list;
        _selectedAccount = nextSelected;
        _loadingAccounts = false;
      });
      if (nextSelected != null) {
        await _loadStatement(nextSelected.id);
      } else {
        setState(() => _statement = null);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _accountsError = e.message;
        _loadingAccounts = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _accountsError = 'تعذر تحميل الحسابات البنكية: $e';
        _loadingAccounts = false;
      });
    }
  }

  Future<void> _loadStatement(int bankAccountId) async {
    final requestSeq = ++_statementRequestSeq;
    setState(() {
      _loadingStatement = true;
      _statementError = null;
    });
    try {
      final statement = await widget.apiService.getBankStatement(
        bankAccountId,
        fromDate: _fromDate,
        toDate: _toDate,
      );
      if (!mounted ||
          requestSeq != _statementRequestSeq ||
          _selectedAccount?.id != bankAccountId) {
        return;
      }
      setState(() {
        _statement = statement;
        _loadingStatement = false;
      });
    } on ApiException catch (e) {
      if (!mounted || requestSeq != _statementRequestSeq) return;
      setState(() {
        _statementError = e.message;
        _loadingStatement = false;
      });
    } catch (e) {
      if (!mounted || requestSeq != _statementRequestSeq) return;
      setState(() {
        _statementError = 'تعذر تحميل كشف الحساب البنكي: $e';
        _loadingStatement = false;
      });
    }
  }

  Future<void> _onCreateBankAccount() async {
    final created = await showCreateBankAccountDialog(
      context,
      apiService: widget.apiService,
    );
    if (created != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم إنشاء الحساب البنكي ${created.bankAccount.displayName}'),
        ),
      );
      await _loadAccounts(keepSelectedId: created.bankAccount.id);
    }
  }

  Future<void> _onDownloadProof(AttachmentModel attachment) async {
    if (_downloadingAttachmentIds.contains(attachment.id)) return;
    setState(() => _downloadingAttachmentIds.add(attachment.id));
    try {
      await openOrDownloadAttachment(
        context,
        apiService: widget.apiService,
        attachment: attachment,
      );
    } finally {
      if (mounted) {
        setState(() => _downloadingAttachmentIds.remove(attachment.id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () => _loadAccounts(keepSelectedId: _selectedAccount?.id),
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
          SectionCard(
            title: 'الحسابات البنكية (${_accounts.length})',
            subtitle: 'اختر حسابًا بنكيًا لعرض كشف الحركات وأرشيف الإثباتات والمرفقات',
            trailing: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _loadingAccounts ? null : () => _loadAccounts(),
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('تحديث'),
                ),
                if (!_isReadOnly)
                  FilledButton.icon(
                    onPressed: _onCreateBankAccount,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('حساب بنكي جديد'),
                  ),
              ],
            ),
            child: _accountsError != null
                ? ErrorBanner(
                    message: _accountsError!,
                    onRetry: () => _loadAccounts(),
                  )
                : _loadingAccounts
                    ? const LoadingView(message: 'جاري تحميل الحسابات البنكية...')
                    : _accounts.isEmpty
                        ? EmptyState(
                            title: 'لا توجد حسابات بنكية مسجلة',
                            subtitle:
                                'أضف حسابًا بنكيًا لتسجيل التحويلات والشيكات وكشوف الحساب.',
                            icon: Icons.account_balance_outlined,
                            action: _isReadOnly
                                ? null
                                : FilledButton.icon(
                                    onPressed: _onCreateBankAccount,
                                    icon: const Icon(Icons.add),
                                    label: const Text('إضافة حساب بنكي'),
                                  ),
                          )
                        : Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: _accounts
                                .map(_buildBankAccountCard)
                                .toList(),
                          ),
          ),
          if (_selectedAccount != null) ...[
            const SizedBox(height: 16),
            _buildStatementSection(_selectedAccount!),
          ],
        ],
      ),
      ),
    );
  }

  Widget _buildBankAccountCard(BankAccountModel acc) {
    final isSelected = _selectedAccount?.id == acc.id;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        if (_selectedAccount?.id == acc.id) return;
        setState(() => _selectedAccount = acc);
        _loadStatement(acc.id);
      },
      child: Container(
        width: 310,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isSelected
              ? AppTheme.primaryColor.withValues(alpha: 0.08)
              : AppTheme.surfaceBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? AppTheme.primaryColor : AppTheme.borderColor,
            width: isSelected ? 1.8 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.account_balance_rounded,
                  color: isSelected ? AppTheme.primaryColor : AppTheme.textSecondary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    acc.bankName,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                StatusBadge.activeFlag(acc.isActive),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${acc.accountLabel} • ****${acc.accountLast4}',
              style: const TextStyle(
                fontSize: 12.5,
                color: AppTheme.textSecondary,
              ),
            ),
            const SizedBox(height: 10),
            const Divider(),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'الرصيد الحالي:',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppTheme.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                MoneyText(
                  acc.currentBalance ?? '0.00',
                  color: AppTheme.primaryColor,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'تاريخ الافتتاح: ${acc.openedOn}',
              style: const TextStyle(
                fontSize: 11.5,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatementSection(BankAccountModel account) {
    return SectionCard(
      title: 'كشف الحساب البنكي وأرشيف الإثباتات — ${account.displayName}',
      subtitle: 'تصفية الحركات البنكية حسب الفترة الزمنية ومعاينة/تنزيل المرفقات',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 210,
                child: DateField(
                  label: 'من تاريخ',
                  value: _fromDate,
                  allowClear: true,
                  onChanged: (v) => setState(() => _fromDate = v),
                ),
              ),
              SizedBox(
                width: 210,
                child: DateField(
                  label: 'إلى تاريخ',
                  value: _toDate,
                  allowClear: true,
                  onChanged: (v) => setState(() => _toDate = v),
                ),
              ),
              FilledButton.icon(
                onPressed: _loadingStatement
                    ? null
                    : () => _loadStatement(account.id),
                icon: const Icon(Icons.filter_alt_outlined, size: 18),
                label: const Text('تطبيق الفترة'),
              ),
              if (_fromDate != null || _toDate != null)
                TextButton.icon(
                  onPressed: _loadingStatement
                      ? null
                      : () {
                          setState(() {
                            _fromDate = null;
                            _toDate = null;
                          });
                          _loadStatement(account.id);
                        },
                  icon: const Icon(Icons.clear, size: 17),
                  label: const Text('مسح التصفية'),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (_statementError != null)
            ErrorBanner(
              message: _statementError!,
              onRetry: () => _loadStatement(account.id),
            )
          else if (_loadingStatement && _statement == null)
            _buildStatementSkeleton()
          else if (_statement != null) ...[
            if (_loadingStatement) ...[
              const LinearProgressIndicator(minHeight: 3),
              const SizedBox(height: 8),
            ],
            Opacity(
              opacity: _loadingStatement ? 0.65 : 1.0,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      _BankKpiCard(
                        label: 'الرصيد الافتتاحي للفترة',
                        amount: _statement!.openingBalance,
                        color: AppTheme.textPrimary,
                      ),
                      _BankKpiCard(
                        label: 'إجمالي الوارد (إيداعات)',
                        amount: _statement!.totalInflows,
                        color: AppTheme.positiveColor,
                      ),
                      _BankKpiCard(
                        label: 'إجمالي الصادر (مسحوبات)',
                        amount: _statement!.totalOutflows,
                        color: AppTheme.negativeColor,
                      ),
                      _BankKpiCard(
                        label: 'الرصيد الختامي',
                        amount: _statement!.closingBalance,
                        color: AppTheme.primaryColor,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (_statement!.transactions.isEmpty)
                    const EmptyState(
                      title: 'لا توجد حركات بنكية في هذه الفترة',
                      subtitle: 'جرّب تغيير نطاق التاريخ أو تسجيل حركات عبر السندات والشيكات.',
                      icon: Icons.receipt_long_outlined,
                    )
                  else
                    LayoutBuilder(
                      builder: (context, constraints) {
                        if (constraints.maxWidth < 600) {
                          return _buildMobileTransactionsList();
                        }
                        return _buildDesktopTransactionsTable();
                      },
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStatementSkeleton() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: List.generate(
            4,
            (_) => Container(
              width: 180,
              height: 76,
              decoration: BoxDecoration(
                color: AppTheme.borderColor.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        ...List.generate(
          3,
          (_) => Container(
            height: 64,
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: AppTheme.borderColor.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMobileTransactionsList() {
    return Column(
      children: _statement!.transactions.map((tx) {
        final isInflow = tx.direction == 'inflow';
        final partyAndVoucher = tx.voucher != null
            ? '${tx.voucher!.voucherNo ?? '#${tx.voucher!.id}'} • ${tx.voucher!.partyName}'
            : (tx.note ?? '—');

        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      tx.effectiveDate,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    StatusBadge(
                      label: isInflow ? 'وارد' : 'صادر',
                      color: isInflow
                          ? AppTheme.positiveColor
                          : AppTheme.negativeColor,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '${AppFormatters.bankTransactionTypeLabel(tx.transactionType)} • $partyAndVoucher',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
                if (tx.bankReference != null && tx.bankReference!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'المرجع: ${tx.bankReference}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
                const Divider(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'المبلغ',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                        MoneyText(
                          tx.amount,
                          color: isInflow
                              ? AppTheme.positiveColor
                              : AppTheme.negativeColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text(
                          'الرصيد الجاري',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                        MoneyText(
                          tx.runningBalance,
                          fontWeight: FontWeight.w700,
                        ),
                      ],
                    ),
                  ],
                ),
                if (tx.attachments.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: tx.attachments.map((att) {
                      final busy = _downloadingAttachmentIds.contains(att.id);
                      return ActionChip(
                        avatar: busy
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.attach_file_rounded, size: 16),
                        label: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 210),
                          child: Text(
                            att.originalName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textDirection: TextDirection.ltr,
                          ),
                        ),
                        onPressed: busy ? null : () => _onDownloadProof(att),
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildDesktopTransactionsTable() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columns: const [
          DataColumn(label: Text('التاريخ')),
          DataColumn(label: Text('نوع الحركة')),
          DataColumn(label: Text('الاتجاه')),
          DataColumn(label: Text('المبلغ')),
          DataColumn(label: Text('الرصيد الجاري')),
          DataColumn(label: Text('المرجع البنكي')),
          DataColumn(label: Text('السند / الطرف')),
          DataColumn(label: Text('المرفقات / الإثباتات')),
                  ],
                  rows: _statement!.transactions.map((tx) {
                    final isInflow = tx.direction == 'inflow';
                    final partyAndVoucher = tx.voucher != null
                        ? '${tx.voucher!.voucherNo ?? '#${tx.voucher!.id}'} • ${tx.voucher!.partyName}'
                        : (tx.note ?? '—');

                    return DataRow(
                      cells: [
                        DataCell(Text(tx.effectiveDate)),
                        DataCell(
                          Text(
                            AppFormatters.bankTransactionTypeLabel(
                              tx.transactionType,
                            ),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        DataCell(
                          StatusBadge(
                            label: isInflow ? 'وارد' : 'صادر',
                            color: isInflow
                                ? AppTheme.positiveColor
                                : AppTheme.negativeColor,
                            icon: isInflow
                                ? Icons.arrow_downward_rounded
                                : Icons.arrow_upward_rounded,
                          ),
                        ),
                        DataCell(
                          MoneyText(
                            tx.amount,
                            color: isInflow
                                ? AppTheme.positiveColor
                                : AppTheme.negativeColor,
                          ),
                        ),
                        DataCell(
                          MoneyText(
                            tx.runningBalance,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                        DataCell(Text(tx.bankReference ?? '—')),
                        DataCell(
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 230),
                            child: Text(
                              partyAndVoucher,
                              overflow: TextOverflow.ellipsis,
                              maxLines: 2,
                            ),
                          ),
                        ),
                        DataCell(
                          tx.attachments.isEmpty
                              ? const Text(
                                  '—',
                                  style: TextStyle(color: AppTheme.textSecondary),
                                )
                              : Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: tx.attachments.map((att) {
                                    final busy = _downloadingAttachmentIds
                                        .contains(att.id);
                                    return ActionChip(
                                      avatar: busy
                                          ? const SizedBox(
                                              width: 14,
                                              height: 14,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                              ),
                                            )
                                          : const Icon(
                                              Icons.attach_file_rounded,
                                              size: 16,
                                            ),
                                      label: Text(
                                        att.originalName,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      onPressed: busy
                                          ? null
                                          : () => _onDownloadProof(att),
                                    );
                                  }).toList(),
                                ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              );
  }
}

class _BankKpiCard extends StatelessWidget {
  const _BankKpiCard({
    required this.label,
    required this.amount,
    required this.color,
  });

  final String label;
  final String amount;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 215,
      padding: const EdgeInsets.all(14),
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
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
        ],
      ),
    );
  }
}
