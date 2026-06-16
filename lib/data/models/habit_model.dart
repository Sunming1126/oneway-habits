import 'package:flutter/material.dart';

enum HabitType { boolean, quantifiable }

enum RepeatType { none, daily, weekdays, weekends, custom }

class HabitModel {
  final String id;
  final String title;
  final String emoji;
  final int colorValue;
  final HabitType type;
  final String? unit;
  final double? targetQty;
  final DateTime? deadline;
  final int? reminderHour;
  final int? reminderMinute;
  final RepeatType repeatType;
  final String? repeatDays;
  final String? notes;
  final String timeSlot; // 'morning' | 'afternoon' | 'evening' | 'anytime'
  final int sortOrder;
  final DateTime createdAt;
  final bool isArchived;

  const HabitModel({
    required this.id,
    required this.title,
    this.emoji = '⭐',
    required this.colorValue,
    this.type = HabitType.boolean,
    this.unit,
    this.targetQty,
    this.deadline,
    this.reminderHour,
    this.reminderMinute,
    this.repeatType = RepeatType.daily,
    this.repeatDays,
    this.notes,
    this.timeSlot = 'anytime',
    this.sortOrder = 0,
    required this.createdAt,
    this.isArchived = false,
  });

  Color get color => Color(colorValue);

  bool get hasReminder => reminderHour != null && reminderMinute != null;

  String get repeatLabel {
    switch (repeatType) {
      case RepeatType.daily:
        return '每天';
      case RepeatType.weekdays:
        return '工作日';
      case RepeatType.weekends:
        return '周末';
      case RepeatType.custom:
        return '自定义';
      case RepeatType.none:
        return '不重复';
    }
  }

  String get timeSlotLabel {
    switch (timeSlot) {
      case 'morning':
        return '早上';
      case 'afternoon':
        return '午后';
      case 'evening':
        return '晚上';
      default:
        return '任意时间';
    }
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'emoji': emoji,
      'color_value': colorValue,
      'type': type.name,
      'unit': unit,
      'target_qty': targetQty,
      'deadline': deadline?.millisecondsSinceEpoch,
      'reminder_hour': reminderHour,
      'reminder_minute': reminderMinute,
      'repeat_type': repeatType.name,
      'repeat_days': repeatDays,
      'notes': notes,
      'time_slot': timeSlot,
      'sort_order': sortOrder,
      'created_at': createdAt.millisecondsSinceEpoch,
      'is_archived': isArchived ? 1 : 0,
    };
  }

  factory HabitModel.fromMap(Map<String, dynamic> m) {
    return HabitModel(
      id: m['id'] as String,
      title: m['title'] as String,
      emoji: (m['emoji'] as String?) ?? '⭐',
      colorValue: (m['color_value'] as int?) ?? 0xFF5E5CE6,
      type: HabitType.values.firstWhere(
        (t) => t.name == (m['type'] as String? ?? 'boolean'),
        orElse: () => HabitType.boolean,
      ),
      unit: m['unit'] as String?,
      targetQty: (m['target_qty'] as num?)?.toDouble(),
      deadline: m['deadline'] != null
          ? DateTime.fromMillisecondsSinceEpoch((m['deadline'] as int))
          : null,
      reminderHour: m['reminder_hour'] as int?,
      reminderMinute: m['reminder_minute'] as int?,
      repeatType: RepeatType.values.firstWhere(
        (r) => r.name == (m['repeat_type'] as String? ?? 'daily'),
        orElse: () => RepeatType.daily,
      ),
      repeatDays: m['repeat_days'] as String?,
      notes: m['notes'] as String?,
      timeSlot: (m['time_slot'] as String?) ?? 'anytime',
      sortOrder: (m['sort_order'] as int?) ?? 0,
      createdAt: DateTime.fromMillisecondsSinceEpoch((m['created_at'] as int)),
      isArchived: (m['is_archived'] as int? ?? 0) == 1,
    );
  }

  /// Returns true if this habit should appear on [date] based on repeatType.
  bool isActiveOnDate(DateTime date) {
    switch (repeatType) {
      case RepeatType.none:
        final d = DateTime(date.year, date.month, date.day);
        final c = DateTime(createdAt.year, createdAt.month, createdAt.day);
        return d == c;
      case RepeatType.daily:
        return true;
      case RepeatType.weekdays:
        return date.weekday >= 1 && date.weekday <= 5;
      case RepeatType.weekends:
        return date.weekday == 6 || date.weekday == 7;
      case RepeatType.custom:
        if (repeatDays == null || repeatDays!.isEmpty) return true;
        final days = repeatDays!
            .split(',')
            .map(int.tryParse)
            .whereType<int>()
            .toSet();
        return days.contains(date.weekday);
    }
  }

  HabitModel copyWith({
    String? title,
    String? emoji,
    int? colorValue,
    HabitType? type,
    String? unit,
    double? targetQty,
    DateTime? deadline,
    int? reminderHour,
    int? reminderMinute,
    RepeatType? repeatType,
    String? repeatDays,
    String? notes,
    String? timeSlot,
    int? sortOrder,
    bool? isArchived,
  }) {
    return HabitModel(
      id: id,
      title: title ?? this.title,
      emoji: emoji ?? this.emoji,
      colorValue: colorValue ?? this.colorValue,
      type: type ?? this.type,
      unit: unit ?? this.unit,
      targetQty: targetQty ?? this.targetQty,
      deadline: deadline ?? this.deadline,
      reminderHour: reminderHour ?? this.reminderHour,
      reminderMinute: reminderMinute ?? this.reminderMinute,
      repeatType: repeatType ?? this.repeatType,
      repeatDays: repeatDays ?? this.repeatDays,
      notes: notes ?? this.notes,
      timeSlot: timeSlot ?? this.timeSlot,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt,
      isArchived: isArchived ?? this.isArchived,
    );
  }
}

class HabitCheckIn {
  final String id;
  final String habitId;
  final DateTime date;
  final bool isCompleted;
  final double? quantity;
  final String? photoPath;
  final String? note;
  final DateTime createdAt;

  const HabitCheckIn({
    required this.id,
    required this.habitId,
    required this.date,
    this.isCompleted = true,
    this.quantity,
    this.photoPath,
    this.note,
    required this.createdAt,
  });

  DateTime get normalizedDate {
    return DateTime(date.year, date.month, date.day);
  }

  Map<String, dynamic> toMap() {
    final d = date;
    final dateNorm = DateTime(d.year, d.month, d.day);
    return {
      'id': id,
      'habit_id': habitId,
      'date': dateNorm.millisecondsSinceEpoch,
      'is_completed': isCompleted ? 1 : 0,
      'quantity': quantity,
      'photo_path': photoPath,
      'note': note,
      'created_at': createdAt.millisecondsSinceEpoch,
    };
  }

  factory HabitCheckIn.fromMap(Map<String, dynamic> m) {
    return HabitCheckIn(
      id: m['id'] as String,
      habitId: m['habit_id'] as String,
      date: DateTime.fromMillisecondsSinceEpoch(m['date'] as int),
      isCompleted: (m['is_completed'] as int? ?? 1) == 1,
      quantity: (m['quantity'] as num?)?.toDouble(),
      photoPath: m['photo_path'] as String?,
      note: m['note'] as String?,
      createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at'] as int),
    );
  }
}
