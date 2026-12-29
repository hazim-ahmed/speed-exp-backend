import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'core/api_client.dart';
import 'core/api_exception.dart';
import 'core/auth_controller.dart';
import 'core/config.dart';
import 'core/theme.dart';
import 'core/url_strategy.dart';
import 'features/audit/audit_log_screen.dart';
import 'features/auth/login_screen.dart';
import 'features/banks/banks_screen.dart';
import 'features/cheques/cheques_screen.dart';
import 'features/contractors/contractors_screen.dart';
import 'features/custody/custody_screen.dart';
import 'features/disbursement_orders/disbursement_orders_screen.dart';
import 'features/extracts/extracts_screen.dart';
import 'features/journal/daily_journal_screen.dart';
import 'features/notifications/notifications_sheet.dart';
import 'features/offline/offline_queue_dialog.dart';
import 'features/orders/orders_screen.dart';
import 'features/projects/projects_screen.dart';
import 'features/reports/executive_overview_screen.dart';
import 'features/reports/project_pnl_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/vouchers/vouchers_screen.dart';
import 'models/auth_models.dart';
import 'models/company_models.dart';
import 'models/notification_models.dart';
import 'services/local_pdf_service.dart';
import 'services/api_service.dart';
import 'services/notification_api.dart';
import 'services/offline_queue_service.dart';
import 'services/push_notification_service.dart';
import 'widgets/app_shell.dart';
import 'widgets/loading_view.dart';

class _AppScrollBehavior extends MaterialScrollBehavior {
  const _AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
    PointerDeviceKind.touch,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
  };
}

class SpeedExpApp extends StatefulWidget {
  const SpeedExpApp({super.key, this.apiClient, this.initialSession});

  final ApiClient? apiClient;
  final SavedSession? initialSession;

  @override
  State<SpeedExpApp> createState() => _SpeedExpAppState();
}

class _SpeedExpAppState extends State<SpeedExpApp> {
  late final ApiClient _apiClient;
  late final bool _ownsApiClient;
  late final ApiService _apiService;
  late final AuthController _authController;
  late final List<AppDestination> _destinations;
  late final List<String> _routePaths;
  late final GoRouter _router;
  final ValueNotifier<int> _unreadNotificationsCount = ValueNotifier<int>(0);
  Timer? _notificationsPollTimer;
  int? _lastNotifsUserId;
  String? _lastToken;
  int? _refreshingRevision;
  final _companyRevision = ValueNotifier<int>(0);

  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  String _documentTitle = AppConfig.appTitle;
  bool _companiesReady = false;
  int _companyLoad = 0;
  AppNotificationModel? _pendingTap;
  List<CompanySummary> _companies = const [];

  bool get _canFetchNotifications =>
      _authController.isAuthenticated && _apiClient.hasToken;

