import 'package:flutter/material.dart';

/// Opaque warm-white surface for bottom sheets.
/// Avoids BackdropFilter which turns gray when blurring the modal barrier.
class SheetSurface extends StatelessWidget {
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
        color: const Color(0xFFF5F2FA),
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
