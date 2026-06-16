import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../l10n/app_localizations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/locale/locale_service.dart';
import '../../../data/services/theme_service.dart';

class OnboardingWelcomeScreen extends StatefulWidget {
  const OnboardingWelcomeScreen({super.key});

  @override
  State<OnboardingWelcomeScreen> createState() => _OnboardingWelcomeScreenState();
}

class _OnboardingWelcomeScreenState extends State<OnboardingWelcomeScreen> {
  static const _onboardingPrefKey = 'has_shown_onboarding_welcome_v1';
  int _currentStep = 0; // 0: 选择语言和颜色, 1: 选择是否登录

  @override
  void initState() {
    super.initState();
    ThemeService.instance.addListener(_onThemeChanged);
  }

  @override
  void dispose() {
    ThemeService.instance.removeListener(_onThemeChanged);
    super.dispose();
  }

  void _onThemeChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      body: Stack(
        children: [
          // 1. 全局实时背景渐变 (跟随 ThemeService 实时渲染)
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: AppColors.backgroundGradient,
              ),
            ),
          ),
          
          // 2. 发光极光色块
          Positioned(
            top: -100, left: -100, width: 350, height: 350,
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.accent.withValues(alpha: 0.15),
              ),
            ),
          ),
          Positioned(
            bottom: -50, right: -50, width: 280, height: 280,
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.accentPurple.withValues(alpha: 0.12),
              ),
            ),
          ),

          // 3. 主界面内容
          SafeArea(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: _buildStepContent(l10n),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepContent(AppLocalizations l10n) {
    if (_currentStep == 0) {
      return _buildStepChooseConfig(l10n);
    } else {
      return _buildStepChooseLogin(l10n);
    }
  }

  // ─── 第一步：选择语言与挑选配色 ──────────────────────────────────────────
  Widget _buildStepChooseConfig(AppLocalizations l10n) {
    return Padding(
      key: const ValueKey('step_choose_config'),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(flex: 1),

          // 发光呼吸感 APP Logo
          Center(
            child: _buildWelcomeLogo(),
          ),

          const SizedBox(height: 18),

          // 标题与副标
          const Center(
            child: Text(
              'OneSay',
              style: TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.bold,
                color: AppColors.fg,
                letterSpacing: -0.8,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              l10n.chooseLangAndTheme,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.muted,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),

          const Spacer(flex: 2),

          // 🌐 语言选择
          _buildSectionHeader('🌐 ' + l10n.selectLanguage.toUpperCase()),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.surface, // visionOS 磨砂玻璃质感白
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
              boxShadow: AppColors.cardShadow,
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: LocaleService.instance.localeCode,
                icon: const Icon(Icons.arrow_drop_down, color: AppColors.fg),
                elevation: 8,
                dropdownColor: Colors.white, // 下拉列表底色
                style: const TextStyle(
                  color: AppColors.fg,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
                borderRadius: BorderRadius.circular(16), // 下拉菜单自身的圆角
                onChanged: (String? newLang) async {
                  if (newLang != null) {
                    await LocaleService.instance.setLocale(Locale(newLang));
                    if (mounted) setState(() {});
                  }
                },
                items: const [
                  DropdownMenuItem<String>(
                    value: 'zh',
                    child: Text('🇨🇳 中文简体 (Chinese)'),
                  ),
                  DropdownMenuItem<String>(
                    value: 'en',
                    child: Text('🇺🇸 English (English)'),
                  ),
                  DropdownMenuItem<String>(
                    value: 'es',
                    child: Text('🇪🇸 Español (Spanish)'),
                  ),
                  DropdownMenuItem<String>(
                    value: 'ja',
                    child: Text('🇯🇵 日本語 (Japanese)'),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 28),

          // 🎨 配色选择 (实时刷新展示)
          _buildSectionHeader('🎨 ' + l10n.chooseThemeColor.toUpperCase()),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _ThemeOptionCircle(
                mode: AppThemeMode.defaultClassic,
                color: const Color(0xFFB85C4A),
                label: l10n.themeClassic,
              ),
              _ThemeOptionCircle(
                mode: AppThemeMode.blueWhite,
                color: const Color(0xFF007AFF),
                label: l10n.themeBlue,
              ),
              _ThemeOptionCircle(
                mode: AppThemeMode.blackWhite,
                color: const Color(0xFF1C1C1E),
                label: l10n.themeObsidian,
              ),
              _ThemeOptionCircle(
                mode: AppThemeMode.pinkWhite,
                color: const Color(0xFFE07A94),
                label: l10n.themeSakura,
              ),
            ],
          ),

          const Spacer(flex: 3),

          // 下一步
          ElevatedButton(
            onPressed: () => setState(() => _currentStep = 1),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: Text(
              l10n.nextStep,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
          const Spacer(flex: 1),
        ],
      ),
    );
  }

  // ─── 第二步：登录或直接体验 ──────────────────────────────────────────
  Widget _buildStepChooseLogin(AppLocalizations l10n) {
    return Padding(
      key: const ValueKey('step_choose_login'),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 返回上一页
          Align(
            alignment: Alignment.topLeft,
            child: TextButton.icon(
              onPressed: () => setState(() => _currentStep = 0),
              icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 14, color: AppColors.muted),
              label: Text(
                l10n.back,
                style: const TextStyle(color: AppColors.muted, fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
          ),
          
          const Spacer(flex: 1),

          // 发光 APP Logo
          Center(
            child: _buildWelcomeLogo(),
          ),

          const SizedBox(height: 18),

          // App 品牌名称
          const Center(
            child: Text(
              'OneSay',
              style: TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.bold,
                color: AppColors.fg,
                letterSpacing: -0.8,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: Text(
              l10n.welcomeSubtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.muted,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),

          const Spacer(flex: 3),

          // 选择是否登录的操作区
          ElevatedButton(
            onPressed: () {
              Navigator.pushNamed(context, '/welcome');
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: Text(
              l10n.signInOrSignUp,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 14),
          OutlinedButton(
            onPressed: _skipAndEnter,
            style: OutlinedButton.styleFrom(
              side: BorderSide(
                color: AppColors.fg.withValues(alpha: 0.15),
                width: 1.2,
              ),
              foregroundColor: AppColors.fg,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: Text(
              l10n.skipAndStart,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const Spacer(flex: 2),
        ],
      ),
    );
  }

  Widget _buildWelcomeLogo() {
    return Container(
      width: 90,
      height: 90,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [AppColors.accent, AppColors.accentBlue],
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.accent.withValues(alpha: 0.35),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: const Icon(
        Icons.mic_none_outlined,
        size: 44,
        color: Colors.white,
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: AppColors.muted,
          letterSpacing: 1.2,
        ),
      ),
    );
  }

  Future<void> _skipAndEnter() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_onboardingPrefKey, true);
    if (!mounted) return;
    Navigator.of(context).pushReplacementNamed('/main');
  }
}

// ─── 语言选择卡 ──────────────────────────────────────────
class _LanguageCard extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _LanguageCard({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.accent.withValues(alpha: 0.08)
              : Colors.white.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? AppColors.accent
                : Colors.white.withValues(alpha: 0.25),
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            color: isSelected ? AppColors.accent : AppColors.fg,
          ),
        ),
      ),
    );
  }
}

// ─── 挑选配色的圆形圈 ──────────────────────────────────────────
class _ThemeOptionCircle extends StatelessWidget {
  final AppThemeMode mode;
  final Color color;
  final String label;

  const _ThemeOptionCircle({
    required this.mode,
    required this.color,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final isSelected = ThemeService.instance.themeMode == mode;
    return GestureDetector(
      onTap: () {
        ThemeService.instance.setThemeMode(mode);
      },
      child: Column(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: isSelected ? AppColors.accent : Colors.transparent,
                width: 2,
              ),
            ),
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color,
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.25),
                    blurRadius: 6,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: isSelected
                  ? const Icon(Icons.check, size: 14, color: Colors.white)
                  : null,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              color: isSelected ? AppColors.accent : AppColors.muted,
            ),
          ),
        ],
      ),
    );
  }
}
