import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/api_exception.dart';
import '../../core/theme.dart';
import '../../models/notification_models.dart';
import '../../services/api_service.dart';
import '../../services/notification_api.dart';
import '../../widgets/loading_view.dart';

Future<void> showNotificationsSheet({
  required BuildContext context,
  required ApiService apiService,
  ValueChanged<int>? onUnreadCountChanged,
  ValueChanged<String?>? onOpenEntity,
}) async {
  Future<void>? pendingMutation;
  String? targetEntityToOpen;
  var shouldNavigateOnClose = false;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    backgroundColor: Colors.white,
    constraints: const BoxConstraints(maxWidth: 560),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: FractionallySizedBox(
          heightFactor: 0.78,
          child: _NotificationsSheetBody(
            apiService: apiService,
            onUnreadCountChanged: onUnreadCountChanged,
            onQueueMutation: (future) {
              pendingMutation = future;
            },
            onSelectNotification: (entityType) {
              shouldNavigateOnClose = true;
              targetEntityToOpen = entityType;
              Navigator.of(sheetContext).pop();
            },
          ),
        ),
      );
    },
  );

  if (shouldNavigateOnClose) {
    onOpenEntity?.call(targetEntityToOpen);
  }

  if (pendingMutation != null) {
    await pendingMutation;
  }
}

class _NotificationsSheetBody extends StatefulWidget {
  const _NotificationsSheetBody({
    required this.apiService,
    this.onUnreadCountChanged,
    required this.onQueueMutation,
    required this.onSelectNotification,
  });

  final ApiService apiService;
  final ValueChanged<int>? onUnreadCountChanged;
  final ValueChanged<Future<void>> onQueueMutation;
  final ValueChanged<String?> onSelectNotification;

  @override
  State<_NotificationsSheetBody> createState() =>
      _NotificationsSheetBodyState();
}

class _NotificationsSheetBodyState extends State<_NotificationsSheetBody> {
  bool _isLoading = true;
  bool _isMarkingAll = false;
  String? _errorMessage;
  int _unreadCount = 0;
  List<AppNotificationModel> _items = const [];

  @override
  void initState() {
    super.initState();
    _loadNotifications();
  }

  Future<void> _loadNotifications({bool showFullLoader = false}) async {
    if (showFullLoader || _items.isEmpty) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    } else {
      setState(() {
        _errorMessage = null;
      });
    }

