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
    final l10n = AppLocalizations.of(context)!;

    // 确定当前高亮镂空区域和气泡文本
    // 步骤说明：
    // 0: 今日 (Today)
    // 1: 习惯 (Habits)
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
      // 步骤 0：今日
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
      // 步骤 1：习惯/统计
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
                  color: Colors.black.withValues(alpha: 0.82),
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
    final l10n = AppLocalizations.of(context)!;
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
      child: Container(
        width: bubbleWidth,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFF1E1E24),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: 0.1), width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.5),
              blurRadius: 24,
              offset: const Offset(0, 10),
            )
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.accent.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${_step + 1} / 4',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColors.accent,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              description,
              style: TextStyle(
                fontSize: 14,
                color: Colors.white.withValues(alpha: 0.85),
                height: 1.5,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed: widget.onDismiss,
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white.withValues(alpha: 0.4),
                  ),
                  child: Text(l10n.guideSkip),
                ),
                ElevatedButton(
                  onPressed: _nextStep,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                  ),
                  child: Text(_step == 3 ? l10n.guideStart : l10n.guideNext),
                ),
              ],
            ),
          ],
        ),
      ),
    );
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
    final backgroundPath = Path()..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    final holePath = Path();

    if (isCircle) {
      final radius = holeRect!.width / 2;
      holePath.addOval(Rect.fromCircle(center: holeRect!.center, radius: radius));
    } else {
      holePath.addRRect(RRect.fromRectAndRadius(holeRect!, const Radius.circular(16)));
    }

    final finalPath = Path.combine(PathOperation.difference, backgroundPath, holePath);
    canvas.drawPath(finalPath, paint);
  }

  @override
  bool shouldRepaint(covariant _HolePainter oldDelegate) {
    return oldDelegate.holeRect != holeRect ||
        oldDelegate.isCircle != isCircle ||
        oldDelegate.color != color;
  }
}
