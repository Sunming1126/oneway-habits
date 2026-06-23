import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../l10n/app_localizations.dart';
import '../../core/constants/app_colors.dart';

class GuideOverlay {
  static const _prefsKey = 'has_shown_app_guide_v1';

  /// 检查是否展示过引导，如果没展示过，则在第一帧之后展示
  static Future<void> checkAndShow(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    final hasShown = prefs.getBool(_prefsKey) ?? false;
    if (!hasShown) {
      if (!context.mounted) return;
      show(context);
    }
  }

  /// 强制展示引导（比如用户手动点击使用教程时）
  static void show(BuildContext context) {
    OverlayEntry? entry;
    entry = OverlayEntry(
      builder: (context) => _GuideWidget(
        onDismiss: () async {
          entry?.remove();
          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool(_prefsKey, true);
        },
      ),
    );
    Overlay.of(context).insert(entry);
  }
}

class _GuideWidget extends StatefulWidget {
  final VoidCallback onDismiss;
  const _GuideWidget({required this.onDismiss});

  @override
  State<_GuideWidget> createState() => _GuideWidgetState();
}

class _GuideWidgetState extends State<_GuideWidget> {
  int _step = 0;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final width = mq.size.width;
    final height = mq.size.height;
    final bottomPadding = mq.padding.bottom;
    final l10n = AppLocalizations.of(context);

    // 确定当前高亮镂空区域和气泡文本
    // 步骤说明：
    // 0: 待办 (Tasks)
    // 1: 记账 (Expenses)
    // 2: 记事 (Notes)
    // 3: 我的 (Profile)

    Rect? holeRect;
    bool isCircle = false;
    String title = '';
    String description = '';
    Alignment bubbleAlignment = Alignment.center;
    double bubbleOffsetFromTarget = 20.0;

    // 悬浮导航栏总高度 62.0，底部边距 10
    const navBarHeight = 62.0;
    final bottomNavTop = height - bottomPadding - 10 - navBarHeight;
    final navWidth = width - 32.0; // 悬浮栏两边各有16的margin
    final itemWidth = navWidth / 4; // 均分4个Tab

    if (_step == 0) {
      // 步骤 0：待办
      title = l10n.guideStep0Title;
      description = l10n.guideStep0Desc;
      holeRect = Rect.fromLTWH(
        16.0 + 0 * itemWidth + 6,
        bottomNavTop + 4,
        itemWidth - 12,
        navBarHeight - 8,
      );
      bubbleAlignment = Alignment.topCenter;
    } else if (_step == 1) {
      // 步骤 1：记账
      title = l10n.guideStep1Title;
      description = l10n.guideStep1Desc;
      holeRect = Rect.fromLTWH(
        16.0 + 1 * itemWidth + 6,
        bottomNavTop + 4,
        itemWidth - 12,
        navBarHeight - 8,
      );
      bubbleAlignment = Alignment.topCenter;
    } else if (_step == 2) {
      // 步骤 2：记事
      title = l10n.guideStep2Title;
      description = l10n.guideStep2Desc;
      holeRect = Rect.fromLTWH(
        16.0 + 2 * itemWidth + 6,
        bottomNavTop + 4,
        itemWidth - 12,
        navBarHeight - 8,
      );
      bubbleAlignment = Alignment.topCenter;
    } else if (_step == 3) {
      // 步骤 3：我的/设置
      title = l10n.guideStep3Title;
      description = l10n.guideStep3Desc;
      holeRect = Rect.fromLTWH(
        16.0 + 3 * itemWidth + 6,
        bottomNavTop + 4,
        itemWidth - 12,
        navBarHeight - 8,
      );
      bubbleAlignment = Alignment.topCenter;
    }

