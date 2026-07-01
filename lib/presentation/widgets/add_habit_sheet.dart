import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';
import '../../core/constants/app_colors.dart';
import '../../data/models/habit_model.dart';
import 'app_toast.dart';
import 'glass_datetime_picker_sheet.dart';
import 'sheet_surface.dart';

class AddHabitSheet extends StatefulWidget {
  final HabitModel? existing;

  const AddHabitSheet({super.key, this.existing});

  static Future<HabitModel?> show(
    BuildContext context, {
    HabitModel? existing,
  }) {
    return showModalBottomSheet<HabitModel>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.22),
      builder: (_) => AddHabitSheet(existing: existing),
    );
  }

  @override
  State<AddHabitSheet> createState() => _AddHabitSheetState();
}

class _AddHabitSheetState extends State<AddHabitSheet> {
  late HabitType _type;
  late TextEditingController _titleCtrl;
  late TextEditingController _unitCtrl;
  late TextEditingController _targetCtrl;
  late TextEditingController _notesCtrl;
  late String _emoji;
  late int _colorValue;
  late String _timeSlot;
  late RepeatType _repeatType;
  DateTime? _deadline;
  int? _reminderHour;
  int? _reminderMinute;

  static const _emojis = [
    '⭐',
    '🔥',
    '💧',
    '🏃',
    '📚',
    '🎯',
    '💊',
    '🍳',
    '🍃',
    '💪',
    '🛏',
    '🎵',
    '✏️',
    '🌱',
    '🚴',
    '☀️',
    '🏠',
    '🍎',
    '📝',
    '💡',
    '😊',
    '🎨',
    '🐕',
    '⚽',
  ];

