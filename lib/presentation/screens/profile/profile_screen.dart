import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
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
import '../../widgets/app_toast.dart';
import '../../widgets/glass_container.dart';
import '../../widgets/guide_overlay.dart';
import '../../widgets/google_logo_icon.dart';
import '../../widgets/paywall_dialog.dart';
import '../../widgets/sheet_surface.dart';

enum _EmailAuthMode { codeLogin, passwordLogin, register, resetPassword }

enum _AuthAction { email, code, google, apple }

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
  bool _restoringSubscription = false;
  Timer? _restoreTimeout;
  Timer? _subscriptionExpiryTimer;
  void Function(SubscriptionEvent event)? _restoreEventHandler;
  void Function(SubscriptionEvent event)? _previousSubscriptionEventHandler;

  @override
  void initState() {
    super.initState();
    _loadQuota();
    ThemeService.instance.addListener(_onThemeChanged);
    LockScreenLiveActivityService.instance.addListener(_onLockScreenChanged);
    QuotaService.instance.onStatusChanged = _onQuotaChanged;
  }

  void _onQuotaChanged(SubscriptionStatus status) {
    if (!mounted) return;
    setState(() => _quotaStatus = status);
    _scheduleSubscriptionExpiryRefresh(status);
    if (kDebugMode && status.hasActivePremium) {
      debugPrint(
        '[Profile] Premium active: subType=${status.subscriptionType}, '
        'expiry=${status.subscriptionExpiry}',
      );
    }
  }

  Future<void> _loadQuota() async {
    await QuotaService.instance.init();
    if (!mounted) return;
    final status = QuotaService.instance.status;
    setState(() => _quotaStatus = status);
    _scheduleSubscriptionExpiryRefresh(status);
  }

  void _scheduleSubscriptionExpiryRefresh(SubscriptionStatus status) {
    _subscriptionExpiryTimer?.cancel();
    if (!status.hasActivePremium) return;

    final nowSeconds = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final delaySeconds = status.subscriptionExpiry - nowSeconds + 1;
    _subscriptionExpiryTimer = Timer(
      Duration(seconds: delaySeconds.clamp(1, 24 * 60 * 60).toInt()),
      () {
        if (!mounted) return;
        final latestStatus = QuotaService.instance.status;
        setState(() => _quotaStatus = latestStatus);
        _scheduleSubscriptionExpiryRefresh(latestStatus);
        unawaited(QuotaService.instance.syncSubscriptionFromBackend());
      },
    );
  }

  @override
  void dispose() {
    _restoreTimeout?.cancel();
    _subscriptionExpiryTimer?.cancel();
    _detachRestoreHandler();
    if (QuotaService.instance.onStatusChanged == _onQuotaChanged) {
      QuotaService.instance.onStatusChanged = null;
    }
    ThemeService.instance.removeListener(_onThemeChanged);
    LockScreenLiveActivityService.instance.removeListener(_onLockScreenChanged);
    super.dispose();
  }

  void _detachRestoreHandler() {
    if (_restoreEventHandler != null &&
        SubscriptionManager.instance.onSubscriptionEvent ==
            _restoreEventHandler) {
      SubscriptionManager.instance.onSubscriptionEvent =
          _previousSubscriptionEventHandler;
    }
    _restoreEventHandler = null;
    _previousSubscriptionEventHandler = null;
  }

  Future<void> _restorePurchases() async {
    if (!SessionService.instance.isLoggedIn ||
        _quotaStatus.hasActivePremium ||
        _restoringSubscription) {
      return;
    }

    setState(() => _restoringSubscription = true);
    _restoreTimeout?.cancel();
    _restoreTimeout = Timer(const Duration(seconds: 90), () {
      if (!mounted || !_restoringSubscription) return;
      _finishRestore(message: context.l10n.restoreNotFound, success: false);
    });

    _previousSubscriptionEventHandler =
        SubscriptionManager.instance.onSubscriptionEvent;
    _restoreEventHandler = (event) {
      _previousSubscriptionEventHandler?.call(event);
      _handleRestoreEvent(event);
    };
    SubscriptionManager.instance.onSubscriptionEvent = _restoreEventHandler;

    await SubscriptionManager.instance.restorePurchases();
  }

  void _handleRestoreEvent(SubscriptionEvent event) {
    if (!mounted || !_restoringSubscription) return;

    switch (event.type) {
      case SubscriptionEventType.purchaseRestored:
      case SubscriptionEventType.purchaseSucceeded:
        _finishRestore(message: context.l10n.purchaseRestored, success: true);
      case SubscriptionEventType.restoreNotFound:
      case SubscriptionEventType.purchaseFailed:
        _finishRestore(
          message: event.message ?? context.l10n.restoreNotFound,
          success: false,
        );
      case SubscriptionEventType.purchaseCancelled:
        _finishRestore(cancelled: true);
      case SubscriptionEventType.purchaseStarted:
      case SubscriptionEventType.purchasePending:
      case SubscriptionEventType.restoreStarted:
        break;
    }
  }

  void _finishRestore({
    String? message,
    bool success = false,
    bool cancelled = false,
  }) {
    _restoreTimeout?.cancel();
    _detachRestoreHandler();
    if (!mounted) return;
    setState(() => _restoringSubscription = false);
    if (cancelled || message == null) return;
    showAppToast(
      context,
      message: message,
      icon: success ? Icons.check_rounded : Icons.error_outline_rounded,
      accent: success ? AppColors.accentGreen : AppColors.accentRed,
    );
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
                  onRestore: _restorePurchases,
                  restoring: _restoringSubscription,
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
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.22),
      builder: (ctx) =>
          _ProfileLoginSheet(onSignedIn: () => widget.onProfileUpdated?.call()),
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

