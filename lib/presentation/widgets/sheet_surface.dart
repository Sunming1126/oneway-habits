import 'package:flutter/material.dart';

/// Opaque warm-white surface for bottom sheets.
/// Avoids BackdropFilter which turns gray when blurring the modal barrier.
class SheetSurface extends StatelessWidget {
  static const Color defaultColor = Color(0xFFF5F2FA);

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double borderRadius;

  const SheetSurface({
    super.key,
    required this.child,
    this.padding,
    this.borderRadius = 28,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        // Warm off-white with a faint lavender tint — matches the morning-sky palette
        color: defaultColor,
        borderRadius: BorderRadius.vertical(top: Radius.circular(borderRadius)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.14),
            blurRadius: 48,
            offset: const Offset(0, -8),
          ),
        ],
      ),
      child: child,
    );
  }
}

class KeyboardAwareSheet extends StatelessWidget {
  final Widget child;
  final Color keyboardGapColor;
  final Duration duration;
  final Curve curve;

  const KeyboardAwareSheet({
    super.key,
    required this.child,
    this.keyboardGapColor = SheetSurface.defaultColor,
    this.duration = const Duration(milliseconds: 180),
    this.curve = Curves.easeOutCubic,
  });

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        if (bottomInset > 0)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: bottomInset + 2,
            child: ColoredBox(color: keyboardGapColor),
          ),
        AnimatedPadding(
          duration: duration,
          curve: curve,
          padding: EdgeInsets.only(bottom: bottomInset),
          child: child,
        ),
      ],
    );
  }
}
