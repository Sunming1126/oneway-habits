import 'dart:async';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz_data;
import '../../core/locale/app_localizations_lookup.dart';
import 'database_service.dart';

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  static const _channelId = 'screenremind_voice';
  static const _activityChannelId = 'screenremind_activity';
  static const _reminderChannelId = 'screenremind_reminder';

  static const _prefReminderEnabled = 'reminder_enabled';
  static const _prefReminderMinutes = 'reminder_advance_minutes';

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  bool _reminderEnabled = true;
  int _reminderMinutes = 60;

  bool get reminderEnabled => _reminderEnabled;
  int get reminderMinutes => _reminderMinutes;

  // ── Dart-side polling (more reliable than AlarmManager on Chinese devices) ──
  Timer? _pollTimer;
  // Track which reminders have already been fired this session
  // Key format: "${taskId}_${reminderMinutes}"
  final Set<String> _firedKeys = {};

  // ── Init ────────────────────────────────────────────────────────────────────

  Future<void> init() async {
    if (kIsWeb || _ready) return;

    tz_data.initializeTimeZones();

    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const ios = DarwinInitializationSettings();
    const settings = InitializationSettings(android: android, iOS: ios);
    await _plugin.initialize(settings);

    final prefs = await SharedPreferences.getInstance();
    _reminderEnabled = prefs.getBool(_prefReminderEnabled) ?? true;
    _reminderMinutes = prefs.getInt(_prefReminderMinutes) ?? 60;

    _ready = true;
  }

  /// Call AFTER the first frame is rendered to avoid startup crashes.
  Future<void> requestPermissionsIfNeeded() async {
    if (!_ready) return;
    try {
      final ap = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (ap == null) return;
      await ap.requestNotificationsPermission();
      if (_reminderEnabled) await ap.requestExactAlarmsPermission();
    } catch (_) {}
  }

  /// Returns true if exact alarms are allowed (Android 12+).
  Future<bool> hasExactAlarmPermission() async {
    try {
      final ap = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (ap == null) return true;
      return await ap.canScheduleExactNotifications() ?? false;
    } catch (_) {
      return true;
    }
  }

  // ── Settings ────────────────────────────────────────────────────────────────

  Future<void> setReminderEnabled(bool value) async {
    _reminderEnabled = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefReminderEnabled, value);
    // Re-schedule / cancel all reminders when toggling
    if (value) {
      await rescheduleAllFromDatabase();
    } else {
      await cancelAllReminders();
    }
  }

  Future<void> setReminderMinutes(int minutes) async {
    _reminderMinutes = minutes;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_prefReminderMinutes, minutes);
    // Reset in-memory fired keys so polling re-evaluates with new advance time
    resetFiredKeys();
    // Re-schedule AlarmManager-based reminders too
    await rescheduleAllFromDatabase();
  }

  // ── Dart-side polling reminders ─────────────────────────────────────────────

  /// Start a 30-second ticker that checks for tasks due soon and fires
  /// an immediate notification.  This is far more reliable than AlarmManager
  /// on MIUI/HyperOS devices.  Call once from the main shell widget.
  void startReminderPolling() {
    _pollTimer?.cancel();
    if (!_reminderEnabled) return;
    // Check immediately, then every 30 seconds
    _checkDueReminders();
    _pollTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _checkDueReminders(),
    );
  }

  void stopReminderPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  /// Reset fired-keys (e.g. when settings change) so reminders are re-evaluated.
  void resetFiredKeys() => _firedKeys.clear();

  Future<void> _checkDueReminders() async {
    if (!_reminderEnabled || !_ready) return;
    final now = DateTime.now();
    try {
      // Filter at DB level — only load pending tasks with future due dates
      final tasks = await DatabaseService.instance
          .getPendingTasksWithReminders();
      for (final task in tasks) {
        final dueDate = task.dueDate!;
        var effectiveAhead = _reminderMinutes;
        var reminderTime = dueDate.subtract(
          Duration(minutes: _reminderMinutes),
        );
        if (reminderTime.isBefore(now) && dueDate.isAfter(now)) {
          reminderTime = dueDate;
          effectiveAhead = 0;
        }
        final key = '${task.id}_$effectiveAhead';
        // Fire if we are within a [-30s, +90s] window of the reminder time
        final diffSecs = now.difference(reminderTime).inSeconds;
        if (diffSecs >= -30 && diffSecs <= 90 && !_firedKeys.contains(key)) {
          _firedKeys.add(key);
          final l10n = appL10n();
          final label = effectiveAhead >= 60
              ? l10n.reminderAheadHours(effectiveAhead ~/ 60)
              : l10n.reminderAheadMinutes(effectiveAhead);
          await _showReminderNow(task.id, task.title, label);
        }
      }
    } catch (_) {}
  }

  Future<void> _showReminderNow(
    String taskId,
    String title,
    String aheadLabel,
  ) async {
    final l10n = appL10n();
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _reminderChannelId,
        l10n.notifReminders,
        channelDescription: l10n.notifRemindersDesc,
        importance: Importance.max,
        priority: Priority.max,
        icon: '@mipmap/ic_launcher',
        visibility: NotificationVisibility.public,
        playSound: true,
        enableVibration: true,
        fullScreenIntent: true,
      ),
    );
    await _plugin.show(
      _notifIdForTask(taskId),
      l10n.taskDueIn(aheadLabel),
      title,
      details,
    );
  }

  // ── Reschedule all from DB ───────────────────────────────────────────────────

  /// Cancel existing reminders and re-schedule for every upcoming pending task
  /// found in the local database.  Call after settings change or app startup.
  Future<void> rescheduleAllFromDatabase() async {
    if (!_ready || !_reminderEnabled) return;
    try {
      await _plugin.cancelAll();
      final tasks = await DatabaseService.instance.getTasks();
      for (final task in tasks) {
        if (!task.isDone && task.dueDate != null) {
          await scheduleTaskReminder(
            taskId: task.id,
            taskTitle: task.title,
            dueDate: task.dueDate!,
          );
        }
      }
    } catch (_) {}
  }

  // ── Instant notifications ────────────────────────────────────────────────────

  Future<void> showAutoSaved(String title) async {
    if (!_ready) return;
    final l10n = appL10n();
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        l10n.notifVoiceMemo,
        channelDescription: l10n.notifVoiceMemoDesc,
        importance: Importance.high,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
      ),
    );
    await _plugin.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      l10n.memoAutoSaved,
      title,
      details,
    );
  }

  Future<void> showActivity(String title, String body) async {
    if (!_ready) return;
    final l10n = appL10n();
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _activityChannelId,
        l10n.notifActivity,
        channelDescription: l10n.notifActivityDesc,
        importance: Importance.high,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
        visibility: NotificationVisibility.public,
      ),
    );
    await _plugin.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title,
      body,
      details,
    );
  }

  // ── Scheduled reminders ──────────────────────────────────────────────────────

  /// Schedule a local notification [advanceMinutes] before [dueDate].
  /// Uses exact alarms if permission is granted, falls back to inexact.
  Future<void> scheduleTaskReminder({
    required String taskId,
    required String taskTitle,
    required DateTime dueDate,
    int? advanceMinutes,
  }) async {
    if (!_ready || !_reminderEnabled) return;
    final now = DateTime.now();
    var effectiveAhead = advanceMinutes ?? _reminderMinutes;
    var scheduledLocal = dueDate.subtract(Duration(minutes: effectiveAhead));
    // If the configured advance window is already missed, still remind at due time.
    if (scheduledLocal.isBefore(now)) {
      if (dueDate.isBefore(now)) return;
      scheduledLocal = dueDate;
      effectiveAhead = 0;
    }

    // Convert local → UTC for zonedSchedule
    final scheduledUtc = tz.TZDateTime.from(scheduledLocal.toUtc(), tz.UTC);

    final l10n = appL10n();
    final notifId = _notifIdForTask(taskId);
    final aheadLabel = effectiveAhead >= 60
        ? l10n.reminderAheadHours(effectiveAhead ~/ 60)
        : l10n.reminderAheadMinutes(effectiveAhead);

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _reminderChannelId,
        l10n.notifReminders,
        channelDescription: l10n.notifRemindersDesc,
        importance: Importance.max, // MAX = heads-up banner
        priority: Priority.max,
        icon: '@mipmap/ic_launcher',
        visibility: NotificationVisibility.public,
        playSound: true,
        enableVibration: true,
        fullScreenIntent: true, // shows even on lock screen
      ),
    );

    // Try exact first; fall back to inexact if permission not granted
    final useExact = await hasExactAlarmPermission();
    final mode = useExact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;

    await _plugin.zonedSchedule(
      notifId,
      l10n.taskDueIn(aheadLabel),
      taskTitle,
      scheduledUtc,
      details,
      androidScheduleMode: mode,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  Future<void> cancelTaskReminder(String taskId) async {
    if (!_ready) return;
    await _plugin.cancel(_notifIdForTask(taskId));
  }

  Future<void> cancelAllReminders() async {
    if (!_ready) return;
    await _plugin.cancelAll();
  }

  int _notifIdForTask(String taskId) => taskId.hashCode.abs() & 0x7FFFFFFF;
}
