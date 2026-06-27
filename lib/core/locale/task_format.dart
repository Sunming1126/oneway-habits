import 'package:intl/intl.dart';
import '../../data/models/task_model.dart';
import '../../l10n/app_localizations.dart';

class TaskFormat {
  static String dueDateLabel(AppLocalizations l10n, TaskModel task) {
    final dueDate = task.dueDate;
    if (dueDate == null || isDateOnly(dueDate)) return '';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(dueDate.year, dueDate.month, dueDate.day);
    final diff = due.difference(today).inDays;
    if (diff < 0) return l10n.overdue;
    if (diff == 0) {
      return _timeOfDay(l10n, dueDate);
    }
    if (diff == 1) return l10n.tomorrow;
    return '${dueDate.month}/${dueDate.day}';
  }

  static bool hasSpecificDueTime(TaskModel task) {
    final dueDate = task.dueDate;
    return dueDate != null && !isDateOnly(dueDate);
  }

  static bool isDateOnly(DateTime dt) {
    return dt.hour == 0 &&
        dt.minute == 0 &&
        dt.second == 0 &&
        dt.millisecond == 0 &&
        dt.microsecond == 0;
  }

  static bool isMorning(DateTime dt) => dt.hour < 12;

  static String dayPeriodTimeLabel(AppLocalizations l10n, DateTime dt) {
    final morning = isMorning(dt);
    final locale = l10n.localeName;
    if (locale.startsWith('zh')) {
      return '${morning ? '上午' : '下午'} ${_clock12(dt)}';
    }
    if (locale.startsWith('ja')) {
      return '${morning ? '午前' : '午後'} ${_clock12(dt)}';
    }
    if (locale.startsWith('es')) {
      return '${morning ? 'Mañana' : 'Tarde'} ${_clock24(dt)}';
    }
    return '${morning ? 'Morning' : 'Afternoon'} ${_clock12(dt)}';
  }

  static String timeOfDay(AppLocalizations l10n, DateTime dt) =>
      _timeOfDay(l10n, dt);

  static String _clock12(DateTime dt) {
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  static String _clock24(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  static String dateTimePickerLabel(AppLocalizations l10n, DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dueDay = DateTime(dt.year, dt.month, dt.day);
    final diff = dueDay.difference(today).inDays;
    if (isDateOnly(dt)) {
      if (diff == 0) return l10n.todayAt(allDayLabel(l10n));
      if (diff == 1) return l10n.tomorrowAt(allDayLabel(l10n));
      final dateStr = DateFormat.Md(l10n.localeName).format(dt);
      return l10n.dateAt(dateStr, allDayLabel(l10n));
    }
    final timeStr = _dateTimePickerTimeOfDay(l10n, dt);
    if (diff == 0) return l10n.todayAt(timeStr);
    if (diff == 1) return l10n.tomorrowAt(timeStr);
    final dateStr = DateFormat.Md(l10n.localeName).format(dt);
    return l10n.dateAt(dateStr, timeStr);
  }

  static String allDayLabel(AppLocalizations l10n) {
    final locale = l10n.localeName;
    if (locale.startsWith('zh')) return '全天';
    if (locale.startsWith('ja')) return '終日';
    if (locale.startsWith('es')) return 'Todo el día';
    return 'All-day';
  }

  static String _timeOfDay(AppLocalizations l10n, DateTime dt) {
    final h = dt.hour;
    final m = dt.minute.toString().padLeft(2, '0');
    final isZh = l10n.localeName.startsWith('zh');
    if (isZh) {
      if (h < 6) return '凌晨 $h:$m';
      if (h < 12) return '上午 $h:$m';
      if (h == 12) return '中午 12:$m';
      if (h < 18) return '下午 ${h - 12}:$m';
      return '晚上 ${h - 12}:$m';
    }
    final period = h >= 12 ? l10n.pm : l10n.am;
    final hour = h > 12 ? h - 12 : (h == 0 ? 12 : h);
    return '$hour:$m $period';
  }

  static String _dateTimePickerTimeOfDay(AppLocalizations l10n, DateTime dt) {
    final locale = l10n.localeName;
    if (locale.startsWith('zh') ||
        locale.startsWith('ja') ||
        locale.startsWith('es')) {
      return _clock24(dt);
    }
    return _timeOfDay(l10n, dt);
  }

  static String priorityName(AppLocalizations l10n, TaskPriority p) {
    switch (p) {
      case TaskPriority.high:
        return l10n.priorityHigh;
      case TaskPriority.medium:
        return l10n.priorityMedium;
      case TaskPriority.low:
        return l10n.priorityLow;
    }
  }

  static String dateLabel(
    AppLocalizations l10n,
    DateTime date,
    DateTime today,
  ) {
    final d = DateTime(date.year, date.month, date.day);
    final t = DateTime(today.year, today.month, today.day);
    final diff = d.difference(t).inDays;
    if (diff == 0) return l10n.today;
    if (diff == 1) return l10n.tomorrow;
    if (diff == -1) return l10n.yesterday;
    final locale = l10n.localeName;
    return DateFormat.MMMd(locale).format(date);
  }

  static List<String> weekdayShort(AppLocalizations l10n) => [
    l10n.weekMon,
    l10n.weekTue,
    l10n.weekWed,
    l10n.weekThu,
    l10n.weekFri,
    l10n.weekSat,
    l10n.weekSun,
  ];
}
