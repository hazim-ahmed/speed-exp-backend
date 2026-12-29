import 'package:flutter/services.dart';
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
/// - Desktop (`>= 1024px`): persistent, scrollable sidebar with grouped sections.
/// - Tablet (`768px - 1023px`): the same sidebar inside a [Drawer].
/// - Mobile (`< 768px`): floating [AnimatedNotchedNavBar] with 4 primary tabs +
///   a "المزيد" (More) grid hub for secondary sections.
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
    this.pendingOfflineCount = 0,
    this.onOpenOfflineQueue,
    this.onQuickNewVoucher,
    this.body,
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
  final int pendingOfflineCount;
  final VoidCallback? onOpenOfflineQueue;
  final VoidCallback? onQuickNewVoucher;

  /// Routed content; falls back to the selected destination's builder.
  final Widget? body;

  static const double tabletBreakpoint = 768;
  static const double desktopBreakpoint = 1024;
  static const double wideBreakpoint = 1280;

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

    final accent = Theme.of(context).colorScheme.primary;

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
                  color: accent.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: accent.withValues(alpha: 0.14),
                  ),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: accent,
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
                            ? accent.withValues(alpha: 0.08)
                            : AppTheme.surfaceBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isSelected
                              ? accent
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
                                      ? accent
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(9),
                                  border: Border.all(
                                    color: isSelected
                                        ? accent
                                        : AppTheme.borderColor,
                                  ),
                                ),
                                child: Icon(
                                  isSelected ? dest.selectedIcon : dest.icon,
                                  size: 18,
                                  color: isSelected
                                      ? Colors.white
                                      : accent,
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
                                        ? accent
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

  static bool _isAdvanced(CompanySummary? company) =>
      company?.code.toLowerCase() == 'advanced';

  Widget _buildCompanySwitcher(double width) {
    final company = companies
        .where((c) => c.id == selectedCompanyId)
        .firstOrNull;
    final canSwitch = companies.length > 1 && onCompanyChanged != null;
    if (company == null && !canSwitch) return const SizedBox.shrink();

    final isDesktop = width >= desktopBreakpoint;
    final advanced = _isAdvanced(company);
    final color = AppTheme.companyPrimaryColor(advanced: advanced);
    final fullName = company?.displayLegalName ?? 'اختر الشركة';
    final maxNameWidth = width >= wideBreakpoint
        ? 420.0
        : isDesktop
        ? 280.0
        : width >= tabletBreakpoint
        ? 200.0
        : width * .19;

    final pill = Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: EdgeInsets.symmetric(horizontal: isDesktop ? 12 : 8),
      decoration: BoxDecoration(
        color: AppTheme.companyContainerColor(advanced: advanced),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            advanced
                ? Icons.precision_manufacturing_outlined
                : Icons.domain_rounded,
            size: 18,
            color: color,
          ),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxNameWidth),
            child: Text(
              isDesktop ? fullName : company?.name ?? fullName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (canSwitch)
            Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: color),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Center(
        child: canSwitch
            ? PopupMenuButton<CompanySummary>(
                tooltip: 'تبديل الشركة الحالية: $fullName',
                position: PopupMenuPosition.under,
                borderRadius: BorderRadius.circular(999),
                constraints: const BoxConstraints(minWidth: 240, maxWidth: 420),
                onSelected: onCompanyChanged,
                itemBuilder: (context) => [
                  for (final item in companies)
                    PopupMenuItem<CompanySummary>(
                      value: item,
                      child: Row(
                        children: [
                          Icon(
                            item.id == selectedCompanyId
                                ? Icons.radio_button_checked
                                : Icons.radio_button_unchecked,
                            size: 18,
                            color: AppTheme.companyPrimaryColor(
                              advanced: _isAdvanced(item),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(child: Text(item.displayLegalName)),
                        ],
                      ),
                    ),
                ],
                child: pill,
              )
            : Tooltip(message: 'الشركة الحالية: $fullName', child: pill),
      ),
    );
  }

  Widget _buildSyncStatus(double width) {
    final hasPending = pendingOfflineCount > 0;
    final color = hasPending ? AppTheme.warningColor : AppTheme.positiveColor;
    final icon = hasPending
        ? Icons.cloud_upload_outlined
        : Icons.cloud_done_outlined;
    final tooltip = hasPending
        ? 'عمليات بانتظار المزامنة: $pendingOfflineCount'
        : 'لا توجد عمليات بانتظار المزامنة';

    if (width >= wideBreakpoint) {
      return Tooltip(
        message: tooltip,
        child: TextButton.icon(
          onPressed: onOpenOfflineQueue,
          style: TextButton.styleFrom(
            foregroundColor: color,
            backgroundColor: hasPending
                ? AppTheme.warningContainer
                : AppTheme.positiveContainer,
          ),
          icon: Icon(icon, size: 18),
          label: Text(hasPending ? 'معلّق: $pendingOfflineCount' : 'لا معلّقات'),
        ),
      );
    }
    return IconButton(
      tooltip: tooltip,
      onPressed: onOpenOfflineQueue,
      icon: Badge(
        isLabelVisible: hasPending,
        backgroundColor: AppTheme.warningColor,
        label: Text('$pendingOfflineCount'),
        child: Icon(icon, color: color),
      ),
    );
  }

  Widget _buildTitle(AppDestination current, double width, Color accent) {
    if (width < desktopBreakpoint) {
      return Row(
        children: [
          if (width >= 400) ...[
            const BrandLogo(size: 34, borderRadius: 10),
            const SizedBox(width: 10),
          ],
          Flexible(child: Text(current.label, overflow: TextOverflow.ellipsis)),
        ],
      );
    }
    final group = _groupLabelFor(current.id);
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(current.selectedIcon, color: accent, size: 20),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${AppConfig.appTitle}  /  $group',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.textSecondary,
                ),
              ),
              Text(
                current.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(height: 1.4),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= desktopBreakpoint;
    final isMobile = width < tabletBreakpoint;
    final isTablet = !isDesktop && !isMobile;
    final accent = Theme.of(context).colorScheme.primary;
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
    final quickNewVoucher =
        currentUser.canWriteVouchers ? onQuickNewVoucher : null;

    _Sidebar buildSidebar({VoidCallback? beforeAction}) => _Sidebar(
      destinations: destinations,
      visibleIndices: visibleIndices,
      selectedIndex: visibleIndices[visibleSelectedIndex],
      currentUser: currentUser,
      showShortcutHint: quickNewVoucher != null,
      onSelect: (index) {
        beforeAction?.call();
        onSelect(index);
      },
      onLogout: () {
        beforeAction?.call();
        onLogout();
      },
    );

    return _NewVoucherShortcut(
      onTrigger: quickNewVoucher,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          toolbarHeight: isDesktop ? 64 : null,
          titleSpacing: isDesktop ? 16 : 12,
          leading: isTablet
              ? Builder(
                  builder: (context) => IconButton(
                    tooltip: 'القائمة',
                    onPressed: () => Scaffold.of(context).openDrawer(),
                    icon: const Icon(Icons.menu_rounded),
                  ),
                )
              : null,
          title: _buildTitle(current, width, accent),
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(1),
            child: Divider(height: 1),
          ),
          actions: [
            if (isDesktop && quickNewVoucher != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Center(
                  child: Tooltip(
                    message: 'سند جديد (Alt+N)',
                    child: FilledButton.icon(
                      onPressed: quickNewVoucher,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('سند جديد'),
                    ),
                  ),
                ),
              ),
            if (onOpenOfflineQueue != null &&
                (!isMobile || pendingOfflineCount > 0))
              _buildSyncStatus(width),
            _buildCompanySwitcher(width),
            _buildNotificationBellButton(),
            if (isMobile && hasMoreHub)
              IconButton(
                tooltip: 'الأقسام والمزيد',
                onPressed: () => _showMoreHub(context, visibleIndices),
                icon: const Icon(Icons.grid_view_rounded),
              ),
            if (isMobile && !hasMoreHub)
              IconButton(
                tooltip: 'تسجيل الخروج',
                onPressed: onLogout,
                icon: const Icon(Icons.logout_rounded),
              ),
            const SizedBox(width: 4),
          ],
        ),
        drawer: isTablet
            ? Drawer(
                width: 270,
                backgroundColor: Colors.white,
                child: SafeArea(
                  child: Builder(
                    builder: (context) => buildSidebar(
                      beforeAction: () => Scaffold.of(context).closeDrawer(),
                    ),
                  ),
                ),
              )
            : null,
        bottomNavigationBar: isMobile
            ? AnimatedNotchedNavBar(
                items: _buildMobileNavItems(visibleDestinations, hasMoreHub),
                selectedIndex: mobileNavIndex,
                activeColor: accent,
                onTap: (idx) {
                  if (!hasMoreHub || idx < _primaryNavCount) {
                    onSelect(visibleIndices[idx]);
                  } else {
                    _showMoreHub(context, visibleIndices);
                  }
                },
              )
            : null,
        body: Row(
          children: [
            if (isDesktop)
              Container(
                width: 260,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: BorderDirectional(
                    end: BorderSide(color: AppTheme.borderColor),
                  ),
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: buildSidebar(),
                ),
              ),
            Expanded(
              child: SafeArea(
                top: false,
                bottom: false,
                child: SelectionArea(child: body ?? current.builder(context)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const List<({String label, List<String> ids})> _navGroups = [
  (label: 'نظرة عامة', ids: ['executive_overview', 'daily_journal']),
  (
    label: 'العمليات المالية',
    ids: ['vouchers', 'custody', 'disbursement_orders', 'banks', 'cheques'],
  ),
  (
    label: 'المشاريع والأطراف',
    ids: ['projects', 'contractors', 'extracts', 'orders'],
  ),
  (label: 'التقارير والرقابة', ids: ['project_pnl', 'audit_log', 'settings']),
];

String _groupLabelFor(String id) =>
    _navGroups.where((g) => g.ids.contains(id)).firstOrNull?.label ?? 'أخرى';

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.destinations,
    required this.visibleIndices,
    required this.selectedIndex,
    required this.currentUser,
    required this.showShortcutHint,
    required this.onSelect,
    required this.onLogout,
  });

  final List<AppDestination> destinations;
  final List<int> visibleIndices;
  final int selectedIndex;
  final UserModel currentUser;
  final bool showShortcutHint;
  final ValueChanged<int> onSelect;
  final VoidCallback onLogout;

  List<({String label, List<int> indices})> _groups() {
    final groups = <({String label, List<int> indices})>[];
    for (final group in _navGroups) {
      final indices = [
        for (final id in group.ids)
          ...visibleIndices.where((i) => destinations[i].id == id),
      ];
      if (indices.isNotEmpty) {
        groups.add((label: group.label, indices: indices));
      }
    }
    final ungrouped = visibleIndices
        .where((i) => !_navGroups.any((g) => g.ids.contains(destinations[i].id)))
        .toList();
    if (ungrouped.isNotEmpty) {
      groups.add((label: 'أخرى', indices: ungrouped));
    }
    return groups;
  }

  Widget _buildItem(int index, Color accent) {
    final destination = destinations[index];
    final selected = index == selectedIndex;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? accent.withValues(alpha: 0.10) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => onSelect(index),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  children: [
                    Icon(
                      selected ? destination.selectedIcon : destination.icon,
                      size: 20,
                      color: selected ? accent : AppTheme.textSecondary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        destination.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          color: selected ? accent : AppTheme.textPrimary,
                        ),
                      ),
                    ),
                    if (selected)
                      Container(
                        width: 4,
                        height: 20,
                        decoration: BoxDecoration(
                          color: accent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFooter(Color accent) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showShortcutHint) ...[
            const Row(
              children: [
                Icon(
                  Icons.keyboard_outlined,
                  size: 16,
                  color: AppTheme.textSecondary,
                ),
                SizedBox(width: 6),
                Text(
                  'Alt+N',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                SizedBox(width: 6),
                Text(
                  'سند جديد',
                  style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: accent.withValues(alpha: 0.12),
                child: Icon(Icons.person_outline, size: 20, color: accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      currentUser.fullName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    Text(
                      currentUser.loginName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    Text(
                      currentUser.roleLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: accent,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'تسجيل الخروج',
                onPressed: onLogout,
                color: AppTheme.negativeColor,
                icon: const Icon(Icons.logout_rounded, size: 20),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Column(
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Row(
            children: [
              BrandLogo(size: 38, borderRadius: 11),
              SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppConfig.appTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    Text(
                      'إدارة حسابات المقاولات',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w500,
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView(
            primary: false,
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            children: [
              for (final group in _groups()) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 12, 10, 4),
                  child: Text(
                    group.label,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ),
                for (final index in group.indices) _buildItem(index, accent),
              ],
            ],
          ),
        ),
        const Divider(height: 1),
        _buildFooter(accent),
      ],
    );
  }
}

/// Handles Alt+N regardless of which widget has focus, except while a dialog
/// or sheet covers the shell.
class _NewVoucherShortcut extends StatefulWidget {
  const _NewVoucherShortcut({required this.onTrigger, required this.child});

  final VoidCallback? onTrigger;
  final Widget child;

  @override
  State<_NewVoucherShortcut> createState() => _NewVoucherShortcutState();
}

class _NewVoucherShortcutState extends State<_NewVoucherShortcut> {
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleKey);
    super.dispose();
  }

  bool _handleKey(KeyEvent event) {
    final onTrigger = widget.onTrigger;
    final keyboard = HardwareKeyboard.instance;
    // The physical key keeps the shortcut working on an Arabic layout.
    final isN =
        event.physicalKey == PhysicalKeyboardKey.keyN ||
        event.logicalKey == LogicalKeyboardKey.keyN;
    if (onTrigger == null ||
        event is! KeyDownEvent ||
        !isN ||
        !keyboard.isAltPressed ||
        keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        ModalRoute.of(context)?.isCurrent == false) {
      return false;
    }
    onTrigger();
    return true;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
