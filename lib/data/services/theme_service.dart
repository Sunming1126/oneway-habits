import 'package:flutter/material.dart';
import 'database_service.dart';

enum AppThemeMode {
  defaultClassic, // 默认红棕渐变
  blueWhite,      // 经典蓝白
  blackWhite,     //  obsidian黑白
  pinkWhite,      // 樱花粉白
}

enum AppBackgroundStyle {
  defaultGradient, // 跟随配色
  auroraPurple,    // 极光紫
  morningMint,     // 晨曦绿
  sunsetOrange,    // 日落橙
  nordicGrey,      // 北欧灰
}

class ThemeService extends ChangeNotifier {
  ThemeService._();
  static final ThemeService instance = ThemeService._();

  AppThemeMode _themeMode = AppThemeMode.defaultClassic;
  AppBackgroundStyle _bgStyle = AppBackgroundStyle.defaultGradient;

  AppThemeMode get themeMode => _themeMode;
  AppBackgroundStyle get bgStyle => _bgStyle;

  bool get isDarkBackground => false;

  Future<void> init() async {
    try {
      final profile = await DatabaseService.instance.getUserProfile();
      final saved = profile['theme_mode'];
      if (saved != null) {
        _themeMode = AppThemeMode.values.firstWhere(
          (m) => m.name == saved,
          orElse: () => AppThemeMode.defaultClassic,
        );
      }
      final savedBg = profile['background_style'];
      if (savedBg != null) {
        _bgStyle = AppBackgroundStyle.values.firstWhere(
          (m) => m.name == savedBg,
          orElse: () => AppBackgroundStyle.defaultGradient,
        );
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> setThemeMode(AppThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();
    try {
      await DatabaseService.instance.setProfileValue('theme_mode', mode.name);
    } catch (_) {}
  }

  Future<void> setBackgroundStyle(AppBackgroundStyle style) async {
    _bgStyle = style;
    notifyListeners();
    try {
      await DatabaseService.instance.setProfileValue('background_style', style.name);
    } catch (_) {}
  }

  Color get accentColor {
    switch (_themeMode) {
      case AppThemeMode.defaultClassic:
        return const Color(0xFFB85C4A);
      case AppThemeMode.blueWhite:
        return const Color(0xFF007AFF);
      case AppThemeMode.blackWhite:
        return const Color(0xFF1C1C1E);
      case AppThemeMode.pinkWhite:
        return const Color(0xFFE07A94);
    }
  }

  LinearGradient get backgroundGradient {
    switch (_bgStyle) {
      case AppBackgroundStyle.auroraPurple:
        return const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFE9D5FF), // soft lavender
            Color(0xFFEDF2F7), // clean slate
            Color(0xFFFFFFFF), // pure white
          ],
          stops: [0.0, 0.45, 1.0],
        );
      case AppBackgroundStyle.morningMint:
        return const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFECFDF5), // pale mint green
            Color(0xFFEDF2F7), // snowy silver grey
            Color(0xFFFFFFFF),
          ],
          stops: [0.0, 0.45, 1.0],
        );
      case AppBackgroundStyle.sunsetOrange:
        return const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFFFF3E0), // creamy peach
            Color(0xFFFFE0B2), // warm apricot
            Color(0xFFFFFFFF),
          ],
          stops: [0.0, 0.4, 1.0],
        );
      case AppBackgroundStyle.nordicGrey:
        return const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFECEFF1), // metallic fog grey
            Color(0xFFF1F3F5), // pearl grey
            Color(0xFFFFFFFF),
          ],
          stops: [0.0, 0.4, 1.0],
        );
      case AppBackgroundStyle.defaultGradient:
        switch (_themeMode) {
          case AppThemeMode.defaultClassic:
            return const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFFE8E0F0), // lavender
                Color(0xFFD4E5F7), // sky blue
                Color(0xFFF0E6E0), // peach
                Color(0xFFE8DDD8), // rose
              ],
              stops: [0.0, 0.35, 0.75, 1.0],
            );
          case AppThemeMode.blueWhite:
            return const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFFD0E7FF), // 梦幻柔蓝
                Color(0xFFE8F4FF), // 晨曦晴空
                Color(0xFFE5DEFF), // 极柔薰衣草紫
                Color(0xFFF3F0FF), // 丁香浅白
              ],
              stops: [0.0, 0.35, 0.75, 1.0],
            );
          case AppThemeMode.blackWhite:
            return const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFFDDE3EA), // 金属雾冷灰
                Color(0xFFECEFF1), // 柔和珍珠白
                Color(0xFFF5F7FA), // 极简银砂slate
                Color(0xFFE4E9F0), // 奢华流银
              ],
              stops: [0.0, 0.35, 0.75, 1.0],
            );
          case AppThemeMode.pinkWhite:
            return const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFFFCE7F3), // 烂漫樱粉
                Color(0xFFFDE2E4), // 蜜桃甜粉
                Color(0xFFFFF1F2), // 融雪暖红
                Color(0xFFFFE4E6), // 玫瑰初绽
              ],
              stops: [0.0, 0.35, 0.75, 1.0],
            );
        }
    }
  }
}
