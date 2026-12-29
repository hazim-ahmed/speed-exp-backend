import 'package:material_ui/material_ui.dart';

/// Wraps wide [DataTable]s with an always-visible horizontal [Scrollbar]
/// and dedicated [ScrollController] so desktop mouse users can clearly see
/// and drag/scroll wide financial tables, plus optional [SelectionArea] for
/// effortless copying of voucher numbers, cost centers, and amounts.
class WebDataTableScroll extends StatefulWidget {
  const WebDataTableScroll({
    super.key,
    required this.child,
    this.minWidth,
    this.enableSelection = true,
    this.padding = const EdgeInsets.only(bottom: 10),
  });

  final Widget child;
  final double? minWidth;
  final bool enableSelection;
  final EdgeInsetsGeometry padding;

  @override
  State<WebDataTableScroll> createState() => _WebDataTableScrollState();
}

class _WebDataTableScrollState extends State<WebDataTableScroll> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final effectiveMinWidth = widget.minWidth ??
            (constraints.hasBoundedWidth ? constraints.maxWidth : 0.0);
        Widget content = SingleChildScrollView(
          controller: _controller,
          scrollDirection: Axis.horizontal,
          padding: widget.padding,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: effectiveMinWidth),
            child: widget.child,
          ),
        );
        if (widget.enableSelection) {
          content = SelectionArea(child: content);
        }
        return Scrollbar(
          controller: _controller,
          thumbVisibility: true,
          trackVisibility: true,
          interactive: true,
          child: content,
        );
      },
    );
  }
}
