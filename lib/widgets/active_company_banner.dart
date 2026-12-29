import 'package:material_ui/material_ui.dart';

import '../core/api_client.dart';
import '../core/theme.dart';
import '../models/company_models.dart';

/// Persistent visual anchor inside financial dialogs (vouchers, disbursement
/// orders, cheques, custody transfers, extracts) so accountants on desktop
/// monitors always see which legal company will record the transaction.
class ActiveCompanyBanner extends StatelessWidget {
  const ActiveCompanyBanner({
    super.key,
    this.company,
    this.client,
    this.actionLabel,
    this.compact = false,
  });

  final CompanySummary? company;
  final ApiClient? client;
  final String? actionLabel;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final resolved = company ?? client?.currentCompany;
    final name = resolved?.displayLegalName ??
        client?.companyName ??
        'الشركة المحددة حاليًا';
    final code = resolved?.code ?? client?.companyCode ?? '';
    final isAdvanced = code.toLowerCase() == 'advanced';

    final accentColor =
        isAdvanced ? const Color(0xFF0F766E) : AppTheme.primaryColor;
    final bgColor =
        isAdvanced ? const Color(0xFFF0FDFA) : AppTheme.primaryContainer;
    final borderColor =
        isAdvanced ? const Color(0xFF99F6E4) : const Color(0xFFBFDBFE);

    final subtitle = actionLabel?.trim().isNotEmpty == true
        ? actionLabel!.trim()
        : 'سيُسجَّل هذا الإجراء المالي ضمن دفاتر هذه الشركة حصريًا';

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 14,
        vertical: compact ? 8 : 10,
      ),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor, width: 1.2),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: accentColor,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              isAdvanced
                  ? Icons.precision_manufacturing_outlined
                  : Icons.domain_rounded,
              color: Colors.white,
              size: compact ? 16 : 18,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'الشركة النشطة: $name',
                      style: TextStyle(
                        fontSize: compact ? 12.5 : 13.5,
                        fontWeight: FontWeight.w800,
                        color: accentColor,
                      ),
                    ),
                    if (code.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: accentColor.withValues(alpha: 0.28),
                          ),
                        ),
                        child: Text(
                          code.toUpperCase(),
                          style: TextStyle(
                            fontFamily: 'Source Code Pro',
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: accentColor,
                            fontFeatures: const [
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                if (!compact) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
