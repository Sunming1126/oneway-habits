import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';

enum TaskPriority { high, medium, low }

enum TaskStatus { pending, done }

class TaskModel {
  final String id;
  final String title;
  final DateTime? dueDate;
  final TaskPriority priority;
  TaskStatus status;
  final String userId;
  final String createdBy;
  final String? assignedTo;
  final String? groupId;
  final String? groupName;
  final Color groupColor;
  final String groupInitial;
  final bool showOnLockScreen;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<MessageModel> messages;

  TaskModel({
    required this.id,
    required this.title,
    this.dueDate,
    required this.priority,
    this.status = TaskStatus.pending,
    this.userId = '',
    required this.createdBy,
    this.assignedTo,
    this.groupId,
    this.groupName,
    this.groupColor = const Color(0xFFB85C4A),
    this.groupInitial = 'P',
    this.showOnLockScreen = true,
    required this.createdAt,
    DateTime? updatedAt,
    this.messages = const [],
  }) : updatedAt = updatedAt ?? createdAt;

  bool get isDone => status == TaskStatus.done;

  Color get priorityColor {
    switch (priority) {
      case TaskPriority.high:
        return AppColors.accentRed;
      case TaskPriority.medium:
        return AppColors.accentOrange;
      case TaskPriority.low:
        return AppColors.accentGreen;
    }
  }

  String get dueDateLabel {
    if (dueDate == null) return '';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(dueDate!.year, dueDate!.month, dueDate!.day);
    final diff = due.difference(today).inDays;
    if (diff < 0) return 'Overdue';
    if (diff == 0) {
      final h = dueDate!.hour;
      final m = dueDate!.minute.toString().padLeft(2, '0');
      final period = h >= 12 ? 'PM' : 'AM';
      final hour = h > 12 ? h - 12 : (h == 0 ? 12 : h);
      return '$hour:$m $period';
    }
    if (diff == 1) return 'Tomorrow';
    return '${dueDate!.month}/${dueDate!.day}';
  }

  bool get isOverdue {
    if (dueDate == null || isDone) return false;
    return dueDate!.isBefore(DateTime.now());
  }

  TaskModel copyWith({
    TaskStatus? status,
    String? userId,
    DateTime? updatedAt,
  }) {
    return TaskModel(
      id: id,
      title: title,
      dueDate: dueDate,
      priority: priority,
      status: status ?? this.status,
      userId: userId ?? this.userId,
      createdBy: createdBy,
      assignedTo: assignedTo,
      groupId: groupId,
      groupName: groupName,
      groupColor: groupColor,
      groupInitial: groupInitial,
      showOnLockScreen: showOnLockScreen,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      messages: messages,
    );
  }
}

class MessageModel {
  final String id;
  final String text;
  final String senderId;
  final String senderName;
  final Color senderColor;
  final bool isMe;
  final DateTime createdAt;

  MessageModel({
    required this.id,
    required this.text,
    required this.senderId,
    required this.senderName,
    required this.senderColor,
    required this.isMe,
    required this.createdAt,
  });
}
