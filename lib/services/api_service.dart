import 'dart:convert';
import 'dart:typed_data';

import '../core/api_client.dart';
import '../models/json_helpers.dart';
import '../models/models.dart';

/// Single unified API service layer covering all Speed-Exp backend endpoints.
class ApiService {
  ApiService({required this.client});

  final ApiClient client;
  String? get currentCompanyDisplayName => client.companyName;
  void Function(CompanySummary)? onCompanyUpdated;

  // ===========================================================================
  // Health & Auth
  // ===========================================================================

  Future<Map<String, dynamic>> checkHealth() async {
    return client.get('/health', handleUnauthorized: false);
  }

  Future<LoginResult> login({
    required String loginName,
    required String password,
  }) async {
    final res = await client.post(
      '/auth/login',
      body: {
        'loginName': loginName,
        'password': password,
      },
      handleUnauthorized: false,
    );
    return LoginResult.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<UserProfileModel> getCurrentUser() async {
    final res = await client.get('/auth/me');
    return UserProfileModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<List<CompanySummary>> listCompanies() async {
    final res = await client.get('/companies');
    return asJsonList(res['data']).map(CompanySummary.fromJson).toList();
  }

  Future<void> setDefaultCompany(int companyId) async {
    await client.patch('/companies/default', body: {'companyId': companyId});
  }

  Future<CompanySummary> updateCompanyProfile(
    int companyId, {
    String? name,
    String? legalName,
    String? crNumber,
    String? vatNumber,
    String? address,
    String? phone,
  }) async {
    final res = await client.patch('/companies/$companyId', body: {
      'name': ?name,
      'legalName': ?legalName,
      'crNumber': ?crNumber,
      'vatNumber': ?vatNumber,
      'address': ?address,
      'phone': ?phone,
    });
    final company = CompanySummary.fromJson(asJsonMap(res['data']) ?? const {});
    if (company.id == client.companyId) {
      client.currentCompany = company;
      await client.setCompanyId(company.id);
    }
    onCompanyUpdated?.call(company);
    return company;
  }

  Future<ProjectCategoryDetailReport> getProjectCategoryDetail(
    int projectId,
    int? expenseCategoryId, {
    String? asOfDate,
  }) async {
    final res = await client.get(
      '/reports/projects/$projectId/categories/${expenseCategoryId?.toString() ?? 'uncategorized'}',
      queryParameters: asOfDate != null ? {'asOfDate': asOfDate} : null,
    );
    return ProjectCategoryDetailReport.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<String?> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final res = await client.post(
      '/auth/change-password',
      body: {
        'currentPassword': currentPassword,
        'newPassword': newPassword,
      },
    );
    final data = asJsonMap(res['data']);
    final token = data?['token']?.toString();
    return (token != null && token.isNotEmpty) ? token : null;
  }

  // ===========================================================================
  // Users & Roles (Admin)
  // ===========================================================================

  Future<List<UserProfileModel>> listUsers() async {
    final res = await client.get('/users');
    return asJsonList(res['data']).map(UserProfileModel.fromJson).toList();
  }

  Future<UserProfileModel> createUser({
    List<int>? companyIds,
    required String fullName,
    required String loginName,
    required String password,
    required String role,
    String? supervisorCode,
    int? contractorId,
    bool? canCreateSupervisors,
    bool? canCreateDisbursementOrders,
    List<int>? assignedProjectIds,
    String? custodyName,
    String? openingAmount,
    String? openedOn,
  }) async {
    final hasOpeningCustody =
        (openingAmount != null && openingAmount.trim().isNotEmpty) ||
            (custodyName != null && custodyName.trim().isNotEmpty);
    final res = await client.post(
      '/users',
      body: {
        'fullName': fullName.trim(),
        'loginName': loginName.trim(),
        'password': password,
        'role': role,
        'companyIds': ?companyIds,
        if (supervisorCode != null && supervisorCode.trim().isNotEmpty)
          'supervisorCode': supervisorCode.trim(),
        'contractorId': ?contractorId,
        'canCreateSupervisors': ?canCreateSupervisors,
        'canCreateDisbursementOrders': ?canCreateDisbursementOrders,
        'assignedProjectIds': ?assignedProjectIds,
        if (hasOpeningCustody)
          'openCustody': {
            if (custodyName != null && custodyName.trim().isNotEmpty)
              'custodyName': custodyName.trim(),
            'openingAmount': (openingAmount?.trim().isNotEmpty ?? false)
                ? openingAmount!.trim()
                : '0.00',
            if (openedOn != null && openedOn.trim().isNotEmpty)
              'openedOn': openedOn.trim(),
          },
      },
    );
    return UserProfileModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<UserProfileModel> updateUser(
    int userId, {
    List<int>? companyIds,
    int? contractorId,
    String? fullName,
    String? role,
    String? supervisorCode,
    bool? isActive,
    bool? canCreateSupervisors,
    bool? canCreateDisbursementOrders,
    List<int>? assignedProjectIds,
    String? password,
  }) async {
    final res = await client.patch(
      '/users/$userId',
      body: {
        'companyIds': ?companyIds,
        'contractorId': ?contractorId,
        if (fullName != null) 'fullName': fullName.trim(),
        'role': ?role,
        if (supervisorCode != null)
          'supervisorCode': supervisorCode.trim().isEmpty
              ? null
              : supervisorCode.trim(),
        'isActive': ?isActive,
        'canCreateSupervisors': ?canCreateSupervisors,
        'canCreateDisbursementOrders': ?canCreateDisbursementOrders,
        'assignedProjectIds': ?assignedProjectIds,
        if (password != null && password.isNotEmpty) 'password': password,
      },
    );
    return UserProfileModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  // ===========================================================================
  // Projects (Cost Centers), Revenues & Costs
  // ===========================================================================

  Future<List<ProjectModel>> listProjects({
    String? status,
    String? search,
  }) async {
    final res = await client.get(
      '/projects',
      queryParameters: {
        if (status != null && status.isNotEmpty) 'status': status,
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      },
    );
    return asJsonList(res['data']).map(ProjectModel.fromJson).toList();
  }

  Future<ProjectModel> getProject(int projectId) async {
    final res = await client.get('/projects/$projectId');
    return ProjectModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<ProjectModel> createProject({
    required String costCenterCode,
    required String name,
    String status = 'active',
  }) async {
    final res = await client.post(
      '/projects',
      body: {
        'costCenterCode': costCenterCode.trim(),
        'name': name.trim(),
        'status': status,
      },
    );
    return ProjectModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<ProjectModel> updateProject(
    int projectId, {
    String? name,
    String? status,
  }) async {
    final res = await client.patch(
      '/projects/$projectId',
      body: {
        if (name != null) 'name': name.trim(),
        'status': ?status,
      },
    );
    return ProjectModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<List<ProjectRevenueModel>> listProjectRevenues(int projectId) async {
    final res = await client.get('/projects/$projectId/revenues');
    return asJsonList(res['data']).map(ProjectRevenueModel.fromJson).toList();
  }

  Future<ProjectRevenueModel> createProjectRevenue(
    int projectId, {
    required String clientName,
    required String amount,
    required String effectiveDate,
    String? referenceNo,
    String? description,
    int? relatedEntryId,
  }) async {
    final res = await client.post(
      '/projects/$projectId/revenues',
      body: {
        'clientName': clientName.trim(),
        'amount': amount.trim(),
        'effectiveDate': effectiveDate.trim(),
        if (referenceNo != null && referenceNo.trim().isNotEmpty)
          'referenceNo': referenceNo.trim(),
        if (description != null && description.trim().isNotEmpty)
          'description': description.trim(),
        'relatedEntryId': ?relatedEntryId,
      },
    );
    return ProjectRevenueModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<List<ProjectCostEntryModel>> listProjectCosts(int projectId) async {
    final res = await client.get('/projects/$projectId/costs');
    return asJsonList(res['data'])
        .map(ProjectCostEntryModel.fromJson)
        .toList();
  }

  Future<ProjectCostEntryModel> createProjectCostEntry(
    int projectId, {
    required String costType, // contractor_work | direct_expense
    int? contractorAccountId,
    int? expenseCategoryId,
    required String amount,
    required String effectiveDate,
    String? referenceNo,
    String? description,
    int? relatedEntryId,
  }) async {
    final res = await client.post(
      '/projects/$projectId/costs',
      body: {
        'costType': costType,
        'contractorAccountId': ?contractorAccountId,
        'expenseCategoryId': ?expenseCategoryId,
        'amount': amount.trim(),
        'effectiveDate': effectiveDate.trim(),
        if (referenceNo != null && referenceNo.trim().isNotEmpty)
          'referenceNo': referenceNo.trim(),
        if (description != null && description.trim().isNotEmpty)
          'description': description.trim(),
        'relatedEntryId': ?relatedEntryId,
      },
    );
    return ProjectCostEntryModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  // ===========================================================================
  // Expense Categories
  // ===========================================================================

  Future<List<ExpenseCategoryModel>> listExpenseCategories() async {
    final res = await client.get('/expense-categories');
    return asJsonList(res['data'])
        .map(ExpenseCategoryModel.fromJson)
        .toList();
  }

  Future<ExpenseCategoryModel> createExpenseCategory({
    required String name,
  }) async {
    final res = await client.post(
      '/expense-categories',
      body: {'name': name.trim()},
    );
    return ExpenseCategoryModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<ExpenseCategoryModel> updateExpenseCategory(
    int id, {
    String? name,
    bool? isActive,
  }) async {
    final res = await client.patch(
      '/expense-categories/$id',
      body: {
        if (name != null) 'name': name.trim(),
        'isActive': ?isActive,
      },
    );
    return ExpenseCategoryModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  // ===========================================================================
  // Contractors & Contractor Project Accounts
  // ===========================================================================

  Future<List<ContractorModel>> listContractors() async {
    final res = await client.get('/contractors');
    return asJsonList(res['data']).map(ContractorModel.fromJson).toList();
  }

  Future<ContractorModel> createContractor({
    required String name,
    String? phone,
    String? referenceNo,
  }) async {
    final res = await client.post(
      '/contractors',
      body: {
        'name': name.trim(),
        if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
        if (referenceNo != null && referenceNo.trim().isNotEmpty)
          'referenceNo': referenceNo.trim(),
      },
    );
    return ContractorModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<ContractorDetailModel> getContractorDetail(int contractorId) async {
    final res = await client.get('/contractors/$contractorId');
    return ContractorDetailModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<ContractorModel> updateContractor(
    int contractorId, {
    String? name,
    String? phone,
    String? referenceNo,
    bool? isActive,
  }) async {
    final res = await client.patch(
      '/contractors/$contractorId',
      body: {
        if (name != null) 'name': name.trim(),
        if (phone != null) 'phone': phone.trim().isEmpty ? null : phone.trim(),
        if (referenceNo != null)
          'referenceNo': referenceNo.trim().isEmpty ? null : referenceNo.trim(),
        'isActive': ?isActive,
      },
    );
    return ContractorModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<ContractorProjectAccountModel> createContractorAccount({
    required int contractorId,
    required int projectId,
    int? expenseCategoryId,
    String agreementMode = 'fixed',
    required String originalAgreedAmount,
    String? openingPaidAmount,
    String? openingPaidNote,
    required String agreedOn,
    required String workDescription,
    String? agreementReference,
  }) async {
    final res = await client.post(
      '/contractor-accounts',
      body: {
        'contractorId': contractorId,
        'projectId': projectId,
        'expenseCategoryId': ?expenseCategoryId,
        'agreementMode': agreementMode,
        'originalAgreedAmount': originalAgreedAmount.trim(),
        if (openingPaidAmount != null && openingPaidAmount.trim().isNotEmpty)
          'openingPaidAmount': openingPaidAmount.trim(),
        if (openingPaidNote != null && openingPaidNote.trim().isNotEmpty)
          'openingPaidNote': openingPaidNote.trim(),
        'agreedOn': agreedOn.trim(),
        'workDescription': workDescription.trim(),
        if (agreementReference != null && agreementReference.trim().isNotEmpty)
          'agreementReference': agreementReference.trim(),
      },
    );
    return ContractorProjectAccountModel.fromJson(
      asJsonMap(res['data']) ?? const {},
    );
  }

  Future<ContractorAccountStatement> getContractorAccountStatement(
    int accountId, {
    String? asOfDate,
  }) async {
    final res = await client.get(
      '/contractor-accounts/$accountId/statement',
      queryParameters: {
        if (asOfDate != null && asOfDate.isNotEmpty) 'asOfDate': asOfDate,
      },
    );
    return ContractorAccountStatement.fromJson(
      asJsonMap(res['data']) ?? const {},
    );
  }

  Future<DownloadedFile> downloadContractorAccountPdf(
    int accountId, {
    String? asOfDate,
  }) {
    return client.downloadBytes(
      '/contractor-accounts/$accountId/pdf',
      queryParameters: {
        if (asOfDate != null && asOfDate.isNotEmpty) 'asOfDate': asOfDate,
      },
    );
  }

  Future<AdjustmentResult> addContractorAccountAdjustment(
    int accountId, {
    required String adjustmentType, // increase | decrease
    required String amount,
    required String effectiveDate,
    required String reason,
  }) async {
    final res = await client.post(
      '/contractor-accounts/$accountId/adjustments',
      body: {
        'adjustmentType': adjustmentType,
        'amount': amount.trim(),
        'effectiveDate': effectiveDate.trim(),
        'reason': reason.trim(),
      },
    );
    return AdjustmentResult.fromJson(asJsonMap(res['data']) ?? const {});
  }

  // ===========================================================================
  // Cash Custody
  // ===========================================================================

  Future<CustodyOverviewModel> createCustody({
    int? holderUserId,
    required String name,
    required String openedOn,
    String openingBalance = '0.00',
  }) async {
    final res = await client.post(
      '/custody',
      body: {
        'holderUserId': ?holderUserId,
        'name': name.trim(),
        'openedOn': openedOn.trim(),
        'openingBalance': openingBalance.trim(),
      },
    );
    return CustodyOverviewModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<List<CustodyOverviewModel>> listCustodies() async {
    final res = await client.get('/custody');
    return asJsonList(res['data']).map(CustodyOverviewModel.fromJson).toList();
  }

  Future<CustodyOverviewModel> getMyCustody() async {
    final res = await client.get('/custody/me');
    return CustodyOverviewModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<CustodyStatementModel> getCustodyStatement(
    int custodyId, {
    String? fromDate,
    String? toDate,
  }) async {
    final res = await client.get(
      '/custody/$custodyId/statement',
      queryParameters: {
        if (fromDate != null && fromDate.isNotEmpty) 'fromDate': fromDate,
        if (toDate != null && toDate.isNotEmpty) 'toDate': toDate,
      },
    );
    return CustodyStatementModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<void> transferCustody({
    required int targetCustodyId,
    required String amount,
    required String effectiveDate,
    String? note,
  }) async {
    await client.post(
      '/custody/transfer',
      body: {
        'targetCustodyId': targetCustodyId,
        'amount': amount.trim(),
        'effectiveDate': effectiveDate.trim(),
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
  }

  // ===========================================================================
  // Bank Accounts
  // ===========================================================================

  Future<List<BankAccountModel>> listBankAccounts() async {
    final res = await client.get('/bank-accounts');
    return asJsonList(res['data']).map(BankAccountModel.fromJson).toList();
  }

  Future<BankCreateResult> createBankAccount({
    required String bankName,
    required String accountLabel,
    required String accountLast4,
    required String openedOn,
    String openingBalance = '0.00',
  }) async {
    final res = await client.post(
      '/bank-accounts',
      body: {
        'bankName': bankName.trim(),
        'accountLabel': accountLabel.trim(),
        'accountLast4': accountLast4.trim(),
        'openedOn': openedOn.trim(),
        'openingBalance': openingBalance.trim(),
      },
    );
    return BankCreateResult.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<BankStatementModel> getBankStatement(
    int bankAccountId, {
    String? fromDate,
    String? toDate,
  }) async {
    final res = await client.get(
      '/bank-accounts/$bankAccountId/statement',
      queryParameters: {
        if (fromDate != null && fromDate.isNotEmpty) 'fromDate': fromDate,
        if (toDate != null && toDate.isNotEmpty) 'toDate': toDate,
      },
    );
    return BankStatementModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  // ===========================================================================
  // Vouchers & PDF Printing
  // ===========================================================================

  Future<List<VoucherModel>> listVouchers({
    String? status,
    String? direction,
    String? purpose,
    String? paymentMethod,
    int? projectId,
    int? contractorId,
    int? bankAccountId,
    String? fromDate,
    String? toDate,
    String? q,
  }) async {
    final res = await client.get(
      '/vouchers',
      queryParameters: {
        if (status != null && status.isNotEmpty) 'status': status,
        if (direction != null && direction.isNotEmpty) 'direction': direction,
        if (purpose != null && purpose.isNotEmpty) 'purpose': purpose,
        if (paymentMethod != null && paymentMethod.isNotEmpty)
          'paymentMethod': paymentMethod,
        'projectId': ?projectId,
        'contractorId': ?contractorId,
        'bankAccountId': ?bankAccountId,
        if (fromDate != null && fromDate.isNotEmpty) 'fromDate': fromDate,
        if (toDate != null && toDate.isNotEmpty) 'toDate': toDate,
        if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
      },
    );
    return asJsonList(res['data']).map(VoucherModel.fromJson).toList();
  }

  Future<({List<VoucherModel> items, int total, int page, int totalPages})>
      listVouchersPage({
    String? status,
    String? direction,
    String? purpose,
    String? paymentMethod,
    int? projectId,
    int? contractorId,
    int? bankAccountId,
    String? fromDate,
    String? toDate,
    String? q,
    int page = 1,
    int limit = 25,
  }) async {
    final res = await client.get(
      '/vouchers',
      queryParameters: {
        if (status != null && status.isNotEmpty) 'status': status,
        if (direction != null && direction.isNotEmpty) 'direction': direction,
        if (purpose != null && purpose.isNotEmpty) 'purpose': purpose,
        if (paymentMethod != null && paymentMethod.isNotEmpty)
          'paymentMethod': paymentMethod,
        'projectId': ?projectId,
        'contractorId': ?contractorId,
        'bankAccountId': ?bankAccountId,
        if (fromDate != null && fromDate.isNotEmpty) 'fromDate': fromDate,
        if (toDate != null && toDate.isNotEmpty) 'toDate': toDate,
        if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
        'page': page,
        'limit': limit,
      },
    );
    final items = asJsonList(res['data']).map(VoucherModel.fromJson).toList();
    final meta = asJsonMap(res['meta']) ?? const {};
    return (
      items: items,
      total: parseInt(meta['total'], items.length),
      page: parseInt(meta['page'], page),
      totalPages: parseInt(meta['totalPages'], 1),
    );
  }

  Future<VoucherModel> getVoucher(int voucherId) async {
    final res = await client.get('/vouchers/$voucherId');
    return VoucherModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<VoucherModel> createDraftVoucher(
    CreateVoucherInput input, {
    String? idempotencyKey,
    String? extractOverrideReason,
  }) async {
    final body = input.toJson();
    final overrideReason =
        extractOverrideReason ?? input.extractOverrideReason;
    if (overrideReason != null && overrideReason.trim().isNotEmpty) {
      body['extractOverrideReason'] = overrideReason.trim();
    }
    final res = await client.post('/vouchers', body: body,
      extraHeaders: {'Idempotency-Key': ?idempotencyKey},
    );
    return VoucherModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<VoucherModel> updateDraftVoucher(
    int voucherId,
    CreateVoucherInput input, {
    String? extractOverrideReason,
  }) async {
    final body = input.toJson();
    final overrideReason =
        extractOverrideReason ?? input.extractOverrideReason;
    if (overrideReason != null && overrideReason.trim().isNotEmpty) {
      body['extractOverrideReason'] = overrideReason.trim();
    }
    final res = await client.put('/vouchers/$voucherId', body: body);
    return VoucherModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<VoucherModel> cancelDraftVoucher(
    int voucherId, {
    String? reason,
  }) async {
    final res = await client.post(
      '/vouchers/$voucherId/cancel-draft',
      body: {
        if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
      },
    );
    return VoucherModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<ConfirmVoucherResult> confirmVoucher(
    int voucherId, [
    ConfirmVoucherInput? input,
  ]) async {
    final res = await client.post(
      '/vouchers/$voucherId/confirm',
      body: input?.toJson() ?? const {},
    );
    return ConfirmVoucherResult(
      voucher: VoucherModel.fromJson(asJsonMap(res['data']) ?? const {}),
      idempotent: parseBool(res['idempotent']),
    );
  }

  Future<CorrectVoucherResult> correctVoucher(
    int voucherId,
    CorrectVoucherInput input,
  ) async {
    final res = await client.post(
      '/vouchers/$voucherId/correct',
      body: input.toJson(),
    );
    return CorrectVoucherResult.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<DownloadedFile> downloadCashVoucherPdf(int voucherId) {
    return client.downloadBytes('/vouchers/$voucherId/pdf');
  }

  // ===========================================================================
  // Cheques
  // ===========================================================================

  Future<List<ChequeModel>> listCheques({
    String? status,
    int? bankAccountId,
    String? fromDueDate,
    String? toDueDate,
  }) async {
    final res = await client.get(
      '/cheques',
      queryParameters: {
        if (status != null && status.isNotEmpty) 'status': status,
        'bankAccountId': ?bankAccountId,
        if (fromDueDate != null && fromDueDate.isNotEmpty)
          'fromDueDate': fromDueDate,
        if (toDueDate != null && toDueDate.isNotEmpty) 'toDueDate': toDueDate,
      },
    );
    return asJsonList(res['data']).map(ChequeModel.fromJson).toList();
  }

  Future<ChequeModel> getCheque(int chequeId) async {
    final res = await client.get('/cheques/$chequeId');
    return ChequeModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<ChequeActionResult> deliverCheque(
    int chequeId, {
    required String eventDate,
    String? note,
  }) =>
      _chequeAction(chequeId, 'deliver', eventDate: eventDate, note: note);

  Future<ChequeActionResult> clearCheque(
    int chequeId, {
    required String eventDate,
    String? note,
  }) =>
      _chequeAction(chequeId, 'clear', eventDate: eventDate, note: note);

  Future<ChequeActionResult> bounceCheque(
    int chequeId, {
    required String eventDate,
    String? note,
  }) =>
      _chequeAction(chequeId, 'bounce', eventDate: eventDate, note: note);

  Future<ChequeActionResult> cancelCheque(
    int chequeId, {
    required String eventDate,
    String? note,
  }) =>
      _chequeAction(chequeId, 'cancel', eventDate: eventDate, note: note);

  Future<ChequeActionResult> _chequeAction(
    int chequeId,
    String action, {
    required String eventDate,
    String? note,
  }) async {
    final res = await client.post(
      '/cheques/$chequeId/$action',
      body: {
        'eventDate': eventDate.trim(),
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
    return ChequeActionResult(
      cheque: ChequeModel.fromJson(asJsonMap(res['data']) ?? const {}),
      idempotent: parseBool(res['idempotent']),
    );
  }

  // ===========================================================================
  // Attachments
  // ===========================================================================

  Future<AttachmentModel> uploadAttachment({
    required Uint8List bytes,
    required String filename,
    required String mimeType,
    required String attachmentType,
    int? voucherId,
    int? chequeEventId,
    int? extractId,
  }) async {
    final fields = <String, String>{
      'attachmentType': attachmentType,
      if (voucherId != null) 'voucherId': voucherId.toString(),
      if (chequeEventId != null) 'chequeEventId': chequeEventId.toString(),
      if (extractId != null) 'extractId': extractId.toString(),
    };
    final res = await client.uploadMultipart(
      '/attachments',
      bytes: bytes,
      filename: filename,
      mimeType: mimeType,
      fields: fields,
    );
    return AttachmentModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<DownloadedFile> downloadAttachment(int attachmentId) {
    return client.downloadBytes('/attachments/$attachmentId/download');
  }

  // ===========================================================================
  // Daily Journal & Project P&L Reports
  // ===========================================================================

  Future<DailyJournalModel> getDailyJournal({
    String? date,
    String? fromDate,
    String? toDate,
    int? projectId,
    int? contractorId,
    int? bankAccountId,
    String? paymentMethod,
    String? direction,
  }) async {
    final res = await client.get(
      '/journals/daily',
      queryParameters: {
        if (date != null && date.isNotEmpty) 'date': date,
        if (fromDate != null && fromDate.isNotEmpty) 'fromDate': fromDate,
        if (toDate != null && toDate.isNotEmpty) 'toDate': toDate,
        'projectId': ?projectId,
        'contractorId': ?contractorId,
        'bankAccountId': ?bankAccountId,
        if (paymentMethod != null && paymentMethod.isNotEmpty)
          'paymentMethod': paymentMethod,
        if (direction != null && direction.isNotEmpty) 'direction': direction,
      },
    );
    return DailyJournalModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<ExecutiveOverviewReport> getExecutiveOverview({
    String? asOfDate,
  }) async {
    final res = await client.get(
      '/reports/executive-overview',
      queryParameters: {
        if (asOfDate != null && asOfDate.isNotEmpty) 'asOfDate': asOfDate,
      },
    );
    return ExecutiveOverviewReport.fromJson(
      asJsonMap(res['data']) ?? const {},
    );
  }

  Future<ProjectPnlReport> getProjectPnl(
    int projectId, {
    String? asOfDate,
  }) async {
    final res = await client.get(
      '/reports/projects/$projectId/pnl',
      queryParameters: {
        if (asOfDate != null && asOfDate.isNotEmpty) 'asOfDate': asOfDate,
      },
    );
    return ProjectPnlReport.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<DownloadedFile> downloadProjectPnlExcel(
    int projectId, {
    String? asOfDate,
  }) {
    return client.downloadBytes(
      '/reports/projects/$projectId/pnl/excel',
      queryParameters: {
        if (asOfDate != null && asOfDate.isNotEmpty) 'asOfDate': asOfDate,
      },
    );
  }

  Future<Map<String, dynamic>> expensesSummary({
    String? fromDate,
    String? toDate,
    int? projectId,
    int? expenseCategoryId,
    String? paymentMethod,
    bool? generalOnly,
  }) async {
    final res = await client.get(
      '/reports/expenses',
      queryParameters: {
        if (fromDate != null && fromDate.isNotEmpty) 'fromDate': fromDate,
        if (toDate != null && toDate.isNotEmpty) 'toDate': toDate,
        'projectId': ?projectId,
        'expenseCategoryId': ?expenseCategoryId,
        if (paymentMethod != null && paymentMethod.isNotEmpty)
          'paymentMethod': paymentMethod,
        if (generalOnly == true) 'generalOnly': 'true',
      },
    );
    return asJsonMap(asJsonMap(res['data'])?['summary']) ?? const {};
  }

  Future<DownloadedFile> downloadExpensesExcel({
    String? fromDate,
    String? toDate,
    int? projectId,
    int? expenseCategoryId,
    String? paymentMethod,
    bool? generalOnly,
  }) {
    return client.downloadBytes(
      '/reports/expenses/excel',
      queryParameters: {
        if (fromDate != null && fromDate.isNotEmpty) 'fromDate': fromDate,
        if (toDate != null && toDate.isNotEmpty) 'toDate': toDate,
        'projectId': ?projectId,
        'expenseCategoryId': ?expenseCategoryId,
        if (paymentMethod != null && paymentMethod.isNotEmpty)
          'paymentMethod': paymentMethod,
        if (generalOnly == true) 'generalOnly': 'true',
      },
    );
  }

  // ===========================================================================
  // Contractor Extracts (المستخلصات)
  // ===========================================================================

  Future<List<ContractorExtractModel>> listExtracts({
    String? status,
    int? contractorAccountId,
    int? projectId,
    int? supervisorUserId,
    String? q,
  }) async {
    final res = await client.get(
      '/extracts',
      queryParameters: {
        if (status != null && status.isNotEmpty) 'status': status,
        'contractorAccountId': ?contractorAccountId,
        'projectId': ?projectId,
        'supervisorUserId': ?supervisorUserId,
        if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
      },
    );
    return asJsonList(res['data'])
        .map(ContractorExtractModel.fromJson)
        .toList();
  }

  Future<ContractorExtractModel> getExtract(int id) async {
    final res = await client.get('/extracts/$id');
    return ContractorExtractModel.fromJson(asJsonMap(res['data']) ?? const {});
  }

  Future<ContractorExtractModel> createExtract({
    required int contractorAccountId,
    required String amount,
    required String extractDate,
    required String workSummary,
    String? notes,
    ExtractPrintDetails? printDetails,
  }) async {
    final res = await client.post(
      '/extracts',
      body: {
        'contractorAccountId': contractorAccountId,
        'amount': amount.trim(),
        'extractDate': extractDate.trim(),
        'workSummary': workSummary.trim(),
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
        if (printDetails != null) 'printDetails': printDetails.toJson(),
      },
    );
    return ContractorExtractModel.fromJson(
      asJsonMap(res['data']) ?? const {},
    );
  }

  Future<ContractorExtractModel> cancelExtract(int extractId) async {
    final res = await client.post('/extracts/$extractId/cancel');
    return ContractorExtractModel.fromJson(
      asJsonMap(res['data']) ?? const {},
    );
  }

  Future<ContractorExtractModel> rejectExtract(
    int extractId, {
    required String reason,
  }) async {
    final res = await client.post(
      '/extracts/$extractId/reject',
      body: {'reason': reason.trim()},
    );
    return ContractorExtractModel.fromJson(
      asJsonMap(res['data']) ?? const {},
    );
  }

  Future<DownloadedFile> downloadExtractPdf(int extractId) {
    return client.downloadBytes('/extracts/$extractId/pdf');
  }

  Future<String> downloadExtractHtml(int extractId) async {
    final file = await client.downloadBytes('/extracts/$extractId/html');
    return utf8.decode(file.bytes);
  }

  Future<String> downloadCashVoucherHtml(int voucherId) async {
    final file = await client.downloadBytes('/vouchers/$voucherId/html');
    return utf8.decode(file.bytes);
  }

  Future<String> downloadContractorAccountHtml(
    int accountId, {
    String? asOfDate,
  }) async {
    final file = await client.downloadBytes(
      '/contractor-accounts/$accountId/html',
      queryParameters: {
        if (asOfDate != null && asOfDate.trim().isNotEmpty) 'asOfDate': asOfDate.trim(),
      },
    );
    return utf8.decode(file.bytes);
  }

  // ===========================================================================
  // Web Push (VAPID)
  // ===========================================================================

  Future<({bool enabled, String? publicKey})> getWebPushPublicKey() async {
    final res = await client.get('/notifications/web-push/public-key');
    final data = asJsonMap(res['data']) ?? const {};
    return (
      enabled: data['enabled'] == true,
      publicKey: parseNullableString(data['publicKey']),
    );
  }

  Future<void> subscribeWebPush({
    required String endpoint,
    required String p256dh,
    required String auth,
  }) async {
    await client.post(
      '/notifications/web-push/subscribe',
      body: {
        'endpoint': endpoint,
        'keys': {
          'p256dh': p256dh,
          'auth': auth,
        },
      },
    );
  }

  Future<void> unsubscribeWebPush(String endpoint) async {
    await client.post(
      '/notifications/web-push/unsubscribe',
      body: {'endpoint': endpoint},
    );
  }

  // ===========================================================================
  // Database Backups
  // ===========================================================================

  Future<List<Map<String, dynamic>>> listBackups() async {
    final res = await client.get('/backups');
    return asJsonList(res['data']);
  }

  Future<Map<String, dynamic>> runManualBackup() async {
    final res = await client.post('/backups/run');
    return asJsonMap(res['data']) ?? const {};
  }

  Future<DownloadedFile> downloadBackup(int backupId) {
    return client.downloadBytes('/backups/$backupId/download');
  }

  // ===========================================================================
  // Audit Log & Scheduled Alerts
  // ===========================================================================

  Future<({List<AuditEventModel> items, int total, int page, int totalPages})>
      listAuditEvents({
    String? entityType,
    String? q,
    int page = 1,
    int limit = 30,
  }) async {
    final res = await client.get(
      '/audit-events',
      queryParameters: {
        if (entityType != null && entityType.isNotEmpty)
          'entityType': entityType,
        if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
        'page': page,
        'limit': limit,
      },
    );
    final items = asJsonList(res['data']).map(AuditEventModel.fromJson).toList();
    final meta = asJsonMap(res['meta']) ?? const {};
    return (
      items: items,
      total: parseInt(meta['total'], items.length),
      page: parseInt(meta['page'], page),
      totalPages: parseInt(meta['totalPages'], 1),
    );
  }

  Future<({int chequesAlerted, int ordersAlerted, int extractsAlerted})>
      runDueAlerts() async {
    final res = await client.post('/alerts/run');
    final data = asJsonMap(res['data']) ?? const {};
    return (
      chequesAlerted: parseInt(data['chequesAlerted'], 0),
      ordersAlerted: parseInt(data['ordersAlerted'], 0),
      extractsAlerted: parseInt(data['extractsAlerted'], 0),
    );
  }
}
