import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../l10n/app_localizations.dart';
import '../../core/constants/app_colors.dart';

class GuideOverlay {
  static const _prefsKey = 'has_shown_app_guide_v2';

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
  static const int _totalSteps = 6;
  static const double _navHorizontalMargin = 16;
  static const double _navBarHeight = 64;
  static const double _navMicGap = 12;
  static const double _micSize = 64;
  static const double _addButtonSize = 58;
  static const double _addScreenMargin = 16;
  static const double _addBottomNavClearance = 88;
  static const String _addPrefKeyX = 'shared_quick_action_x_ratio_v1';
  static const String _addPrefKeyY = 'shared_quick_action_y_ratio_v1';

  int _step = 0;
  double? _savedAddXRatio;
  double? _savedAddYRatio;

  @override
  void initState() {
    super.initState();
    _loadAddButtonPosition();
  }

  Future<void> _loadAddButtonPosition() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _savedAddXRatio = prefs.getDouble(_addPrefKeyX);
      _savedAddYRatio = prefs.getDouble(_addPrefKeyY);
    });
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final width = mq.size.width;
    final height = mq.size.height;
    final bottomPadding = mq.padding.bottom;
    final l10n = AppLocalizations.of(context);

    Rect? holeRect;
    bool isCircle = false;
    String title = '';
    String description = '';
    Alignment bubbleAlignment = Alignment.center;
    double bubbleOffsetFromTarget = 20.0;

    final bottomNavTop = height - bottomPadding - 10 - _navBarHeight;
    final navWidth = width - _navHorizontalMargin * 2 - _navMicGap - _micSize;
    final itemWidth = navWidth / 4;

    switch (_step) {
      case 0:
        title = l10n.guideStep0Title;
        description = l10n.guideStep0Desc;
        holeRect = _navItemRect(0, itemWidth, bottomNavTop);
        bubbleAlignment = Alignment.topCenter;
        break;
      case 1:
        title = l10n.guideStep1Title;
        description = l10n.guideStep1Desc;
        holeRect = _navItemRect(1, itemWidth, bottomNavTop);
        bubbleAlignment = Alignment.topCenter;
        break;
      case 2:
        title = l10n.guideStep2Title;
        description = l10n.guideStep2Desc;
        holeRect = _navItemRect(2, itemWidth, bottomNavTop);
        bubbleAlignment = Alignment.topCenter;
        break;
      case 3:
        title = l10n.guideStep3Title;
        description = l10n.guideStep3Desc;
        holeRect = _navItemRect(3, itemWidth, bottomNavTop);
        bubbleAlignment = Alignment.topCenter;
        break;
      case 4:
        title = l10n.guideStep4Title;
        description = l10n.guideStep4Desc;
        holeRect = Rect.fromLTWH(
          width - _navHorizontalMargin - _micSize,
          bottomNavTop,
          _micSize,
          _micSize,
        );
        isCircle = true;
        bubbleAlignment = Alignment.topCenter;
        break;
      case 5:
        title = l10n.guideStep5Title;
        description = l10n.guideStep5Desc;
        holeRect = _addButtonRect(mq);
        isCircle = true;
        bubbleAlignment = Alignment.topCenter;
        bubbleOffsetFromTarget = 16.0;
        break;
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
          if (_step == 5 && holeRect != null) _buildAddButtonPreview(holeRect),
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
    if (_step < _totalSteps - 1) {
      setState(() {
        _step++;
      });
    } else {
      widget.onDismiss();
    }
  }

  Rect _navItemRect(int index, double itemWidth, double top) {
    return Rect.fromLTWH(
      _navHorizontalMargin + index * itemWidth + 4,
      top + 4,
      itemWidth - 8,
      _navBarHeight - 8,
    );
  }

  Rect _addButtonRect(MediaQueryData media) {
    final maxX = media.size.width - _addScreenMargin - _addButtonSize;
    final maxY =
        media.size.height -
        media.padding.bottom -
        _addBottomNavClearance -
        _addButtonSize;
    final bounds = Rect.fromLTRB(
      _addScreenMargin,
      media.padding.top + _addScreenMargin,
      maxX.clamp(_addScreenMargin, media.size.width).toDouble(),
      maxY
          .clamp(media.padding.top + _addScreenMargin, media.size.height)
          .toDouble(),
    );
    final savedX = _savedAddXRatio;
    final savedY = _savedAddYRatio;
    final x = savedX == null
        ? bounds.right
        : bounds.left + (bounds.right - bounds.left) * savedX.clamp(0.0, 1.0);
    final y = savedY == null
        ? bounds.bottom
        : bounds.top + (bounds.bottom - bounds.top) * savedY.clamp(0.0, 1.0);
    return Rect.fromLTWH(x, y, _addButtonSize, _addButtonSize);
  }

  Widget _buildAddButtonPreview(Rect rect) {
    return Positioned(
      left: rect.left,
      top: rect.top,
      width: rect.width,
      height: rect.height,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: 0.92),
            border: Border.all(color: Colors.white.withValues(alpha: 0.86)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.14),
                blurRadius: 22,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Icon(Icons.add_rounded, color: AppColors.fg, size: 34),
        ),
      ),
    );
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
                        '${_step + 1}/$_totalSteps',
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
                    value: (_step + 1) / _totalSteps,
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
                        _step == _totalSteps - 1
                            ? l10n.guideStart
                            : l10n.guideNext,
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
        return Icons.local_fire_department_rounded;
      case 2:
        return Icons.auto_stories_rounded;
      case 3:
        return Icons.person_outline_rounded;
      case 4:
        return Icons.mic_rounded;
      case 5:
        return Icons.add_rounded;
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
