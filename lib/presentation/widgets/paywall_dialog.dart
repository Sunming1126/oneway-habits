import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/locale/locale_service.dart';
import '../../data/services/quota_service.dart';
import '../../data/services/subscription_manager.dart';
import 'app_toast.dart';

class PaywallDialog extends StatefulWidget {
  final SubscriptionManager subscriptionManager;
  final SubscriptionStatus currentStatus;

  const PaywallDialog({
    super.key,
    required this.subscriptionManager,
    required this.currentStatus,
  });

  static void show(
    BuildContext context,
    SubscriptionManager manager,
    SubscriptionStatus status,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.5),
      builder: (_) =>
          PaywallDialog(subscriptionManager: manager, currentStatus: status),
    );
  }

  @override
  State<PaywallDialog> createState() => _PaywallDialogState();
}

class _PaywallDialogState extends State<PaywallDialog> {
  bool _purchasing = false;
  String? _purchasingPlan;

  bool get isChinese => LocaleService.instance.isChinese;

  String get _monthlyPrice => widget.subscriptionManager.getMonthlyPrice();

  String get _yearlyPrice => widget.subscriptionManager.getYearlyPrice();

  Future<void> _subscribe(String plan) async {
    if (_purchasing) return;
    setState(() {
      _purchasing = true;
      _purchasingPlan = plan;
    });

    bool ok;
    if (plan == 'monthly') {
      ok = await widget.subscriptionManager.subscribeMonthly();
    } else {
      ok = await widget.subscriptionManager.subscribeYearly();
    }

    if (!mounted) return;
    if (ok) {
      showAppToast(
        context,
        message: isChinese ? '订阅成功！' : 'Subscription activated!',
        icon: Icons.check_rounded,
        accent: AppColors.accentGreen,
      );
      Navigator.pop(context);
    } else {
      setState(() {
        _purchasing = false;
        _purchasingPlan = null;
      });
      showAppToast(
        context,
        message: isChinese ? '订阅失败，请稍后重试' : 'Purchase failed, please try again',
        icon: Icons.error_outline_rounded,
        accent: AppColors.accentRed,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = widget.currentStatus;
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
                isChinese ? '今日免费次数已用完' : 'Daily Free Quota Reached',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppColors.fg,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                isChinese
                    ? '免费用户每月 ${status.monthlyLimit} 条语音记录\n订阅解锁无限语音记录'
                    : 'Free plan: ${status.monthlyLimit} voice records per month\nSubscribe for unlimited access',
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
                onTap: _purchasing ? null : () => _subscribe('yearly'),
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
                                  isChinese ? '年度订阅' : 'Yearly',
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
                                    isChinese ? '推荐' : 'Best Value',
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
                              isChinese
                                  ? '约 \$4.17/月，折合 \$49.9/年'
                                  : '~\$4.17/mo, billed \$49.9/yr',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.white.withValues(alpha: 0.7),
                              ),
                            ),
                          ],
                        ),
                      ),
                      _buildArrow(),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // Monthly plan
              GestureDetector(
                onTap: _purchasing ? null : () => _subscribe('monthly'),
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
                              isChinese ? '月度订阅' : 'Monthly',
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
                              isChinese ? '每月自动续费' : 'Billed monthly',
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      _buildArrow(),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Not now
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  isChinese ? '稍后再说' : 'Not now',
                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildArrow() {
    if (_purchasing) {
      return const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white54),
      );
    }
    return Icon(
      Icons.chevron_right,
      color: AppColors.muted.withValues(alpha: 0.5),
      size: 20,
    );
  }
}
