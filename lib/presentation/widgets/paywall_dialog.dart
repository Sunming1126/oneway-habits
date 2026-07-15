import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/locale/l10n_extension.dart';
import '../../data/services/quota_service.dart';
import '../../data/services/session_service.dart';
import '../../data/services/subscription_manager.dart';
import 'app_toast.dart';

enum PaywallEntryReason { quotaExceeded, manualUpgrade }

class PaywallDialog extends StatefulWidget {
  final SubscriptionManager subscriptionManager;
  final SubscriptionStatus currentStatus;
  final PaywallEntryReason entryReason;

  const PaywallDialog({
    super.key,
    required this.subscriptionManager,
    required this.currentStatus,
    this.entryReason = PaywallEntryReason.manualUpgrade,
  });

  static void show(
    BuildContext context,
    SubscriptionManager manager,
    SubscriptionStatus status, {
    PaywallEntryReason reason = PaywallEntryReason.manualUpgrade,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.5),
      builder: (_) => PaywallDialog(
        subscriptionManager: manager,
        currentStatus: status,
        entryReason: reason,
      ),
    );
  }

  @override
  State<PaywallDialog> createState() => _PaywallDialogState();
}

class _PaywallDialogState extends State<PaywallDialog> {
  String? _purchasingPlan;
  bool _restoring = false;
  bool _rebinding = false;
  Timer? _purchaseTimeout;
  void Function(SubscriptionEvent event)? _previousSubscriptionEventHandler;
  late final void Function(SubscriptionEvent event) _subscriptionEventHandler;

  String get _monthlyPrice => widget.subscriptionManager.getMonthlyPrice();

  String get _yearlyPrice => widget.subscriptionManager.getYearlyPrice();

  @override
  void initState() {
    super.initState();
    _previousSubscriptionEventHandler =
        widget.subscriptionManager.onSubscriptionEvent;
    _subscriptionEventHandler = (event) {
      _previousSubscriptionEventHandler?.call(event);
      _handleSubscriptionEvent(event);
    };
    widget.subscriptionManager.onSubscriptionEvent = _subscriptionEventHandler;
  }

  @override
  void dispose() {
    _purchaseTimeout?.cancel();
    if (widget.subscriptionManager.onSubscriptionEvent ==
        _subscriptionEventHandler) {
      widget.subscriptionManager.onSubscriptionEvent =
          _previousSubscriptionEventHandler;
    }
    super.dispose();
  }

  Future<void> _subscribe(String plan) async {
    if (_busy) return;
    setState(() {
      _purchasingPlan = plan;
    });

    final started = plan == 'monthly'
        ? await widget.subscriptionManager.subscribeMonthly()
        : await widget.subscriptionManager.subscribeYearly();

    if (!mounted) return;
    if (!started) {
      setState(() {
        _purchasingPlan = null;
      });
      showAppToast(
        context,
        message: context.l10n.purchaseFailedRetry,
        icon: Icons.error_outline_rounded,
        accent: AppColors.accentRed,
      );
      return;
    }

    _startPurchaseTimeout(
      duration: const Duration(seconds: 18),
      timeoutMessage: context.l10n.purchaseFailedRetry,
    );
  }

  Future<void> _restorePurchases() async {
    if (_busy) return;
    if (!SessionService.instance.isLoggedIn) return;

    setState(() => _restoring = true);
    _startPurchaseTimeout(
      duration: const Duration(seconds: 90),
      timeoutMessage: context.l10n.restoreNotFound,
    );
    await widget.subscriptionManager.restorePurchases();
  }

  void _startPurchaseTimeout({
    Duration duration = const Duration(seconds: 90),
    String? timeoutMessage,
  }) {
    _purchaseTimeout?.cancel();
    _purchaseTimeout = Timer(duration, () {
      if (!mounted) return;
      setState(() {
        _purchasingPlan = null;
        _restoring = false;
      });
      if (timeoutMessage == null) return;
      showAppToast(
        context,
        message: timeoutMessage,
        icon: Icons.error_outline_rounded,
        accent: AppColors.accentRed,
      );
    });
  }