  @override
  void initState() {
    super.initState();
    _ownsApiClient = widget.apiClient == null;
    _apiClient =
        widget.apiClient ??
        ApiClient(initialToken: widget.initialSession?.token);
    _apiService = ApiService(client: _apiClient);
    LocalPdfService.client = _apiClient;
    _apiService.onCompanyUpdated = (updated) {
      if (!mounted) return;
      setState(
        () => _companies = [
          for (final c in _companies) c.id == updated.id ? updated : c,
        ],
      );
      _companyRevision.value++;
    };
    _authController = AuthController(
      apiService: _apiService,
      initialUser: widget.initialSession?.user,
    );

    _routePaths = const [
      '/journal',
      '/vouchers',
      '/custody',
      '/projects',
      '/contractors',
      '/extracts',
      '/disbursement-orders',
      '/orders',
      '/banks',
      '/cheques',
      '/reports',
      '/executive-overview',
      '/audit-log',
      '/settings',
    ];

    _destinations = [
      AppDestination(
        id: 'daily_journal',
        label: 'اليومية',
        icon: Icons.today_outlined,
        selectedIcon: Icons.today_rounded,
        builder: (_) => DailyJournalScreen(apiService: _apiService),
      ),
      AppDestination(
        id: 'vouchers',
        label: 'السندات',
        icon: Icons.receipt_long_outlined,
        selectedIcon: Icons.receipt_long_rounded,
        builder: (_) => VouchersScreen(
          apiService: _apiService,
          currentUser: _authController.currentUser,
        ),
      ),
      AppDestination(
        id: 'custody',
        label: 'العهدة النقدية',
        icon: Icons.account_balance_wallet_outlined,
        selectedIcon: Icons.account_balance_wallet_rounded,
        builder: (_) => CustodyScreen(
          apiService: _apiService,
          currentUser: _authController.currentUser,
        ),
      ),
      AppDestination(
        id: 'projects',
        label: 'المشاريع',
        icon: Icons.apartment_outlined,
        selectedIcon: Icons.apartment_rounded,
        builder: (_) => ProjectsScreen(
          apiService: _apiService,
          currentUser: _authController.currentUser,
        ),
      ),
      AppDestination(
        id: 'contractors',
        label: 'المقاولون',
        icon: Icons.engineering_outlined,
        selectedIcon: Icons.engineering_rounded,
        builder: (_) => ContractorsScreen(
          apiService: _apiService,
          currentUser: _authController.currentUser,
        ),
      ),
      AppDestination(
        id: 'extracts',
        label: 'المستخلصات',
        icon: Icons.assignment_outlined,
        selectedIcon: Icons.assignment_rounded,
        builder: (_) => ExtractsScreen(
          apiService: _apiService,
          currentUser: _authController.currentUser,
        ),
      ),
      AppDestination(
        id: 'disbursement_orders',
        label: 'أوامر الصرف',
        icon: Icons.request_quote_outlined,
        selectedIcon: Icons.request_quote_rounded,
        builder: (_) => DisbursementOrdersScreen(
          apiService: _apiService,
          currentUser: _authController.currentUser,
        ),
      ),
      AppDestination(
        id: 'orders',
        label: 'الطلبات',
        icon: Icons.inventory_2_outlined,
        selectedIcon: Icons.inventory_2_rounded,
        builder: (_) => OrdersScreen(
          apiService: _apiService,
          currentUser: _authController.currentUser,
        ),
      ),
      AppDestination(
        id: 'banks',
        label: 'الحسابات البنكية',
        icon: Icons.account_balance_outlined,
        selectedIcon: Icons.account_balance_rounded,
        builder: (_) => BanksScreen(
          apiService: _apiService,
          currentUser: _authController.currentUser,
        ),
      ),
      AppDestination(
        id: 'cheques',
        label: 'الشيكات',
        icon: Icons.payments_outlined,
        selectedIcon: Icons.payments_rounded,
        builder: (_) => ChequesScreen(
          apiService: _apiService,
          currentUser: _authController.currentUser,
        ),
      ),
      AppDestination(
        id: 'project_pnl',
        label: 'ربح وخسارة المشروع',
        icon: Icons.analytics_outlined,
        selectedIcon: Icons.analytics_rounded,
        builder: (_) => ProjectPnlScreen(apiService: _apiService),
      ),
      AppDestination(
        id: 'executive_overview',
        label: 'ملخص الإدارة',
        icon: Icons.insights_outlined,
        selectedIcon: Icons.insights_rounded,
        builder: (_) => ExecutiveOverviewScreen(apiService: _apiService),
      ),
      AppDestination(
        id: 'audit_log',
        label: 'سجل الرقابة',
        icon: Icons.history_edu_outlined,
        selectedIcon: Icons.history_edu_rounded,
        builder: (_) => AuditLogScreen(apiService: _apiService),
      ),
      AppDestination(
        id: 'settings',
        label: 'الإعدادات',
        icon: Icons.settings_outlined,
        selectedIcon: Icons.settings_rounded,
        builder: (_) => SettingsScreen(
          apiService: _apiService,
          authController: _authController,
        ),
      ),
    ];

    _router = GoRouter(
      initialLocation: _defaultLandingPath(widget.initialSession?.user),
      refreshListenable: _authController,
      redirect: (context, state) {
        if (_authController.isInitializing) return null;
        final path = state.uri.path;
        final isLoggedIn = _authController.isAuthenticated;

        if (!isLoggedIn) {
          return path == '/login' ? null : '/login';
        }
        final user = _authController.currentUser;
        if (path == '/login' || path == '/') {
          return _defaultLandingPath(user);
        }
        if (user?.isSupervisor == true && _isSupervisorBlockedPath(path)) {
          return '/vouchers';
        }
        if ((user?.isContractor == true ||
                user?.isGuard == true ||
                user?.isProcurement == true) &&
            !_isLimitedRoleAllowedPath(path, user)) {
          return '/orders';
        }
        return null;
      },
      routes: [
        GoRoute(
          path: '/login',
          builder: (context, state) => ListenableBuilder(
            listenable: _authController,
            builder: (context, child) {
              if (_authController.isInitializing) {
                return const Scaffold(
                  body: LoadingView(message: 'جاري التحقق من الجلسة...'),
                );
              }
              return LoginScreen(authController: _authController);
            },
          ),
        ),
        ShellRoute(
          builder: (context, state, child) {
            if (_authController.isInitializing) {
              return const Scaffold(
                body: LoadingView(message: 'جاري التحقق من الجلسة...'),
              );
            }
            final user = _authController.currentUser;
            if (user == null) {
              return LoginScreen(authController: _authController);
            }
            final idx = _sectionIndexOf(state.uri.path);
            final selectedIndex = idx >= 0 ? idx : 0;

            return ListenableBuilder(
              listenable: Listenable.merge([
                _authController,
                _unreadNotificationsCount,
                _companyRevision,
              ]),
              builder: (shellContext, _) {
                final user = _authController.currentUser;
                if (!_companiesReady || user == null || user.id != _lastNotifsUserId) {
                  return const Scaffold(
                    body: LoadingView(message: 'جاري تحميل الشركات...'),
                  );
                }
                if (_apiClient.companyId == null) {
                  return Scaffold(
                    body: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('تعذر تحديد شركة متاحة لهذا الحساب.'),
                          TextButton(
                            onPressed: _loadCompanies,
                            child: const Text('إعادة المحاولة'),
                          ),
                          TextButton(
                            onPressed: () => _authController.logout(),
                            child: const Text('تسجيل الخروج'),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                final companyName = _apiClient.companyName;
                _updateDocumentTitle(
                  companyName == null
                      ? '${_destinations[selectedIndex].label} | ${AppConfig.appTitle}'
                      : '${_destinations[selectedIndex].label} — $companyName | ${AppConfig.appTitle}',
                );
                final queue = OfflineQueueService.forApi(_apiService);
                unawaited(queue.ensureLoaded());
                return ListenableBuilder(
                  key: ValueKey('${user.id}:${_apiClient.companyId}'),
                  listenable: queue,
                  builder: (context, _) => AppShell(
                    destinations: _destinations,
                    selectedIndex: selectedIndex,
                    unreadNotificationsCount: _unreadNotificationsCount.value,
                    onOpenNotifications: () {
                      unawaited(_openNotifications(shellContext));
                    },
                    onSelect: (index) {
                      if (index == selectedIndex && state.uri.hasQuery) {
                        _openFresh(_routePaths[index]);
                      } else {
                        shellContext.go(_routePaths[index]);
                      }
                      unawaited(_refreshUnreadNotifications());
                    },
                    currentUser: user,
                    companies: _companies,
                    selectedCompanyId: _apiClient.companyId,
                    onCompanyChanged: _switchCompany,
                    pendingOfflineCount: queue.pendingCount,
                    onOpenOfflineQueue: () {
                      unawaited(
                        showDialog<void>(
                          context: shellContext,
                          builder: (_) => OfflineQueueDialog(
                            apiService: _apiService,
                            onSynced: _reloadAfterSync,
                          ),
                        ),
                      );
                    },
                    onQuickNewVoucher: user.canWriteVouchers
                        ? () => _openFresh('/vouchers?new=1')
                        : null,
                    onLogout: () async {
                      await PushNotificationService.instance
                          .unregisterFromBackend(_apiService);
                      await _authController.logout();
                    },
                    body: child,
                  ),
                );
              },
            );
          },
          routes: [
            for (var i = 0; i < _routePaths.length; i++) ...[
              _sectionRoute(_routePaths[i], _destinations[i]),
              if (_detailPaths[_routePaths[i]] case final detailPath?)
                _sectionRoute(detailPath, _destinations[i]),
            ],
          ],
        ),
      ],
    );

    PushNotificationService.instance.bindCallbacks(
      onForegroundNotification: () => unawaited(_refreshUnreadNotifications()),
      onTapNotification: _openNotification,
    );

    _authController.addListener(_handleAuthChanged);
    _authController.initialize();
    _handleAuthChanged();
  }

  static const Map<String, String> _detailPaths = {
    '/vouchers': '/vouchers/:id',
    '/projects': '/projects/:id',
    '/contractors': '/contractors/:id',
    '/cheques': '/cheques/:id',
    '/reports': '/reports/project/:id',
  };

  int _sectionIndexOf(String path) =>
      _routePaths.indexWhere((p) => path == p || path.startsWith('$p/'));

  static int? _linkedId(GoRouterState state) {
    final query = state.uri.queryParameters;
    return int.tryParse(
      state.pathParameters['id'] ??
          (state.uri.path.startsWith('/reports')
              ? query['projectId']
              : query['id']) ??
          '',
    );
  }

  /// Navigates with a unique token so the target section is rebuilt even when
  /// it is already open.
  void _openFresh(String location) => _router.go(
    location,
    extra: DateTime.now().microsecondsSinceEpoch,
  );

  void _reloadAfterSync() {
    if (!mounted) return;
    final uri = _router.routerDelegate.currentConfiguration.uri;
    if (const {
      '/journal',
      '/vouchers',
      '/custody',
      '/orders',
    }.contains(uri.path)) {
      _openFresh(uri.toString());
    }
  }

  GoRoute _sectionRoute(String path, AppDestination destination) {
    return GoRoute(
      path: path,
      pageBuilder: (context, state) {
        final id = _linkedId(state);
        final isNew = state.uri.queryParameters['new'] == '1';
        return NoTransitionPage<void>(
          key: state.pageKey,
          child: _SectionHost(
            target: id != null || isNew ? '$id:$isNew' : null,
            openToken: state.extra,
            // The shell navigator keeps its state across company switches, so
            // the scope is what forces a reload with the new company's data.
            listenable: Listenable.merge([_authController, _companyRevision]),
            scope: () =>
                '${_authController.currentUser?.id}:${_apiClient.companyId}',
            builder: (context) => _buildSection(context, destination, state),
          ),
        );
      },
    );
  }
  Widget _buildSection(
    BuildContext context,
    AppDestination destination,
    GoRouterState state,
  ) {
    final query = state.uri.queryParameters;
    final id = _linkedId(state);
    final user = _authController.currentUser;
    return switch (destination.id) {
      'daily_journal' => DailyJournalScreen(
        apiService: _apiService,
        initialQuery: query,
      ),
      'vouchers' => VouchersScreen(
        apiService: _apiService,
        currentUser: user,
        initialVoucherId: id,
        openCreateOnInit: query['new'] == '1',
        initialQuery: query,
      ),
      'projects' => ProjectsScreen(
        apiService: _apiService,
        currentUser: user,
        initialProjectId: id,
      ),
      'contractors' => ContractorsScreen(
        apiService: _apiService,
        currentUser: user,
        initialContractorId: id,
      ),
      'cheques' => ChequesScreen(
        apiService: _apiService,
        currentUser: user,
        initialChequeId: id,
        initialQuery: query,
      ),
      'project_pnl' => ProjectPnlScreen(
        apiService: _apiService,
        initialProjectId: id,
        initialAsOfDate: query['asOfDate'],
      ),
      _ => destination.builder(context),
    };
  }

  void _updateDocumentTitle(String title) {
    _documentTitle = title;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setWebDocumentTitle(_documentTitle);
    });
  }

  Future<void> _openNotification(AppNotificationModel notification) async {
    if (!mounted) return;
    if (!_companiesReady) {
      _pendingTap = notification;
      return;
    }
    if (!_canFetchNotifications || _apiClient.companyId == null) return;
    final companyId = notification.companyId;
    if (companyId != null && companyId != _apiClient.companyId) {
      final ctx = _router.routerDelegate.navigatorKey.currentContext;
      if (ctx == null) return;
      final target = _companies.where((c) => c.id == companyId).firstOrNull;
      final session = _apiClient.sessionChanges.value;
      final confirmed = await showDialog<bool>(
        context: ctx,
        builder: (context) => AlertDialog(
          content: Text(
            target == null ? 'الشركة الخاصة بهذا الإشعار غير متاحة لحسابك.' : 'هذا الإشعار يخص شركة أخرى. هل تريد التبديل إليها وفتح القسم المعني؟',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إغلاق'),
            ),
            if (target != null)
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text('التبديل إلى ${target.name}'),
              ),
          ],
        ),
      );
      if (!mounted ||
          target == null ||
          confirmed != true ||
          session != _apiClient.sessionChanges.value) {
        return;
      }
      _router.routerDelegate.navigatorKey.currentState?.popUntil(
        (route) => route.isFirst,
      );
      await _switchCompany(target);
      if (!mounted || _apiClient.companyId != companyId) return;
    }
    _navigateToNotificationEntity(
      notification.entityType,
      notification.entityId,
    );
  }

  void _handleAuthChanged() {
    if (!_canFetchNotifications) {
      _updateDocumentTitle(AppConfig.appTitle);
      _companyLoad++;
      _companiesReady = false;
      if (_lastNotifsUserId != null) _pendingTap = null;
      if (_companies.isNotEmpty) setState(() => _companies = const []);
      _notificationsPollTimer?.cancel();
      _notificationsPollTimer = null;
      _lastNotifsUserId = null;
      _lastToken = null;
      if (_unreadNotificationsCount.value != 0) {
        _unreadNotificationsCount.value = 0;
      }
      return;
    }

    _notificationsPollTimer ??= Timer.periodic(
      const Duration(seconds: 60),
      (_) => unawaited(_refreshUnreadNotifications()),
    );

    final currentUserId = _authController.currentUser?.id;
    if (currentUserId != null &&
        (_lastNotifsUserId != currentUserId ||
            _lastToken != _apiClient.token)) {
      _lastToken = _apiClient.token;
      _lastNotifsUserId = currentUserId;
      _companies = const [];
      _companiesReady = false;
      _unreadNotificationsCount.value = 0;
      unawaited(_loadCompanies());
    }
  }

  Future<void> _loadCompanies() async {
    final userId = _authController.currentUser?.id;
    if (userId == null) return;
    if (_companiesReady) {
      _companiesReady = false;
      _companyRevision.value++;
    }
    final request = ++_companyLoad;
    bool valid() =>
        mounted &&
        request == _companyLoad &&
        _canFetchNotifications &&
        _authController.currentUser?.id == userId;
    try {
      await _apiClient.loadCompanyForUser(userId);
      if (!valid()) return;
      final companies = await _apiService.listCompanies().timeout(
        const Duration(seconds: 8),
      );
      if (!valid()) return;
      _companies = companies;
      final selected =
          companies.where((c) => c.id == _apiClient.companyId).firstOrNull ??
          companies.where((c) => c.isDefault).firstOrNull ??
          companies.firstOrNull;
      _apiClient.currentCompany = selected;
      await _apiClient.setCompanyId(selected?.id, userId: userId);
    } catch (error) {
      // Offline access is restricted to the user's last saved company.
      if (valid() && error is ApiException && error.statusCode == 403) {
        _apiClient.clearCompanyMemory();
        _companies = const [];
      }
      if (valid() && _apiClient.currentCompany != null && _companies.isEmpty) {
        _companies = [_apiClient.currentCompany!];
      }
    }
    if (!valid()) return;
    setState(() => _companiesReady = true);
    _companyRevision.value++;
    if (_apiClient.companyId == null) return;
    unawaited(_refreshUnreadNotifications());
    unawaited(
      PushNotificationService.instance.syncTokenWithBackend(_apiService),
    );
    final pending = _pendingTap;
    _pendingTap = null;
    if (pending != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (valid()) unawaited(_openNotification(pending));
      });
    }
  }

  Future<void> _switchCompany(CompanySummary company) async {
    if (!_canFetchNotifications ||
        !_companies.contains(company) ||
        company.id == _apiClient.companyId) {
      return;
    }
    _apiClient.currentCompany = company;
    final saved = _apiClient.setCompanyId(
      company.id,
      userId: _authController.currentUser!.id,
    );
    _unreadNotificationsCount.value = 0;
    // Record ids and filters in the URL belong to the previous company.
    final uri = _router.routerDelegate.currentConfiguration.uri;
    final section = _sectionIndexOf(uri.path);
    if (section >= 0 && (uri.path != _routePaths[section] || uri.hasQuery)) {
      _openFresh(_routePaths[section]);
    }
    _companyRevision.value++;
    setState(() {});
    _messengerKey.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('تم التبديل إلى شركة ${company.displayLegalName}'),
        ),
      );
    unawaited(_refreshUnreadNotifications());
    await saved;
  }

  Future<void> _refreshUnreadNotifications() async {
    final revision = _apiClient.sessionChanges.value;
    if (!mounted ||
        !_canFetchNotifications ||
        !_companiesReady ||
        _apiClient.companyId == null ||
        _refreshingRevision == revision) {
      return;
    }
    _refreshingRevision = revision;
    try {
      final feed = await _apiService.getNotifications();
      if (!mounted ||
          !_canFetchNotifications ||
          revision != _apiClient.sessionChanges.value) {
        return;
      }
      _unreadNotificationsCount.value = feed.unreadCount < 0
          ? 0
          : feed.unreadCount;
    } catch (_) {
      // Ignore transient network errors during background badge refresh.
    } finally {
      if (_refreshingRevision == revision) _refreshingRevision = null;
    }
  }

  Future<void> _openNotifications(BuildContext shellContext) async {
    if (!_canFetchNotifications) return;
    final revision = _apiClient.sessionChanges.value;
    await showNotificationsSheet(
      context: shellContext,
      apiService: _apiService,
      onUnreadCountChanged: (count) {
        if (mounted &&
            _canFetchNotifications &&
            revision == _apiClient.sessionChanges.value) {
          _unreadNotificationsCount.value = count < 0 ? 0 : count;
        }
      },
      onOpenEntity: _openNotification,
    );
    if (mounted && _canFetchNotifications) {
      unawaited(_refreshUnreadNotifications());
    }
  }

  void _navigateToNotificationEntity(String? entityType, int? entityId) {
    final normalized = entityType?.trim().toLowerCase();
    if (normalized == null || normalized.isEmpty) return;

    final isSupervisor = _authController.currentUser?.isSupervisor == true;
    final isContractorOrGuard =
        _authController.currentUser?.isContractor == true ||
        _authController.currentUser?.isGuard == true ||
        _authController.currentUser?.isProcurement == true;
    final String? destinationId = switch (normalized) {
      'voucher' || 'vouchers' => 'vouchers',
      'extract' || 'extracts' => 'extracts',
      'disbursement_order' || 'disbursement_orders' => 'disbursement_orders',
      'order' || 'orders' => 'orders',
      'custody' => 'custody',
      'cheque' => 'cheques',
      'contractor_account' => 'contractors',
      'project' || 'projects' => isSupervisor ? 'extracts' : 'projects',
      _ => null,
    };
    if (destinationId == null) return;

    final idx = _destinations.indexWhere((d) => d.id == destinationId);
    if (idx < 0 || idx >= _routePaths.length) return;

    final targetPath = _routePaths[idx];
    if (isSupervisor && _isSupervisorBlockedPath(targetPath)) {
      return;
    }
    if (isContractorOrGuard &&
        !_isLimitedRoleAllowedPath(targetPath, _authController.currentUser)) {
      return;
    }
    final hasDeepLink =
        entityId != null &&
        entityId > 0 &&
        const {'vouchers', 'projects', 'cheques'}.contains(destinationId);
    if (hasDeepLink) {
      _openFresh('$targetPath/$entityId');
    } else {
      _router.go(targetPath);
    }
    unawaited(_refreshUnreadNotifications());
  }

  static const List<String> _supervisorBlockedPaths = [
    '/journal',
    '/banks',
    '/cheques',
    '/reports',
    '/executive-overview',
    '/audit-log',
    '/projects',
    '/contractors',
  ];

  String _defaultLandingPath(UserModel? user) {
    if (user?.isContractor == true ||
        user?.isGuard == true ||
        user?.isProcurement == true) {
      return '/orders';
    }
    if (user?.isSupervisor == true) return '/vouchers';
    if (user?.isBoardMember == true) return '/executive-overview';
    return '/journal';
  }

  bool _isSupervisorBlockedPath(String path) {
    return _supervisorBlockedPaths.any(
      (blocked) => path == blocked || path.startsWith('$blocked/'),
    );
  }

  bool _isLimitedRoleAllowedPath(String path, UserModel? user) {
    if (path == '/disbursement-orders' ||
        path.startsWith('/disbursement-orders/')) {
      return user?.canAccessDisbursementOrders == true;
    }
    return path == '/orders' ||
        path.startsWith('/orders/') ||
        path == '/settings' ||
        path.startsWith('/settings/');
  }

  @override
  void dispose() {
    PushNotificationService.instance.bindCallbacks();
    if (identical(LocalPdfService.client, _apiClient)) {
      LocalPdfService.client = null;
    }
    _companyRevision.dispose();
    _notificationsPollTimer?.cancel();
    _notificationsPollTimer = null;
    _authController.removeListener(_handleAuthChanged);
    _unreadNotificationsCount.dispose();
    _router.dispose();
    _authController.dispose();
    if (_ownsApiClient) {
      _apiClient.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      // MaterialApp rewrites the tab title on rebuild, so keep it in sync.
      title: kIsWeb ? _documentTitle : AppConfig.appTitle,
      scaffoldMessengerKey: _messengerKey,
      scrollBehavior: const _AppScrollBehavior(),
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(
        advanced: _companies.any(
          (c) => c.id == _apiClient.companyId && c.code == 'advanced',
        ),
      ),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      routerConfig: _router,
      builder: (context, child) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}

/// Recreates a section when its scope changes or a link is explicitly opened.
/// Screens rewriting their own URL (filters, closing a linked dialog) must not
/// lose their state.
class _SectionHost extends StatefulWidget {
  const _SectionHost({
    required this.target,
    required this.openToken,
    required this.listenable,
    required this.scope,
    required this.builder,
  });

  final String? target;
  final Object? openToken;
  final Listenable listenable;
  final String Function() scope;
  final WidgetBuilder builder;

  @override
  State<_SectionHost> createState() => _SectionHostState();
}

class _SectionHostState extends State<_SectionHost> {
  int _generation = 0;
  late String _targetScope;

  @override
  void initState() {
    super.initState();
    _targetScope = widget.scope();
  }

  @override
  void didUpdateWidget(_SectionHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    final reopened =
        widget.openToken != null && widget.openToken != oldWidget.openToken;
    final retargeted =
        widget.target != null && widget.target != oldWidget.target;
    if (reopened || retargeted) {
      _generation++;
      _targetScope = widget.scope();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.listenable,
      builder: (context, _) {
        final scope = widget.scope();
        // A linked record must not be requested from another company while the
        // redirect to the section root is still being applied.
        if (widget.target != null && scope != _targetScope) {
          return const SizedBox.shrink();
        }
        return KeyedSubtree(
          key: ValueKey('$scope:$_generation'),
          child: widget.builder(context),
        );
      },
    );
  }
}