    return Material(
      color: Colors.transparent,
      child: Stack(
        children: [
          // 蒙版层带高亮镂空
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _nextStep,
              child: CustomPaint(
                painter: _HolePainter(
                  holeRect: holeRect,
                  isCircle: isCircle,
                  color: Colors.black.withValues(alpha: 0.62),
                ),
              ),
            ),
          ),

          // 气泡展示
          if (holeRect != null)
            _buildBubble(
              context: context,
              targetRect: holeRect,
              alignment: bubbleAlignment,
              offset: bubbleOffsetFromTarget,
              title: title,
              description: description,
              width: width,
              height: height,
            ),
        ],
      ),
    );
  }

  void _nextStep() {
    if (_step < 3) {
      setState(() {
        _step++;
      });
    } else {
      widget.onDismiss();
    }
  }

  Widget _buildBubble({
    required BuildContext context,
    required Rect targetRect,
    required Alignment alignment,
    required double offset,
    required String title,
    required String description,
    required double width,
    required double height,
  }) {
    final l10n = AppLocalizations.of(context);
    // 根据对齐方式计算气泡在屏幕中的具体偏移
    double? left;
    double? right;
    double? top;
    double? bottom;

    final bubbleWidth = width * 0.85;

    if (alignment == Alignment.bottomCenter) {
      top = targetRect.bottom + offset;
      left = (width - bubbleWidth) / 2;
    } else if (alignment == Alignment.topCenter) {
      bottom = (height - targetRect.top) + offset;
      left = (width - bubbleWidth) / 2;
    } else {
      // 默认居中
      top = height / 2 - 100;
      left = (width - bubbleWidth) / 2;
    }

    return Positioned(
      left: left,
      right: right,
      top: top,
      bottom: bottom,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: Container(
            width: bubbleWidth,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.88),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.7),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.16),
                  blurRadius: 30,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: AppColors.accent.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(_stepIcon, color: AppColors.accent, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _cleanTitle(title),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppColors.fg,
                          height: 1.2,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${_step + 1}/4',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppColors.accent,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: (_step + 1) / 4,
                    minHeight: 5,
                    color: AppColors.accent,
                    backgroundColor: AppColors.accent.withValues(alpha: 0.12),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.fg.withValues(alpha: 0.72),
                    height: 1.55,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    TextButton(
                      onPressed: widget.onDismiss,
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.muted,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                      ),
                      child: Text(l10n.guideSkip),
                    ),
                    const Spacer(),
                    FilledButton(
                      onPressed: _nextStep,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.accent,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 13,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Text(
                        _step == 3 ? l10n.guideStart : l10n.guideNext,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  IconData get _stepIcon {
    switch (_step) {
      case 0:
        return Icons.check_circle_outline_rounded;
      case 1:
        return Icons.receipt_long_rounded;
      case 2:
        return Icons.auto_stories_rounded;
      case 3:
        return Icons.person_outline_rounded;
      default:
        return Icons.touch_app_rounded;
    }
  }

  String _cleanTitle(String title) {
    return title
        .replaceAll('�', '')
        .replaceAll(RegExp(r'^[\s📅📈💸✍️⚙️]+'), '')
        .trim();
  }
}

class _HolePainter extends CustomPainter {
  final Rect? holeRect;
  final bool isCircle;
  final Color color;

  _HolePainter({
    required this.holeRect,
    required this.isCircle,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;

    if (holeRect == null) {
      canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), paint);
      return;
    }

    // 通过 Path combine 来挖出高亮孔洞
    final backgroundPath = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    final holePath = Path();

    if (isCircle) {
      final radius = holeRect!.width / 2;
      holePath.addOval(
        Rect.fromCircle(center: holeRect!.center, radius: radius),
      );
    } else {
      holePath.addRRect(
        RRect.fromRectAndRadius(holeRect!, const Radius.circular(16)),
      );
    }

    final finalPath = Path.combine(
      PathOperation.difference,
      backgroundPath,
      holePath,
    );
    canvas.drawPath(finalPath, paint);
  }

  @override
  bool shouldRepaint(covariant _HolePainter oldDelegate) {
    return oldDelegate.holeRect != holeRect ||
        oldDelegate.isCircle != isCircle ||
        oldDelegate.color != color;
  }
}
