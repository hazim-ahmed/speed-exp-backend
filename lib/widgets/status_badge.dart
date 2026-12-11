import 'package:material_ui/material_ui.dart';

import '../core/formatters.dart';
import '../core/theme.dart';

class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  final String label;
  final Color color;
  final IconData? icon;

  factory StatusBadge.voucherStatus(String status, {Key? key}) {
    final Color color;
    switch (status) {
      case 'confirmed':
        color = AppTheme.positiveColor;
        break;
      case 'draft':
        color = AppTheme.warningColor;
        break;
      case 'cancelled':
        color = AppTheme.negativeColor;
        break;
      default:
        color = AppTheme.textSecondary;
    }
    return StatusBadge(
      key: key,
      label: AppFormatters.voucherStatusLabel(status),
      color: color,
    );
  }

  factory StatusBadge.chequeStatus(String status, {Key? key}) {
    final Color color;
    switch (status) {
      case 'cleared':
        color = AppTheme.positiveColor;
        break;
      case 'delivered':
        color = AppTheme.warningColor;
        break;
      case 'issued':
        color = AppTheme.infoColor;
        break;
      case 'bounced':
      case 'cancelled':
        color = AppTheme.negativeColor;
        break;
      default:
        color = AppTheme.textSecondary;
    }
    return StatusBadge(
      key: key,
      label: AppFormatters.chequeStatusLabel(status),
      color: color,
    );
  }

  factory StatusBadge.projectStatus(String status, {Key? key}) {
    final Color color;
    switch (status) {
      case 'active':
        color = AppTheme.positiveColor;
        break;
      case 'completed':
        color = AppTheme.infoColor;
        break;
      case 'on_hold':
        color = AppTheme.warningColor;
        break;
      default:
        color = AppTheme.textSecondary;
    }
    return StatusBadge(
      key: key,
      label: AppFormatters.projectStatusLabel(status),
      color: color,
    );
  }

  factory StatusBadge.direction(String direction, {Key? key}) {
    final isReceipt = direction == 'receipt';
    return StatusBadge(
      key: key,
      label: AppFormatters.voucherDirectionLabel(direction),
      color: isReceipt ? AppTheme.positiveColor : AppTheme.negativeColor,
      icon: isReceipt ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
    );
  }

  factory StatusBadge.pnlResult(String resultType, {Key? key}) {
    final Color color;
    switch (resultType) {
      case 'profit':
        color = AppTheme.positiveColor;
        break;
      case 'loss':
        color = AppTheme.negativeColor;
        break;
      default:
        color = AppTheme.textSecondary;
    }
    return StatusBadge(
      key: key,
      label: AppFormatters.pnlResultLabel(resultType),
      color: color,
    );
  }

  factory StatusBadge.activeFlag(bool isActive, {Key? key}) {
    return StatusBadge(
      key: key,
      label: isActive ? 'نشط' : 'معطّل',
      color: isActive ? AppTheme.positiveColor : AppTheme.textSecondary,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
