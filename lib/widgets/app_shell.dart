import 'package:material_ui/material_ui.dart';

import '../core/config.dart';
import '../core/theme.dart';
import '../models/auth_models.dart';
import '../models/company_models.dart';
import 'animated_notched_nav_bar.dart';
import 'brand_logo.dart';

class AppDestination {
  const AppDestination({
    required this.id,
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.builder,
  });

  final String id;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final WidgetBuilder builder;
}

/// Responsive Arabic RTL application shell:
/// - Desktop (`>= 960px`): persistent RTL [NavigationRail] (extended on wide screens).
/// - Mobile / Tablet (`< 960px`): floating [AnimatedNotchedNavBar] with 4 primary
///   tabs + a "المزيد" (More) grid hub for secondary sections.
class AppShell extends StatelessWidget {
  const AppShell({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelect,
    required this.currentUser,
    required this.onLogout,
    this.unreadNotificationsCount = 0,
    this.onOpenNotifications,
    this.companies = const [],
    this.selectedCompanyId,
    this.onCompanyChanged,
  });

  final List<AppDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final UserModel currentUser;
  final VoidCallback onLogout;
  final int unreadNotificationsCount;
  final VoidCallback? onOpenNotifications;
  final List<CompanySummary> companies;
  final int? selectedCompanyId;
  final ValueChanged<CompanySummary>? onCompanyChanged;

  static const double desktopBreakpoint = 960;
  static const double extendedRailBreakpoint = 1240;

  static const int _primaryNavCount = 4;

  static const Set<String> _supervisorAllowedDestinationIds = {
    'vouchers',
    'custody',
    'extracts',
    'orders',
    'settings',
  };

  static const Set<String> _contractorAllowedDestinationIds = {
    'orders',
    'settings',
  };

  List<int> _visibleDestinationIndices() {
    final Set<String>? allowed;
    if (currentUser.isContractor ||
        currentUser.isGuard ||
        currentUser.isProcurement) {
      allowed = {
        ..._contractorAllowedDestinationIds,
        if (currentUser.canAccessDisbursementOrders) 'disbursement_orders',
      };
    } else if (currentUser.isSupervisor) {
      allowed = {
        ..._supervisorAllowedDestinationIds,
        if (currentUser.canAccessDisbursementOrders) 'disbursement_orders',
      };
    } else {
      allowed = null;
    }
    if (allowed == null) {
      return List<int>.generate(destinations.length, (i) => i);
    }
    final filtered = <int>[];
    for (var i = 0; i < destinations.length; i++) {
      if (allowed.contains(destinations[i].id)) {
        filtered.add(i);
      }
    }
    return filtered.isNotEmpty
        ? filtered
        : List<int>.generate(destinations.length, (i) => i);
  }

  static const Map<String, String> _secondarySubtitles = {
    'contractors': 'العقود وكشوف الحساب',
    'extracts': 'إصدار وصرف المستخلصات',
    'disbursement_orders': 'إصدار وصرف لأي مستفيد',
    'orders': 'طلبيات المواد والمشاريع',
    'banks': 'الأرصدة والتحويلات',
    'cheques': 'المتابعة والتحصيل',
    'project_pnl': 'الأرباح والخسائر',
    'executive_overview': 'ملخص الصندوق والمشرفين',
    'audit_log': 'تتبع العمليات والمراجعة',
    'settings': 'الحساب وكلمة المرور',
  };