class _ProfileLoginSheet extends StatefulWidget {
  final VoidCallback? onSignedIn;

  const _ProfileLoginSheet({this.onSignedIn});

  @override
  State<_ProfileLoginSheet> createState() => _ProfileLoginSheetState();
}

class _ProfileLoginSheetState extends State<_ProfileLoginSheet> {
  final _emailCtrl = TextEditingController();
  final _pwCtrl = TextEditingController();
  final _confirmPwCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _inviteCtrl = TextEditingController();

  _EmailAuthMode _mode = _EmailAuthMode.codeLogin;
  _AuthAction? _loadingAction;
  String? _error;
  String? _info;
  bool _codeSent = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;

  bool get _isRegister => _mode == _EmailAuthMode.register;
  bool get _loading => _loadingAction != null;
  bool _isLoading(_AuthAction action) => _loadingAction == action;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _pwCtrl.dispose();
    _confirmPwCtrl.dispose();
    _codeCtrl.dispose();
    _nameCtrl.dispose();
    _inviteCtrl.dispose();
    super.dispose();
  }

  bool _needsCode(_EmailAuthMode value) =>
      value == _EmailAuthMode.codeLogin ||
      value == _EmailAuthMode.register ||
      value == _EmailAuthMode.resetPassword;

  bool _needsPassword(_EmailAuthMode value) =>
      value == _EmailAuthMode.passwordLogin ||
      value == _EmailAuthMode.register ||
      value == _EmailAuthMode.resetPassword;

  bool _needsConfirmPassword(_EmailAuthMode value) =>
      value == _EmailAuthMode.register || value == _EmailAuthMode.resetPassword;

  String _codePurpose(_EmailAuthMode value) {
    return switch (value) {
      _EmailAuthMode.register => 'register',
      _EmailAuthMode.resetPassword => 'reset_password',
      _ => 'login',
    };
  }

  String _primaryLabel(BuildContext context) {
    final l10n = context.l10n;
    return switch (_mode) {
      _EmailAuthMode.codeLogin => l10n.loginWithCode,
      _EmailAuthMode.passwordLogin => l10n.signIn,
      _EmailAuthMode.register => l10n.register,
      _EmailAuthMode.resetPassword => l10n.resetPassword,
    };
  }

  String _title(BuildContext context) {
    final l10n = context.l10n;
    return switch (_mode) {
      _EmailAuthMode.register => l10n.createAccount,
      _EmailAuthMode.resetPassword => l10n.resetPassword,
      _ => l10n.welcomeBack,
    };
  }

  String _subtitle(BuildContext context) {
    final l10n = context.l10n;
    return switch (_mode) {
      _EmailAuthMode.register => l10n.joinSubtitle,
      _EmailAuthMode.resetPassword => l10n.resetPasswordSubtitle,
      _ => l10n.signInSubtitle,
    };
  }

  void _switchMode(_EmailAuthMode mode) {
    setState(() {
      _mode = mode;
      _error = null;
      _info = null;
      _codeSent = false;
    });
  }

  void _clearMessages() {
    if (_error == null && _info == null) return;
    setState(() {
      _error = null;
      _info = null;
    });
  }

  Future<void> _sendCode() async {
    final l10n = context.l10n;
    final email = _emailCtrl.text.trim();
    if (email.isEmpty) {
      setState(() => _error = l10n.fillAllFields);
      return;
    }

    setState(() {
      _loadingAction = _AuthAction.code;
      _error = null;
      _info = null;
    });

    try {
      final result = await SessionService.instance.sendEmailCode(
        email,
        purpose: _codePurpose(_mode),
      );
      if (!mounted) return;
      setState(() {
        _codeSent = true;
        _info = result.debugCode == null
            ? l10n.verificationCodeSent
            : l10n.verificationCodeSentDebug(result.debugCode!);
        _loadingAction = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loadingAction = null;
      });
    }
  }

  Future<void> _submitEmail() async {
    final l10n = context.l10n;
    final email = _emailCtrl.text.trim();
    final pw = _pwCtrl.text;
    final confirmPw = _confirmPwCtrl.text;
    final code = _codeCtrl.text.trim();

    if (email.isEmpty || (_needsPassword(_mode) && pw.isEmpty)) {
      setState(() => _error = l10n.fillAllFields);
      return;
    }
    if (_needsCode(_mode) && code.isEmpty) {
      setState(() => _error = l10n.enterVerificationCode);
      return;
    }
    if (_needsConfirmPassword(_mode) &&
        (confirmPw.isEmpty || pw != confirmPw)) {
      setState(() => _error = l10n.passwordsDoNotMatch);
      return;
    }
    if (_isRegister && _nameCtrl.text.trim().isEmpty) {
      setState(() => _error = l10n.enterUsername);
      return;
    }

    setState(() {
      _loadingAction = _AuthAction.email;
      _error = null;
      _info = null;
    });

    try {
      if (_mode == _EmailAuthMode.register) {
        await SessionService.instance.register(
          email,
          pw,
          _nameCtrl.text.trim(),
          inviteCode: _inviteCtrl.text.trim(),
          emailCode: code,
        );
      } else if (_mode == _EmailAuthMode.codeLogin) {
        await SessionService.instance.loginWithEmailCode(email, code);
      } else if (_mode == _EmailAuthMode.resetPassword) {
        await SessionService.instance.resetPassword(email, code, pw);
      } else {
        await SessionService.instance.login(email, pw);
      }

      await _restoreSubscriptionAfterSignIn();
      if (!mounted) return;
      widget.onSignedIn?.call();
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loadingAction = null;
      });
    }
  }

  Future<void> _signInWithGoogle() async {
    setState(() {
      _loadingAction = _AuthAction.google;
      _error = null;
      _info = null;
    });
    try {
      await SessionService.instance.loginWithGoogle();
      await _restoreSubscriptionAfterSignIn();
      if (!mounted) return;
      widget.onSignedIn?.call();
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loadingAction = null;
      });
    }
  }

  Future<void> _signInWithApple() async {
    setState(() {
      _loadingAction = _AuthAction.apple;
      _error = null;
      _info = null;
    });
    try {
      await SessionService.instance.loginWithApple();
      await _restoreSubscriptionAfterSignIn();
      if (!mounted) return;
      widget.onSignedIn?.call();
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loadingAction = null;
      });
    }
  }

  Future<void> _restoreSubscriptionAfterSignIn() async {
    if (!SessionService.instance.isLoggedIn) return;
    await QuotaService.instance.syncSubscriptionFromBackend();
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.88;

    return KeyboardAwareSheet(
      child: SafeArea(
        top: false,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusScope.of(context).unfocus(),
          child: SheetSurface(
            borderRadius: 30,
            padding: EdgeInsets.zero,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight),
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(22, 12, 22, 28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 38,
                        height: 5,
                        margin: const EdgeInsets.only(bottom: 20),
                        decoration: BoxDecoration(
                          color: AppColors.border,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                    Text(
                      _title(context),
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        color: AppColors.fg,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      _subtitle(context),
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.35,
                        fontWeight: FontWeight.w500,
                        color: AppColors.muted,
                      ),
                    ),
                    const SizedBox(height: 22),
                    if (_mode != _EmailAuthMode.resetPassword) ...[
                      _buildSocialButtons(context),
                      const SizedBox(height: 18),
                      _buildSectionDivider(context.l10n.signInWithEmail),
                      const SizedBox(height: 16),
                    ],
                    _buildEmailForm(context),
                    _buildFeedback(),
                    const SizedBox(height: 18),
                    _PrimaryAuthButton(
                      label: _primaryLabel(context),
                      loading: _isLoading(_AuthAction.email),
                      onPressed: _loading ? null : _submitEmail,
                    ),
                    const SizedBox(height: 10),
                    _buildAccountLinks(context),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSocialButtons(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      children: [
        _SocialAuthButton(
          label: _isRegister ? l10n.signUpWithApple : l10n.signInWithApple,
          icon: const Icon(Icons.apple_rounded, size: 24),
          loading: _isLoading(_AuthAction.apple),
          onPressed: _loading ? null : _signInWithApple,
          dark: true,
        ),
        const SizedBox(height: 10),
        _SocialAuthButton(
          label: _isRegister ? l10n.signUpWithGoogle : l10n.signInWithGoogle,
          icon: const GoogleLogoIcon(size: 20),
          loading: _isLoading(_AuthAction.google),
          onPressed: _loading ? null : _signInWithGoogle,
        ),
      ],
    );
  }

  Widget _buildSectionDivider(String label) {
    return Row(
      children: [
        const Expanded(child: Divider(color: Color(0x1F2A2528), height: 1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            label,
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const Expanded(child: Divider(color: Color(0x1F2A2528), height: 1)),
      ],
    );
  }

  Widget _buildEmailForm(BuildContext context) {
    final l10n = context.l10n;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      child: Column(
        key: ValueKey(_mode),
        children: [
          if (_mode == _EmailAuthMode.codeLogin ||
              _mode == _EmailAuthMode.passwordLogin) ...[
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: const Color(0xFFF1EDF5),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _AuthModeButton(
                      label: l10n.loginWithCode,
                      selected: _mode == _EmailAuthMode.codeLogin,
                      onTap: _loading
                          ? () {}
                          : () => _switchMode(_EmailAuthMode.codeLogin),
                    ),
                  ),
                  Expanded(
                    child: _AuthModeButton(
                      label: l10n.loginWithPassword,
                      selected: _mode == _EmailAuthMode.passwordLogin,
                      onTap: _loading
                          ? () {}
                          : () => _switchMode(_EmailAuthMode.passwordLogin),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          if (_isRegister) ...[
            _AuthTextField(
              controller: _nameCtrl,
              hintText: l10n.username,
              icon: Icons.person_outline_rounded,
              enabled: !_loading,
              onChanged: (_) => _clearMessages(),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
          ],
          _AuthTextField(
            controller: _emailCtrl,
            hintText: l10n.email,
            icon: Icons.alternate_email_rounded,
            enabled: !_loading,
            keyboardType: TextInputType.emailAddress,
            onChanged: (_) => _clearMessages(),
            textInputAction: TextInputAction.next,
          ),
          if (_needsCode(_mode)) ...[
            const SizedBox(height: 12),
            _AuthTextField(
              controller: _codeCtrl,
              hintText: l10n.verificationCode,
              icon: Icons.pin_outlined,
              enabled: !_loading,
              keyboardType: TextInputType.number,
              onChanged: (_) => _clearMessages(),
              textInputAction: TextInputAction.next,
              suffix: _InlineActionButton(
                label: _codeSent
                    ? l10n.resendVerificationCode
                    : l10n.sendVerificationCode,
                loading: _isLoading(_AuthAction.code),
                onPressed: _loading ? null : _sendCode,
              ),
            ),
          ],
          if (_needsPassword(_mode)) ...[
            const SizedBox(height: 12),
            _AuthTextField(
              controller: _pwCtrl,
              hintText: _mode == _EmailAuthMode.resetPassword
                  ? l10n.newPassword
                  : l10n.password,
              icon: Icons.lock_outline_rounded,
              enabled: !_loading,
              obscureText: _obscurePassword,
              onChanged: (_) => _clearMessages(),
              textInputAction: _needsConfirmPassword(_mode)
                  ? TextInputAction.next
                  : TextInputAction.done,
              onSubmitted: _needsConfirmPassword(_mode)
                  ? null
                  : (_) => _submitEmail(),
              suffix: IconButton(
                onPressed: _loading
                    ? null
                    : () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 20,
                ),
              ),
            ),
          ],
          if (_needsConfirmPassword(_mode)) ...[
            const SizedBox(height: 12),
            _AuthTextField(
              controller: _confirmPwCtrl,
              hintText: l10n.confirmPassword,
              icon: Icons.verified_user_outlined,
              enabled: !_loading,
              obscureText: _obscureConfirmPassword,
              onChanged: (_) => _clearMessages(),
              textInputAction: _isRegister
                  ? TextInputAction.next
                  : TextInputAction.done,
              onSubmitted: _isRegister ? null : (_) => _submitEmail(),
              suffix: IconButton(
                onPressed: _loading
                    ? null
                    : () => setState(
                        () =>
                            _obscureConfirmPassword = !_obscureConfirmPassword,
                      ),
                icon: Icon(
                  _obscureConfirmPassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 20,
                ),
              ),
            ),
          ],
          if (_isRegister) ...[
            const SizedBox(height: 12),
            _AuthTextField(
              controller: _inviteCtrl,
              hintText: l10n.inviteCode,
              icon: Icons.vpn_key_outlined,
              enabled: !_loading,
              onChanged: (_) => _clearMessages(),
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submitEmail(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFeedback() {
    final message = _error ?? _info;
    if (message == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: _AuthMessage(message: message, isError: _error != null),
    );
  }

  Widget _buildAccountLinks(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      children: [
        if (_mode != _EmailAuthMode.resetPassword)
          TextButton(
            onPressed: _loading
                ? null
                : () => _switchMode(
                    _isRegister
                        ? _EmailAuthMode.codeLogin
                        : _EmailAuthMode.register,
                  ),
            child: Text(
              _isRegister
                  ? l10n.alreadyHaveAccountSignIn
                  : l10n.noAccountSignUp,
              style: TextStyle(
                color: AppColors.accent,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        TextButton(
          onPressed: _loading
              ? null
              : () => _switchMode(
                  _mode == _EmailAuthMode.resetPassword
                      ? _EmailAuthMode.codeLogin
                      : _EmailAuthMode.resetPassword,
                ),
          child: Text(
            _mode == _EmailAuthMode.resetPassword
                ? l10n.backToSignIn
                : l10n.forgotPassword,
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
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

class _AuthTextField extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;
  final IconData icon;
  final bool enabled;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool obscureText;
  final Widget? suffix;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  const _AuthTextField({
    required this.controller,
    required this.hintText,
    required this.icon,
    this.enabled = true,
    this.keyboardType,
    this.textInputAction,
    this.obscureText = false,
    this.suffix,
    this.onChanged,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      enabled: enabled,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      obscureText: obscureText,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: AppColors.fg,
      ),
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: const TextStyle(
          color: AppColors.muted,
          fontSize: 15,
          fontWeight: FontWeight.w500,
        ),
        prefixIcon: Icon(icon, size: 20, color: AppColors.muted),
        suffixIcon: suffix,
        suffixIconConstraints: const BoxConstraints(
          minWidth: 44,
          minHeight: 44,
        ),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.86),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: Colors.black.withValues(alpha: 0.04)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: Colors.black.withValues(alpha: 0.04)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: AppColors.accent, width: 1.4),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: Colors.black.withValues(alpha: 0.03)),
        ),
      ),
    );
  }
}

class _InlineActionButton extends StatelessWidget {
  final String label;
  final bool loading;
  final VoidCallback? onPressed;

  const _InlineActionButton({
    required this.label,
    required this.loading,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 36),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          foregroundColor: AppColors.accent,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
        ),
        child: loading
            ? SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.accent,
                ),
              )
            : Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
      ),
    );
  }
}

class _PrimaryAuthButton extends StatelessWidget {
  final String label;
  final bool loading;
  final VoidCallback? onPressed;

  const _PrimaryAuthButton({
    required this.label,
    required this.loading,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 54,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.accent,
          disabledBackgroundColor: AppColors.accent.withValues(alpha: 0.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        child: loading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation(Colors.white),
                ),
              )
            : Text(
                label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
      ),
    );
  }
}

class _SocialAuthButton extends StatelessWidget {
  final String label;
  final Widget icon;
  final bool loading;
  final VoidCallback? onPressed;
  final bool dark;

  const _SocialAuthButton({
    required this.label,
    required this.icon,
    required this.loading,
    required this.onPressed,
    this.dark = false,
  });

  @override
  Widget build(BuildContext context) {
    final foreground = dark ? Colors.white : AppColors.fg;
    return SizedBox(
      height: 54,
      width: double.infinity,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          backgroundColor: dark ? const Color(0xFF121214) : Colors.white,
          foregroundColor: foreground,
          disabledForegroundColor: foreground.withValues(alpha: 0.55),
          side: BorderSide(color: Colors.black.withValues(alpha: 0.08)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (loading)
              SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: dark ? Colors.white : AppColors.accent,
                ),
              )
            else
              IconTheme(
                data: IconThemeData(color: foreground),
                child: icon,
              ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: foreground,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AuthMessage extends StatelessWidget {
  final String message;
  final bool isError;

  const _AuthMessage({required this.message, required this.isError});

  @override
  Widget build(BuildContext context) {
    final color = isError ? AppColors.accentRed : AppColors.accentGreen;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isError ? Icons.error_outline_rounded : Icons.check_circle_rounded,
            color: color,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: color,
                fontSize: 13,
                height: 1.35,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SubscriptionCard extends StatelessWidget {
  final SubscriptionStatus status;
  final VoidCallback onUpgrade;
  final VoidCallback? onRestore;
  final bool restoring;

  const _SubscriptionCard({
    required this.status,
    required this.onUpgrade,
    this.onRestore,
    this.restoring = false,
  });

  String _formatExpiry(int seconds) {
    final date = DateTime.fromMillisecondsSinceEpoch(seconds * 1000).toLocal();
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '${date.year}/$month/$day $hour:$minute';
  }

  Future<void> _launchUrl(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Widget _subscriptionActionChip({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
    Color? color,
    bool enabled = true,
  }) {
    final c = color ?? AppColors.accent;
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: c.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!enabled)
                SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(strokeWidth: 2, color: c),
                )
              else
                Icon(icon, size: 15, color: c),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: c,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isPremium = status.hasActivePremium;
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
                Flexible(
                  child: Text(
                    isPremium
                        ? (status.subscriptionExpiry > 0
                              ? '${l10n.memberPremiumDesc}  ·  ${l10n.subscriptionExpiry(_formatExpiry(status.subscriptionExpiry))}'
                              : l10n.memberPremiumDesc)
                        : l10n.memberFreeDesc('${status.monthlyLimit}'),
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.muted,
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ),
              ],
            ),
            if (isPremium) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _subscriptionActionChip(
                    label: l10n.manageSubscription,
                    icon: Icons.manage_accounts_outlined,
                    onTap: () => _launchUrl(
                      'https://apps.apple.com/account/subscriptions',
                    ),
                  ),
                  _subscriptionActionChip(
                    label: l10n.requestRefund,
                    icon: Icons.receipt_long_outlined,
                    color: AppColors.muted,
                    onTap: () => _launchUrl('https://reportaproblem.apple.com'),
                  ),
                ],
              ),
            ],
            if (!isPremium) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    SessionService.instance.isLoggedIn
                        ? Icons.calendar_today_outlined
                        : Icons.lock_outline_rounded,
                    size: 14,
                    color: AppColors.muted.withValues(alpha: 0.6),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    SessionService.instance.isLoggedIn
                        ? l10n.remainingQuota(
                            '${status.monthCount}',
                            '${status.monthlyLimit}',
                          )
                        : l10n.memberLoginPrompt('${status.monthlyLimit}'),
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.muted.withValues(alpha: 0.6),
                    ),
                  ),
                ],
              ),
              if (SessionService.instance.isLoggedIn) ...[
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
                if (!kIsWeb &&
                    defaultTargetPlatform == TargetPlatform.iOS &&
                    onRestore != null) ...[
                  const SizedBox(height: 10),
                  _subscriptionActionChip(
                    label: l10n.restorePurchases,
                    icon: Icons.restore_rounded,
                    color: AppColors.muted,
                    enabled: !restoring,
                    onTap: onRestore!,
                  ),
                ],
              ],
            ],
          ],
        ),
      ),
    );
  }
}