    try {
      final feed = await widget.apiService.getNotifications();
      if (!mounted) return;
      setState(() {
        _items = feed.items;
        _unreadCount = feed.unreadCount;
        _isLoading = false;
        _errorMessage = null;
      });
      widget.onUnreadCountChanged?.call(feed.unreadCount);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'تعذر تحميل الإشعارات حاليًا. يرجى المحاولة مجددًا.';
      });
    }
  }

  Future<void> _markAllAsRead() async {
    if (_unreadCount <= 0 || _isMarkingAll) return;

    final previousItems = _items;
    final previousUnread = _unreadCount;
    final nowIso = DateTime.now().toUtc().toIso8601String();

    setState(() {
      _isMarkingAll = true;
      _unreadCount = 0;
      _items = _items
          .map(
            (n) => n.isRead
                ? n
                : n.copyWith(isRead: true, readAt: n.readAt ?? nowIso),
          )
          .toList();
    });
    widget.onUnreadCountChanged?.call(0);

    try {
      await widget.apiService.markAllNotificationsRead();
      if (!mounted) return;
      setState(() {
        _isMarkingAll = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isMarkingAll = false;
        _items = previousItems;
        _unreadCount = previousUnread;
      });
      widget.onUnreadCountChanged?.call(previousUnread);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isMarkingAll = false;
        _items = previousItems;
        _unreadCount = previousUnread;
      });
      widget.onUnreadCountChanged?.call(previousUnread);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('تعذر تحديث حالة الإشعارات.')),
      );
    }
  }

  void _handleTapNotification(AppNotificationModel item) {
    if (!item.isRead) {
      final nextUnread = (_unreadCount - 1) < 0 ? 0 : (_unreadCount - 1);
      final nowIso = DateTime.now().toUtc().toIso8601String();
      setState(() {
        _unreadCount = nextUnread;
        _items = _items
            .map(
              (n) => n.id == item.id
                  ? n.copyWith(isRead: true, readAt: n.readAt ?? nowIso)
                  : n,
            )
            .toList();
      });
      widget.onUnreadCountChanged?.call(nextUnread);

      final mutation = widget.apiService
          .markNotificationRead(item.id)
          .then<void>((_) {})
          .catchError((_) {});
      widget.onQueueMutation(mutation);
    }

    widget.onSelectNotification(item.entityType);
  }

  ({IconData icon, Color color}) _visualForType(String type) {
    switch (type) {
      case 'extract_issued':
        return (
          icon: Icons.assignment_outlined,
          color: AppTheme.primaryColor,
        );
      case 'extract_paid':
        return (
          icon: Icons.check_circle_outline,
          color: AppTheme.positiveColor,
        );
      case 'extract_rejected':
        return (
          icon: Icons.cancel_outlined,
          color: AppTheme.negativeColor,
        );
      case 'custody_funded':
        return (
          icon: Icons.account_balance_wallet_outlined,
          color: AppTheme.secondaryColor,
        );
      case 'projects_assigned':
        return (
          icon: Icons.apartment_outlined,
          color: AppTheme.infoColor,
        );
      default:
        return (
          icon: Icons.notifications_outlined,
          color: AppTheme.primaryColor,
        );
    }
  }

  String _formatDateTime(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final parsed = DateTime.tryParse(trimmed)?.toLocal();
    if (parsed == null) return trimmed;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final itemDay = DateTime(parsed.year, parsed.month, parsed.day);
    final diffDays = today.difference(itemDay).inDays;

    final hh = parsed.hour.toString().padLeft(2, '0');
    final mm = parsed.minute.toString().padLeft(2, '0');
    final timePart = '$hh:$mm';

    if (diffDays == 0) {
      return 'اليوم • $timePart';
    }
    if (diffDays == 1) {
      return 'أمس • $timePart';
    }

    final yyyy = parsed.year.toString().padLeft(4, '0');
    final mo = parsed.month.toString().padLeft(2, '0');
    final dd = parsed.day.toString().padLeft(2, '0');
    return '$yyyy-$mo-$dd • $timePart';
  }

  @override
  Widget build(BuildContext context) {
    final canMarkAll = _unreadCount > 0 && !_isMarkingAll && !_isLoading;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Center(
          child: Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppTheme.borderColor,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 16, 10),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.notifications_outlined,
                      color: AppTheme.primaryColor,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'الإشعارات',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: _unreadCount > 0
                          ? AppTheme.negativeColor.withValues(alpha: 0.12)
                          : AppTheme.surfaceBg,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: _unreadCount > 0
                            ? AppTheme.negativeColor.withValues(alpha: 0.30)
                            : AppTheme.borderColor,
                      ),
                    ),
                    child: Text(
                      '$_unreadCount',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: _unreadCount > 0
                            ? AppTheme.negativeColor
                            : AppTheme.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton(
                    onPressed: canMarkAll ? _markAllAsRead : null,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      textStyle: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: const Text('تحديد الكل كمقروء'),
                  ),
                  IconButton(
                    tooltip: 'تحديث',
                    visualDensity: VisualDensity.compact,
                    onPressed: _isLoading
                        ? null
                        : () => _loadNotifications(
                              showFullLoader: _items.isEmpty,
                            ),
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                  ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: _buildContent(),
        ),
      ],
    );
  }

  Widget _buildContent() {
    if (_isLoading && _items.isEmpty) {
      return const LoadingView(message: 'جاري تحميل الإشعارات...');
    }

    if (_errorMessage != null && _items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.negativeColor.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.error_outline_rounded,
                  color: AppTheme.negativeColor,
                  size: 32,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () => _loadNotifications(showFullLoader: true),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('إعادة المحاولة'),
              ),
            ],
          ),
        ),
      );
    }

    if (_items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _loadNotifications,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 56),
          children: [
            Center(
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withValues(alpha: 0.06),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.notifications_none_rounded,
                  size: 40,
                  color: AppTheme.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'لا توجد إشعارات حاليًا',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'ستظهر هنا التنبيهات الخاصة بالمستخلصات والعهد والمشاريع.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadNotifications,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: _items.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final item = _items[index];
          final visual = _visualForType(item.type);
          final isUnread = !item.isRead;
          final formattedDate = _formatDateTime(item.createdAt);

          return Material(
            color: isUnread
                ? AppTheme.primaryColor.withValues(alpha: 0.06)
                : Colors.white,
            child: InkWell(
              onTap: () => _handleTapNotification(item),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: visual.color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        visual.icon,
                        color: visual.color,
                        size: 21,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  item.title,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: isUnread
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                              ),
                              if (isUnread) ...[
                                const SizedBox(width: 8),
                                Padding(
                                  padding: const EdgeInsets.only(top: 5),
                                  child: Container(
                                    width: 8,
                                    height: 8,
                                    decoration: const BoxDecoration(
                                      color: AppTheme.primaryColor,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (item.body.trim().isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              item.body,
                              style: const TextStyle(
                                fontSize: 13,
                                height: 1.4,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                          if (formattedDate.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                const Icon(
                                  Icons.access_time_rounded,
                                  size: 13,
                                  color: AppTheme.textSecondary,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  formattedDate,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
