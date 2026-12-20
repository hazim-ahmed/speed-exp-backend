import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../models/models.dart';
import '../../widgets/widgets.dart';

/// Displays a contractor's project account financial standing clearly
/// before drafting or confirming a `contractor_payment` voucher.
class ContractorAccountSummaryCard extends StatelessWidget {
  const ContractorAccountSummaryCard({
    super.key,
    required this.statement,
    this.compact = false,
  });

  final ContractorAccountStatement statement;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(compact ? 12 : 14),
      decoration: BoxDecoration(
        color: AppTheme.primaryColor.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: AppTheme.primaryColor.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.engineering_outlined,
                  size: 18,
                  color: AppTheme.primaryColor,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${statement.contractorName} — ${statement.projectName}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'مركز التكلفة: ${statement.costCenterCode}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primaryColor,
                  ),
                ),
              ),
              if (statement.isOpenAgreement)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.infoColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'حساب مفتوح (بدون اتفاق)',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.infoColor,
                    ),
                  ),
                ),
            ],
          ),
          if (statement.workDescription.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              statement.workDescription,
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              if (!statement.isOpenAgreement)
                _metricCell(
                  label: 'الاتفاق الحالي',
                  amount: statement.currentAgreedAmount,
                  color: AppTheme.textPrimary,
                ),
              _metricCell(
                label: 'المدفوع فعليًا',
                amount: statement.netPaid,
                color: AppTheme.infoColor,
              ),
              _metricCell(
                label: 'الشيكات المعلقة',
                amount: statement.pendingCheques,
                color: AppTheme.warningColor,
              ),
              if (!statement.isOpenAgreement) ...[
                _metricCell(
                  label: 'المتبقي من الاتفاق',
                  amount: statement.remainingFromAgreement,
                  color: AppTheme.secondaryColor,
                ),
                _metricCell(
                  label: 'المتاح للدفع',
                  amount: statement.availableToPay,
                  color:
                      AppFormatters.isNegativeAmount(statement.availableToPay) ||
                              AppFormatters.isZeroAmount(statement.availableToPay)
                          ? AppTheme.negativeColor
                          : AppTheme.positiveColor,
                  highlight: true,
                ),
              ] else ...[
                _metricCell(
                  label: 'العمل المنفذ',
                  amount: statement.executedWorkAmount,
                  color: AppTheme.secondaryColor,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _metricCell({
    required String label,
    required String amount,
    required Color color,
    bool highlight = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: highlight ? color.withValues(alpha: 0.1) : Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: highlight
              ? color.withValues(alpha: 0.4)
              : AppTheme.borderColor,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              color: AppTheme.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          MoneyText(
            amount,
            color: color,
            fontSize: 13,
            fontWeight: FontWeight.w800,
          ),
        ],
      ),
    );
  }
}
