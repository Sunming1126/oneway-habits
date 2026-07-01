import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/locale/l10n_extension.dart';
import '../../../core/locale/locale_service.dart';
import '../../../data/models/user_model.dart';
import '../../../data/services/quota_service.dart';
import '../../../data/services/session_service.dart';
import '../../../data/services/subscription_manager.dart';
import '../../../data/services/theme_service.dart';
import '../../../data/services/database_service.dart';
import '../../../data/services/lock_screen_live_activity_service.dart';
import '../../widgets/glass_container.dart';
import '../../widgets/guide_overlay.dart';
import '../../widgets/google_logo_icon.dart';
import '../../widgets/paywall_dialog.dart';

enum _EmailAuthMode { codeLogin, passwordLogin, register, resetPassword }

class ProfileScreen extends StatefulWidget {
  final UserModel? user;
  final bool isLoggedIn;
  final VoidCallback? onLogin;
  final VoidCallback? onProfileUpdated;

  const ProfileScreen({
    super.key,
    this.user,
    this.isLoggedIn = false,
    this.onLogin,
    this.onProfileUpdated,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  SubscriptionStatus _quotaStatus = const SubscriptionStatus();

  @override
  void initState() {
    super.initState();
    _loadQuota();
    ThemeService.instance.addListener(_onThemeChanged);
    LockScreenLiveActivityService.instance.addListener(_onLockScreenChanged);
    QuotaService.instance.onStatusChanged = _onQuotaChanged;
  }

  void _onQuotaChanged(SubscriptionStatus status) {
    if (mounted) setState(() => _quotaStatus = status);
  }

  Future<void> _loadQuota() async {
    await QuotaService.instance.init();
    if (mounted) setState(() => _quotaStatus = QuotaService.instance.status);
  }

  @override
  void dispose() {
    ThemeService.instance.removeListener(_onThemeChanged);
    LockScreenLiveActivityService.instance.removeListener(_onLockScreenChanged);
    super.dispose();
  }

  void _onThemeChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _onLockScreenChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _pickLanguage() async {
    final l10n = context.l10n;
    final currentCode = LocaleService.instance.localeCode;
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        decoration: const BoxDecoration(
          color: Color(0xFFF5F2FA),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.language,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.fg,
              ),
            ),
            const SizedBox(height: 12),
            _LanguageOption(
              label: '🇺🇸 English',
              selected: currentCode == 'en',
              onTap: () => Navigator.pop(ctx, 'en'),
            ),
            const SizedBox(height: 8),
            _LanguageOption(
              label: '🇨🇳 中文简体',
              selected: currentCode == 'zh',
              onTap: () => Navigator.pop(ctx, 'zh'),
            ),
            const SizedBox(height: 8),
            _LanguageOption(
              label: '🇪🇸 Español',
              selected: currentCode == 'es',
              onTap: () => Navigator.pop(ctx, 'es'),
            ),
            const SizedBox(height: 8),
            _LanguageOption(
              label: '🇯🇵 日本語',
              selected: currentCode == 'ja',
              onTap: () => Navigator.pop(ctx, 'ja'),
            ),
          ],
        ),
      ),
    );
    if (picked != null) {
      await LocaleService.instance.setLocale(Locale(picked));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final user = widget.user;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              20,
              MediaQuery.of(context).padding.top + 14,
              20,
              0,
            ),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                // Profile card
                _ProfileIdentityCard(
                  user: user,
                  notSignedInLabel: l10n.notSignedIn,
                  signInHint: l10n.signInToCustomize,
                  userIdBuilder: l10n.userId,
                  onPickAvatar: _pickAvatarColor,
                  onEditUsername: _editUsername,
                ),
                const SizedBox(height: 12),

                // Subscription status card
                _SubscriptionCard(
                  status: _quotaStatus,
                  onUpgrade: () {
                    PaywallDialog.show(
                      context,
                      SubscriptionManager.instance,
                      _quotaStatus,
                    );
                  },
                ),

                const SizedBox(height: 10),
                _Section(
                  title: l10n.language,
                  accentColor: AppColors.accent,
                  icon: Icons.language_rounded,
                  children: [
                    _ArrowRow(
                      label:
                          {
                            'zh': '🇨🇳 中文简体',
                            'en': '🇺🇸 English',
                            'es': '🇪🇸 Español',
                            'ja': '🇯🇵 日本語',
                          }[LocaleService.instance.localeCode] ??
                          '🇺🇸 English',
                      onTap: _pickLanguage,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _Section(
                  title: l10n.appearanceTitle,
                  accentColor: AppColors.accent,
                  icon: Icons.palette_outlined,
                  children: [
                    _AppearanceGroupLabel(label: l10n.themeColorLabel),
                    Padding(
                      padding: const EdgeInsets.only(top: 10, bottom: 14),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _buildThemeSelectorItem(
                            AppThemeMode.defaultClassic,
                            const Color(0xFFB85C4A),
                            l10n.themeClassic,
                          ),
                          _buildThemeSelectorItem(
                            AppThemeMode.blueWhite,
                            const Color(0xFF007AFF),
                            l10n.themeBlue,
                          ),
                          _buildThemeSelectorItem(
                            AppThemeMode.blackWhite,
                            const Color(0xFF1C1C1E),
                            l10n.themeObsidian,
                          ),
                          _buildThemeSelectorItem(
                            AppThemeMode.pinkWhite,
                            const Color(0xFFE07A94),
                            l10n.themeSakura,
                          ),
                        ],
                      ),
                    ),
                    Divider(
                      height: 1,
                      color: AppColors.accent.withValues(alpha: 0.14),
                    ),
                    const SizedBox(height: 12),
                    _AppearanceGroupLabel(label: l10n.backgroundStyleLabel),
                    Padding(
                      padding: const EdgeInsets.only(top: 10, bottom: 4),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        clipBehavior: Clip.none,
                        child: Row(
                          children: [
                            _buildBgSelectorItem(
                              AppBackgroundStyle.defaultGradient,
                              l10n.backgroundDefault,
                              const LinearGradient(
                                colors: [Color(0xFFE8E0F0), Color(0xFFD4E5F7)],
                              ),
                            ),
                            const SizedBox(width: 18),
                            _buildBgSelectorItem(
                              AppBackgroundStyle.auroraPurple,
                              l10n.backgroundPurple,
                              const LinearGradient(
                                colors: [Color(0xFFE9D5FF), Color(0xFFEDF2F7)],
                              ),
                            ),
                            const SizedBox(width: 18),
                            _buildBgSelectorItem(
                              AppBackgroundStyle.morningMint,
                              l10n.backgroundMint,
                              const LinearGradient(
                                colors: [Color(0xFFECFDF5), Color(0xFFEDF2F7)],
                              ),
                            ),
                            const SizedBox(width: 18),
                            _buildBgSelectorItem(
                              AppBackgroundStyle.sunsetOrange,
                              l10n.backgroundOrange,
                              const LinearGradient(
                                colors: [Color(0xFFFFF3E0), Color(0xFFFFE0B2)],
                              ),
                            ),
                            const SizedBox(width: 18),
                            _buildBgSelectorItem(
                              AppBackgroundStyle.nordicGrey,
                              l10n.backgroundGrey,
                              const LinearGradient(
                                colors: [Color(0xFFECEFF1), Color(0xFFF1F3F5)],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _Section(
                  title: l10n.lockScreenLiveActivity,
                  accentColor: AppColors.accent,
                  icon: Icons.lock_clock_rounded,
                  children: [
                    _ValueRow(
                      label: l10n.lockScreenDisplay,
                      value: _lockScreenPrivacyLabel(
                        LockScreenLiveActivityService.instance.privacyMode,
                      ),
                      onTap: _pickLockScreenPrivacy,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _Section(
                  title: l10n.helpTutorial,
                  accentColor: AppColors.accent,
                  icon: Icons.help_outline_rounded,
                  children: [
                    _ArrowRow(
                      label: l10n.showTutorialGuide,
                      onTap: () => GuideOverlay.show(context),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                // Account
                _Section(
                  title: l10n.account,
                  accentColor: AppColors.accent,
                  icon: Icons.person_outline_rounded,
                  children: [
                    if (!widget.isLoggedIn)
                      _ArrowRow(
                        label: l10n.signIn,
                        labelColor: AppColors.accent,
                        onTap: () => _showLoginSheet(context),
                      ),
                    if (widget.isLoggedIn) ...[
                      _ArrowRow(
                        label: l10n.signOut,
                        labelColor: AppColors.accentRed,
                        onTap: () async {
                          await SessionService.instance.logout();
                          widget.onProfileUpdated?.call();
                        },
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                Center(
                  child: Text(
                    l10n.appVersion,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.muted,
                    ),
                  ),
                ),
                const SizedBox(height: 80),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _editUsername() async {
    if (widget.user == null) return;
    final l10n = context.l10n;
    final ctrl = TextEditingController(text: widget.user!.username);
    final name = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(l10n.editUsername),
        content: TextField(
          controller: ctrl,
          autofocus: false,
          decoration: InputDecoration(hintText: l10n.newUsername),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, ctrl.text.trim()),
            child: Text(l10n.save),
          ),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) {
      await SessionService.instance.updateProfile(username: name);
      widget.onProfileUpdated?.call();
    }
  }

  Future<void> _pickAvatarColor() async {
    if (widget.user == null) return;
    final colors = [
      AppColors.accent,
      AppColors.accentRed,
      AppColors.accentOrange,
      AppColors.accentGreen,
      AppColors.accentBlue,
      AppColors.accentPurple,
    ];
    final l10n = context.l10n;
    final picked = await showDialog<Color>(
      context: context,
      builder: (_) => SimpleDialog(
        title: Text(l10n.avatarColor),
        children: colors
            .map(
              (c) => SimpleDialogOption(
                onPressed: () => Navigator.pop(context, c),
                child: Row(
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: c,
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
    if (picked != null) {
      await SessionService.instance.updateProfile(
        avatarColor: picked.toARGB32(),
      );
      widget.onProfileUpdated?.call();
    }
  }

  String _lockScreenPrivacyLabel(LockScreenPrivacyMode mode) {
    final l10n = context.l10n;
    return switch (mode) {
      LockScreenPrivacyMode.titles => l10n.lockPrivacyShowTitles,
      LockScreenPrivacyMode.countOnly => l10n.lockPrivacyCountOnly,
      LockScreenPrivacyMode.off => l10n.lockPrivacyOff,
    };
  }

  Future<void> _pickLockScreenPrivacy() async {
    final l10n = context.l10n;
    final current = LockScreenLiveActivityService.instance.privacyMode;
    final picked = await showModalBottomSheet<LockScreenPrivacyMode>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.22),
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 30),
        decoration: const BoxDecoration(
          color: Color(0xFFF8F6FA),
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 5,
              margin: const EdgeInsets.only(bottom: 18),
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            _LockScreenPrivacyOption(
              label: l10n.lockPrivacyShowTitles,
              subtitle: l10n.lockPrivacyShowTitlesSub,
              selected: current == LockScreenPrivacyMode.titles,
              onTap: () => Navigator.pop(ctx, LockScreenPrivacyMode.titles),
            ),
            const SizedBox(height: 8),
            _LockScreenPrivacyOption(
              label: l10n.lockPrivacyCountOnly,
              subtitle: l10n.lockPrivacyCountOnlySub,
              selected: current == LockScreenPrivacyMode.countOnly,
              onTap: () => Navigator.pop(ctx, LockScreenPrivacyMode.countOnly),
            ),
            const SizedBox(height: 8),
            _LockScreenPrivacyOption(
              label: l10n.lockPrivacyOff,
              subtitle: l10n.lockPrivacyOffSub,
              selected: current == LockScreenPrivacyMode.off,
              onTap: () => Navigator.pop(ctx, LockScreenPrivacyMode.off),
            ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    await LockScreenLiveActivityService.instance.setPrivacyMode(picked);
    await DatabaseService.instance.refreshLockScreenLiveActivity();
  }

  void _showLoginSheet(BuildContext context) {
    final l10n = context.l10n;
    final emailCtrl = TextEditingController();
    final pwCtrl = TextEditingController();
    final confirmPwCtrl = TextEditingController();
    final codeCtrl = TextEditingController();
    bool isRegister = false;
    final nameCtrl = TextEditingController();
    final inviteCtrl = TextEditingController();
    var mode = _EmailAuthMode.codeLogin;
    String? sheetError;
    String? sheetInfo;
    bool isLoading = false;
    bool codeSent = false;

    bool needsCode(_EmailAuthMode value) =>
        value == _EmailAuthMode.codeLogin ||
        value == _EmailAuthMode.register ||
        value == _EmailAuthMode.resetPassword;

    bool needsPassword(_EmailAuthMode value) =>
        value == _EmailAuthMode.passwordLogin ||
        value == _EmailAuthMode.register ||
        value == _EmailAuthMode.resetPassword;

    bool needsConfirmPassword(_EmailAuthMode value) =>
        value == _EmailAuthMode.register ||
        value == _EmailAuthMode.resetPassword;

    String codePurpose(_EmailAuthMode value) {
      return switch (value) {
        _EmailAuthMode.register => 'register',
        _EmailAuthMode.resetPassword => 'reset_password',
        _ => 'login',
      };
    }

    String titleFor(_EmailAuthMode value) {
      return switch (value) {
        _EmailAuthMode.codeLogin => l10n.emailCodeLogin,
        _EmailAuthMode.passwordLogin => l10n.emailPasswordLogin,
        _EmailAuthMode.register => l10n.createAccount,
        _EmailAuthMode.resetPassword => l10n.resetPassword,
      };
    }

    String actionLabelFor(_EmailAuthMode value) {
      return switch (value) {
        _EmailAuthMode.codeLogin => l10n.loginWithCode,
        _EmailAuthMode.passwordLogin => l10n.signIn,
        _EmailAuthMode.register => l10n.register,
        _EmailAuthMode.resetPassword => l10n.resetPassword,
      };
    }

    void switchMode(
      void Function(void Function()) setSheetState,
      _EmailAuthMode value,
    ) {
      setSheetState(() {
        mode = value;
        isRegister = value == _EmailAuthMode.register;
        sheetError = null;
        sheetInfo = null;
        codeSent = false;
      });
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.22),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
          return AnimatedPadding(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            padding: EdgeInsets.only(bottom: bottomInset),
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: const BoxDecoration(
                    color: AppColors.bg,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(28),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 36,
                          height: 5,
                          margin: const EdgeInsets.only(bottom: 20),
                          decoration: BoxDecoration(
                            color: AppColors.border,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                      Text(
                        titleFor(mode),
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (mode == _EmailAuthMode.codeLogin ||
                          mode == _EmailAuthMode.passwordLogin) ...[
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.62),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: _AuthModeButton(
                                  label: l10n.loginWithCode,
                                  selected: mode == _EmailAuthMode.codeLogin,
                                  onTap: () => switchMode(
                                    setSheetState,
                                    _EmailAuthMode.codeLogin,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: _AuthModeButton(
                                  label: l10n.loginWithPassword,
                                  selected:
                                      mode == _EmailAuthMode.passwordLogin,
                                  onTap: () => switchMode(
                                    setSheetState,
                                    _EmailAuthMode.passwordLogin,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (isRegister) ...[
                        TextField(
                          controller: nameCtrl,
                          enabled: !isLoading,
                          onChanged: (_) =>
                              setSheetState(() => sheetError = null),
                          decoration: InputDecoration(hintText: l10n.username),
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextField(
                        controller: emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        enabled: !isLoading,
                        onChanged: (_) =>
                            setSheetState(() => sheetError = null),
                        decoration: InputDecoration(hintText: l10n.email),
                      ),
                      if (needsCode(mode)) ...[
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: codeCtrl,
                                keyboardType: TextInputType.number,
                                enabled: !isLoading,
                                onChanged: (_) => setSheetState(() {
                                  sheetError = null;
                                  sheetInfo = null;
                                }),
                                decoration: InputDecoration(
                                  hintText: l10n.verificationCode,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            TextButton(
                              onPressed: isLoading
                                  ? null
                                  : () async {
                                      final email = emailCtrl.text.trim();
                                      if (email.isEmpty) {
                                        setSheetState(
                                          () => sheetError = l10n.fillAllFields,
                                        );
                                        return;
                                      }
                                      setSheetState(() {
                                        isLoading = true;
                                        sheetError = null;
                                        sheetInfo = null;
                                      });
                                      try {
                                        final result = await SessionService
                                            .instance
                                            .sendEmailCode(
                                              email,
                                              purpose: codePurpose(mode),
                                            );
                                        setSheetState(() {
                                          codeSent = true;
                                          sheetInfo = result.debugCode == null
                                              ? l10n.verificationCodeSent
                                              : l10n.verificationCodeSentDebug(
                                                  result.debugCode!,
                                                );
                                          isLoading = false;
                                        });
                                      } catch (e) {
                                        setSheetState(() {
                                          sheetError = e
                                              .toString()
                                              .replaceFirst('Exception: ', '');
                                          isLoading = false;
                                        });
                                      }
                                    },
                              child: Text(
                                codeSent
                                    ? l10n.resendVerificationCode
                                    : l10n.sendVerificationCode,
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (needsPassword(mode)) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: pwCtrl,
                          obscureText: true,
                          enabled: !isLoading,
                          onChanged: (_) =>
                              setSheetState(() => sheetError = null),
                          decoration: InputDecoration(
                            hintText: mode == _EmailAuthMode.resetPassword
                                ? l10n.newPassword
                                : l10n.password,
                          ),
                        ),
                      ],
                      if (needsConfirmPassword(mode)) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: confirmPwCtrl,
                          obscureText: true,
                          enabled: !isLoading,
                          onChanged: (_) =>
                              setSheetState(() => sheetError = null),
                          decoration: InputDecoration(
                            hintText: l10n.confirmPassword,
                          ),
                        ),
                      ],
                      if (isRegister) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: inviteCtrl,
                          enabled: !isLoading,
                          onChanged: (_) =>
                              setSheetState(() => sheetError = null),
                          decoration: InputDecoration(
                            hintText: l10n.inviteCode,
                            prefixIcon: const Icon(
                              Icons.vpn_key_outlined,
                              size: 18,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      if (sheetInfo != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Text(
                            sheetInfo!,
                            style: const TextStyle(
                              color: AppColors.accentGreen,
                              fontSize: 13,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      if (sheetError != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Text(
                            sheetError!,
                            style: const TextStyle(
                              color: AppColors.accentRed,
                              fontSize: 13,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      FilledButton(
                        onPressed: isLoading
                            ? null
                            : () async {
                                final email = emailCtrl.text.trim();
                                final pw = pwCtrl.text;
                                final code = codeCtrl.text.trim();
                                final confirmPw = confirmPwCtrl.text;
                                if (email.isEmpty ||
                                    (needsPassword(mode) && pw.isEmpty)) {
                                  setSheetState(
                                    () => sheetError = l10n.fillAllFields,
                                  );
                                  return;
                                }
                                if (needsCode(mode) && code.isEmpty) {
                                  setSheetState(
                                    () =>
                                        sheetError = l10n.enterVerificationCode,
                                  );
                                  return;
                                }
                                if (needsConfirmPassword(mode) &&
                                    (confirmPw.isEmpty || pw != confirmPw)) {
                                  setSheetState(
                                    () => sheetError = l10n.passwordsDoNotMatch,
                                  );
                                  return;
                                }
                                if (isRegister &&
                                    nameCtrl.text.trim().isEmpty) {
                                  setSheetState(
                                    () => sheetError = l10n.enterUsername,
                                  );
                                  return;
                                }
                                setSheetState(() {
                                  isLoading = true;
                                  sheetError = null;
                                });
                                try {
                                  if (mode == _EmailAuthMode.register) {
                                    await SessionService.instance.register(
                                      email,
                                      pw,
                                      nameCtrl.text.trim(),
                                      inviteCode: inviteCtrl.text.trim(),
                                      emailCode: code,
                                    );
                                  } else if (mode == _EmailAuthMode.codeLogin) {
                                    await SessionService.instance
                                        .loginWithEmailCode(email, code);
                                  } else if (mode ==
                                      _EmailAuthMode.resetPassword) {
                                    await SessionService.instance.resetPassword(
                                      email,
                                      code,
                                      pw,
                                    );
                                  } else {
                                    await SessionService.instance.login(
                                      email,
                                      pw,
                                    );
                                  }
                                  widget.onProfileUpdated?.call();
                                  if (ctx.mounted) Navigator.pop(ctx);
                                } catch (e) {
                                  setSheetState(() {
                                    sheetError = e.toString().replaceFirst(
                                      'Exception: ',
                                      '',
                                    );
                                    isLoading = false;
                                  });
                                }
                              },
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.accent,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: isLoading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation(
                                    Colors.white,
                                  ),
                                ),
                              )
                            : Text(actionLabelFor(mode)),
                      ),
                      if (mode != _EmailAuthMode.resetPassword) ...[
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: isLoading
                              ? null
                              : () async {
                                  setSheetState(() {
                                    isLoading = true;
                                    sheetError = null;
                                    sheetInfo = null;
                                  });
                                  try {
                                    await SessionService.instance
                                        .loginWithGoogle();
                                    widget.onProfileUpdated?.call();
                                    if (ctx.mounted) Navigator.pop(ctx);
                                  } catch (e) {
                                    setSheetState(() {
                                      sheetError = e.toString().replaceFirst(
                                        'Exception: ',
                                        '',
                                      );
                                      isLoading = false;
                                    });
                                  }
                                },
                          icon: const GoogleLogoIcon(size: 18),
                          label: Text(
                            isRegister
                                ? l10n.signUpWithGoogle
                                : l10n.signInWithGoogle,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            side: BorderSide(color: Colors.grey.shade300),
                          ),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: isLoading
                              ? null
                              : () async {
                                  setSheetState(() {
                                    isLoading = true;
                                    sheetError = null;
                                    sheetInfo = null;
                                  });
                                  try {
                                    await SessionService.instance
                                        .loginWithApple();
                                    widget.onProfileUpdated?.call();
                                    if (ctx.mounted) Navigator.pop(ctx);
                                  } catch (e) {
                                    setSheetState(() {
                                      sheetError = e.toString().replaceFirst(
                                        'Exception: ',
                                        '',
                                      );
                                      isLoading = false;
                                    });
                                  }
                                },
                          icon: const Icon(Icons.apple, size: 20),
                          label: Text(
                            isRegister
                                ? l10n.signUpWithApple
                                : l10n.signInWithApple,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.fg,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            side: BorderSide(color: Colors.grey.shade300),
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      if (mode != _EmailAuthMode.resetPassword)
                        TextButton(
                          onPressed: isLoading
                              ? null
                              : () => switchMode(
                                  setSheetState,
                                  mode == _EmailAuthMode.register
                                      ? _EmailAuthMode.codeLogin
                                      : _EmailAuthMode.register,
                                ),
                          child: Text(
                            mode == _EmailAuthMode.register
                                ? l10n.alreadyHaveAccountSignIn
                                : l10n.noAccountSignUp,
                            style: TextStyle(
                              color: AppColors.accent,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      TextButton(
                        onPressed: isLoading
                            ? null
                            : () => switchMode(
                                setSheetState,
                                mode == _EmailAuthMode.resetPassword
                                    ? _EmailAuthMode.codeLogin
                                    : _EmailAuthMode.resetPassword,
                              ),
                        child: Text(
                          mode == _EmailAuthMode.resetPassword
                              ? l10n.backToSignIn
                              : l10n.forgotPassword,
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildThemeSelectorItem(AppThemeMode mode, Color color, String label) {
    final isSelected = ThemeService.instance.themeMode == mode;
    return GestureDetector(
      onTap: () {
        ThemeService.instance.setThemeMode(mode);
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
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

  Widget _buildBgSelectorItem(
    AppBackgroundStyle style,
    String label,
    LinearGradient gradient,
  ) {
    final isSelected = ThemeService.instance.bgStyle == style;
    return GestureDetector(
      onTap: () {
        ThemeService.instance.setBackgroundStyle(style);
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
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
                gradient: gradient,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.5),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: isSelected
                  ? Icon(
                      Icons.check,
                      size: 14,
                      color: ThemeService.instance.isDarkBackground
                          ? Colors.white
                          : AppColors.fg,
                    )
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

class _ProfileIdentityCard extends StatelessWidget {
  final UserModel? user;
  final String notSignedInLabel;
  final String signInHint;
  final String Function(Object id) userIdBuilder;
  final VoidCallback onPickAvatar;
  final VoidCallback onEditUsername;

  const _ProfileIdentityCard({
    required this.user,
    required this.notSignedInLabel,
    required this.signInHint,
    required this.userIdBuilder,
    required this.onPickAvatar,
    required this.onEditUsername,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        GestureDetector(
          onTap: onPickAvatar,
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: user?.avatarColor ?? AppColors.accent,
              gradient: user == null
                  ? LinearGradient(
                      colors: [AppColors.accent, AppColors.accentPurple],
                    )
                  : null,
            ),
            alignment: Alignment.center,
            child: Text(
              user?.initial ?? '?',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 30,
              ),
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                onTap: onEditUsername,
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        user?.username ?? notSignedInLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppColors.fg,
                        ),
                      ),
                    ),
                    if (user != null) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.edit, size: 14, color: AppColors.muted),
                    ],
                  ],
                ),
              ),
              Text(
                user?.email ?? signInHint,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, color: AppColors.muted),
              ),
              if (user != null)
                Text(
                  userIdBuilder(user!.id),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: AppColors.muted),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AppearanceGroupLabel extends StatelessWidget {
  final String label;

  const _AppearanceGroupLabel({required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 5,
          height: 5,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.accent.withValues(alpha: 0.72),
          ),
        ),
        const SizedBox(width: 7),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: AppColors.fg.withValues(alpha: 0.68),
          ),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final Color? accentColor;
  final IconData? icon;

  const _Section({
    required this.title,
    required this.children,
    this.accentColor,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final accent = accentColor ?? AppColors.accent;
    return GlassContainer(
      margin: const EdgeInsets.only(bottom: 0),
      borderRadius: 24,
      color: accent.withValues(alpha: 0.075),
      customBorder: Border.all(color: accent.withValues(alpha: 0.22)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(
              children: [
                if (icon != null) ...[
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accent.withValues(alpha: 0.12),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.48),
                      ),
                    ),
                    child: Icon(icon, size: 14, color: accent),
                  ),
                  const SizedBox(width: 8),
                ],
                Text(
                  title.toUpperCase(),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: accent.withValues(alpha: 0.86),
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Column(children: children),
          ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }
}

class _ValueRow extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;

  const _ValueRow({
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.42),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.54)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.fg,
                  ),
                ),
              ),
              Text(
                value,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.accent.withValues(alpha: 0.78),
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.chevron_right_rounded,
                size: 19,
                color: AppColors.accent.withValues(alpha: 0.62),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LockScreenPrivacyOption extends StatelessWidget {
  final String label;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _LockScreenPrivacyOption({
    required this.label,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.accent.withValues(alpha: 0.13)
              : Colors.white.withValues(alpha: 0.78),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected
                ? AppColors.accent.withValues(alpha: 0.42)
                : AppColors.border.withValues(alpha: 0.45),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: AppColors.fg,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              Icon(
                Icons.check_circle_rounded,
                color: AppColors.accent,
                size: 21,
              ),
          ],
        ),
      ),
    );
  }
}

class _LanguageOption extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _LanguageOption({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.accent.withValues(alpha: 0.12)
              : Colors.white.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? AppColors.accent.withValues(alpha: 0.5)
                : AppColors.border.withValues(alpha: 0.4),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected ? AppColors.accent : AppColors.fg,
                ),
              ),
            ),
            if (selected)
              Icon(
                Icons.check_circle_rounded,
                size: 20,
                color: AppColors.accent,
              ),
          ],
        ),
      ),
    );
  }
}

class _ArrowRow extends StatelessWidget {
  final String label;
  final Color? labelColor;
  final VoidCallback? onTap;

  const _ArrowRow({required this.label, this.labelColor, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.42),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.54)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: labelColor ?? AppColors.fg,
                  ),
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 19,
                color: labelColor ?? AppColors.accent.withValues(alpha: 0.62),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AuthModeButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _AuthModeButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: selected ? Colors.white : AppColors.muted,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _SubscriptionCard extends StatelessWidget {
  final SubscriptionStatus status;
  final VoidCallback onUpgrade;

  const _SubscriptionCard({required this.status, required this.onUpgrade});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isPremium = status.isPremium;
    final accent = AppColors.accent;

    return GlassContainer(
      borderRadius: 24,
      color: accent.withValues(alpha: 0.085),
      customBorder: Border.all(color: accent.withValues(alpha: 0.24)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.48),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isPremium ? Icons.workspace_premium : Icons.flash_on,
                        size: 14,
                        color: accent,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        isPremium ? l10n.memberPremiumActive : l10n.memberFree,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                if (!isPremium)
                  TextButton(
                    onPressed: onUpgrade,
                    style: TextButton.styleFrom(
                      backgroundColor: accent.withValues(alpha: 0.13),
                      foregroundColor: accent,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    child: Text(
                      l10n.upgradeToPremium,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  isPremium ? Icons.mic : Icons.mic_none_outlined,
                  size: 16,
                  color: accent.withValues(alpha: 0.72),
                ),
                const SizedBox(width: 6),
                Text(
                  isPremium
                      ? l10n.memberPremiumDesc
                      : l10n.memberFreeDesc('${status.monthlyLimit}'),
                  style: const TextStyle(fontSize: 13, color: AppColors.muted),
                ),
              ],
            ),
            if (!isPremium) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.calendar_today_outlined,
                    size: 14,
                    color: AppColors.muted.withValues(alpha: 0.6),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    l10n.remainingQuota(
                      '${status.monthCount}',
                      '${status.monthlyLimit}',
                    ),
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.muted.withValues(alpha: 0.6),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: status.monthCount / status.monthlyLimit,
                  backgroundColor: AppColors.muted.withValues(alpha: 0.15),
                  valueColor: AlwaysStoppedAnimation(
                    status.remainingFree == 0 ? AppColors.accentRed : accent,
                  ),
                  minHeight: 4,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
