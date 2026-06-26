import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../core/constants/app_colors.dart';
import '../../core/locale/l10n_extension.dart';
import '../../l10n/app_localizations.dart';

/// 单个心情的定义：emoji + 底色（淡） + 墨色（深）。
///
/// 关键克制 —— [color] 是淡色（做底），[ink] 是深色（做字/边），
/// 全为低彩度；同一时刻只有被选中的心情才会显色，其余保持中性玻璃态。
class MoodDef {
  final String emoji;
  final Color color;
  final Color ink;

  const MoodDef(this.emoji, this.color, this.ink);
}

/// 8 个心情，按「积极 → 平静 → 低落」的情绪梯度排列（排列本身即信息）。
/// 这是全局唯一的心情来源，新建 / 语音识别 / 详情页三处共用。
const moodDefs = <String, MoodDef>{
  '开心': MoodDef('😊', Color(0xFFD9A24A), Color(0xFF8A5A12)),
  '兴奋': MoodDef('🤩', Color(0xFFE07A6E), Color(0xFF9A3B2E)),
  '感恩': MoodDef('🙏', Color(0xFFC98A9A), Color(0xFF8A4258)),
  '平静': MoodDef('😌', Color(0xFF7FAE9A), Color(0xFF33614F)),
  '一般': MoodDef('😐', Color(0xFF9A95A0), Color(0xFF56525C)),
  '疲惫': MoodDef('😴', Color(0xFFA392B8), Color(0xFF5A4674)),
  '焦虑': MoodDef('😣', Color(0xFFB8924A), Color(0xFF6E5512)),
  '难过': MoodDef('😢', Color(0xFF7E93B8), Color(0xFF3A5278)),
};

/// 心情顺序（积极 → 平静 → 低落）。
const moodOrder = ['开心', '兴奋', '感恩', '平静', '一般', '疲惫', '焦虑', '难过'];

/// 中文 mood id（DB 存储用）→ 当前 locale 的显示文本。
///
/// DB / LLM 输出统一用中文 key 做 id（避免数据迁移），UI 显示通过本函数转译。
/// 未知 mood 原样返回，向后兼容。
String moodLabelFor(AppLocalizations l10n, String moodKey) {
  switch (moodKey) {
    case '开心':
      return l10n.moodHappy;
    case '兴奋':
      return l10n.moodExcited;
    case '感恩':
      return l10n.moodGrateful;
    case '平静':
      return l10n.moodCalm;
    case '一般':
      return l10n.moodMeh;
    case '疲惫':
      return l10n.moodTired;
    case '焦虑':
      return l10n.moodAnxious;
    case '难过':
      return l10n.moodSad;
    default:
      return moodKey;
  }
}

/// 心情选择网格。新建、语音识别、详情页共用同一套 UI。
///
/// [selected] 当前选中的心情（可空）。[enabled] 为 false 时禁用点击。
/// [onSelected] 选中某个心情时回调。返回值即被选心情的字符串。
class MoodPickerGrid extends StatelessWidget {
  final String? selected;
  final bool enabled;
  final ValueChanged<String> onSelected;

  const MoodPickerGrid({
    super.key,
    this.selected,
    this.enabled = true,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 4,
      mainAxisSpacing: 9,
      crossAxisSpacing: 9,
      childAspectRatio: 1.0,
      children: moodOrder.map((mood) {
        final def = moodDefs[mood]!;
        final isSelected = selected == mood;
        return _MoodCard(
          mood: mood,
          def: def,
          selected: isSelected,
          enabled: enabled,
          onTap: () => onSelected(mood),
        );
      }).toList(),
    );
  }
}

class _MoodCard extends StatefulWidget {
  final String mood;
  final MoodDef def;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  const _MoodCard({
    required this.mood,
    required this.def,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  @override
  State<_MoodCard> createState() => _MoodCardState();
}

class _MoodCardState extends State<_MoodCard> {
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.enabled ? _handleTap : null,
      child: AnimatedScale(
        scale: widget.selected ? 1.06 : 1.0,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: widget.selected
                ? widget.def.color.withValues(alpha: 0.14)
                : AppColors.bg.withValues(alpha: 0.62),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: widget.selected
                  ? widget.def.color.withValues(alpha: 0.34)
                  : Colors.transparent,
            ),
            boxShadow: widget.selected
                ? [
                    BoxShadow(
                      color: widget.def.color.withValues(alpha: 0.35),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.def.emoji,
                style: TextStyle(
                  fontSize: 24,
                  color: widget.selected
                      ? widget.def.color
                      : AppColors.muted.withValues(alpha: 0.85),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                moodLabelFor(context.l10n, widget.mood),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight:
                      widget.selected ? FontWeight.w800 : FontWeight.w600,
                  color: widget.selected ? widget.def.ink : AppColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
      // 选中时轻弹跳（flutter_animate），非选中态无附加动画
    )
        .animate(
          target: widget.selected ? 1 : 0,
        )
        .moveY(
          begin: 0,
          end: widget.selected ? -2 : 0,
          duration: 160.ms,
          curve: Curves.easeOut,
        );
  }

  void _handleTap() {
    HapticFeedback.selectionClick();
    widget.onTap();
  }
}

/// 以底部弹层形式选择心情。用于新建 / 语音识别流程。
///
/// 返回用户选中的心情字符串；点遮罩或返回则为 null（取消）。
Future<String?> showMoodPickerSheet(
  BuildContext context, {
  String? selected,
}) {
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 24,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            ctx.l10n.moodPickerTitle,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.fg,
            ),
          ),
          const SizedBox(height: 14),
          MoodPickerGrid(
            selected: selected,
            onSelected: (mood) => Navigator.pop(ctx, mood),
          ),
        ],
      ),
    ),
  );
}