  void _showMoreHub(
    BuildContext context,
    List<int> visibleIndices,
  ) {
    final secondaryIndices = visibleIndices.length > _primaryNavCount
        ? visibleIndices.sublist(_primaryNavCount)
        : const <int>[];

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        final maxSheetHeight = MediaQuery.sizeOf(sheetCtx).height * 0.85;
        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxSheetHeight),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
              // User profile summary header
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppTheme.primaryColor.withValues(alpha: 0.14),
                  ),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: AppTheme.primaryColor,
                      child: const Icon(
                        Icons.person_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            currentUser.fullName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          Text(
                            currentUser.loginName,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        Navigator.of(sheetCtx).pop();
                        onLogout();
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: AppTheme.negativeColor,
                      ),
                      icon: const Icon(Icons.logout_rounded, size: 18),
                      label: const Text('خروج'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'الأقسام والتقارير',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: secondaryIndices.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.75,
                ),
                itemBuilder: (context, idx) {
                  final destIndex = secondaryIndices[idx];
                  final dest = destinations[destIndex];
                  final isSelected = destIndex == selectedIndex;
                  final subtitle = _secondarySubtitles[dest.id];
                  return InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      onSelect(destIndex);
                    },
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppTheme.primaryColor.withValues(alpha: 0.08)
                            : AppTheme.surfaceBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isSelected
                              ? AppTheme.primaryColor
                              : AppTheme.borderColor,
                          width: isSelected ? 1.5 : 1,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? AppTheme.primaryColor
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(9),
                                  border: Border.all(
                                    color: isSelected
                                        ? AppTheme.primaryColor
                                        : AppTheme.borderColor,
                                  ),
                                ),
                                child: Icon(
                                  isSelected ? dest.selectedIcon : dest.icon,
                                  size: 18,
                                  color: isSelected
                                      ? Colors.white
                                      : AppTheme.primaryColor,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  dest.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: isSelected
                                        ? AppTheme.primaryColor
                                        : AppTheme.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (subtitle != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
            ),
          ),
        );
      },
    );
  }

  List<NotchedNavItem> _buildMobileNavItems(
    List<AppDestination> visibleDestinations,
    bool hasMoreHub,
  ) {
    final primary = visibleDestinations.take(_primaryNavCount).map((d) {
      final shortLabel = switch (d.id) {
        'custody' => 'العهدة',
        _ => d.label,
      };
      return NotchedNavItem(
        label: shortLabel,
        icon: d.icon,
        selectedIcon: d.selectedIcon,
      );
    }).toList();

    if (hasMoreHub) {
      primary.add(
        const NotchedNavItem(
          label: 'المزيد',
          icon: Icons.grid_view_outlined,
          selectedIcon: Icons.grid_view_rounded,
        ),
      );
    }
    return primary;
  }

  Widget _buildNotificationBellButton() {
    final badgeText = unreadNotificationsCount > 9
        ? '9+'
        : '$unreadNotificationsCount';
    return IconButton(
      tooltip: 'الإشعارات',
      onPressed: onOpenNotifications,
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          Icon(
            unreadNotificationsCount > 0
                ? Icons.notifications_active_outlined
                : Icons.notifications_outlined,
          ),
          if (unreadNotificationsCount > 0)
            PositionedDirectional(
              top: -5,
              end: -6,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 4.5,
                  vertical: 1.5,
                ),
                constraints: const BoxConstraints(
                  minWidth: 17,
                  minHeight: 17,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.negativeColor,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                alignment: Alignment.center,
                child: Text(
                  badgeText,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    height: 1.0,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= desktopBreakpoint;
    final isExtended = width >= extendedRailBreakpoint;
    final visibleIndices = _visibleDestinationIndices();
    final visibleDestinations = [
      for (final i in visibleIndices) destinations[i],
    ];
    final rawVisibleSelected = visibleIndices.indexOf(selectedIndex);
    final visibleSelectedIndex =
        rawVisibleSelected >= 0 ? rawVisibleSelected : 0;
    final current = visibleDestinations[visibleSelectedIndex];
    final hasMoreHub = visibleDestinations.length > _primaryNavCount;
    final mobileNavIndex = !hasMoreHub || visibleSelectedIndex < _primaryNavCount
        ? visibleSelectedIndex
        : _primaryNavCount;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: isDesktop ? 16 : 12,
        title: Row(
          children: [
            if (!isDesktop) ...[
              const BrandLogo(size: 34, borderRadius: 10),
              const SizedBox(width: 10),
            ] else ...[
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  current.selectedIcon,
                  color: AppTheme.primaryColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
            ],
            Flexible(
              child: Text(
                current.label,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
        actions: [
          for (final company in companies.where((c) => c.id == selectedCompanyId))
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Chip(
                label: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: isDesktop ? 220 : MediaQuery.sizeOf(context).width * .23),
                  child: Text(company.name, overflow: TextOverflow.ellipsis),
                ),
                backgroundColor: company.code == 'advanced'
                    ? const Color(0xFFCCFBF1)
                    : const Color(0xFFEAF1FF),
              ),
            ),
          if (companies.length > 1)
            PopupMenuButton<CompanySummary>(
              tooltip: 'تبديل الشركة الحالية',
              icon: const Icon(Icons.business_center_outlined),
              onSelected: onCompanyChanged,
              itemBuilder: (context) => companies
                  .map((company) => PopupMenuItem<CompanySummary>(
                        value: company,
                        child: Row(
                          children: [
                            Icon(
                              company.id == selectedCompanyId
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_unchecked,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Flexible(child: Text(company.name)),
                          ],
                        ),
                      ))
                  .toList(),
            ),
          if (isDesktop)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 15,
                    backgroundColor:
                        AppTheme.primaryColor.withValues(alpha: 0.12),
                    child: const Icon(
                      Icons.person_outline,
                      size: 18,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        currentUser.fullName,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      Text(
                        currentUser.loginName,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          _buildNotificationBellButton(),
          if (!isDesktop && hasMoreHub)
            IconButton(
              tooltip: 'الأقسام والمزيد',
              onPressed: () => _showMoreHub(context, visibleIndices),
              icon: const Icon(Icons.grid_view_rounded),
            ),
          IconButton(
            tooltip: 'تسجيل الخروج',
            onPressed: onLogout,
            icon: const Icon(Icons.logout_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      bottomNavigationBar: isDesktop
          ? null
          : AnimatedNotchedNavBar(
              items: _buildMobileNavItems(visibleDestinations, hasMoreHub),
              selectedIndex: mobileNavIndex,
              onTap: (idx) {
                if (!hasMoreHub || idx < _primaryNavCount) {
                  onSelect(visibleIndices[idx]);
                } else {
                  _showMoreHub(context, visibleIndices);
                }
              },
            ),
      body: Row(
        children: [
          if (isDesktop) ...[
            NavigationRail(
              extended: isExtended,
              minExtendedWidth: 220,
              selectedIndex: visibleSelectedIndex,
              onDestinationSelected: (idx) => onSelect(visibleIndices[idx]),
              labelType: isExtended
                  ? NavigationRailLabelType.none
                  : NavigationRailLabelType.all,
              leading: Padding(
                padding:
                    const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const BrandLogo(size: 38, borderRadius: 11),
                    if (isExtended) ...[
                      const SizedBox(width: 10),
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            AppConfig.appTitle,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          Text(
                            'إدارة حسابات المقاولات',
                            style: TextStyle(
                              fontWeight: FontWeight.w500,
                              fontSize: 11,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              destinations: visibleDestinations
                  .map(
                    (d) => NavigationRailDestination(
                      icon: Icon(d.icon),
                      selectedIcon: Icon(d.selectedIcon),
                      label: Text(d.label),
                    ),
                  )
                  .toList(),
            ),
            const VerticalDivider(width: 1),
          ],
          Expanded(
            child: SafeArea(
              top: false,
              bottom: false,
              child: current.builder(context),
            ),
          ),
        ],
      ),
    );
  }
}
