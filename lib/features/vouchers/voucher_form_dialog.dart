import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../models/models.dart';
import '../../services/offline_queue_service.dart';
import '../../services/services.dart';
import '../../widgets/widgets.dart';
import 'contractor_account_summary_card.dart';
import 'money_math.dart';

class VoucherFormDialog extends StatefulWidget {
  const VoucherFormDialog({
    super.key,
    required this.apiService,
    this.existingDraft,
    this.initialExtract,
    this.initialDirection,
    this.initialPurpose,
    required this.projects,
    required this.bankAccounts,
    required this.expenseCategories,
    required this.contractors,
    this.isSupervisor = false,
    this.isAdmin = false,
  });

  final ApiService apiService;
  final VoucherModel? existingDraft;
  final ContractorExtractModel? initialExtract;
  final String? initialDirection;
  final String? initialPurpose;
  final List<ProjectModel> projects;
  final List<BankAccountModel> bankAccounts;
  final List<ExpenseCategoryModel> expenseCategories;
  final List<ContractorModel> contractors;
  final bool isSupervisor;
  final bool isAdmin;

  @override
  State<VoucherFormDialog> createState() => _VoucherFormDialogState();
}

class _DraftLineState {
  _DraftLineState({
    String amount = '',
    String description = '',
    this.projectId,
    this.contractorId,
    this.contractorAccountId,
    this.extractId,
    this.expenseCategoryId,
    this.costEntryId,
    this.revenueEntryId,
  }) : amountController = TextEditingController(text: amount),
       descriptionController = TextEditingController(text: description);

  final TextEditingController amountController;
  final TextEditingController descriptionController;

  int? projectId;
  int? contractorId;
  int? contractorAccountId;
  int? extractId;
  int? expenseCategoryId;
  int? costEntryId;
  int? revenueEntryId;

  void dispose() {
    amountController.dispose();
    descriptionController.dispose();
  }
}

