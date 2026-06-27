import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';

class SwipeDeleteBackground extends StatelessWidget {
  final String label;
  final EdgeInsetsGeometry margin;
  final double borderRadius;

  const SwipeDeleteBackground({
    super.key,
    required this.label,
    this.margin = EdgeInsets.zero,
    this.borderRadius = 18,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            AppColors.accentRed.withValues(alpha: 0.02),
            AppColors.accentRed.withValues(alpha: 0.18),
            AppColors.accentRed.withValues(alpha: 0.34),
          ],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.46)),
        boxShadow: [
          BoxShadow(
            color: AppColors.accentRed.withValues(alpha: 0.18),
            blurRadius: 24,
            offset: const Offset(0, 8),
            spreadRadius: -10,
          ),
        ],
      ),
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.only(right: 16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.78),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white.withValues(alpha: 0.64)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.delete_outline_rounded,
              color: AppColors.accentRed,
              size: 18,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: const TextStyle(
                color: AppColors.accentRed,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
