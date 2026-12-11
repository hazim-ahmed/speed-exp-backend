import 'package:material_ui/material_ui.dart';

import '../core/formatters.dart';
import '../core/theme.dart';

/// Displays a monetary decimal [String] safely (never uses `double`).
class MoneyText extends StatelessWidget {
  const MoneyText(
    this.amount, {
    super.key,
    this.showCurrency = true,
    this.colorBySign = false,
    this.style,
    this.color,
    this.fontWeight,
    this.fontSize,
    this.textAlign,
  });

  final String amount;
  final bool showCurrency;
  final bool colorBySign;
  final TextStyle? style;
  final Color? color;
  final FontWeight? fontWeight;
  final double? fontSize;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    Color? resolvedColor = color;
    if (resolvedColor == null && colorBySign) {
      if (AppFormatters.isNegativeAmount(amount)) {
        resolvedColor = AppTheme.negativeColor;
      } else if (!AppFormatters.isZeroAmount(amount)) {
        resolvedColor = AppTheme.positiveColor;
      } else {
        resolvedColor = AppTheme.textSecondary;
      }
    }

    final baseStyle = style ?? Theme.of(context).textTheme.bodyMedium;
    final formatted = AppFormatters.formatMoney(
      amount,
      showCurrency: showCurrency,
    );

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Text(
        formatted,
        textAlign: textAlign,
        style: baseStyle?.copyWith(
          color: resolvedColor ?? baseStyle.color,
          fontWeight: fontWeight ?? baseStyle.fontWeight ?? FontWeight.w600,
          fontSize: fontSize ?? baseStyle.fontSize,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
