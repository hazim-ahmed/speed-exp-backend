import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../models/models.dart';
import '../../services/services.dart';
import '../../widgets/widgets.dart';

class AuditLogScreen extends StatefulWidget {
  const AuditLogScreen({
    super.key,
    required this.apiService,
  });

  final ApiService apiService;

  @override
  State<AuditLogScreen> createState() => _AuditLogScreenState();
}

class _AuditLogScreenState extends State<AuditLogScreen> {
  bool _isLoading = true;
  String? _errorMessage;
  String? _entityTypeFilter;
  final TextEditingController _searchCtrl = TextEditingController();

  List<AuditEventModel> _events = const [];
  int _page = 1;
  int _totalPages = 1;
  int _total = 0;
  int _requestSeq = 0;

  @override
  void initState() {
    super.initState();
    _loadEvents(page: 1);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadEvents({int? page}) async {
    final targetPage = page ?? _page;
    final seq = ++_requestSeq;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final result = await widget.apiService.listAuditEvents(
        entityType: _entityTypeFilter,
        q: _searchCtrl.text.trim(),
        page: targetPage,
        limit: 30,
      );
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _events = result.items;
        _page = result.page;
        _totalPages = result.totalPages;
        _total = result.total;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _errorMessage = AppErrorMessages.friendly(
          e,
          fallback: 'تعذر تحميل سجل الرقابة.',
        );
        _isLoading = false;
      });
    }
  }

  String _entityLabel(String type) {
    switch (type) {
      case 'voucher':
        return 'سند مالي';
      case 'contractor_extract':
        return 'مستخلص مقاول';
      case 'contractor_order':
        return 'طلبية مقاول';
      case 'cheque':
        return 'شيك';
      case 'user':
        return 'مستخدم';
      case 'project':
        return 'مشروع';
      default:
        return type;
    }
  }

  String _actionLabel(String action) {
    switch (action) {
      case 'create':
      case 'create_draft':
      case 'order_created':
        return 'إنشاء';
      case 'confirm':
        return 'تأكيد';
      case 'cancel':
      case 'order_cancelled':
        return 'إلغاء';
      case 'reject':
      case 'order_rejected':
        return 'رفض';
      case 'order_approved':
        return 'اعتماد طلبية';
      case 'order_delivered':
        return 'استلام مواد في الموقع';
      case 'correct':
        return 'تصحيح';
      case 'update':
        return 'تعديل';
      default:
        return action;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surfaceBg,
      body: RefreshIndicator(
        onRefresh: () => _loadEvents(page: _page),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 12,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'سجل المراجعة والرقابة',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'تتبع جميع عمليات الإنشاء والتعديل والاعتماد والرفض والاستلام في النظام',
                      style: TextStyle(
                        fontSize: 13.5,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
                OutlinedButton.icon(
                  onPressed: _isLoading ? null : () => _loadEvents(page: _page),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('تحديث'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in <String?, String>{
                  null: 'الكل',
                  'voucher': 'السندات',
                  'contractor_extract': 'المستخلصات',
                  'contractor_order': 'الطلبيات',
                  'cheque': 'الشيكات',
                  'user': 'المستخدمون',
                }.entries)
                  ChoiceChip(
                    label: Text(entry.value),
                    selected: _entityTypeFilter == entry.key,
                    onSelected: (_) {
                      setState(() => _entityTypeFilter = entry.key);
                      _loadEvents(page: 1);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _searchCtrl,
              textInputAction: TextInputAction.search,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _loadEvents(page: 1),
              decoration: InputDecoration(
                labelText: 'بحث في سجل الرقابة',
                hintText: 'ابحث بالسبب أو الإجراء أو نوع السجل...',
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        tooltip: 'مسح البحث',
                        icon: const Icon(Icons.clear, size: 16),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() {});
                          _loadEvents(page: 1);
                        },
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 16),
            if (_isLoading && _events.isNotEmpty) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: const LinearProgressIndicator(minHeight: 3),
              ),
              const SizedBox(height: 12),
            ],
            if (_errorMessage != null) ...[
              ErrorBanner(
                message: _errorMessage!,
                onRetry: () => _loadEvents(page: _page),
              ),
              const SizedBox(height: 14),
            ],
            if (_isLoading && _events.isEmpty)
              const LoadingView(message: 'جاري تحميل سجل الرقابة...')
            else if (_events.isEmpty)
              const EmptyState(
                icon: Icons.history_edu_outlined,
                title: 'لا توجد أحداث مسجلة',
                subtitle:
                    'ستظهر هنا كل العمليات المنفذة على السندات والمستخلصات والطلبيات.',
              )
            else ...[
              for (final ev in _events) ...[
                Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ExpansionTile(
                    tilePadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                    leading: CircleAvatar(
                      backgroundColor:
                          AppTheme.primaryColor.withValues(alpha: 0.1),
                      child: const Icon(
                        Icons.verified_user_outlined,
                        color: AppTheme.primaryColor,
                        size: 20,
                      ),
                    ),
                    title: Text.rich(
                      TextSpan(
                        text:
                            '${_actionLabel(ev.action)} • ${_entityLabel(ev.entityType)} ',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: AppTheme.textPrimary,
                        ),
                        children: [
                          TextSpan(
                            text: '#${ev.entityId}',
                            style: AppTypography.code(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primaryColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    subtitle: Text(
                      'بواسطة: ${ev.actorName ?? 'مستخدم #${ev.actorUserId}'} • ${ev.occurredAt.length >= 16 ? ev.occurredAt.substring(0, 16).replaceFirst('T', ' ') : ev.occurredAt}',
                      style: AppTypography.tabular(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    children: [
                      if (ev.reason != null && ev.reason!.isNotEmpty) ...[
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            'السبب / الملاحظة: ${ev.reason}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                      ],
                      if (ev.metadata != null && ev.metadata!.isNotEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppTheme.surfaceBg,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppTheme.borderColor),
                          ),
                          child: SelectableText(
                            const JsonEncoder.withIndent('  ')
                                .convert(ev.metadata),
                            textDirection: TextDirection.ltr,
                            style: AppTypography.code(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              if (_totalPages > 1)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.borderColor),
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      Text(
                        'صفحة $_page من $_totalPages (إجمالي $_total حدث)',
                        style: AppTypography.tabular(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _page > 1 && !_isLoading
                                ? () => _loadEvents(page: _page - 1)
                                : null,
                            icon: const Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                            ),
                            label: const Text('السابق'),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: _page < _totalPages && !_isLoading
                                ? () => _loadEvents(page: _page + 1)
                                : null,
                            icon: const Icon(
                              Icons.chevron_left_rounded,
                              size: 18,
                            ),
                            label: const Text('التالي'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
