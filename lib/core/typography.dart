import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Centralized typography styles for tabular numerals and monospace identifiers
/// matching the Speed-Exp Enterprise Design System.
class AppTypography {
  const AppTypography._();

  static const List<FontFeature> tabularFeatures = [
    FontFeature.tabularFigures(),
  ];

  static TextStyle tabular({
    double fontSize = 13,
    FontWeight fontWeight = FontWeight.w600,
    Color? color,
    double? height,
  }) {
    return TextStyle(
      fontFamily: 'IBM Plex Sans Arabic',
      fontSize: fontSize < 12 ? 12 : fontSize,
      fontWeight: fontWeight,
      color: color ?? AppTheme.textPrimary,
      height: height,
      fontFeatures: tabularFeatures,
    );
  }

  static TextStyle code({
    double fontSize = 13,
    FontWeight fontWeight = FontWeight.w600,
    Color? color,
  }) {
    return TextStyle(
      fontFamily: 'Source Code Pro',
      fontFamilyFallback: const ['IBM Plex Sans Arabic', 'monospace'],
      fontSize: fontSize < 12 ? 12 : fontSize,
      fontWeight: fontWeight,
      color: color ?? AppTheme.textPrimary,
      fontFeatures: tabularFeatures,
    );
  }
}
