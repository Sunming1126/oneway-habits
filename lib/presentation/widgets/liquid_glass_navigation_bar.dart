import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A Flutter recreation of the iOS 26 floating Liquid Glass tab bar.
///
/// The outer surface behaves like Apple's regular glass material, while the
/// selected item is rendered as a second, brighter lens. During selection
/// changes the lens stretches along its direction of travel before settling.
class LiquidGlassNavigationBar extends StatefulWidget {
  const LiquidGlassNavigationBar({
    super.key,
    required this.currentIndex,
    required this.items,
    required this.onTap,
    required this.selectedColor,
    this.height = 64,
  }) : assert(items.length > 1),
       assert(currentIndex >= 0 && currentIndex < items.length);

  final int currentIndex;
  final List<LiquidGlassNavigationItem> items;
  final ValueChanged<int> onTap;
  final Color selectedColor;
  final double height;

  @override
  State<LiquidGlassNavigationBar> createState() =>
      _LiquidGlassNavigationBarState();
}

class LiquidGlassNavigationItem {
  const LiquidGlassNavigationItem({
    required this.icon,
    required this.label,
    this.selectedIcon,
  });

  final IconData icon;
  final IconData? selectedIcon;
  final String label;
}

class _LiquidGlassNavigationBarState extends State<LiquidGlassNavigationBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _lensController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
    value: 1,
  );

  late double _fromIndex = widget.currentIndex.toDouble();
  late double _toIndex = widget.currentIndex.toDouble();
  bool _reduceMotion = false;

  double get _currentLensPosition {
    final progress = Curves.easeOutCubic.transform(_lensController.value);
    return ui.lerpDouble(_fromIndex, _toIndex, progress) ?? _toIndex;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (_reduceMotion && _lensController.isAnimating) {
      _lensController.value = 1;
    }
  }

  @override
  void didUpdateWidget(covariant LiquidGlassNavigationBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex == widget.currentIndex) return;

    _fromIndex = _currentLensPosition;
    _toIndex = widget.currentIndex.toDouble();
    if (_reduceMotion) {
      _lensController.value = 1;
    } else {
      _lensController.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _lensController.dispose();
    super.dispose();
  }

  void _select(int index) {
    if (index == widget.currentIndex) return;
    HapticFeedback.selectionClick();
    widget.onTap(index);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.maybeOf(context);
    final highContrast = media?.highContrast ?? false;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = widget.height / 2;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: isDark ? 0.26 : (highContrast ? 0.16 : 0.11),
            ),
            blurRadius: 28,
            spreadRadius: -7,
            offset: const Offset(0, 10),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.055),
            blurRadius: 7,
            spreadRadius: -3,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: SizedBox(
            height: widget.height,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  stops: const [0, 0.42, 1],
                  colors: isDark
                      ? [
                          Colors.white.withValues(
                            alpha: highContrast ? 0.28 : 0.21,
                          ),
                          Colors.white.withValues(
                            alpha: highContrast ? 0.20 : 0.13,
                          ),
                          Colors.black.withValues(
                            alpha: highContrast ? 0.28 : 0.18,
                          ),
                        ]
                      : [
                          Colors.white.withValues(
                            alpha: highContrast ? 0.86 : 0.66,
                          ),
                          Colors.white.withValues(
                            alpha: highContrast ? 0.72 : 0.48,
                          ),
                          Colors.white.withValues(
                            alpha: highContrast ? 0.68 : 0.40,
                          ),
                        ],
                ),
              ),
              child: CustomPaint(
                painter: _GlassEdgePainter(
                  isDark: isDark,
                  highContrast: highContrast,
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final itemWidth =
                        constraints.maxWidth / widget.items.length;
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        AnimatedBuilder(
                          animation: _lensController,
                          builder: (context, child) {
                            final rawProgress = _lensController.value;
                            final progress = _reduceMotion
                                ? 1.0
                                : Curves.easeOutCubic.transform(rawProgress);
                            final position = _reduceMotion
                                ? _toIndex
                                : ui.lerpDouble(
                                        _fromIndex,
                                        _toIndex,
                                        progress,
                                      ) ??
                                      _toIndex;
                            final travel = (_toIndex - _fromIndex).abs();
                            final stretch = _reduceMotion
                                ? 0.0
                                : math.sin(math.pi * rawProgress) *
                                      math.min(
                                        itemWidth * 0.28,
                                        14 + travel * 5,
                                      );
                            final lensWidth = itemWidth - 8 + stretch;
                            final center = (position + 0.5) * itemWidth;

                            return Positioned(
                              left: center - lensWidth / 2,
                              top: 4,
                              bottom: 4,
                              width: lensWidth,
                              child: child!,
                            );
                          },
                          child: _SelectionLens(
                            key: const ValueKey('liquid-glass-selection-lens'),
                            radius: radius - 4,
                            selectedColor: widget.selectedColor,
                            isDark: isDark,
                            highContrast: highContrast,
                          ),
                        ),
                        Row(
                          children: [
                            for (
                              var index = 0;
                              index < widget.items.length;
                              index++
                            )
                              Expanded(
                                child: _NavigationItemView(
                                  item: widget.items[index],
                                  selected: index == widget.currentIndex,
                                  selectedColor: widget.selectedColor,
                                  unselectedColor: isDark
                                      ? Colors.white.withValues(alpha: 0.78)
                                      : const Color(
                                          0xFF272329,
                                        ).withValues(alpha: 0.78),
                                  reduceMotion: _reduceMotion,
                                  onTap: () => _select(index),
                                ),
                              ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SelectionLens extends StatelessWidget {
  const _SelectionLens({
    super.key,
    required this.radius,
    required this.selectedColor,
    required this.isDark,
    required this.highContrast,
  });

  final double radius;
  final Color selectedColor;
  final bool isDark;
  final bool highContrast;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: isDark ? 0.22 : (highContrast ? 0.10 : 0.065),
            ),
            blurRadius: 12,
            spreadRadius: -4,
            offset: const Offset(0, 4),
          ),
          BoxShadow(
            color: selectedColor.withValues(alpha: isDark ? 0.08 : 0.045),
            blurRadius: 14,
            spreadRadius: -6,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: CustomPaint(
          painter: _LensEdgePainter(isDark: isDark),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isDark
                    ? [
                        Colors.white.withValues(
                          alpha: highContrast ? 0.34 : 0.26,
                        ),
                        Colors.white.withValues(
                          alpha: highContrast ? 0.20 : 0.13,
                        ),
                      ]
                    : [
                        Colors.white.withValues(
                          alpha: highContrast ? 0.96 : 0.82,
                        ),
                        Colors.white.withValues(
                          alpha: highContrast ? 0.82 : 0.56,
                        ),
                      ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavigationItemView extends StatefulWidget {
  const _NavigationItemView({
    required this.item,
    required this.selected,
    required this.selectedColor,
    required this.unselectedColor,
    required this.reduceMotion,
    required this.onTap,
  });

  final LiquidGlassNavigationItem item;
  final bool selected;
  final Color selectedColor;
  final Color unselectedColor;
  final bool reduceMotion;
  final VoidCallback onTap;

  @override
  State<_NavigationItemView> createState() => _NavigationItemViewState();
}

class _NavigationItemViewState extends State<_NavigationItemView> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final duration = widget.reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 180);

    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.item.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _setPressed(true),
        onTapCancel: () => _setPressed(false),
        onTapUp: (_) => _setPressed(false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.93 : 1,
          duration: widget.reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 110),
          curve: Curves.easeOut,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: widget.selected ? 1 : 0),
            duration: duration,
            curve: Curves.easeOutCubic,
            builder: (context, selectedAmount, child) {
              final color = Color.lerp(
                widget.unselectedColor,
                widget.selectedColor,
                selectedAmount,
              )!;
              final icon = selectedAmount > 0.5
                  ? widget.item.selectedIcon ?? widget.item.icon
                  : widget.item.icon;

              return ExcludeSemantics(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Transform.scale(
                      scale: 1 + selectedAmount * 0.045,
                      child: Icon(icon, size: 22, color: color),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.item.label,
                      maxLines: 1,
                      overflow: TextOverflow.fade,
                      softWrap: false,
                      style: TextStyle(
                        color: color,
                        fontSize: 10,
                        height: 1.05,
                        letterSpacing: -0.1,
                        fontWeight: selectedAmount > 0.5
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _GlassEdgePainter extends CustomPainter {
  const _GlassEdgePainter({required this.isDark, required this.highContrast});

  final bool isDark;
  final bool highContrast;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(0.7),
      Radius.circular(size.height / 2 - 0.7),
    );
    final edgePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = highContrast ? 1.35 : 1.05
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        stops: [0, 0.38, 0.72, 1],
        colors: [
          Color(0xE6FFFFFF),
          Color(0x66FFFFFF),
          Color(0x24000000),
          Color(0x8CFFFFFF),
        ],
      ).createShader(rect);
    canvas.drawRRect(rrect, edgePaint);

    final innerPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = Colors.white.withValues(alpha: isDark ? 0.11 : 0.24);
    canvas.drawRRect(rrect.deflate(1.15), innerPaint);
  }

  @override
  bool shouldRepaint(covariant _GlassEdgePainter oldDelegate) =>
      oldDelegate.isDark != isDark || oldDelegate.highContrast != highContrast;
}

class _LensEdgePainter extends CustomPainter {
  const _LensEdgePainter({required this.isDark});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(0.65),
      Radius.circular(size.height / 2 - 0.65),
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: isDark
            ? const [Color(0x9FFFFFFF), Color(0x22FFFFFF), Color(0x26000000)]
            : const [Color(0xFFFFFFFF), Color(0x70FFFFFF), Color(0x16000000)],
      ).createShader(rect);
    canvas.drawRRect(rrect, paint);

    final glintRect = Rect.fromLTWH(
      size.width * 0.14,
      1.6,
      size.width * 0.56,
      1.1,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(glintRect, const Radius.circular(1)),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0x00FFFFFF), Color(0xBFFFFFFF), Color(0x00FFFFFF)],
        ).createShader(glintRect),
    );
  }

  @override
  bool shouldRepaint(covariant _LensEdgePainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}