  static const _colors = [
    0xFF5E5CE6,
    0xFF34C759,
    0xFFFF9F0A,
    0xFFFF453A,
    0xFF64D2FF,
    0xFFFF6B8A,
    0xFF30D158,
    0xFFBF5AF2,
    0xFFFF6B6B,
    0xFF5AC8FA,
    0xFFFFCC00,
    0xFF8B5CF6,
  ];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _type = e?.type ?? HabitType.boolean;
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _unitCtrl = TextEditingController(text: e?.unit ?? '');
    _targetCtrl = TextEditingController(
      text: e?.targetQty != null
          ? e!.targetQty!.toStringAsFixed(e.targetQty! % 1 == 0 ? 0 : 1)
          : '',
    );
    _notesCtrl = TextEditingController(text: e?.notes ?? '');
    _emoji = e?.emoji ?? '⭐';
    _colorValue = e?.colorValue ?? 0xFF5E5CE6;
    _timeSlot = e?.timeSlot ?? 'anytime';
    _repeatType = e?.repeatType ?? RepeatType.daily;
    _deadline = e?.deadline;
    _reminderHour = e?.reminderHour;
    _reminderMinute = e?.reminderMinute;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _unitCtrl.dispose();
    _targetCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _save() {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      showAppToast(
        context,
        message: '请输入习惯名称',
        icon: Icons.info_outline_rounded,
        accent: AppColors.accentOrange,
      );
      return;
    }
    final habit = HabitModel(
      id: widget.existing?.id ?? const Uuid().v4(),
      title: title,
      emoji: _emoji,
      colorValue: _colorValue,
      type: _type,
      unit: _type == HabitType.quantifiable ? _unitCtrl.text.trim() : null,
      targetQty: _type == HabitType.quantifiable
          ? double.tryParse(_targetCtrl.text.trim())
          : null,
      deadline: _deadline,
      reminderHour: _reminderHour,
      reminderMinute: _reminderMinute,
      repeatType: _repeatType,
      timeSlot: _timeSlot,
      notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      createdAt: widget.existing?.createdAt ?? DateTime.now(),
    );
    Navigator.of(context).pop(habit);
  }

  bool get _isCustomTimeSlot =>
      _timeSlot != 'morning' &&
      _timeSlot != 'afternoon' &&
      _timeSlot != 'evening' &&
      _timeSlot != 'anytime';

  Future<void> _pickCustomTimeSlot() async {
    final start = await GlassDateTimePickerSheet.pickTime(
      context,
      initialTime: const TimeOfDay(hour: 9, minute: 0),
      title: '选择开始时间',
    );
    if (start == null) return;

    final startStr =
        '${start.hour.toString().padLeft(2, '0')}:${start.minute.toString().padLeft(2, '0')}';

    if (!mounted) return;
    final hasEndTime = await _askEndTime();

    if (hasEndTime == true) {
      if (!mounted) return;
      final end = await GlassDateTimePickerSheet.pickTime(
        context,
        initialTime: TimeOfDay(
          hour: (start.hour + 1) % 24,
          minute: start.minute,
        ),
        title: '选择结束时间',
      );
      if (end != null) {
        final endStr =
            '${end.hour.toString().padLeft(2, '0')}:${end.minute.toString().padLeft(2, '0')}';
        setState(() {
          _timeSlot = '$startStr-$endStr';
        });
        return;
      }
    }

    setState(() {
      _timeSlot = startStr;
    });
  }

  Future<void> _pickDeadline() async {
    final picked = await GlassDateTimePickerSheet.pickDate(
      context,
      initialDate: _deadline ?? DateTime.now().add(const Duration(days: 30)),
      firstDate: DateTime.now(),
      lastDate: DateTime(2040),
      title: '截止时间',
    );
    if (picked != null) setState(() => _deadline = picked);
  }

  Future<void> _pickReminder() async {
    final picked = await GlassDateTimePickerSheet.pickTime(
      context,
      initialTime: _reminderHour != null
          ? TimeOfDay(hour: _reminderHour!, minute: _reminderMinute ?? 0)
          : const TimeOfDay(hour: 8, minute: 0),
      title: '提醒',
    );
    if (picked != null) {
      setState(() {
        _reminderHour = picked.hour;
        _reminderMinute = picked.minute;
      });
    }
  }

  Future<bool?> _askEndTime() {
    return showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.18),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            14,
            0,
            14,
            MediaQuery.of(ctx).padding.bottom + 12,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(30),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.78),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.62),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '打卡时间段',
                      style: TextStyle(
                        color: AppColors.fg,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '是否需要设定结束时间？',
                      style: TextStyle(color: AppColors.muted, fontSize: 14),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: _TimeChoiceButton(
                            label: '仅整点',
                            onTap: () => Navigator.of(ctx).pop(false),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _TimeChoiceButton(
                            label: '设定结束',
                            active: true,
                            onTap: () => Navigator.of(ctx).pop(true),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final maxH = MediaQuery.of(context).size.height * 0.90;
    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.only(bottom: bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH),
        child: SheetSurface(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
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
                  // Title
                  Text(
                    widget.existing == null ? '新建习惯' : '编辑习惯',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.fg,
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Type selector
                  _SectionLabel('类型'),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _TypeChip(
                        label: '完成与否',
                        icon: Icons.check_circle_outline,
                        isActive: _type == HabitType.boolean,
                        onTap: () => setState(() => _type = HabitType.boolean),
                      ),
                      const SizedBox(width: 12),
                      _TypeChip(
                        label: '可量化的',
                        icon: Icons.show_chart,
                        isActive: _type == HabitType.quantifiable,
                        onTap: () =>
                            setState(() => _type = HabitType.quantifiable),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Color + Emoji row
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _SectionLabel('颜色'),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: _colors.map((c) {
                                final isActive = c == _colorValue;
                                return GestureDetector(
                                  onTap: () => setState(() => _colorValue = c),
                                  child: Container(
                                    width: 28,
                                    height: 28,
                                    decoration: BoxDecoration(
                                      color: Color(c),
                                      shape: BoxShape.circle,
                                      border: isActive
                                          ? Border.all(
                                              color: Color(c),
                                              width: 3,
                                            )
                                          : null,
                                      boxShadow: isActive
                                          ? [
                                              BoxShadow(
                                                color: Color(
                                                  c,
                                                ).withValues(alpha: 0.5),
                                                blurRadius: 6,
                                              ),
                                            ]
                                          : null,
                                    ),
                                    child: isActive
                                        ? const Icon(
                                            Icons.check,
                                            color: Colors.white,
                                            size: 14,
                                          )
                                        : null,
                                  ),
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _SectionLabel('图标'),
                          const SizedBox(height: 8),
                          GestureDetector(
                            onTap: _showEmojiPicker,
                            child: Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                color: Color(
                                  _colorValue,
                                ).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: Color(
                                    _colorValue,
                                  ).withValues(alpha: 0.4),
                                ),
                              ),
                              child: Center(
                                child: Text(
                                  _emoji,
                                  style: const TextStyle(fontSize: 26),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Title input
                  _SectionLabel('名称'),
                  const SizedBox(height: 8),
                  _TextInput(controller: _titleCtrl, hint: '输入习惯名称'),
                  const SizedBox(height: 18),

                  // Quantifiable fields
                  if (_type == HabitType.quantifiable) ...[
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _SectionLabel('单位'),
                              const SizedBox(height: 8),
                              _TextInput(
                                controller: _unitCtrl,
                                hint: '如：km、杯、页',
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _SectionLabel('目标数量'),
                              const SizedBox(height: 8),
                              _TextInput(
                                controller: _targetCtrl,
                                hint: '如：5',
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                  ],

                  // Time slot
                  _SectionLabel('打卡时间'),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _SlotChip(
                        label: '早上',
                        icon: '🌅',
                        value: 'morning',
                        current: _timeSlot,
                        onTap: () => setState(() => _timeSlot = 'morning'),
                      ),
                      const SizedBox(width: 8),
                      _SlotChip(
                        label: '午后',
                        icon: '☀️',
                        value: 'afternoon',
                        current: _timeSlot,
                        onTap: () => setState(() => _timeSlot = 'afternoon'),
                      ),
                      const SizedBox(width: 8),
                      _SlotChip(
                        label: '晚上',
                        icon: '🌙',
                        value: 'evening',
                        current: _timeSlot,
                        onTap: () => setState(() => _timeSlot = 'evening'),
                      ),
                      const SizedBox(width: 8),
                      _SlotChip(
                        label: '随时',
                        icon: '⚡',
                        value: 'anytime',
                        current: _timeSlot,
                        onTap: () => setState(() => _timeSlot = 'anytime'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: _pickCustomTimeSlot,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: _isCustomTimeSlot
                            ? AppColors.accent.withValues(alpha: 0.08)
                            : AppColors.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: _isCustomTimeSlot
                              ? AppColors.accent.withValues(alpha: 0.35)
                              : AppColors.border,
                          width: 1.0,
                        ),
                      ),
                      child: Row(
                        children: [
                          const Text('⏱️', style: TextStyle(fontSize: 16)),
                          const SizedBox(width: 10),
                          Text(
                            _isCustomTimeSlot ? '自定义打卡时间' : '选择自定义时间段...',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _isCustomTimeSlot
                                  ? AppColors.accent
                                  : AppColors.muted,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            _isCustomTimeSlot ? _timeSlot : '去设定',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: _isCustomTimeSlot
                                  ? AppColors.accent
                                  : AppColors.muted.withValues(alpha: 0.5),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.chevron_right,
                            size: 16,
                            color: _isCustomTimeSlot
                                ? AppColors.accent
                                : AppColors.muted.withValues(alpha: 0.5),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Repeat
                  _SectionLabel('重复'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: RepeatType.values.map((r) {
                      const labels = {
                        RepeatType.daily: '每天',
                        RepeatType.weekdays: '工作日',
                        RepeatType.weekends: '周末',
                        RepeatType.none: '不重复',
                      };
                      final label = labels[r];
                      if (label == null) return const SizedBox.shrink();
                      final isActive = _repeatType == r;
                      return GestureDetector(
                        onTap: () => setState(() => _repeatType = r),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: isActive
                                ? Color(_colorValue).withValues(alpha: 0.15)
                                : AppColors.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: isActive
                                  ? Color(_colorValue).withValues(alpha: 0.5)
                                  : AppColors.border,
                            ),
                          ),
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: isActive
                                  ? Color(_colorValue)
                                  : AppColors.muted,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 18),

                  // Deadline + Reminder row
                  Row(
                    children: [
                      Expanded(
                        child: _InfoTile(
                          icon: Icons.flag_outlined,
                          label: '截止时间',
                          value: _deadline == null
                              ? '无限'
                              : '${_deadline!.month}/${_deadline!.day}/${_deadline!.year}',
                          accent: Color(_colorValue),
                          onTap: _pickDeadline,
                          onClear: _deadline != null
                              ? () => setState(() => _deadline = null)
                              : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _InfoTile(
                          icon: Icons.notifications_outlined,
                          label: '提醒',
                          value: _reminderHour == null
                              ? '关闭'
                              : '${_reminderHour.toString().padLeft(2, '0')}:${_reminderMinute.toString().padLeft(2, '0')}',
                          accent: Color(_colorValue),
                          onTap: _pickReminder,
                          onClear: _reminderHour != null
                              ? () => setState(() {
                                  _reminderHour = null;
                                  _reminderMinute = null;
                                })
                              : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Notes
                  _SectionLabel('备注'),
                  const SizedBox(height: 8),
                  _TextInput(
                    controller: _notesCtrl,
                    hint: '添加备注（可选）',
                    maxLines: 3,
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
                          colors: [
                            Color(_colorValue),
                            Color(_colorValue).withValues(alpha: 0.75),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Color(_colorValue).withValues(alpha: 0.4),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Text(
                        widget.existing == null ? '创建习惯' : '保存修改',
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
        ), // SheetSurface
      ), // ConstrainedBox
    );
  }

  void _showEmojiPicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.muted.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              '选择图标',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: _emojis
                  .map(
                    (e) => GestureDetector(
                      onTap: () {
                        setState(() => _emoji = e);
                        Navigator.pop(context);
                      },
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: e == _emoji
                              ? Color(_colorValue).withValues(alpha: 0.15)
                              : AppColors.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: e == _emoji
                              ? Border.all(
                                  color: Color(
                                    _colorValue,
                                  ).withValues(alpha: 0.5),
                                )
                              : null,
                        ),
                        child: Center(
                          child: Text(e, style: const TextStyle(fontSize: 24)),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _TypeChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isActive;
  final VoidCallback onTap;

  const _TypeChip({
    required this.label,
    required this.icon,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: isActive
                ? AppColors.accent.withValues(alpha: 0.12)
                : AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isActive
                  ? AppColors.accent.withValues(alpha: 0.5)
                  : AppColors.border,
              width: 1.5,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 24,
                color: isActive ? AppColors.accent : AppColors.muted,
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: isActive ? AppColors.accent : AppColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SlotChip extends StatelessWidget {
  final String label;
  final String icon;
  final String value;
  final String current;
  final VoidCallback onTap;

  const _SlotChip({
    required this.label,
    required this.icon,
    required this.value,
    required this.current,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isActive = current == value;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isActive
                ? AppColors.accent.withValues(alpha: 0.12)
                : AppColors.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isActive
                  ? AppColors.accent.withValues(alpha: 0.4)
                  : AppColors.border,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(icon, style: const TextStyle(fontSize: 16)),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: isActive ? AppColors.accent : AppColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color accent;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  const _InfoTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.accent,
    required this.onTap,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: accent),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(fontSize: 10, color: AppColors.muted),
                  ),
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.fg,
                    ),
                  ),
                ],
              ),
            ),
            if (onClear != null)
              GestureDetector(
                onTap: onClear,
                child: Icon(Icons.close, size: 14, color: AppColors.muted),
              ),
          ],
        ),
      ),
    );
  }
}

class _TimeChoiceButton extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _TimeChoiceButton({
    required this.label,
    required this.onTap,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: BoxDecoration(
          color: active
              ? AppColors.accentRed
              : const Color(0xFFE9E9EB).withValues(alpha: 0.88),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? Colors.white : AppColors.fg,
            fontSize: 15,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: AppColors.muted,
        letterSpacing: 0.5,
      ),
    );
  }
}

class _TextInput extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final int maxLines;
  final TextInputType keyboardType;

  const _TextInput({
    required this.controller,
    required this.hint,
    this.maxLines = 1,
    this.keyboardType = TextInputType.text,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: TextField(
        controller: controller,
        maxLines: maxLines,
        keyboardType: keyboardType,
        style: const TextStyle(fontSize: 14, color: AppColors.fg),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(color: AppColors.muted.withValues(alpha: 0.6)),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
          border: InputBorder.none,
        ),
      ),
    );
  }
}