  void _handleSubscriptionEvent(SubscriptionEvent event) {
    if (!mounted) return;

    switch (event.type) {
      case SubscriptionEventType.purchaseStarted:
      case SubscriptionEventType.purchasePending:
      case SubscriptionEventType.restoreStarted:
        setState(() {
          _purchasingPlan = event.type == SubscriptionEventType.restoreStarted
              ? null
              : event.subscriptionType ?? _purchasingPlan;
          _restoring = event.type == SubscriptionEventType.restoreStarted;
        });
        break;
      case SubscriptionEventType.purchaseSucceeded:
      case SubscriptionEventType.purchaseRestored:
        _purchaseTimeout?.cancel();
        setState(() {
          _purchasingPlan = null;
          _restoring = false;
        });
        showAppToast(
          context,
          message: event.type == SubscriptionEventType.purchaseRestored
              ? context.l10n.purchaseRestored
              : context.l10n.subscriptionActivated,
          icon: Icons.check_rounded,
          accent: AppColors.accentGreen,
        );
        Navigator.pop(context);
        break;
      case SubscriptionEventType.purchaseCancelled:
        _purchaseTimeout?.cancel();
        setState(() {
          _purchasingPlan = null;
          _restoring = false;
        });
        showAppToast(
          context,
          message: event.alreadySubscribed
              ? context.l10n.purchaseCancelledAlreadySubscribed
              : context.l10n.purchaseCancelled,
          icon: Icons.close_rounded,
          accent: AppColors.muted,
        );
        break;
      case SubscriptionEventType.purchaseFailed:
      case SubscriptionEventType.restoreNotFound:
        _purchaseTimeout?.cancel();
        setState(() {
          _purchasingPlan = null;
          _restoring = false;
        });
        // 若是「Apple 订阅已绑在别的账号」，服务端会附带一次性换绑 token：
        // 弹确认框引导用户把会员从原账号转移到当前账号，而非只弹错误 toast。
        if (QuotaService.instance.lastRebindToken != null &&
            QuotaService.instance.lastRebindToken!.isNotEmpty) {
          _showRebindConfirm();
          return;
        }
        showAppToast(
          context,
          message: event.type == SubscriptionEventType.restoreNotFound
              ? (event.message ?? context.l10n.restoreNotFound)
              : (event.message ?? context.l10n.purchaseFailedRetry),
          icon: Icons.error_outline_rounded,
          accent: AppColors.accentRed,
        );
        break;
    }
  }

  Future<void> _showRebindConfirm() async {
    final hint = QuotaService.instance.lastBoundAccountIdHint;
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.rebindDialogTitle),
        content: Text(l10n.rebindDialogBody(hint ?? '')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.rebindConfirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _performRebind();
  }

  Future<void> _performRebind() async {
    final token = QuotaService.instance.lastRebindToken;
    if (token == null || token.isEmpty) return;
    setState(() => _rebinding = true);
    final ok = await QuotaService.instance.rebindSubscription(token);
    if (!mounted) return;
    setState(() => _rebinding = false);
    if (ok) {
      widget.subscriptionManager.onSubscriptionChanged?.call(true, null);
      showAppToast(
        context,
        message: context.l10n.rebindSuccess,
        icon: Icons.check_rounded,
        accent: AppColors.accentGreen,
      );
      Navigator.pop(context);
    } else {
      showAppToast(
        context,
        message:
            QuotaService.instance.lastSubscriptionErrorMessage ??
            context.l10n.rebindFailed,
        icon: Icons.error_outline_rounded,
        accent: AppColors.accentRed,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final status = widget.currentStatus;
    final quotaExceeded =
        widget.entryReason == PaywallEntryReason.quotaExceeded;
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFFF5F2FA),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag handle
              Container(
                width: 36,
                height: 5,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(height: 20),

              // Header
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [AppColors.accent, AppColors.accentPurple],
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  Icons.workspace_premium_rounded,
                  color: Colors.white,
                  size: 28,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                quotaExceeded ? l10n.paywallQuotaTitle : l10n.upgradeToPremium,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppColors.fg,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                quotaExceeded
                    ? l10n.paywallQuotaBody('${status.monthlyLimit}')
                    : l10n.paywallUpgradeBody,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.muted,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 20),

              // Yearly plan (highlighted)
              GestureDetector(
                onTap: _busy ? null : () => _subscribe('yearly'),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF5E5CE6), Color(0xFF7B5CF0)],
                    ),
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.accent.withValues(alpha: 0.3),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.star_rounded,
                        color: Colors.amber,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  l10n.yearlyPlan,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    l10n.bestValue,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _yearlyPrice,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                            Text(
                              l10n.yearlyBillingNote,
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.white.withValues(alpha: 0.7),
                              ),
                            ),
                          ],
                        ),
                      ),
                      _buildArrow(plan: 'yearly', highlighted: true),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // Monthly plan
              GestureDetector(
                onTap: _busy ? null : () => _subscribe('monthly'),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.calendar_today_rounded,
                        color: AppColors.muted.withValues(alpha: 0.6),
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.monthlyPlan,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: AppColors.fg,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _monthlyPrice,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: AppColors.fg,
                              ),
                            ),
                            Text(
                              l10n.billedMonthly,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      _buildArrow(plan: 'monthly'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              if (!kIsWeb &&
                  defaultTargetPlatform == TargetPlatform.iOS &&
                  SessionService.instance.isLoggedIn &&
                  !widget.currentStatus.hasActivePremium)
                TextButton(
                  onPressed: _busy ? null : _restorePurchases,
                  child: _restoring
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
                          l10n.restorePurchases,
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),

              // Not now
              TextButton(
                onPressed: _busy ? null : () => Navigator.pop(context),
                child: Text(
                  l10n.later,
                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildArrow({required String plan, bool highlighted = false}) {
    if (_purchasingPlan == plan) {
      return SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: highlighted ? Colors.white54 : AppColors.accent,
        ),
      );
    }
    return Icon(
      Icons.chevron_right,
      color: AppColors.muted.withValues(alpha: 0.5),
      size: 20,
    );
  }

  bool get _purchasing => _purchasingPlan != null;

  // 换绑期间也禁用交互，避免重入。
  bool get _busy => _purchasing || _restoring || _rebinding;
}
