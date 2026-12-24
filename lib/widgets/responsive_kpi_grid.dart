import 'package:material_ui/material_ui.dart';

/// Responsive grid for KPI summary cards and metric tiles:
/// - On mobile (`maxWidth < 560`), always lays out 2 equal-width columns so
///   cards fill the available width symmetrically without leaving blank space.
/// - On wider screens, distributes 2..4 columns based on [minColumnWidth].
class ResponsiveKpiGrid extends StatelessWidget {
  const ResponsiveKpiGrid({
    super.key,
    required this.children,
    this.minColumnWidth = 195,
    this.minMobileColumns = 2,
    this.maxColumns = 4,
    this.spacing = 10,
  });

  final List<Widget> children;
  final double minColumnWidth;
  final int minMobileColumns;
  final int maxColumns;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        final int columns;
        if (maxWidth < 260) {
          columns = 1;
        } else if (maxWidth < 560) {
          columns = minMobileColumns.clamp(1, maxColumns);
        } else {
          columns = (maxWidth / minColumnWidth).floor().clamp(2, maxColumns);
        }
        final itemWidth = (maxWidth - spacing * (columns - 1)) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: children
              .map(
                (child) => SizedBox(
                  width: itemWidth,
                  child: child,
                ),
              )
              .toList(),
        );
      },
    );
  }
}
