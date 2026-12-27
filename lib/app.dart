import 'dart:async';

import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'core/api_client.dart';
import 'core/auth_controller.dart';
import 'core/config.dart';
import 'core/theme.dart';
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
import 'features/orders/orders_screen.dart';
import 'features/projects/projects_screen.dart';
import 'features/reports/executive_overview_screen.dart';
import 'features/reports/project_pnl_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/vouchers/vouchers_screen.dart';
import 'models/auth_models.dart';
import 'models/company_models.dart';
import 'services/api_service.dart';
import 'services/notification_api.dart';
import 'services/push_notification_service.dart';
import 'widgets/app_shell.dart';
import 'widgets/loading_view.dart';

class SpeedExpApp extends StatefulWidget {
  const SpeedExpApp({
    super.key,
    this.apiClient,
    this.initialSession,
  });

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
  bool _isRefreshingNotifications = false;
  List<CompanySummary> _companies = const [];

  bool get _canFetchNotifications =>
      _authController.isAuthenticated && _apiClient.hasToken;

  @override
  void initState() {
    super.initState();
    _ownsApiClient = widget.apiClient == null;
    _apiClient = widget.apiClient ??
        ApiClient(initialToken: widget.initialSession?.token);
    _apiService = ApiService(client: _apiClient);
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
            final idx = _routePaths.indexWhere(
              (p) => state.uri.path.startsWith(p),
            );
            final selectedIndex = idx >= 0 ? idx : 0;

            return ValueListenableBuilder<int>(
              valueListenable: _unreadNotificationsCount,
              builder: (shellContext, unreadCount, _) {
                return AppShell(
                  key: ValueKey('${user.id}:${_apiClient.companyId}'),
                  destinations: _destinations,
                  selectedIndex: selectedIndex,
                  unreadNotificationsCount: unreadCount,
                  onOpenNotifications: () {
                    unawaited(_openNotifications(shellContext));
                  },
                  onSelect: (index) {
                    shellContext.go(_routePaths[index]);
                    unawaited(_refreshUnreadNotifications());
                  },
                  currentUser: user,
                  companies: _companies,
                  selectedCompanyId: _apiClient.companyId,
                  onCompanyChanged: (company) async {
                    await _apiClient.setCompanyId(company.id);
                    if (mounted) setState(() {});
                  },
                  onLogout: () async {
                    await PushNotificationService.instance
                        .unregisterFromBackend(_apiService);
                    await _authController.logout();
                  },
                );
              },
            );
          },
          routes: List.generate(
            _routePaths.length,
            (i) => GoRoute(
              path: _routePaths[i],
              builder: (context, state) => _destinations[i].builder(context),
            ),
          ),
        ),
      ],
    );

    PushNotificationService.instance.bindCallbacks(
      onForegroundNotification: () => unawaited(_refreshUnreadNotifications()),
      onTapNotification: _navigateFromNotificationEntity,
    );

    _authController.addListener(_handleAuthChanged);
    _authController.initialize();
    _handleAuthChanged();
  }

  void _navigateFromNotificationEntity(String? entityType) {
    final targetPath = switch (entityType) {
      'voucher' => '/vouchers',
      'extract' => '/extracts',
      'disbursement_order' => '/disbursement-orders',
      'custody' => '/custody',
      'cheque' => '/cheques',
      'contractor_account' => '/contractors',
      'project' => '/projects',
      _ => null,
    };
    if (targetPath != null) {
      _router.go(targetPath);
    }
    unawaited(_refreshUnreadNotifications());
  }

  void _handleAuthChanged() {
    if (!_canFetchNotifications) {
      if (_companies.isNotEmpty) setState(() => _companies = const []);
      _notificationsPollTimer?.cancel();
      _notificationsPollTimer = null;
      _lastNotifsUserId = null;
      if (_unreadNotificationsCount.value != 0) {
        _unreadNotificationsCount.value = 0;
      }
      return;
    }

    if (_companies.isEmpty) {
      unawaited(_loadCompanies());
    }

    _notificationsPollTimer ??= Timer.periodic(
      const Duration(seconds: 60),
      (_) => unawaited(_refreshUnreadNotifications()),
    );

    final currentUserId = _authController.currentUser?.id;
    if (currentUserId != null && _lastNotifsUserId != currentUserId) {
      _lastNotifsUserId = currentUserId;
      _unreadNotificationsCount.value = 0;
      unawaited(_refreshUnreadNotifications());
      unawaited(
        PushNotificationService.instance.syncTokenWithBackend(_apiService),
      );
    }
  }

  Future<void> _loadCompanies() async {
    try {
      final companies = await _apiService.listCompanies();
      if (!mounted || !_canFetchNotifications) return;
      if (_apiClient.companyId == null && companies.isNotEmpty) {
        final preferred = companies.firstWhere(
          (company) => company.isDefault,
          orElse: () => companies.first,
        );
        await _apiClient.setCompanyId(preferred.id);
      }
      if (mounted) setState(() => _companies = companies);
    } catch (_) {
      // Company selection is non-blocking for existing sessions.
    }
  }

  Future<void> _refreshUnreadNotifications() async {
    if (!mounted || !_canFetchNotifications || _isRefreshingNotifications) {
      return;
    }
    _isRefreshingNotifications = true;
    try {
      final feed = await _apiService.getNotifications();
      if (!mounted || !_canFetchNotifications) return;
      _unreadNotificationsCount.value =
          feed.unreadCount < 0 ? 0 : feed.unreadCount;
    } catch (_) {
      // Ignore transient network errors during background badge refresh.
    } finally {
      _isRefreshingNotifications = false;
    }
  }

  Future<void> _openNotifications(BuildContext shellContext) async {
    if (!_canFetchNotifications) return;
    await showNotificationsSheet(
      context: shellContext,
      apiService: _apiService,
      onUnreadCountChanged: (count) {
        if (mounted && _canFetchNotifications) {
          _unreadNotificationsCount.value = count < 0 ? 0 : count;
        }
      },
      onOpenEntity: _navigateToNotificationEntity,
    );
    if (mounted && _canFetchNotifications) {
      unawaited(_refreshUnreadNotifications());
    }
  }

  void _navigateToNotificationEntity(String? entityType) {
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
    _router.go(targetPath);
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
      title: AppConfig.appTitle,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(advanced: _companies.any((c) => c.id == _apiClient.companyId && c.code == 'advanced')),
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
