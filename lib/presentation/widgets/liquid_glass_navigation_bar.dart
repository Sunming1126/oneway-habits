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
    with TickerProviderStateMixin {
  late final AnimationController _lensController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
    value: 1,
  );
  late final AnimationController _interactionController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 170),
  );

  late double _fromIndex = widget.currentIndex.toDouble();
  late double _toIndex = widget.currentIndex.toDouble();
  late double _dragPosition = widget.currentIndex.toDouble();
  late int _dragVisualIndex = widget.currentIndex;
  double _dragGrabOffset = 0;
  double _dragStretch = 0;
  double _barWidth = 1;
  int? _pendingDragSelection;
  bool _dragging = false;
  bool _reduceMotion = false;

  static const double _edgeSafeInset = 12;
  static const double _lensBoundaryInset = 4;

  double get _currentLensPosition {
    final progress = Curves.easeOutCubic.transform(_lensController.value);
    return ui.lerpDouble(_fromIndex, _toIndex, progress) ?? _toIndex;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (_reduceMotion) {
      if (_lensController.isAnimating) _lensController.value = 1;
      if (_interactionController.isAnimating) {
        _interactionController.value = _dragging ? 1 : 0;
      }
    }
  }

  @override
  void didUpdateWidget(covariant LiquidGlassNavigationBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex == widget.currentIndex) return;

    if (_pendingDragSelection == widget.currentIndex) {
      _pendingDragSelection = null;
      return;
    }

    _fromIndex = _currentLensPosition;
    _toIndex = widget.currentIndex.toDouble();
    _lensController.duration = const Duration(milliseconds: 460);
    if (_reduceMotion) {
      _lensController.value = 1;
    } else {
      _lensController.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _lensController.dispose();
    _interactionController.dispose();
    super.dispose();
  }

  void _select(int index) {
    if (index == widget.currentIndex) return;
    HapticFeedback.selectionClick();
    widget.onTap(index);
  }

  double get _effectiveBarWidth =>
      math.max(1.0, _barWidth - _edgeSafeInset * 2);

  double get _itemWidth => _effectiveBarWidth / widget.items.length;

  double _positionForLocalX(double x) =>
      ((x - _edgeSafeInset) / _itemWidth - 0.5).clamp(
        0.0,
        widget.items.length - 1.0,
      );

  void _handleDragStart(DragStartDetails details) {
    final currentPosition = _currentLensPosition;
    _lensController.stop();
    _pendingDragSelection = null;
    _dragGrabOffset =
        _positionForLocalX(details.localPosition.dx) - currentPosition;
    _dragPosition = currentPosition;
    _dragVisualIndex = currentPosition.round();
    _dragStretch = 0;
    setState(() => _dragging = true);

    if (_reduceMotion) {
      _interactionController.value = 1;
    } else {
      _interactionController.forward(from: _interactionController.value);
    }
    HapticFeedback.lightImpact();
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    if (!_dragging) return;
    final nextPosition =
        (_positionForLocalX(details.localPosition.dx) - _dragGrabOffset).clamp(
          0.0,
          widget.items.length - 1.0,
        );
    final nextIndex = nextPosition.round();
    if (nextIndex != _dragVisualIndex) {
      _dragVisualIndex = nextIndex;
      HapticFeedback.selectionClick();
    }

    setState(() {
      _dragPosition = nextPosition;
      final impulse = (details.primaryDelta?.abs() ?? 0) * 2.2;
      _dragStretch = ui
          .lerpDouble(_dragStretch, impulse, 0.42)!
          .clamp(0.0, _itemWidth * 0.16);
    });
  }

  void _handleDragEnd(DragEndDetails details) {
    if (!_dragging) return;
    final projectedPosition =
        _dragPosition + details.velocity.pixelsPerSecond.dx / _itemWidth * 0.08;
    final target = projectedPosition.round().clamp(0, widget.items.length - 1);
    _settleDrag(target);
  }

  void _handleDragCancel() {
    if (!_dragging) return;
    _settleDrag(widget.currentIndex);
  }

  void _settleDrag(int target) {
    final start = _dragPosition;
    setState(() {
      _dragging = false;
      _dragStretch = 0;
      _dragVisualIndex = target;
      _pendingDragSelection = target == widget.currentIndex ? null : target;
    });

    _fromIndex = start;
    _toIndex = target.toDouble();
    _lensController.duration = const Duration(milliseconds: 320);
    if (_reduceMotion) {
      _interactionController.value = 0;
      _lensController.value = 1;
    } else {
      _interactionController.reverse();
      _lensController.forward(from: 0);
    }

    if (target != widget.currentIndex) {
      widget.onTap(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.maybeOf(context);
    final highContrast = media?.highContrast ?? false;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = widget.height / 2;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: _handleDragStart,
      onHorizontalDragUpdate: _handleDragUpdate,
      onHorizontalDragEnd: _handleDragEnd,
      onHorizontalDragCancel: _handleDragCancel,
      child: AnimatedScale(
        scale: _dragging ? 1.018 : 1,
        duration: _reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 170),
        curve: _dragging ? Curves.easeOutBack : Curves.easeOutCubic,
        child: DecoratedBox(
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
          child: SizedBox(
            height: widget.height,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(radius),
                    child: BackdropFilter(
                      filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            stops: const [0, 0.42, 1],
                            colors: isDark
                                ? [
                                    Colors.white.withValues(
                                      alpha: highContrast ? 0.34 : 0.28,
                                    ),
                                    Colors.white.withValues(
                                      alpha: highContrast ? 0.28 : 0.22,
                                    ),
                                    Colors.black.withValues(
                                      alpha: highContrast ? 0.18 : 0.10,
                                    ),
                                  ]
                                : [
                                    Colors.white.withValues(
                                      alpha: highContrast ? 0.98 : 0.90,
                                    ),
                                    Colors.white.withValues(
                                      alpha: highContrast ? 0.94 : 0.86,
                                    ),
                                    Colors.white.withValues(
                                      alpha: highContrast ? 0.92 : 0.80,
                                    ),
                                  ],
                          ),
                        ),
                        child: CustomPaint(
                          painter: _GlassEdgePainter(
                            isDark: isDark,
                            highContrast: highContrast,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                LayoutBuilder(
                  builder: (context, constraints) {
                    _barWidth = constraints.maxWidth;
                    final itemWidth = _itemWidth;
                    final visualIndex = _dragging
                        ? _dragVisualIndex
                        : (_pendingDragSelection ?? widget.currentIndex);
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        AnimatedBuilder(
                          animation: Listenable.merge([
                            _lensController,
                            _interactionController,
                          ]),
                          builder: (context, _) {
                            final rawProgress = _lensController.value;
                            final progress = _reduceMotion
                                ? 1.0
                                : Curves.easeOutCubic.transform(rawProgress);
                            final position = _dragging
                                ? _dragPosition
                                : (_reduceMotion
                                      ? _toIndex
                                      : ui.lerpDouble(
                                              _fromIndex,
                                              _toIndex,
                                              progress,
                                            ) ??
                                            _toIndex);
                            final travel = (_toIndex - _fromIndex).abs();
                            final travelStretch = _dragging || _reduceMotion
                                ? 0.0
                                : math.sin(math.pi * rawProgress) *
                                      math.min(
                                        itemWidth * 0.28,
                                        14 + travel * 5,
                                      );
                            final interaction = _interactionController.value;
                            final interactionStretch =
                                interaction * itemWidth * 0.14 + _dragStretch;
                            final lensWidth =
                                itemWidth -
                                8 +
                                travelStretch +
                                interactionStretch;
                            final center =
                                _edgeSafeInset + (position + 0.5) * itemWidth;
                            final verticalInset = ui.lerpDouble(
                              4,
                              -4,
                              interaction,
                            )!;
                            final maxLeft = math.max(
                              _lensBoundaryInset,
                              _barWidth - lensWidth - _lensBoundaryInset,
                            );
                            final left = (center - lensWidth / 2)
                                .clamp(_lensBoundaryInset, maxLeft)
                                .toDouble();

                            return Positioned(
                              left: left,
                              top: verticalInset,
                              bottom: verticalInset,
                              width: lensWidth,
                              child: _SelectionLens(
                                key: const ValueKey(
                                  'liquid-glass-selection-lens',
                                ),
                                radius: radius - verticalInset,
                                selectedColor: widget.selectedColor,
                                isDark: isDark,
                                highContrast: highContrast,
                                interaction: interaction,
                              ),
                            );
                          },
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: _edgeSafeInset,
                          ),
                          child: Row(
                            children: [
                              for (
                                var index = 0;
                                index < widget.items.length;
                                index++
                              )
                                Expanded(
                                  child: _NavigationItemView(
                                    item: widget.items[index],
                                    selected: index == visualIndex,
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
                        ),
                      ],
                    );
                  },
                ),
              ],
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
    required this.interaction,
  });

  final double radius;
  final Color selectedColor;
  final bool isDark;
  final bool highContrast;
  final double interaction;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: isDark
                  ? 0.22 + interaction * 0.08
                  : (highContrast ? 0.10 : 0.065) + interaction * 0.045,
            ),
            blurRadius: 12 + interaction * 10,
            spreadRadius: -4 + interaction * 1.5,
            offset: Offset(0, 4 + interaction * 3),
          ),
          BoxShadow(
            color: Colors.white.withValues(alpha: isDark ? 0.04 : 0.08),
            blurRadius: 10,
            spreadRadius: -7,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(
            sigmaX: 2 + interaction * 2.5,
            sigmaY: 2 + interaction * 2.5,
          ),
          child: CustomPaint(
            painter: _LensEdgePainter(isDark: isDark, interaction: interaction),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: isDark
                      ? [
                          Colors.white.withValues(
                            alpha:
                                (highContrast ? 0.34 : 0.26) +
                                interaction * 0.08,
                          ),
                          Colors.white.withValues(
                            alpha:
                                (highContrast ? 0.20 : 0.13) +
                                interaction * 0.04,
                          ),
                        ]
                      : [
                          Colors.white.withValues(
                            alpha: highContrast ? 1.0 : 0.96,
                          ),
                          Colors.white.withValues(
                            alpha: highContrast ? 0.94 : 0.88,
                          ),
                        ],
                ),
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
  const _LensEdgePainter({required this.isDark, required this.interaction});

  final bool isDark;
  final double interaction;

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

    if (interaction > 0) {
      final spectralPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1 + interaction * 1.4
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            const Color(0x0000DFFF),
            const Color(0xFF00DFFF).withValues(alpha: interaction * 0.42),
            Colors.white.withValues(alpha: interaction * 0.68),
            Colors.white.withValues(alpha: interaction * 0.18),
            const Color(0x00FFFFFF),
          ],
        ).createShader(rect);
      canvas.drawRRect(rrect.deflate(0.9), spectralPaint);

      final causticRect = Rect.fromLTWH(
        size.width * 0.23,
        -1.5,
        size.width * 0.54,
        7 + interaction * 2,
      );
      canvas.drawOval(
        causticRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..shader = LinearGradient(
            colors: [
              const Color(0x0000E5FF),
              const Color(0xFF00E5FF).withValues(alpha: interaction * 0.35),
              Colors.white.withValues(alpha: interaction * 0.62),
              Colors.white.withValues(alpha: interaction * 0.16),
              const Color(0x00FFFFFF),
            ],
          ).createShader(causticRect),
      );

      final lowerCausticRect = Rect.fromLTWH(
        size.width * 0.20,
        size.height - 5.5 - interaction * 1.5,
        size.width * 0.60,
        7 + interaction * 2,
      );
      canvas.drawOval(
        lowerCausticRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1
          ..shader = LinearGradient(
            colors: [
              const Color(0x00FFFFFF),
              Colors.white.withValues(alpha: interaction * 0.14),
              Colors.white.withValues(alpha: interaction * 0.48),
              const Color(0xFF00E5FF).withValues(alpha: interaction * 0.32),
              const Color(0x0000E5FF),
            ],
          ).createShader(lowerCausticRect),
      );
    }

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
      oldDelegate.isDark != isDark || oldDelegate.interaction != interaction;
}
