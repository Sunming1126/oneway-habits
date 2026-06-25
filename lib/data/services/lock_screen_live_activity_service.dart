import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/locale/locale_service.dart';
import '../models/task_model.dart';

enum LockScreenPrivacyMode {
  titles,
  countOnly,
  off;

  String get storageValue => switch (this) {
    LockScreenPrivacyMode.titles => 'titles',
    LockScreenPrivacyMode.countOnly => 'countOnly',
    LockScreenPrivacyMode.off => 'off',
  };

  static LockScreenPrivacyMode fromStorage(String? value) {
    return switch (value) {
      'countOnly' => LockScreenPrivacyMode.countOnly,
      'off' => LockScreenPrivacyMode.off,
      _ => LockScreenPrivacyMode.titles,
    };
  }
}

class LockScreenLiveActivityService extends ChangeNotifier {
  LockScreenLiveActivityService._();
  static final LockScreenLiveActivityService instance =
      LockScreenLiveActivityService._();

  static const _channel = MethodChannel('com.onesay/live_activity');
  static const _privacyModeKey = 'lock_screen_live_activity_privacy_mode';

  LockScreenPrivacyMode _privacyMode = LockScreenPrivacyMode.titles;

  LockScreenPrivacyMode get privacyMode => _privacyMode;
  bool get isEnabled => _privacyMode != LockScreenPrivacyMode.off;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _privacyMode = LockScreenPrivacyMode.fromStorage(
      prefs.getString(_privacyModeKey),
    );
  }

  Future<void> setPrivacyMode(LockScreenPrivacyMode mode) async {
    if (_privacyMode == mode) return;
    _privacyMode = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_privacyModeKey, mode.storageValue);
    notifyListeners();
  }

  Future<void> syncTasks(List<TaskModel> tasks) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return;

    final visibleTasks = _visiblePendingTasks(tasks);
    if (_privacyMode == LockScreenPrivacyMode.off || visibleTasks.isEmpty) {
      await _invokeSafely('endTasksActivity');
      return;
    }

    final overdueCount = visibleTasks.where((task) => task.isOverdue).length;
    final activeTasks = visibleTasks.where((task) => !task.isOverdue).toList();

    final payload = <String, dynamic>{
      'privacyMode': _privacyMode.storageValue,
      'count': visibleTasks.length,
      'activeCount': activeTasks.length,
      'overdueCount': overdueCount,
      'urgentCount': activeTasks
          .where((task) => task.priority == TaskPriority.high)
          .length,
      'tasks': activeTasks.take(3).map(_taskPayload).toList(),
    };

    await _invokeSafely('syncTasksActivity', payload);
  }

  List<TaskModel> _visiblePendingTasks(List<TaskModel> tasks) {
    final result = tasks.where((task) {
      if (task.isDone || !task.showOnLockScreen) return false;
      return true;
    }).toList();

    result.sort((a, b) {
      final aOverdue = a.isOverdue ? 1 : 0;
      final bOverdue = b.isOverdue ? 1 : 0;
      final overdue = aOverdue.compareTo(bOverdue);
      if (overdue != 0) return overdue;
      final priority = _priorityRank(
        a.priority,
      ).compareTo(_priorityRank(b.priority));
      if (priority != 0) return priority;
      return (a.dueDate ?? a.createdAt).compareTo(b.dueDate ?? b.createdAt);
    });
    return result;
  }

  Map<String, dynamic> _taskPayload(TaskModel task) {
    return {
      'id': task.id,
      'title': task.title,
      'dueLabel': _dueLabel(task),
      'isUrgent': task.priority == TaskPriority.high,
      'isOverdue': task.isOverdue,
      'isDueSoon': _isDueSoon(task),
    };
  }

  String _dueLabel(TaskModel task) {
    final dueDate = task.dueDate;
    final isChinese = LocaleService.instance.isChinese;
    if (dueDate == null) return '';
    if (task.isOverdue) return isChinese ? '已逾期' : 'Overdue';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    if (_isDateOnly(dueDate)) {
      if (_isSameDay(dueDate, today)) return isChinese ? '今天到期' : 'Today';
      if (_isSameDay(dueDate, tomorrow)) return isChinese ? '明天' : 'Tomorrow';
      return isChinese
          ? '${dueDate.month}月${dueDate.day}日'
          : '${dueDate.month}/${dueDate.day}';
    }
    final hour = dueDate.hour.toString().padLeft(2, '0');
    final minute = dueDate.minute.toString().padLeft(2, '0');
    if (_isSameDay(dueDate, today)) {
      return '$hour:$minute';
    }
    if (_isSameDay(dueDate, tomorrow)) {
      return isChinese ? '明天 $hour:$minute' : 'Tomorrow $hour:$minute';
    }
    return isChinese
        ? '${dueDate.month}月${dueDate.day}日 $hour:$minute'
        : '${dueDate.month}/${dueDate.day} $hour:$minute';
  }

  Future<void> _invokeSafely(String method, [Object? arguments]) async {
    try {
      await _channel.invokeMethod(method, arguments);
    } catch (error) {
      debugPrint('[LiveActivity] $method failed: $error');
    }
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  bool _isDateOnly(DateTime value) {
    return value.hour == 0 &&
        value.minute == 0 &&
        value.second == 0 &&
        value.millisecond == 0 &&
        value.microsecond == 0;
  }

  bool _isDueSoon(TaskModel task) {
    final dueDate = task.dueDate;
    if (dueDate == null || task.isOverdue || _isDateOnly(dueDate)) {
      return false;
    }
    final remaining = dueDate.difference(DateTime.now());
    return !remaining.isNegative && remaining <= const Duration(hours: 2);
  }

  int _priorityRank(TaskPriority priority) {
    return switch (priority) {
      TaskPriority.high => 0,
      TaskPriority.medium => 1,
      TaskPriority.low => 2,
    };
  }
}