class _VoucherFormDialogState extends State<VoucherFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _scrollController = ScrollController();

  final _partyNameKey = GlobalKey();
  final _amountKey = GlobalKey();
  final _bankRefKey = GlobalKey();
  final _chequeNoKey = GlobalKey();
  final _overrideReasonKey = GlobalKey();

  final _partyNameFocus = FocusNode();
  final _amountFocus = FocusNode();
  final _bankRefFocus = FocusNode();
  final _chequeNoFocus = FocusNode();
  final _overrideReasonFocus = FocusNode();

  bool _submittedOnce = false;

  late String _direction;
  late String _purpose;
  late String _paymentMethod;
  late String _voucherDate;

  final _partyNameController = TextEditingController();
  final _amountController = TextEditingController();
  final _descriptionController = TextEditingController();

  // Bank transfer fields
  int? _bankAccountId;
  final _bankReferenceController = TextEditingController();
  String? _bankExecutionDate;

  // Cheque fields
  final _chequeNoController = TextEditingController();
  String _chequeIssuedOn = AppFormatters.todayIso();
  String _chequeDueOn = AppFormatters.todayIso();

  // Admin extract override fields
  bool _extractOverrideEnabled = false;
  final _extractOverrideReasonController = TextEditingController();

  bool get _isExtractOverrideActive =>
      widget.isAdmin &&
      _purpose == 'contractor_payment' &&
      _extractOverrideEnabled;

  bool _autoSumLines = true;
  bool _isSaving = false;
  String? _errorMessage;

  final List<_DraftLineState> _lines = [];

  // Caches for async dropdowns
  final Map<int, ContractorDetailModel> _contractorDetailsCache = {};
  final Map<int, bool> _loadingContractor = {};
  final Map<int, ContractorAccountStatement> _accountStatementCache = {};
  final Map<int, List<ContractorExtractModel>> _accountExtractsCache = {};
  final Map<int, bool> _loadingAccountExtracts = {};

  final Map<int, List<ProjectCostEntryModel>> _projectCostsCache = {};
  final Map<int, bool> _loadingProjectCosts = {};

  final Map<int, List<ProjectRevenueModel>> _projectRevenuesCache = {};
  final Map<int, bool> _loadingProjectRevenues = {};

  late List<ExpenseCategoryModel> _expenseCategories;
  bool _loadingExpenseCategories = false;

  // Pending transfer proof attachment to upload after saving draft
  PickedAttachmentData? _pendingProof;

  bool get _isEditing => widget.existingDraft != null;

  int? get _defaultDirectExpenseCategoryId {
    final active = _expenseCategories.where((c) => c.isActive).firstOrNull;
    return (active ?? _expenseCategories.firstOrNull)?.id;
  }

  List<ExpenseCategoryModel> _selectableCategoriesFor(int? selectedCategoryId) {
    final list = _expenseCategories
        .where((c) => c.isActive || c.id == selectedCategoryId)
        .toList();
    return list.isNotEmpty ? list : _expenseCategories;
  }

  void _applyDefaultCategoryToDirectExpenseLines() {
    if (_purpose != 'direct_expense') return;
    final defaultId = _defaultDirectExpenseCategoryId;
    if (defaultId == null) return;
    for (final line in _lines) {
      if (line.expenseCategoryId == null && line.costEntryId == null) {
        line.expenseCategoryId = defaultId;
      }
    }
  }

  Future<void> _ensureExpenseCategoriesLoaded() async {
    if (_expenseCategories.isNotEmpty || _loadingExpenseCategories) return;
    setState(() => _loadingExpenseCategories = true);
    try {
      final fetched = await widget.apiService.listExpenseCategories();
      if (!mounted) return;
      setState(() {
        _expenseCategories = fetched;
        _loadingExpenseCategories = false;
        _applyDefaultCategoryToDirectExpenseLines();
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingExpenseCategories = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _expenseCategories = List<ExpenseCategoryModel>.from(
      widget.expenseCategories,
    );
    final draft = widget.existingDraft;
    if (draft != null) {
      _direction = draft.direction;
      _purpose = draft.purpose;
      _paymentMethod = draft.paymentMethod;
      _voucherDate = draft.voucherDate;
      _partyNameController.text = draft.partyName;
      _amountController.text = draft.amount;
      _descriptionController.text = draft.description ?? '';
      _bankAccountId = draft.bankAccountId;
      _bankReferenceController.text = draft.bankReference ?? '';
      _bankExecutionDate = draft.bankExecutionDate;
      _chequeNoController.text =
          draft.draftChequeNo ?? draft.cheque?.chequeNo ?? '';
      _chequeIssuedOn =
          draft.draftChequeIssuedOn ??
          draft.cheque?.issuedOn ??
          draft.voucherDate;
      _chequeDueOn =
          draft.draftChequeDueOn ?? draft.cheque?.dueOn ?? draft.voucherDate;
      final existingOverride = draft.extractOverrideReason?.trim() ?? '';
      _extractOverrideReasonController.text = existingOverride;
      _extractOverrideEnabled =
          widget.isAdmin &&
          draft.purpose == 'contractor_payment' &&
          (existingOverride.isNotEmpty ||
              draft.lines.any((l) => l.extractId == null));

      if (draft.lines.isNotEmpty) {
        for (final l in draft.lines) {
          final resolvedCostEntryId = widget.isSupervisor
              ? null
              : l.costEntryId;
          final resolvedCategoryId =
              l.expenseCategoryId ??
              (_purpose == 'direct_expense' && resolvedCostEntryId == null
                  ? _defaultDirectExpenseCategoryId
                  : null);
          final lineState = _DraftLineState(
            amount: l.amount,
            description: l.description ?? '',
            projectId: l.projectId,
            contractorId: l.contractorAccount?.contractorId,
            contractorAccountId: l.contractorAccountId,
            extractId: l.extractId,
            expenseCategoryId: resolvedCategoryId,
            costEntryId: resolvedCostEntryId,
            revenueEntryId: l.revenueEntryId,
          );
          _lines.add(lineState);
        }
      } else {
        _lines.add(
          _DraftLineState(
            amount: draft.amount,
            expenseCategoryId: _purpose == 'direct_expense'
                ? _defaultDirectExpenseCategoryId
                : null,
          ),
        );
      }
      _hydrateExistingLines();
    } else if (widget.initialExtract != null) {
      final ext = widget.initialExtract!;
      final acc = ext.contractorAccount;
      _direction = 'disbursement';
      _purpose = 'contractor_payment';
      _paymentMethod = 'cash';
      _voucherDate = AppFormatters.todayIso();
      _bankExecutionDate = AppFormatters.todayIso();
      _partyNameController.text = acc?.contractor?.name ?? '';
      _amountController.text = ext.remainingAmount;
      _descriptionController.text = 'صرف مستخلص ${ext.extractNo}';
      _accountExtractsCache[ext.contractorAccountId] = [ext];
      _lines.add(
        _DraftLineState(
          amount: ext.remainingAmount,
          description: ext.workSummary,
          projectId: acc?.projectId,
          contractorId: acc?.contractorId,
          contractorAccountId: ext.contractorAccountId,
          extractId: ext.id,
          expenseCategoryId: acc?.expenseCategoryId,
        ),
      );
      _hydrateExistingLines();
    } else {
      _direction = widget.initialDirection ?? 'disbursement';
      _purpose =
          widget.initialPurpose ??
          (_direction == 'receipt'
              ? 'custody_funding'
              : (widget.isSupervisor
                    ? 'direct_expense'
                    : 'contractor_payment'));
      _paymentMethod = 'cash';
      _voucherDate = AppFormatters.todayIso();
      _bankExecutionDate = AppFormatters.todayIso();
      _lines.add(
        _DraftLineState(
          projectId:
              (_purpose == 'direct_expense' && widget.projects.length == 1)
              ? widget.projects.first.id
              : null,
          expenseCategoryId: _purpose == 'direct_expense'
              ? _defaultDirectExpenseCategoryId
              : null,
        ),
      );
      _hydrateExistingLines();
    }
    if (_expenseCategories.isEmpty &&
        (_purpose == 'direct_expense' ||
            _purpose == 'contractor_payment' ||
            _purpose == 'other')) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _ensureExpenseCategoriesLoaded();
      });
    }
  }

  Future<void> _hydrateExistingLines() async {
    for (final line in _lines) {
      if (_purpose == 'contractor_payment') {
        if (line.contractorId != null) {
          await _ensureContractorDetail(line.contractorId!);
        } else if (line.contractorAccountId != null) {
          await _loadStatementForAccount(line.contractorAccountId!, line);
        }
        if (line.contractorAccountId != null) {
          await _ensureAccountExtracts(line.contractorAccountId!);
        }
      } else if (_purpose == 'direct_expense' &&
          !widget.isSupervisor &&
          line.projectId != null) {
        await _ensureProjectCosts(line.projectId!);
      } else if (_purpose == 'client_receipt' && line.projectId != null) {
        await _ensureProjectRevenues(line.projectId!);
      }
    }
  }

  /// A pending draft on [extract] that belongs to a voucher other than this one.
  ExtractPendingDraftVoucher? _blockingDraft(ContractorExtractModel? extract) {
    final draft = extract?.pendingDraftVoucher;
    if (draft == null || draft.id == widget.existingDraft?.id) return null;
    return draft;
  }

  Future<void> _ensureAccountExtracts(int accountId) async {
    if (_loadingAccountExtracts[accountId] == true) return;
    setState(() => _loadingAccountExtracts[accountId] = true);
    try {
      final list = await widget.apiService.listExtracts(
        contractorAccountId: accountId,
      );
      if (!mounted) return;
      setState(() {
        _accountExtractsCache[accountId] = list;
        _loadingAccountExtracts[accountId] = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingAccountExtracts[accountId] = false);
    }
  }

  Future<void> _loadStatementForAccount(
    int accountId,
    _DraftLineState line,
  ) async {
    try {
      final st = await widget.apiService.getContractorAccountStatement(
        accountId,
      );
      if (!mounted) return;
      setState(() {
        _accountStatementCache[accountId] = st;
        line.contractorId = st.contractorId;
        line.projectId = st.projectId;
      });
      await _ensureContractorDetail(st.contractorId);
    } catch (_) {
      // Ignore if unable to fetch
    }
  }

  Future<void> _ensureContractorDetail(int contractorId) async {
    if (_contractorDetailsCache.containsKey(contractorId) ||
        _loadingContractor[contractorId] == true) {
      return;
    }
    setState(() => _loadingContractor[contractorId] = true);
    try {
      final detail = await widget.apiService.getContractorDetail(contractorId);
      if (!mounted) return;
      setState(() {
        _contractorDetailsCache[contractorId] = detail;
        for (final acc in detail.projectAccounts) {
          _accountStatementCache[acc.accountId] = acc;
        }
        _loadingContractor[contractorId] = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingContractor[contractorId] = false);
    }
  }

  Future<void> _ensureProjectCosts(int projectId) async {
    if (widget.isSupervisor) return;
    if (_projectCostsCache.containsKey(projectId) ||
        _loadingProjectCosts[projectId] == true) {
      return;
    }
    setState(() => _loadingProjectCosts[projectId] = true);
    try {
      final list = await widget.apiService.listProjectCosts(projectId);
      if (!mounted) return;
      setState(() {
        _projectCostsCache[projectId] = list
            .where(
              (c) => c.costType == 'direct_expense' && c.status == 'active',
            )
            .toList();
        _loadingProjectCosts[projectId] = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingProjectCosts[projectId] = false);
    }
  }

  Future<void> _ensureProjectRevenues(int projectId) async {
    if (_projectRevenuesCache.containsKey(projectId) ||
        _loadingProjectRevenues[projectId] == true) {
      return;
    }
    setState(() => _loadingProjectRevenues[projectId] = true);
    try {
      final list = await widget.apiService.listProjectRevenues(projectId);
      if (!mounted) return;
      setState(() {
        _projectRevenuesCache[projectId] = list
            .where((r) => r.status == 'active')
            .toList();
        _loadingProjectRevenues[projectId] = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingProjectRevenues[projectId] = false);
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _partyNameFocus.dispose();
    _amountFocus.dispose();
    _bankRefFocus.dispose();
    _chequeNoFocus.dispose();
    _overrideReasonFocus.dispose();
    _partyNameController.dispose();
    _amountController.dispose();
    _descriptionController.dispose();
    _bankReferenceController.dispose();
    _chequeNoController.dispose();
    _extractOverrideReasonController.dispose();
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  List<String> _purposesForDirection(String direction) {
    if (widget.isSupervisor) {
      return const ['direct_expense', 'other'];
    }
    if (direction == 'receipt') {
      return const ['client_receipt', 'custody_funding', 'other'];
    }
    return const [
      'contractor_payment',
      'direct_expense',
      'custody_return',
      'other',
    ];
  }

  void _onDirectionChanged(String? newDir) {
    if (newDir == null || newDir == _direction) return;
    final allowed = _purposesForDirection(newDir);
    var changedPurpose = false;
    setState(() {
      _direction = newDir;
      if (!allowed.contains(_purpose)) {
        _purpose = allowed.first;
        _resetLinePurposeFields();
        changedPurpose = true;
      }
    });
    if (changedPurpose &&
        _expenseCategories.isEmpty &&
        (_purpose == 'direct_expense' ||
            _purpose == 'contractor_payment' ||
            _purpose == 'other')) {
      _ensureExpenseCategoriesLoaded();
    }
  }

  void _onPurposeChanged(String? newPurpose) {
    if (newPurpose == null || newPurpose == _purpose) return;
    setState(() {
      _purpose = newPurpose;
      _resetLinePurposeFields();
    });
    if (_expenseCategories.isEmpty &&
        (_purpose == 'direct_expense' ||
            _purpose == 'contractor_payment' ||
            _purpose == 'other')) {
      _ensureExpenseCategoriesLoaded();
    }
  }

  void _resetLinePurposeFields() {
    final defaultCategoryId = _purpose == 'direct_expense'
        ? _defaultDirectExpenseCategoryId
        : null;
    for (final line in _lines) {
      line.contractorId = null;
      line.contractorAccountId = null;
      line.extractId = null;
      line.expenseCategoryId = defaultCategoryId;
      line.costEntryId = null;
      line.revenueEntryId = null;
      if (_purpose == 'custody_funding' || _purpose == 'custody_return') {
        line.projectId = null;
      } else if (_purpose == 'direct_expense' &&
          line.projectId == null &&
          widget.projects.length == 1) {
        line.projectId = widget.projects.first.id;
      }
    }
  }

  void _syncAmountFromLines() {
    if (!_autoSumLines) return;
    final sum = MoneyMath.sumStrings(
      _lines.map((l) => l.amountController.text),
    );
    _amountController.text = sum;
  }

  void _addLine() {
    final newLine = _DraftLineState(
      projectId: (_purpose == 'direct_expense' && widget.projects.length == 1)
          ? widget.projects.first.id
          : null,
      expenseCategoryId: _purpose == 'direct_expense'
          ? _defaultDirectExpenseCategoryId
          : null,
    );
    setState(() {
      _lines.add(newLine);
    });
    if (_purpose == 'direct_expense' &&
        !widget.isSupervisor &&
        newLine.projectId != null) {
      _ensureProjectCosts(newLine.projectId!);
    }
  }

  void _removeLine(int index) {
    if (_lines.length <= 1) return;
    setState(() {
      final removed = _lines.removeAt(index);
      removed.dispose();
      _syncAmountFromLines();
    });
  }

  void _focusAndScrollTo(GlobalKey key, [FocusNode? focusNode]) {
    focusNode?.requestFocus();
    final ctx = key.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        alignment: 0.15,
      );
    }
  }

  void _scrollToTop() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    }
  }

  /// The banner sits at the top of a long form, so bring it into view.
  void _showError(String message) {
    setState(() => _errorMessage = message);
    _scrollToTop();
  }

  Future<void> _saveDraft() async {
    if (_isSaving) return;
    setState(() {
      _submittedOnce = true;
      _errorMessage = null;
    });

    if (!(_formKey.currentState?.validate() ?? false)) {
      final missingOverrideReason =
          _isExtractOverrideActive &&
          _extractOverrideReasonController.text.trim().length < 3;
      setState(() {
        _errorMessage = missingOverrideReason
            ? 'يرجى إدخال سبب الصرف بدون مستخلص (3 أحرف على الأقل).'
            : 'يرجى مراجعة الحقول المطلوبة المميزة باللون الأحمر.';
      });
      if (_partyNameController.text.trim().isEmpty) {
        _focusAndScrollTo(_partyNameKey, _partyNameFocus);
      } else if (!_autoSumLines &&
          !MoneyMath.isPositive(_amountController.text.trim())) {
        _focusAndScrollTo(_amountKey, _amountFocus);
      } else if (missingOverrideReason) {
        _focusAndScrollTo(_overrideReasonKey, _overrideReasonFocus);
      } else if (_paymentMethod == 'bank_transfer' &&
          _bankReferenceController.text.trim().isEmpty) {
        _focusAndScrollTo(_bankRefKey, _bankRefFocus);
      } else if (_paymentMethod == 'cheque' &&
          _chequeNoController.text.trim().isEmpty) {
        _focusAndScrollTo(_chequeNoKey, _chequeNoFocus);
      } else {
        _scrollToTop();
      }
      return;
    }

    if (_autoSumLines) {
      _syncAmountFromLines();
    }

    final headerAmount = _amountController.text.trim();
    if (!MoneyMath.isPositive(headerAmount)) {
      _showError('يجب أن يكون إجمالي السند مبلغًا موجبًا أكبر من الصفر.');
      return;
    }

    final linesSum = MoneyMath.sumStrings(
      _lines.map((l) => l.amountController.text),
    );
    if (!MoneyMath.areEqual(headerAmount, linesSum)) {
      _showError('إجمالي السند (${AppFormatters.formatMoney(headerAmount)}) لا يساوي مجموع البنود (${AppFormatters.formatMoney(linesSum)}).');
      return;
    }

    // Validate bank / cheque requirements
    final requiresBankAccount =
        _paymentMethod == 'cheque' ||
        (_paymentMethod == 'bank_transfer' && _purpose != 'custody_funding');
    if (requiresBankAccount && _bankAccountId == null) {
      _showError('يرجى اختيار الحساب البنكي.');
      return;
    }

    // Validate lines according to purpose
    final lineInputs = <VoucherLineInput>[];
    for (var i = 0; i < _lines.length; i++) {
      final l = _lines[i];
      final amt = l.amountController.text.trim();
      if (!MoneyMath.isPositive(amt)) {
        _showError('البند #${i + 1}: يرجى إدخال مبلغ موجب صحيح.');
        return;
      }
      if (_purpose == 'contractor_payment' && l.contractorAccountId == null) {
        _showError('البند #${i + 1}: يرجى اختيار المقاول وحساب المشروع للمقاول.');
        return;
      }
      if (_purpose == 'contractor_payment' &&
          !_isExtractOverrideActive &&
          l.extractId == null) {
        _showError('يجب اختيار مستخلص معتمد لصرف دفعة المقاول');
        return;
      }
      if (_purpose == 'contractor_payment' &&
          _isExtractOverrideActive &&
          l.extractId == null &&
          _extractOverrideReasonController.text.trim().length < 3) {
        _showError('يرجى إدخال سبب الصرف بدون مستخلص (3 أحرف على الأقل).');
        _focusAndScrollTo(_overrideReasonKey, _overrideReasonFocus);
        return;
      }
      if (_purpose == 'contractor_payment' && l.extractId != null) {
        final blocking = _blockingDraft(
          _accountExtractsCache[l.contractorAccountId]
              ?.where((e) => e.id == l.extractId)
              .firstOrNull,
        );
        if (blocking != null) {
          _showError(
            'يوجد مسودة سند صرف قائمة لهذا المستخلص برقم #${blocking.id}. عدّلها أو أكدها بدلاً من إنشاء مسودة جديدة.',
          );
          return;
        }
      }
      if (_purpose == 'direct_expense' && l.projectId == null) {
        _showError('البند #${i + 1}: يرجى اختيار المشروع للمصروف المباشر.');
        return;
      }
      if (_purpose == 'direct_expense' && l.expenseCategoryId == null) {
        _showError('البند #${i + 1}: يرجى اختيار بند / تصنيف المصروف للمصروف المباشر.');
        return;
      }
      if (_purpose == 'client_receipt' && l.projectId == null) {
        _showError('البند #${i + 1}: يرجى اختيار المشروع لتحصيل العميل.');
        return;
      }

      lineInputs.add(
        VoucherLineInput(
          amount: amt,
          projectId:
              (_purpose == 'custody_funding' || _purpose == 'custody_return')
              ? null
              : l.projectId,
          contractorAccountId: _purpose == 'contractor_payment'
              ? l.contractorAccountId
              : null,
          extractId: _purpose == 'contractor_payment' ? l.extractId : null,
          expenseCategoryId:
              (_purpose == 'direct_expense' ||
                  _purpose == 'contractor_payment' ||
                  _purpose == 'other')
              ? l.expenseCategoryId
              : null,
          costEntryId: (_purpose == 'direct_expense' && !widget.isSupervisor)
              ? l.costEntryId
              : null,
          revenueEntryId: _purpose == 'client_receipt'
              ? l.revenueEntryId
              : null,
          description: l.descriptionController.text.trim().isEmpty
              ? null
              : l.descriptionController.text.trim(),
        ),
      );
    }

    final overrideReason =
        _isExtractOverrideActive &&
            _extractOverrideReasonController.text.trim().isNotEmpty
        ? _extractOverrideReasonController.text.trim()
        : null;

    final input = CreateVoucherInput(
      direction: _direction,
      purpose: _purpose,
      paymentMethod: _paymentMethod,
      amount: headerAmount,
      voucherDate: _voucherDate,
      partyName: _partyNameController.text.trim(),
      description: _descriptionController.text.trim().isEmpty
          ? null
          : _descriptionController.text.trim(),
      bankAccountId:
          (_paymentMethod == 'bank_transfer' || _paymentMethod == 'cheque')
          ? _bankAccountId
          : null,
      bankReference: _paymentMethod == 'bank_transfer'
          ? _bankReferenceController.text.trim()
          : null,
      bankExecutionDate: _paymentMethod == 'bank_transfer'
          ? _bankExecutionDate
          : null,
      cheque: _paymentMethod == 'cheque'
          ? ChequeInput(
              bankAccountId: _bankAccountId,
              chequeNo: _chequeNoController.text.trim(),
              issuedOn: _chequeIssuedOn,
              dueOn: _chequeDueOn,
            )
          : null,
      extractOverrideReason: overrideReason,
      lines: lineInputs,
    );

    setState(() => _isSaving = true);

    final queue = OfflineQueueService.forApi(widget.apiService);
    final draftId = OfflineQueueService.newId();
    final draftTitle = _direction == 'receipt' ? 'سند قبض' : 'سند صرف';
    final party = _partyNameController.text.trim();
    final label = party.isEmpty ? _amountController.text.trim() : party;
    try {
      VoucherModel saved;
      if (_isEditing) {
        saved = await widget.apiService.updateDraftVoucher(
          widget.existingDraft!.id,
          input,
          extractOverrideReason: overrideReason,
        );
      } else {
        saved = await widget.apiService.createDraftVoucher(
          input,
          idempotencyKey: OfflineQueueService.keyFor(
            'voucher',
            draftId,
            companyId: widget.apiService.client.companyId,
          ),
          extractOverrideReason: overrideReason,
        );
      }

      // Upload transfer proof immediately if picked
      if (_paymentMethod == 'bank_transfer' && _pendingProof != null) {
        try {
          await widget.apiService.uploadAttachment(
            bytes: _pendingProof!.bytes,
            filename: _pendingProof!.filename,
            mimeType: _pendingProof!.mimeType,
            attachmentType: 'transfer_proof',
            voucherId: saved.id,
          );
          saved = await widget.apiService.getVoucher(saved.id);
        } catch (_) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'حُفظ السند. تحقق من إرفاق إثبات التحويل قبل التأكيد.',
              ),
            ),
          );
        }
      }

      if (!mounted) return;
      Navigator.of(context).pop(saved);
    } on ApiException catch (e) {
      if (!_isEditing && e.code == 'NETWORK_ERROR') {
        final persisted = await queue.enqueue(
          id: draftId,
          type: 'voucher',
          title: '$draftTitle — $label',
          payload: input.toJson(),
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              persisted
                  ? 'لا يوجد اتصال بالإنترنت — تم حفظ مسودة السند محلياً للمزامنة لاحقاً.'
                  : 'تعذر الحفظ الدائم. المسودة في الذاكرة فقط، زامنها قبل إغلاق التطبيق.',
            ),
          ),
        );
        Navigator.of(context).pop();
        return;
      }
      if (!mounted) return;
      final message = MoneyMath.friendlyErrorMessage(
        e.code,
        e.message,
        details: e.details,
      );
      final details = e.details;
      if (e.isConflict &&
          details is Map &&
          details['existingDraftVoucherId'] != null) {
        setState(() => _isSaving = false);
        _showError(message);
        final accountIds = _lines
            .map((l) => l.contractorAccountId)
            .whereType<int>()
            .toSet();
        for (final accountId in accountIds) {
          _ensureAccountExtracts(accountId);
        }
        return;
      }
      setState(() {
        _errorMessage = message;
        _isSaving = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'تعذر حفظ مسودة السند. يرجى المحاولة مرة أخرى.';
        _isSaving = false;
      });
    }
  }

  double? _responsiveFieldWidth(BuildContext context, double desktopWidth) {
    return MediaQuery.sizeOf(context).width < 640
        ? double.infinity
        : desktopWidth;
  }

  @override
  Widget build(BuildContext context) {
    final linesSum = MoneyMath.sumStrings(
      _lines.map((l) => l.amountController.text),
    );
    final headerMatchesSum = MoneyMath.areEqual(
      _amountController.text.trim().isEmpty ? '0.00' : _amountController.text,
      linesSum,
    );
    final allowedPurposes = _purposesForDirection(_direction);

    return KeyboardDialogScope(
      onSubmit: _saveDraft,
      onCancel: () => Navigator.of(context).pop(),
      isSubmitting: _isSaving,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880, maxHeight: 780),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ActiveCompanyBanner(
                client: widget.apiService.client,
                compact: true,
              ),
              const SizedBox(height: 10),
              // Dialog Header
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
                child: Row(
                  children: [
                    Icon(
                      _isEditing ? Icons.edit_document : Icons.post_add_rounded,
                      color: AppTheme.primaryColor,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _isEditing
                            ? 'تعديل مسودة السند #${widget.existingDraft!.id}'
                            : 'إنشاء مسودة سند جديدة',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 17.5,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'إغلاق',
                      visualDensity: VisualDensity.compact,
                      onPressed: _isSaving
                          ? null
                          : () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              const Divider(),

              // Form Body
              Flexible(
                child: SingleChildScrollView(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(20),
                  child: Form(
                    key: _formKey,
                    autovalidateMode: _submittedOnce
                        ? AutovalidateMode.onUserInteraction
                        : AutovalidateMode.disabled,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_errorMessage != null) ...[
                          ErrorBanner(
                            message: _errorMessage!,
                            onDismiss: () =>
                                setState(() => _errorMessage = null),
                          ),
                          const SizedBox(height: 16),
                        ],
                        if (widget.initialExtract != null) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.primaryColor.withValues(
                                alpha: 0.08,
                              ),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: AppTheme.primaryColor.withValues(
                                  alpha: 0.25,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.receipt_long_rounded,
                                  size: 18,
                                  color: AppTheme.primaryColor,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'صرف مرتبط بالمستخلص ${widget.initialExtract!.extractNo} • المتبقي: ${AppFormatters.formatMoney(widget.initialExtract!.remainingAmount, showCurrency: true)}',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.primaryColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],

                        // Row 1: Direction, Purpose, Payment Method, Date
                        ResponsiveFormGrid(
                          minColumnWidth: 190,
                          fields: [
                            DropdownButtonFormField<String>(
                              initialValue: _direction,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'نوع السند *',
                              ),
                              items: widget.isSupervisor
                                  ? const [
                                      DropdownMenuItem(
                                        value: 'disbursement',
                                        child: Text('سند صرف'),
                                      ),
                                    ]
                                  : const [
                                      DropdownMenuItem(
                                        value: 'disbursement',
                                        child: Text('سند صرف'),
                                      ),
                                      DropdownMenuItem(
                                        value: 'receipt',
                                        child: Text('سند قبض'),
                                      ),
                                    ],
                              onChanged: _isSaving || widget.isSupervisor
                                  ? null
                                  : _onDirectionChanged,
                            ),
                            DropdownButtonFormField<String>(
                              initialValue: allowedPurposes.contains(_purpose)
                                  ? _purpose
                                  : allowedPurposes.first,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'الغرض *',
                              ),
                              items: allowedPurposes
                                  .map(
                                    (p) => DropdownMenuItem(
                                      value: p,
                                      child: Text(
                                        AppFormatters.voucherPurposeLabel(p),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: _isSaving ? null : _onPurposeChanged,
                            ),
                            DropdownButtonFormField<String>(
                              initialValue: _paymentMethod,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'طريقة الدفع *',
                              ),
                              items: widget.isSupervisor
                                  ? const [
                                      DropdownMenuItem(
                                        value: 'cash',
                                        child: Text('نقدي (عهدة)'),
                                      ),
                                    ]
                                  : const [
                                      DropdownMenuItem(
                                        value: 'cash',
                                        child: Text('نقدي (عهدة)'),
                                      ),
                                      DropdownMenuItem(
                                        value: 'bank_transfer',
                                        child: Text('تحويل بنكي'),
                                      ),
                                      DropdownMenuItem(
                                        value: 'cheque',
                                        child: Text('شيك'),
                                      ),
                                    ],
                              onChanged: _isSaving || widget.isSupervisor
                                  ? null
                                  : (v) {
                                      if (v != null) {
                                        setState(() => _paymentMethod = v);
                                      }
                                    },
                            ),
                            DateField(
                              label: 'تاريخ السند *',
                              value: _voucherDate,
                              enabled: !_isSaving,
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() => _voucherDate = v);
                                }
                              },
                              validator: (v) =>
                                  (v == null || v.isEmpty) ? 'مطلوب' : null,
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // Row 2: Party Name, Amount, Description
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          crossAxisAlignment: WrapCrossAlignment.start,
                          children: [
                            SizedBox(
                              key: _partyNameKey,
                              width: _responsiveFieldWidth(context, 280),
                              child: TextFormField(
                                controller: _partyNameController,
                                focusNode: _partyNameFocus,
                                enabled: !_isSaving,
                                decoration: const InputDecoration(
                                  labelText: 'اسم الطرف (المستفيد / الدافع) *',
                                  hintText: 'اسم المقاول أو العميل أو المورد',
                                ),
                                validator: (v) =>
                                    (v == null || v.trim().isEmpty)
                                    ? 'يرجى إدخال اسم الطرف'
                                    : null,
                              ),
                            ),
                            SizedBox(
                              key: _amountKey,
                              width: _responsiveFieldWidth(context, 220),
                              child: TextFormField(
                                controller: _amountController,
                                focusNode: _amountFocus,
                                enabled: !_isSaving && !_autoSumLines,
                                textDirection: TextDirection.ltr,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                decoration: InputDecoration(
                                  labelText: 'المبلغ الإجمالي *',
                                  suffixText: AppConfig.defaultCurrency,
                                  helperText: _autoSumLines
                                      ? 'محسوب تلقائيًا من مجموع البنود'
                                      : null,
                                ),
                                onChanged: (_) => setState(() {}),
                                validator: (v) {
                                  if (!MoneyMath.isPositive(v ?? '')) {
                                    return 'مبلغ موجب غير صالح';
                                  }
                                  return null;
                                },
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Checkbox(
                                    value: _autoSumLines,
                                    onChanged: _isSaving
                                        ? null
                                        : (val) {
                                            setState(() {
                                              _autoSumLines = val ?? true;
                                              if (_autoSumLines) {
                                                _syncAmountFromLines();
                                              }
                                            });
                                          },
                                  ),
                                  const Text(
                                    'جمع تلقائي من البنود',
                                    style: TextStyle(fontSize: 13),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        TextFormField(
                          controller: _descriptionController,
                          enabled: !_isSaving,
                          maxLines: 2,
                          decoration: const InputDecoration(
                            labelText: 'البيان / الوصف العام (اختياري)',
                            hintText: 'تفاصيل إضافية حول السند...',
                          ),
                        ),

                        // Bank Transfer section
                        if (_paymentMethod == 'bank_transfer') ...[
                          const SizedBox(height: 16),
                          _buildBankTransferSection(),
                        ],

                        // Cheque section
                        if (_paymentMethod == 'cheque') ...[
                          const SizedBox(height: 16),
                          _buildChequeSection(),
                        ],

                        // Admin-only extract override section for contractor payments
                        if (widget.isAdmin &&
                            _purpose == 'contractor_payment') ...[
                          const SizedBox(height: 16),
                          _buildAdminExtractOverrideSection(),
                        ],

                        // Dynamic Lines section
                        const SizedBox(height: 18),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            const Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'بنود السند وتوزيع المشاريع',
                                  style: TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                                Text(
                                  'يمكنك إضافة أكثر من بند على عدة مشاريع ضمن نفس السند',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                            OutlinedButton.icon(
                              onPressed: _isSaving ? null : _addLine,
                              icon: const Icon(Icons.add, size: 18),
                              label: const Text('إضافة بند'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),

                        ...List.generate(_lines.length, _buildLineCard),

                        // Lines Sum Footer
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: headerMatchesSum
                                ? AppTheme.positiveColor.withValues(alpha: 0.06)
                                : AppTheme.warningColor.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: headerMatchesSum
                                  ? AppTheme.positiveColor.withValues(
                                      alpha: 0.3,
                                    )
                                  : AppTheme.warningColor.withValues(
                                      alpha: 0.4,
                                    ),
                            ),
                          ),
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 10,
                            runSpacing: 6,
                            children: [
                              Text(
                                headerMatchesSum
                                    ? 'مجموع البنود مطابق لإجمالي السند:'
                                    : 'تنبيه: مجموع البنود لا يطابق الإجمالي المدخل:',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  color: headerMatchesSum
                                      ? AppTheme.positiveColor
                                      : AppTheme.warningColor,
                                ),
                              ),
                              MoneyText(
                                linesSum,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: headerMatchesSum
                                    ? AppTheme.positiveColor
                                    : AppTheme.warningColor,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              const Divider(),
              // Dialog Actions
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton(
                      onPressed: _isSaving
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: const Text('إلغاء'),
                    ),
                    const SizedBox(width: 12),
                    FilledButton.icon(
                      onPressed: _isSaving ? null : _saveDraft,
                      icon: _isSaving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.save_outlined, size: 18),
                      label: Text(
                        _isSaving
                            ? 'جاري الحفظ...'
                            : (_isEditing ? 'حفظ التعديلات' : 'حفظ كمسودة'),
                      ),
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

  Widget _buildBankTransferSection() {
    final existingProofs =
        widget.existingDraft?.attachments
            .where((a) => a.attachmentType == 'transfer_proof')
            .toList() ??
        const <AttachmentModel>[];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.secondaryColor.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: AppTheme.secondaryColor.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(
                Icons.account_balance_outlined,
                size: 18,
                color: AppTheme.secondaryColor,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'بيانات التحويل البنكي وإثبات التحويل',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ResponsiveFormGrid(
            minColumnWidth: 210,
            maxColumns: 3,
            fields: [
              DropdownButtonFormField<int?>(
                initialValue: _bankAccountId,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: _purpose == 'custody_funding'
                      ? 'الحساب البنكي (اختياري للحوالة الواردة)'
                      : 'الحساب البنكي *',
                ),
                items: [
                  if (_purpose == 'custody_funding')
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text(
                        'حوالة واردة مباشرة للعهدة (بدون حساب بنكي)',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ...widget.bankAccounts.map(
                    (b) => DropdownMenuItem<int?>(
                      value: b.id,
                      child: Text(
                        b.displayName,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
                onChanged: _isSaving
                    ? null
                    : (v) => setState(() => _bankAccountId = v),
                validator: (v) => (_purpose != 'custody_funding' && v == null)
                    ? 'يرجى اختيار الحساب البنكي'
                    : null,
              ),
              TextFormField(
                controller: _bankReferenceController,
                style: AppTypography.code(),
                enabled: !_isSaving,
                decoration: const InputDecoration(
                  labelText: 'المرجع البنكي',
                  hintText: 'رقم الحوالة / المرجع',
                ),
              ),
              DateField(
                label: 'تاريخ تنفيذ التحويل',
                value: _bankExecutionDate,
                allowClear: true,
                enabled: !_isSaving,
                onChanged: (v) => setState(() => _bankExecutionDate = v),
              ),
            ],
          ),
          const SizedBox(height: 12),
          WebAttachmentDropZone(
            label: 'إثبات التحويل البنكي',
            selectedFile: _pendingProof,
            enabled: !_isSaving,
            onChanged: (file) => setState(() => _pendingProof = file),
          ),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              if (existingProofs.isNotEmpty)
                ...existingProofs.map(
                  (a) => Chip(
                    avatar: const Icon(
                      Icons.check_circle_outline,
                      size: 16,
                      color: AppTheme.primaryColor,
                    ),
                    label: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 210),
                      child: Text(
                        'مرفق حالي: ${a.originalName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'ملاحظة: يمكنك توزيع التحويل البنكي على عدة مشاريع عبر إضافة عدة بنود وإرفاق إثبات تحويل واحد للسند.',
            style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildAdminExtractOverrideSection() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _extractOverrideEnabled
            ? AppTheme.warningColor.withValues(alpha: 0.06)
            : AppTheme.surfaceBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: _extractOverrideEnabled
              ? AppTheme.warningColor.withValues(alpha: 0.35)
              : AppTheme.borderColor,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              secondary: Icon(
                Icons.admin_panel_settings_outlined,
                color: _extractOverrideEnabled
                    ? AppTheme.warningColor
                    : AppTheme.textSecondary,
              ),
              title: const Text(
                'صرف استثنائي بدون مستخلص (بصلاحية المحاسب العام)',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
              subtitle: const Text(
                'تفعيل هذا الخيار يسمح بصرف دفعة للمقاول بدون ربطها بمستخلص معتمد مع تسجيل السبب في سجل التدقيق',
                style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
              ),
              value: _extractOverrideEnabled,
              onChanged: _isSaving
                  ? null
                  : (val) {
                      setState(() {
                        _extractOverrideEnabled = val;
                      });
                    },
            ),
          ),
          if (_extractOverrideEnabled) ...[
            const SizedBox(height: 10),
            TextFormField(
              key: _overrideReasonKey,
              controller: _extractOverrideReasonController,
              focusNode: _overrideReasonFocus,
              enabled: !_isSaving,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'سبب الصرف بدون مستخلص *',
                hintText: 'اذكر مبرر الصرف الاستثنائي بدون مستخلص معتمد (3 أحرف على الأقل)...',
              ),
              validator: (v) {
                if (!_isExtractOverrideActive) return null;
                if (v == null || v.trim().length < 3) {
                  return 'يرجى إدخال سبب الصرف بدون مستخلص (3 أحرف على الأقل)';
                }
                return null;
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildChequeSection() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.infoColor.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.infoColor.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(
                Icons.receipt_long_outlined,
                size: 18,
                color: AppTheme.infoColor,
              ),
              SizedBox(width: 8),
              Text(
                'بيانات الشيك',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  color: AppTheme.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              SizedBox(
                width: _responsiveFieldWidth(context, 260),
                child: DropdownButtonFormField<int?>(
                  initialValue: _bankAccountId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'الحساب البنكي *',
                  ),
                  items: widget.bankAccounts
                      .map(
                        (b) => DropdownMenuItem<int?>(
                          value: b.id,
                          child: Text(
                            b.displayName,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: _isSaving
                      ? null
                      : (v) => setState(() => _bankAccountId = v),
                  validator: (v) =>
                      v == null ? 'يرجى اختيار الحساب البنكي' : null,
                ),
              ),
              SizedBox(
                width: _responsiveFieldWidth(context, 180),
                child: TextFormField(
                  controller: _chequeNoController,
                  style: AppTypography.code(),
                  enabled: !_isSaving,
                  decoration: const InputDecoration(
                    labelText: 'رقم الشيك *',
                    hintText: 'مثال: 001425',
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'مطلوب' : null,
                ),
              ),
              SizedBox(
                width: _responsiveFieldWidth(context, 175),
                child: DateField(
                  label: 'تاريخ الإصدار *',
                  value: _chequeIssuedOn,
                  enabled: !_isSaving,
                  onChanged: (v) {
                    if (v != null) setState(() => _chequeIssuedOn = v);
                  },
                  validator: (v) => (v == null || v.isEmpty) ? 'مطلوب' : null,
                ),
              ),
              SizedBox(
                width: _responsiveFieldWidth(context, 175),
                child: DateField(
                  label: 'تاريخ الاستحقاق *',
                  value: _chequeDueOn,
                  enabled: !_isSaving,
                  onChanged: (v) {
                    if (v != null) setState(() => _chequeDueOn = v);
                  },
                  validator: (v) => (v == null || v.isEmpty) ? 'مطلوب' : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLineCard(int index) {
    final line = _lines[index];
    final contractorDetail = line.contractorId != null
        ? _contractorDetailsCache[line.contractorId!]
        : null;
    final selectedStatement = line.contractorAccountId != null
        ? _accountStatementCache[line.contractorAccountId!]
        : null;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: AppTheme.surfaceBg,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  'البند #${index + 1}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                    color: AppTheme.primaryColor,
                  ),
                ),
                const Spacer(),
                if (_lines.length > 1)
                  IconButton(
                    tooltip: 'حذف البند',
                    onPressed: _isSaving ? null : () => _removeLine(index),
                    icon: const Icon(
                      Icons.delete_outline,
                      size: 19,
                      color: AppTheme.negativeColor,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),

            // Purpose-specific fields
            if (_purpose == 'contractor_payment') ...[
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  SizedBox(
                    width: _responsiveFieldWidth(context, 250),
                    child: DropdownButtonFormField<int?>(
                      initialValue: line.contractorId,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'المقاول *'),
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
                      onChanged: _isSaving
                          ? null
                          : (cId) {
                              setState(() {
                                line.contractorId = cId;
                                line.contractorAccountId = null;
                                line.extractId = null;
                                line.projectId = null;
                                if (cId != null &&
                                    _partyNameController.text.trim().isEmpty) {
                                  final c = widget.contractors
                                      .where((x) => x.id == cId)
                                      .firstOrNull;
                                  if (c != null) {
                                    _partyNameController.text = c.name;
                                  }
                                }
                              });
                              if (cId != null) {
                                _ensureContractorDetail(cId);
                              }
                            },
                    ),
                  ),
                  SizedBox(
                    width: _responsiveFieldWidth(context, 310),
                    child: _loadingContractor[line.contractorId] == true
                        ? const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                                SizedBox(width: 8),
                                Text('جاري تحميل حسابات المقاول...'),
                              ],
                            ),
                          )
                        : DropdownButtonFormField<int?>(
                            initialValue:
                                contractorDetail?.projectAccounts.any(
                                      (a) =>
                                          a.accountId ==
                                          line.contractorAccountId,
                                    ) ==
                                    true
                                ? line.contractorAccountId
                                : null,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'حساب المشروع / البند للمقاول *',
                            ),
                            items:
                                (contractorDetail?.projectAccounts ??
                                        const <ContractorAccountStatement>[])
                                    .map(
                                      (a) => DropdownMenuItem<int?>(
                                        value: a.accountId,
                                        child: Text(
                                          '${a.costCenterCode} - ${a.projectName} • ${a.expenseCategoryName ?? a.workDescription} ${a.isOpenAgreement ? '(حساب مفتوح)' : '(المتاح: ${AppFormatters.formatMoney(a.availableToPay)})'}',
                                          style: AppTypography.code(),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    )
                                    .toList(),
                            onChanged: _isSaving || contractorDetail == null
                                ? null
                                : (accId) {
                                    final acc = contractorDetail.projectAccounts
                                        .where((a) => a.accountId == accId)
                                        .firstOrNull;
                                    setState(() {
                                      line.contractorAccountId = accId;
                                      line.extractId = null;
                                      line.projectId = acc?.projectId;
                                      line.expenseCategoryId =
                                          acc?.expenseCategoryId;
                                      if (acc != null) {
                                        _accountStatementCache[acc.accountId] =
                                            acc;
                                      }
                                    });
                                    if (accId != null) {
                                      _ensureAccountExtracts(accId);
                                    }
                                  },
                          ),
                  ),
                  SizedBox(
                    width: _responsiveFieldWidth(context, 210),
                    child: DropdownButtonFormField<int?>(
                      initialValue:
                          _selectableCategoriesFor(line.expenseCategoryId)
                              .any((c) => c.id == line.expenseCategoryId)
                          ? line.expenseCategoryId
                          : null,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'البند / تصنيف المصروف',
                      ),
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('تلقائي من العقد / بدون تصنيف'),
                        ),
                        ..._selectableCategoriesFor(line.expenseCategoryId).map(
                          (cat) => DropdownMenuItem<int?>(
                            value: cat.id,
                            child: Text(
                              cat.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                      onChanged: _isSaving
                          ? null
                          : (v) => setState(() => line.expenseCategoryId = v),
                    ),
                  ),
                  SizedBox(
                    width: _responsiveFieldWidth(context, 280),
                    child: line.contractorAccountId == null
                        ? DropdownButtonFormField<int?>(
                            initialValue: null,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: _isExtractOverrideActive
                                  ? 'ربط بمستخلص (اختياري)'
                                  : 'المستخلص المعتمد للصرف *',
                            ),
                            items: const [
                              DropdownMenuItem<int?>(
                                value: null,
                                child: Text('اختر حساب المشروع أولاً'),
                              ),
                            ],
                            onChanged: null,
                          )
                        : (_loadingAccountExtracts[line.contractorAccountId!] ==
                                  true
                              ? const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 12),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      ),
                                      SizedBox(width: 8),
                                      Text('جاري تحميل المستخلصات...'),
                                    ],
                                  ),
                                )
                              : Builder(
                                  builder: (context) {
                                    final allExtracts =
                                        _accountExtractsCache[line
                                            .contractorAccountId!] ??
                                        const <ContractorExtractModel>[];
                                    final availableExtracts = allExtracts
                                        .where(
                                          (e) =>
                                              e.canPay ||
                                              e.id == line.extractId,
                                        )
                                        .toList();
                                    final hasMatch = availableExtracts.any(
                                      (e) => e.id == line.extractId,
                                    );
                                    return DropdownButtonFormField<int?>(
                                      initialValue: hasMatch
                                          ? line.extractId
                                          : null,
                                      isExpanded: true,
                                      decoration: InputDecoration(
                                        labelText: _isExtractOverrideActive
                                            ? 'ربط بمستخلص (اختياري)'
                                            : 'المستخلص المعتمد للصرف *',
                                        helperText:
                                            !_isExtractOverrideActive &&
                                                availableExtracts.isEmpty
                                            ? 'لا يوجد مستخلص معتمد جاهز للصرف لهذا العقد'
                                            : null,
                                        helperStyle: const TextStyle(
                                          color: AppTheme.warningColor,
                                          fontSize: 11.5,
                                        ),
                                      ),
                                      items: [
                                        DropdownMenuItem<int?>(
                                          value: null,
                                          child: Text(
                                            _isExtractOverrideActive
                                                ? 'بدون ربط بمستخلص (صرف استثنائي)'
                                                : (availableExtracts.isEmpty
                                                      ? 'لا توجد مستخلصات جاهزة للصرف'
                                                      : 'اختر المستخلص المعتمد...'),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        ...availableExtracts.map((ext) {
                                          final blocking = _blockingDraft(ext);
                                          return DropdownMenuItem<int?>(
                                            value: ext.id,
                                            enabled: blocking == null,
                                            child: Text(
                                              blocking == null
                                                  ? '${ext.extractNo} • المتبقي: ${AppFormatters.formatMoney(ext.remainingAmount)}'
                                                  : '${ext.extractNo} • لها مسودة #${blocking.id}',
                                              overflow: TextOverflow.ellipsis,
                                              style: blocking == null
                                                  ? null
                                                  : const TextStyle(
                                                      color: AppTheme
                                                          .textSecondary,
                                                    ),
                                            ),
                                          );
                                        }),
                                      ],
                                      onChanged: _isSaving
                                          ? null
                                          : (extId) {
                                              final selected = availableExtracts
                                                  .where((e) => e.id == extId)
                                                  .firstOrNull;
                                              setState(() {
                                                line.extractId = extId;
                                                if (selected != null &&
                                                    line.amountController.text
                                                        .trim()
                                                        .isEmpty) {
                                                  line.amountController.text =
                                                      selected.remainingAmount;
                                                  _syncAmountFromLines();
                                                }
                                              });
                                            },
                                    );
                                  },
                                )),
                  ),
                ],
              ),
              if (line.extractId != null) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Builder(
                    builder: (context) {
                      final ext =
                          (_accountExtractsCache[line.contractorAccountId ??
                                      -1] ??
                                  const <ContractorExtractModel>[])
                              .where((e) => e.id == line.extractId)
                              .firstOrNull;
                      final label = ext != null
                          ? 'مرتبط بالمستخلص ${ext.extractNo}'
                          : 'مرتبط بمستخلص #${line.extractId}';
                      return Chip(
                        avatar: const Icon(
                          Icons.receipt_long_rounded,
                          size: 16,
                          color: AppTheme.primaryColor,
                        ),
                        label: Text(
                          label,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                        backgroundColor: AppTheme.primaryColor.withValues(
                          alpha: 0.08,
                        ),
                        side: BorderSide(
                          color: AppTheme.primaryColor.withValues(alpha: 0.25),
                        ),
                      );
                    },
                  ),
                ),
              ],
              if (selectedStatement != null) ...[
                const SizedBox(height: 10),
                ContractorAccountSummaryCard(
                  statement: selectedStatement,
                  compact: true,
                ),
              ],
              const SizedBox(height: 12),
            ] else if (_purpose == 'direct_expense') ...[
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  SizedBox(
                    width: _responsiveFieldWidth(context, 240),
                    child: DropdownButtonFormField<int?>(
                      initialValue:
                          widget.projects.any((p) => p.id == line.projectId)
                          ? line.projectId
                          : null,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'المشروع / مركز التكلفة *',
                      ),
                      items: widget.projects
                          .map(
                            (p) => DropdownMenuItem<int?>(
                              value: p.id,
                              child: Text(
                                p.displayName,
                                style: AppTypography.code(),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: _isSaving
                          ? null
                          : (pId) {
                              setState(() {
                                line.projectId = pId;
                                line.costEntryId = null;
                                line.expenseCategoryId ??=
                                    _defaultDirectExpenseCategoryId;
                              });
                              if (pId != null && !widget.isSupervisor) {
                                _ensureProjectCosts(pId);
                              }
                            },
                      validator: (v) => v == null
                          ? 'يرجى اختيار المشروع للمصروف المباشر'
                          : null,
                    ),
                  ),
                  SizedBox(
                    width: _responsiveFieldWidth(context, 230),
                    child: _loadingExpenseCategories
                        ? const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                                SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'جاري تحميل بنود المصروف...',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : Builder(
                            builder: (context) {
                              final categories = _selectableCategoriesFor(
                                line.expenseCategoryId,
                              );
                              final hasValidCategory = categories.any(
                                (c) => c.id == line.expenseCategoryId,
                              );
                              final categoryValue = hasValidCategory
                                  ? line.expenseCategoryId
                                  : null;
                              return DropdownButtonFormField<int?>(
                                key: ValueKey(
                                  'direct_cat_${index}_${categoryValue ?? 'null'}_${categories.length}',
                                ),
                                initialValue: categoryValue,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'بند / تصنيف المصروف *',
                                ),
                                items: [
                                  ...categories.map(
                                    (cat) => DropdownMenuItem<int?>(
                                      value: cat.id,
                                      child: Text(
                                        cat.name,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                ],
                                onChanged: _isSaving
                                    ? null
                                    : (v) => setState(
                                        () => line.expenseCategoryId = v,
                                      ),
                                validator: (v) => v == null
                                    ? 'يرجى اختيار بند / تصنيف المصروف'
                                    : null,
                              );
                            },
                          ),
                  ),
                  if (!widget.isSupervisor)
                    SizedBox(
                      width: _responsiveFieldWidth(context, 280),
                      child: _loadingProjectCosts[line.projectId] == true
                          ? const Padding(
                              padding: EdgeInsets.symmetric(vertical: 12),
                              child: Text('جاري تحميل المصروفات المسجلة...'),
                            )
                          : DropdownButtonFormField<int?>(
                              initialValue:
                                  (_projectCostsCache[line.projectId] ??
                                          const [])
                                      .any((c) => c.id == line.costEntryId)
                                  ? line.costEntryId
                                  : null,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'ربط بقيد مصروف مسجل (اختياري)',
                              ),
                              items: [
                                const DropdownMenuItem<int?>(
                                  value: null,
                                  child: Text('بدون ربط (أو إنشاء تلقائي)'),
                                ),
                                ...(_projectCostsCache[line.projectId] ??
                                        const <ProjectCostEntryModel>[])
                                    .map(
                                      (c) => DropdownMenuItem<int?>(
                                        value: c.id,
                                        child: Text(
                                          '#${c.id} • ${AppFormatters.formatMoney(c.amount)} • ${c.effectiveDate}${c.description != null ? ' - ${c.description}' : ''}',
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ),
                              ],
                              onChanged: _isSaving || line.projectId == null
                                  ? null
                                  : (v) => setState(() {
                                      line.costEntryId = v;
                                      final linkedCategory =
                                          _projectCostsCache[line.projectId]
                                              ?.where((cost) => cost.id == v)
                                              .firstOrNull
                                              ?.expenseCategoryId;
                                      line.expenseCategoryId =
                                          linkedCategory ??
                                          line.expenseCategoryId ??
                                          _defaultDirectExpenseCategoryId;
                                    }),
                            ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
            ] else if (_purpose == 'client_receipt') ...[
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  SizedBox(
                    width: _responsiveFieldWidth(context, 260),
                    child: DropdownButtonFormField<int?>(
                      initialValue: line.projectId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'المشروع / مركز التكلفة *',
                      ),
                      items: widget.projects
                          .map(
                            (p) => DropdownMenuItem<int?>(
                              value: p.id,
                              child: Text(
                                p.displayName,
                                style: AppTypography.code(),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: _isSaving
                          ? null
                          : (pId) {
                              setState(() {
                                line.projectId = pId;
                                line.revenueEntryId = null;
                              });
                              if (pId != null) {
                                _ensureProjectRevenues(pId);
                              }
                            },
                    ),
                  ),
                  SizedBox(
                    width: _responsiveFieldWidth(context, 320),
                    child: _loadingProjectRevenues[line.projectId] == true
                        ? const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Text('جاري تحميل إيرادات المشروع...'),
                          )
                        : DropdownButtonFormField<int?>(
                            initialValue:
                                (_projectRevenuesCache[line.projectId] ??
                                        const [])
                                    .any((r) => r.id == line.revenueEntryId)
                                ? line.revenueEntryId
                                : null,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'ربط بقيد إيراد مسجل (اختياري)',
                            ),
                            items: [
                              const DropdownMenuItem<int?>(
                                value: null,
                                child: Text('بدون ربط بقيد إيراد'),
                              ),
                              ...(_projectRevenuesCache[line.projectId] ??
                                      const <ProjectRevenueModel>[])
                                  .map(
                                    (r) => DropdownMenuItem<int?>(
                                      value: r.id,
                                      child: Text(
                                        '#${r.id} • ${r.clientName} • ${AppFormatters.formatMoney(r.amount)} (${r.effectiveDate})',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                            ],
                            onChanged: _isSaving || line.projectId == null
                                ? null
                                : (v) =>
                                      setState(() => line.revenueEntryId = v),
                          ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ] else if (_purpose == 'custody_funding' ||
                _purpose == 'custody_return') ...[
              // Internal bank <-> custody transfer: never tied to a project.
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.swap_horiz_rounded, size: 18),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'تحويل داخلي بين البنك والعهدة، لا يرتبط بمشروع.',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ] else ...[
              // Other / office expenses: optional project + expense category
              if (_purpose == 'other' && _direction == 'disbursement') ...[
                SizedBox(
                  width: _responsiveFieldWidth(context, 280),
                  child: DropdownButtonFormField<int?>(
                    initialValue:
                        _selectableCategoriesFor(line.expenseCategoryId)
                            .any((c) => c.id == line.expenseCategoryId)
                        ? line.expenseCategoryId
                        : null,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: widget.isSupervisor
                          ? 'تصنيف المصروف / النثريات (اختياري)'
                          : 'تصنيف مصروف المكتب',
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('بدون تصنيف'),
                      ),
                      ..._selectableCategoriesFor(line.expenseCategoryId).map(
                        (cat) => DropdownMenuItem<int?>(
                          value: cat.id,
                          child: Text(
                            cat.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: _isSaving
                        ? null
                        : (v) => setState(() => line.expenseCategoryId = v),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              SizedBox(
                width: _responsiveFieldWidth(context, 280),
                child: DropdownButtonFormField<int?>(
                  initialValue: line.projectId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'المشروع (اختياري)',
                  ),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('غير مرتبط بمشروع'),
                    ),
                    ...widget.projects.map(
                      (p) => DropdownMenuItem<int?>(
                        value: p.id,
                        child: Text(
                          p.displayName,
                          style: AppTypography.code(),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  onChanged: _isSaving
                      ? null
                      : (v) => setState(() => line.projectId = v),
                ),
              ),
              const SizedBox(height: 12),
            ],

            // Line amount & description
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                SizedBox(
                  width: _responsiveFieldWidth(context, 200),
                  child: TextFormField(
                    controller: line.amountController,
                    enabled: !_isSaving,
                    textDirection: TextDirection.ltr,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'مبلغ البند *',
                      hintText: '0.00',
                      suffixText: AppConfig.defaultCurrency,
                    ),
                    onChanged: (_) {
                      setState(() {
                        _syncAmountFromLines();
                      });
                    },
                    validator: (v) {
                      if (!MoneyMath.isPositive(v ?? '')) {
                        return 'أدخل مبلغًا موجبًا';
                      }
                      return null;
                    },
                  ),
                ),
                SizedBox(
                  width: _responsiveFieldWidth(context, 360),
                  child: TextFormField(
                    controller: line.descriptionController,
                    enabled: !_isSaving,
                    decoration: const InputDecoration(
                      labelText: 'وصف البند (اختياري)',
                      hintText: 'مثال: دفعة على الحساب - أعمال خرسانة',
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
