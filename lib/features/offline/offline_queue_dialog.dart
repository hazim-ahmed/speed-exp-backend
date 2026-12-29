import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../services/offline_queue_service.dart';
import '../../services/services.dart';
import '../../widgets/widgets.dart';

class OfflineQueueDialog extends StatelessWidget {
  const OfflineQueueDialog({
    super.key,
    required this.apiService,
    this.onSynced,
  });

  final ApiService apiService;
  final VoidCallback? onSynced;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: apiService.client.sessionChanges,
      builder: (context, revision, child) => _buildQueue(context),
    );
  }

  String _formatCreatedAt(String rawIso) {
    final trimmed = rawIso.trim();
    if (trimmed.length >= 16) {
      return trimmed.substring(0, 16).replaceFirst('T', ' ');
    }
    return trimmed;
  }

  Future<void> _copyErrorDetails(BuildContext context, String errorText) async {
    await Clipboard.setData(ClipboardData(text: errorText));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تم نسخ تفاصيل الخطأ إلى الحافظة.'),
      ),
    );
  }

  Widget _buildQueue(BuildContext context) {
    final queue = OfflineQueueService.forApi(apiService);
    queue.ensureLoaded();
    return ListenableBuilder(
      listenable: queue,
      builder: (context, _) {
        final items = queue.items;
        return KeyboardDialogScope(
          isSubmitting: queue.isSyncing,
          onCancel: () => Navigator.of(context).pop(),
          child: AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.cloud_off_rounded, color: AppTheme.warningColor),
                SizedBox(width: 8),
                Expanded(child: Text('المسودات المحفوظة بدون إنترنت')),
              ],
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: items.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Text(
                        'لا توجد مسودات بانتظار المزامنة حالياً.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    )
                  : ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 420),
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var index = 0; index < items.length; index++) ...[
                              if (index > 0) const Divider(height: 16),
                              _buildDraftItemTile(context, queue, items[index]),
                            ],
                          ],
                        ),
                      ),
                    ),
            ),
            actions: [
              TextButton(
                onPressed:
                    queue.isSyncing ? null : () => Navigator.of(context).pop(),
                child: const Text('إغلاق'),
              ),
              if (items.isNotEmpty)
                FilledButton.icon(
                  onPressed: queue.isSyncing
                      ? null
                      : () async {
                          final result = await queue.syncAll(apiService);
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'تمت مزامنة ${result.syncedCount} مسودة'
                                '${result.failedCount > 0 ? ' (تعذر ${result.failedCount})' : ''}',
                              ),
                            ),
                          );
                          if (result.syncedCount > 0) {
                            onSynced?.call();
                          }
                        },
                  icon: queue.isSyncing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.sync_rounded, size: 18),
                  label: const Text('مزامنة الآن'),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDraftItemTile(
    BuildContext context,
    OfflineQueueService queue,
    OfflineDraftItem item,
  ) {
    final hasError = item.lastError != null && item.lastError!.trim().isNotEmpty;
    final formattedDate = _formatCreatedAt(item.createdAtIso);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: item.isBlocked
            ? AppTheme.negativeContainer.withValues(alpha: 0.45)
            : AppTheme.surfaceBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: item.isBlocked
              ? AppTheme.negativeColor.withValues(alpha: 0.35)
              : AppTheme.borderColor,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: AppTheme.primaryColor.withValues(alpha: 0.1),
                child: Icon(
                  item.type == 'order'
                      ? Icons.inventory_2_outlined
                      : Icons.receipt_long_outlined,
                  color: AppTheme.primaryColor,
                  size: 19,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppTheme.borderColor),
                          ),
                          child: Text(
                            item.companyName ??
                                apiService.client.companyName ??
                                'الشركة الحالية',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                        ),
                        Text(
                          item.type == 'order' ? 'طلبية مقاول' : 'سند مالي',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                        if (formattedDate.isNotEmpty)
                          Text(
                            formattedDate,
                            style: AppTypography.tabular(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'حذف المسودة',
                onPressed: queue.isSyncing
                    ? null
                    : () => queue.removeById(item.id),
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  color: AppTheme.negativeColor,
                  size: 20,
                ),
              ),
            ],
          ),
          if (item.isBlocked) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppTheme.negativeColor.withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.block_rounded,
                        size: 16,
                        color: AppTheme.negativeColor,
                      ),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'المزامنة التلقائية محظورة',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.negativeColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'رفض الخادم هذه المسودة بسبب تعارض في البيانات أو تغيّر في الصلاحيات أو إغلاق السجل المرتبط. راجع تفاصيل الخطأ أدناه ثم جرّب إعادة المحاولة يدويًا أو احذف المسودة وأعد إدخالها.',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton.icon(
                      onPressed: queue.isSyncing
                          ? null
                          : () async {
                              final result = await queue.syncAll(
                                apiService,
                                retryId: item.id,
                              );
                              if (context.mounted && result.syncedCount > 0) {
                                onSynced?.call();
                              }
                            },
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text('إعادة محاولة'),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (hasError) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AppTheme.negativeColor.withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Icon(
                      Icons.error_outline_rounded,
                      size: 16,
                      color: AppTheme.negativeColor,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SelectableText(
                      'آخر خطأ: ${item.lastError}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.negativeColor,
                        height: 1.35,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'نسخ تفاصيل الخطأ',
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: () =>
                        _copyErrorDetails(context, item.lastError!),
                    icon: const Icon(
                      Icons.copy_rounded,
                      size: 16,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
