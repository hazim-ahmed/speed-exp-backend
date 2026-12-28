import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../services/offline_queue_service.dart';
import '../../services/services.dart';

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

  Widget _buildQueue(BuildContext context) {
    final queue = OfflineQueueService.forApi(apiService);
    queue.ensureLoaded();
    return ListenableBuilder(
      listenable: queue,
      builder: (context, _) {
        final items = queue.items;
        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.cloud_off_rounded, color: AppTheme.warningColor),
              SizedBox(width: 8),
              Expanded(child: Text('المسودات المحفوظة بدون إنترنت')),
            ],
          ),
          content: SizedBox(
            width: 480,
            child: items.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      'لا توجد مسودات بانتظار المزامنة حالياً.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.textSecondary),
                    ),
                  )
                : SizedBox(
                    height: 300,
                    child: ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const Divider(height: 12),
                      itemBuilder: (context, index) {
                        final item = items[index];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            backgroundColor:
                                AppTheme.primaryColor.withValues(alpha: 0.1),
                            child: Icon(
                              item.type == 'order'
                                  ? Icons.inventory_2_outlined
                                  : Icons.receipt_long_outlined,
                              color: AppTheme.primaryColor,
                              size: 20,
                            ),
                          ),
                          title: Text(
                            item.title,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Chip(label: Text(item.companyName ?? apiService.client.companyName ?? 'الشركة الحالية')),
                              if (item.isBlocked) ...[
                                const Text('المزامنة التلقائية محظورة', style: TextStyle(color: AppTheme.negativeColor)),
                                TextButton(
                                  onPressed: queue.isSyncing ? null : () async {
                                    final result = await queue.syncAll(apiService, retryId: item.id);
                                    if (context.mounted && result.syncedCount > 0) onSynced?.call();
                                  },
                                  child: const Text('إعادة محاولة'),
                                ),
                              ],
                              Text(
                                item.type == 'order'
                                    ? 'طلبية مقاول'
                                    : 'سند مالي',
                                style: const TextStyle(fontSize: 12),
                              ),
                              if (item.lastError != null)
                                Text(
                                  'آخر خطأ: ${item.lastError}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppTheme.negativeColor,
                                  ),
                                ),
                            ],
                          ),
                          trailing: IconButton(
                            tooltip: 'حذف المسودة',
                            onPressed: queue.isSyncing
                                ? null
                                : () => queue.removeById(item.id),
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              color: AppTheme.negativeColor,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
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
        );
      },
    );
  }
}
