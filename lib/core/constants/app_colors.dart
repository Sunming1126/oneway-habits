import 'package:flutter/material.dart';
import '../../data/services/theme_service.dart';

class AppColors {
  AppColors._();

  // VisionOS morning-sky palette - Made dynamic to adapt to user chosen palette
  static Color get accent => ThemeService.instance.accentColor;
  static Color get accentSoft => ThemeService.instance.accentColor.withValues(alpha: 0.18);
  static const accentGreen = Color(0xFF34C759);
  static const accentRed = Color(0xFFFF453A);
  static const accentOrange = Color(0xFFFF9F0A);
  static const accentBlue = Color(0xFF64D2FF);
  static const accentPurple = Color(0xFF8B5CF6);

  static const bg = Color(0xFFE6E0EC);
  // Glass surface: raised to ~65% white so cards look solid like reference
  static const surface = Color(0xA6FFFFFF);      // ~65% white
  static const surfaceStrong = Color(0xCCFFFFFF); // ~80% white – used on sheets
  static const fg = Color(0xFF2A2528);
  static const muted = Color(0xFF7A7080);
  static const border = Color(0x52FFFFFF);        // rgba(255,255,255,0.32)

  static const lockGradientTop = Color(0xFF1A1040);
  static const lockGradientBottom = Color(0xFF0A2010);

  static final cardShadow = [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.07),
      blurRadius: 32,
      offset: const Offset(0, 10),
      spreadRadius: -6,
    ),
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.03),
      blurRadius: 6,
      offset: const Offset(0, 2),
    ),
  ];

  // Dynamic background gradient based on chosen theme palette
  static LinearGradient get backgroundGradient => ThemeService.instance.backgroundGradient;

  static const List<Color> groupColors = [
    Color(0xFFFF6B6B),
    Color(0xFFFF9F0A),
    Color(0xFF30D158),
    Color(0xFF64D2FF),
    Color(0xFF5E5CE6),
    Color(0xFF8B5CF6),
    Color(0xFFFF6B8A),
    Color(0xFF5AC8FA),
  ];
}
