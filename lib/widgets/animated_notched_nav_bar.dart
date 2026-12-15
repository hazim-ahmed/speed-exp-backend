import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';

class NotchedNavItem {
  const NotchedNavItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// Floating white pill navigation bar with an animated top notch and dot
/// indicator above the active item (supports both RTL and LTR).
class AnimatedNotchedNavBar extends StatelessWidget {
  const AnimatedNotchedNavBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onTap,
    this.activeColor = AppTheme.primaryColor,
    this.inactiveColor = AppTheme.textSecondary,
  });

  final List<NotchedNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onTap;
  final Color activeColor;
  final Color inactiveColor;

  @override
  Widget build(BuildContext context) {
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final clampedIndex = selectedIndex.clamp(0, items.length - 1);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final totalWidth = constraints.maxWidth;
            const rowHorizontalPad = 10.0;
            final innerWidth = totalWidth - rowHorizontalPad * 2;
            final slotWidth = innerWidth / items.length;
            const cornerRadius = 18.0;
            const notchHalfWidth = 14.0;
            final minCenter = cornerRadius + notchHalfWidth + 1.0;
            final maxCenter = totalWidth - minCenter;
            final rawCenterX = isRtl
                ? totalWidth - rowHorizontalPad - slotWidth * (clampedIndex + 0.5)
                : rowHorizontalPad + slotWidth * (clampedIndex + 0.5);
            final targetCenterX = rawCenterX.clamp(minCenter, maxCenter);

            return TweenAnimationBuilder<double>(
              tween: Tween<double>(end: targetCenterX),
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              builder: (context, notchCenterX, _) {
                return SizedBox(
                  height: 76,
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.bottomCenter,
                    children: [
                      // Floating pill background with animated curved notch
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: 68,
                        child: CustomPaint(
                          painter: _NotchedPillPainter(
                            notchCenterX: notchCenterX,
                            backgroundColor: Colors.white,
                            borderColor: AppTheme.borderColor,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(
                              rowHorizontalPad,
                              6,
                              rowHorizontalPad,
                              0,
                            ),
                            child: Row(
                              children: List.generate(items.length, (i) {
                                final item = items[i];
                                final isSelected = i == clampedIndex;
                                final color =
                                    isSelected ? activeColor : inactiveColor;
                                return Expanded(
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(20),
                                    onTap: () => onTap(i),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 6,
                                        horizontal: 2,
                                      ),
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          AnimatedScale(
                                            scale: isSelected ? 1.08 : 1.0,
                                            duration: const Duration(
                                              milliseconds: 200,
                                            ),
                                            child: Icon(
                                              isSelected
                                                  ? item.selectedIcon
                                                  : item.icon,
                                              size: 22,
                                              color: color,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            item.label,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: isSelected
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                              color: color,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ),
                          ),
                        ),
                      ),
                      // Floating indicator dot nestled inside the notch
                      Positioned(
                        left: notchCenterX - 4.0,
                        top: 2,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: activeColor,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: activeColor.withValues(alpha: 0.35),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _NotchedPillPainter extends CustomPainter {
  _NotchedPillPainter({
    required this.notchCenterX,
    required this.backgroundColor,
    required this.borderColor,
  });

  final double notchCenterX;
  final Color backgroundColor;
  final Color borderColor;

  @override
  void paint(Canvas canvas, Size size) {
    const cornerRadius = 18.0;
    const notchHalfWidth = 14.0;
    const notchDepth = 9.0;

    final clampedCenter = notchCenterX.clamp(
      cornerRadius + notchHalfWidth + 1.0,
      size.width - cornerRadius - notchHalfWidth - 1.0,
    );

    final path = Path()
      ..moveTo(cornerRadius, 0)
      ..lineTo(clampedCenter - notchHalfWidth, 0)
      ..cubicTo(
        clampedCenter - notchHalfWidth * 0.55,
        0,
        clampedCenter - notchHalfWidth * 0.45,
        notchDepth,
        clampedCenter,
        notchDepth,
      )
      ..cubicTo(
        clampedCenter + notchHalfWidth * 0.45,
        notchDepth,
        clampedCenter + notchHalfWidth * 0.55,
        0,
        clampedCenter + notchHalfWidth,
        0,
      )
      ..lineTo(size.width - cornerRadius, 0)
      ..arcToPoint(
        Offset(size.width, cornerRadius),
        radius: const Radius.circular(cornerRadius),
      )
      ..lineTo(size.width, size.height - cornerRadius)
      ..arcToPoint(
        Offset(size.width - cornerRadius, size.height),
        radius: const Radius.circular(cornerRadius),
      )
      ..lineTo(cornerRadius, size.height)
      ..arcToPoint(
        Offset(0, size.height - cornerRadius),
        radius: const Radius.circular(cornerRadius),
      )
      ..lineTo(0, cornerRadius)
      ..arcToPoint(
        const Offset(cornerRadius, 0),
        radius: const Radius.circular(cornerRadius),
      )
      ..close();

    canvas.drawShadow(
      path,
      Colors.black.withValues(alpha: 0.14),
      14,
      true,
    );

    final fillPaint = Paint()
      ..color = backgroundColor
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fillPaint);

    final strokePaint = Paint()
      ..color = borderColor.withValues(alpha: 0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawPath(path, strokePaint);
  }

  @override
  bool shouldRepaint(covariant _NotchedPillPainter oldDelegate) {
    return oldDelegate.notchCenterX != notchCenterX ||
        oldDelegate.backgroundColor != backgroundColor;
  }
}
