import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';
import '../../core/constants/app_colors.dart';
import '../../data/models/habit_model.dart';
import 'app_toast.dart';
import 'sheet_surface.dart';

class HabitCheckInSheet extends StatefulWidget {
  final HabitModel habit;
  final HabitCheckIn? existing;
  final DateTime date;

  const HabitCheckInSheet({
    super.key,
    required this.habit,
    this.existing,
    required this.date,
  });

  static Future<HabitCheckIn?> show(
    BuildContext context, {
    required HabitModel habit,
    HabitCheckIn? existing,
    required DateTime date,
  }) {
    return showModalBottomSheet<HabitCheckIn>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.22),
      builder: (_) =>
          HabitCheckInSheet(habit: habit, existing: existing, date: date),
    );
  }

  @override
  State<HabitCheckInSheet> createState() => _HabitCheckInSheetState();
}

class _HabitCheckInSheetState extends State<HabitCheckInSheet> {
  late TextEditingController _quantityCtrl;
  late TextEditingController _noteCtrl;
  bool _isCompleted = true;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _isCompleted = e?.isCompleted ?? true;
    _quantityCtrl = TextEditingController(
      text: e?.quantity != null
          ? (e!.quantity! % 1 == 0
                ? e.quantity!.toInt().toString()
                : e.quantity!.toStringAsFixed(1))
          : '',
    );
    _noteCtrl = TextEditingController(text: e?.note ?? '');
  }

  @override
  void dispose() {
    _quantityCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _save() {
    final habit = widget.habit;
    HabitCheckIn checkIn;
    if (habit.type == HabitType.quantifiable) {
      final qty = double.tryParse(_quantityCtrl.text.trim());
      if (qty == null || qty <= 0) {
        showAppToast(
          context,
          message: '请输入有效的数量',
          icon: Icons.info_outline_rounded,
          accent: AppColors.accentOrange,
        );
        return;
      }
      checkIn = HabitCheckIn(
        id: widget.existing?.id ?? const Uuid().v4(),
        habitId: habit.id,
        date: widget.date,
        isCompleted: true,
        quantity: qty,
        note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
        createdAt: widget.existing?.createdAt ?? DateTime.now(),
      );
    } else {
      checkIn = HabitCheckIn(
        id: widget.existing?.id ?? const Uuid().v4(),
        habitId: habit.id,
        date: widget.date,
        isCompleted: _isCompleted,
        note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
        createdAt: widget.existing?.createdAt ?? DateTime.now(),
      );
    }
    Navigator.of(context).pop(checkIn);
  }

  @override
  Widget build(BuildContext context) {
    final habit = widget.habit;
    final color = habit.color;
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final isEdit = widget.existing != null;

    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.only(bottom: bottom),
      child: SheetSurface(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Handle
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(top: 12, bottom: 16),
                    decoration: BoxDecoration(
                      color: AppColors.muted.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),

                // Header
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Center(
                        child: Text(
                          habit.emoji,
                          style: const TextStyle(fontSize: 24),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            habit.title,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppColors.fg,
                            ),
                          ),
                          Text(
                            _formatDate(widget.date),
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isEdit)
                      GestureDetector(
                        onTap: () => Navigator.of(context).pop(null),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.accentRed.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '撤销打卡',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.accentRed,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 24),

                if (habit.type == HabitType.boolean) ...[
                  // Completion toggle
                  _SectionLabel('完成状态'),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _StatusChip(
                        label: '✅ 已完成',
                        isActive: _isCompleted,
                        color: AppColors.accentGreen,
                        onTap: () => setState(() => _isCompleted = true),
                      ),
                      const SizedBox(width: 12),
                      _StatusChip(
                        label: '❌ 未完成',
                        isActive: !_isCompleted,
                        color: AppColors.accentRed,
                        onTap: () => setState(() => _isCompleted = false),
                      ),
                    ],
                  ),
                ] else ...[
                  // Quantity input
                  _SectionLabel(
                    '数量${habit.unit != null ? '（${habit.unit}）' : ''}',
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      GestureDetector(
                        onTap: () {
                          final v = double.tryParse(_quantityCtrl.text) ?? 0;
                          if (v > 0) {
                            _quantityCtrl.text = (v - 1).toStringAsFixed(
                              v - 1 % 1 == 0 ? 0 : 1,
                            );
                          }
                        },
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: color.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Icon(Icons.remove, color: color),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: color.withValues(alpha: 0.4),
                              width: 1.5,
                            ),
                          ),
                          child: TextField(
                            controller: _quantityCtrl,
                            textAlign: TextAlign.center,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: color,
                            ),
                            decoration: InputDecoration(
                              hintText: '0',
                              hintStyle: TextStyle(
                                color: color.withValues(alpha: 0.3),
                              ),
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 10,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      GestureDetector(
                        onTap: () {
                          final v = double.tryParse(_quantityCtrl.text) ?? 0;
                          _quantityCtrl.text = (v + 1).toInt().toString();
                        },
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: color.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Icon(Icons.add, color: color),
                        ),
                      ),
                    ],
                  ),
                  if (habit.targetQty != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      '目标：${habit.targetQty!.toStringAsFixed(habit.targetQty! % 1 == 0 ? 0 : 1)} ${habit.unit ?? ''}',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                  ],
                ],

                const SizedBox(height: 18),

                // Note
                _SectionLabel('备注（可选）'),
                const SizedBox(height: 8),
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: TextField(
                    controller: _noteCtrl,
                    maxLines: 2,
                    style: const TextStyle(fontSize: 14, color: AppColors.fg),
                    decoration: InputDecoration(
                      hintText: '今天有什么感受？',
                      hintStyle: TextStyle(
                        color: AppColors.muted.withValues(alpha: 0.5),
                      ),
                      contentPadding: const EdgeInsets.all(12),
                      border: InputBorder.none,
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Save button
                GestureDetector(
                  onTap: () {
                    HapticFeedback.mediumImpact();
                    _save();
                  },
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [color, color.withValues(alpha: 0.75)],
                      ),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: color.withValues(alpha: 0.4),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Text(
                      isEdit ? '更新打卡' : '完成打卡 🎉',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatDate(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(d.year, d.month, d.day);
    if (target == today) return '今天';
    if (target == today.subtract(const Duration(days: 1))) return '昨天';
    return '${d.month}月${d.day}日';
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppColors.muted,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String label;
  final bool isActive;
  final Color color;
  final VoidCallback onTap;

  const _StatusChip({
    required this.label,
    required this.isActive,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: isActive ? color.withValues(alpha: 0.12) : AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isActive ? color.withValues(alpha: 0.5) : AppColors.border,
              width: 1.5,
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: isActive ? color : AppColors.muted,
            ),
          ),
        ),
      ),
    );
  }
}
