import 'package:material_ui/material_ui.dart';

/// Responsive grid for form & filter fields:
/// - On narrow mobile screens (`< 460px` or single column), each field expands
///   to full width (100%) so fields align cleanly without jagged gaps.
/// - On wider screens, fields distribute evenly across 2..4 columns.
/// - Optional [actions] sit neatly side-by-side at full width on mobile or
///   aligned at the end on larger screens.
class ResponsiveFormGrid extends StatelessWidget {
  const ResponsiveFormGrid({
    super.key,
    required this.fields,
    this.actions = const [],
    this.minColumnWidth = 220,
    this.maxColumns = 4,
    this.spacing = 12,
  });

  final List<Widget> fields;
  final List<Widget> actions;
  final double minColumnWidth;
  final int maxColumns;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        final columns =
            (maxWidth / minColumnWidth).floor().clamp(1, maxColumns);
        final itemWidth =
            (maxWidth - spacing * (columns - 1)) / columns;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: spacing,
              runSpacing: spacing,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: fields
                  .map(
                    (field) => SizedBox(
                      width: itemWidth,
                      child: field,
                    ),
                  )
                  .toList(),
            ),
            if (actions.isNotEmpty) ...[
              SizedBox(height: spacing + 2),
              if (columns == 1 && actions.length == 2)
                Row(
                  children: [
                    Expanded(child: actions[0]),
                    SizedBox(width: spacing),
                    Expanded(child: actions[1]),
                  ],
                )
              else if (columns == 1 && actions.length == 1)
                SizedBox(width: double.infinity, child: actions[0])
              else
                Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  alignment: WrapAlignment.start,
                  children: actions,
                ),
            ],
          ],
        );
      },
    );
  }
}
