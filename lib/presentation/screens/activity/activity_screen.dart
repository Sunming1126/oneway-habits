import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/locale/l10n_extension.dart';
import '../../../core/locale/task_format.dart';
import '../../../data/models/task_model.dart';
import '../../../data/services/database_service.dart';
import '../../../data/services/notification_service.dart';
import '../../widgets/task_detail_sheet.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Activity Screen  —  月历鸟瞰 + 日事件列表
//
// 与 Today 页的区别：
//   • Today = 操作视角（玻璃卡片 + 动画勾选）——做什么
//   • Activity = 规划/回顾视角（日历 + 事件条）——安排了什么
//
// 日历圆点颜色：绿 = 当天全部完成，橙 = 当天有待办，双点 = 既有完成也有待办
// 事件卡片：白底 + 左彩色边框（群组色），时间居左，状态图标居右
// ─────────────────────────────────────────────────────────────────────────────

class ActivityScreen extends StatefulWidget {
  final VoidCallback? onActivityChanged;
  final ValueNotifier<int>? reloadTrigger;

  const ActivityScreen({super.key, this.onActivityChanged, this.reloadTrigger});

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen>
    with SingleTickerProviderStateMixin {
  final _db = DatabaseService.instance;
  List<TaskModel> _allTasks = [];
  bool _loading = true;

  DateTime _selectedDate = DateTime.now();
  late DateTime _displayMonth;

  bool _monthMode = false;
  late AnimationController _expandCtrl;
  late Animation<double> _expandAnim;
  double _dragAccum = 0;

  // Memoized map to avoid O(n) recomputation on every build
  Map<String, _DotStatus>? _dotStatusCache;
  List<TaskModel>? _selectedDateTasksCache;
  DateTime? _selectedDateTasksCacheDate;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedDate = DateTime(now.year, now.month, now.day);
    _displayMonth = DateTime(now.year, now.month);
    _expandCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _expandAnim = CurvedAnimation(parent: _expandCtrl, curve: Curves.easeInOut);
    _load();
    widget.reloadTrigger?.addListener(_load);
  }

  @override
  void dispose() {
    _expandCtrl.dispose();
    widget.reloadTrigger?.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final tasks = await _db.getTasks();
    if (!mounted) return;
    _dotStatusCache = null;
    _selectedDateTasksCache = null;
    setState(() {
      _allTasks = tasks;
      _loading = false;
    });
  }

  // ── Data helpers ────────────────────────────────────────────────────────────

  String _dateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// 任务的"日历归属日期"：有截止日期用截止日期，否则用创建日期
  DateTime _taskCalendarDate(TaskModel t) => t.dueDate ?? t.createdAt;

  /// Per-date status: done / pending / both. Cached to avoid O(n) rebuild.
  Map<String, _DotStatus> get _dotStatusByDate {
    if (_dotStatusCache != null) return _dotStatusCache!;
    final map = <String, _DotStatus>{};
    for (final t in _allTasks) {
      final k = _dateKey(_taskCalendarDate(t));
      final prev = map[k];
      if (prev == null) {
        map[k] = t.isDone ? _DotStatus.done : _DotStatus.pending;
      } else if (prev == _DotStatus.done && !t.isDone) {
        map[k] = _DotStatus.both;
      } else if (prev == _DotStatus.pending && t.isDone) {
        map[k] = _DotStatus.both;
      }
    }
    _dotStatusCache = map;
    return map;
  }

  List<TaskModel> get _selectedDateTasks {
    if (_selectedDateTasksCacheDate == _selectedDate &&
        _selectedDateTasksCache != null) {
      return _selectedDateTasksCache!;
    }
    final key = _dateKey(_selectedDate);
    final list =
        _allTasks.where((t) => _dateKey(_taskCalendarDate(t)) == key).toList()
          ..sort((a, b) {
            // 有截止时间的排前面，按时间升序；无时间的排后面
            final aHasTime = a.dueDate != null;
            final bHasTime = b.dueDate != null;
            if (aHasTime && !bHasTime) return -1;
            if (!aHasTime && bHasTime) return 1;
            if (aHasTime && bHasTime) {
              final cmp = a.dueDate!.compareTo(b.dueDate!);
              if (cmp != 0) return cmp;
            }
            // 完成的排后面
            if (a.isDone && !b.isDone) return 1;
            if (!a.isDone && b.isDone) return -1;
            return 0;
          });
    _selectedDateTasksCache = list;
    _selectedDateTasksCacheDate = _selectedDate;
    return list;
  }

  // ── Calendar helpers ─────────────────────────────────────────────────────────

  List<List<DateTime>> _calendarRows(DateTime month) {
    final first = DateTime(month.year, month.month, 1);
    final last = DateTime(month.year, month.month + 1, 0);
    final start = first.subtract(Duration(days: first.weekday - 1));
    final end = last.add(Duration(days: 7 - last.weekday));
    final dates = <DateTime>[];
    for (var d = start; !d.isAfter(end); d = d.add(const Duration(days: 1))) {
      dates.add(d);
    }
    final rows = <List<DateTime>>[];
    for (int i = 0; i < dates.length; i += 7) {
      rows.add(dates.sublist(i, min(i + 7, dates.length)));
    }
    return rows;
  }

  int _weekRowIndex(List<List<DateTime>> rows, DateTime date) {
    for (int i = 0; i < rows.length; i++) {
      if (rows[i].any((d) => _sameDay(d, date))) return i;
    }
    return 0;
  }

  void _expand() {
    if (_monthMode) return;
    setState(() => _monthMode = true);
    _expandCtrl.forward();
  }

  void _collapse() {
    if (!_monthMode) return;
    setState(() {
      _monthMode = false;
      _displayMonth = DateTime(_selectedDate.year, _selectedDate.month);
    });
    _expandCtrl.reverse();
  }

  void _toggle() => _monthMode ? _collapse() : _expand();

  void _onDragUpdate(DragUpdateDetails d) {
    _dragAccum += d.delta.dy;
    if (_dragAccum > 14 && !_monthMode) _expand();
    if (_dragAccum < -14 && _monthMode) _collapse();
  }

  void _onDragEnd(DragEndDetails _) => _dragAccum = 0;

  String _monthLabel(DateTime d, String locale) {
    if (locale.startsWith('zh')) {
      const months = [
        '一月',
        '二月',
        '三月',
        '四月',
        '五月',
        '六月',
        '七月',
        '八月',
        '九月',
        '十月',
        '十一月',
        '十二月',
      ];
      return months[d.month - 1];
    }
    return DateFormat('MMMM yyyy').format(d);
  }

  // ── Task actions ─────────────────────────────────────────────────────────────

  void _openDetail(TaskModel task) {
    final taskId = task.id;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.22),
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.65,
        minChildSize: 0.4,
        maxChildSize: 0.92,
        expand: false,
        builder: (_, __) => StatefulBuilder(
          builder: (ctx, setSheetState) {
            final current = _allTasks.firstWhere(
              (t) => t.id == taskId,
              orElse: () => task,
            );
            return TaskDetailSheet(
              task: current,
              onToggle: () async {
                final newStatus = current.isDone
                    ? TaskStatus.pending
                    : TaskStatus.done;
                await _db.updateTaskStatus(taskId, newStatus);
                setSheetState(() {});
                await _load();
              },
            );
          },
        ),
      ),
    );
  }

  Future<void> _toggleTask(TaskModel task) async {
    final newStatus = task.isDone ? TaskStatus.pending : TaskStatus.done;
    await _db.updateTaskStatus(task.id, newStatus);
    if (newStatus == TaskStatus.done) {
      NotificationService.instance.cancelTaskReminder(task.id);
    } else if (task.dueDate != null) {
      NotificationService.instance.scheduleTaskReminder(
        taskId: task.id,
        taskTitle: task.title,
        dueDate: task.dueDate!,
      );
    }
    await _load();
    widget.onActivityChanged?.call();
  }

  // ── Build ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final weekDayLabels = TaskFormat.weekdayShort(l10n);
    final dotMap = _dotStatusByDate;
    final rows = _calendarRows(_displayMonth);
    final weekRowIdx = _weekRowIndex(rows, _selectedDate);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          // ── Calendar card ────────────────────────────────────────────────────
          GestureDetector(
            onVerticalDragUpdate: _onDragUpdate,
            onVerticalDragEnd: _onDragEnd,
            child: Container(
              margin: EdgeInsets.fromLTRB(
                14,
                MediaQuery.of(context).padding.top + 4,
                14,
                6,
              ),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.93),
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.07),
                    blurRadius: 18,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                children: [
                  // Month + nav header
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 8, 4),
                    child: Row(
                      children: [
                        Text(
                          _monthLabel(_displayMonth, l10n.localeName),
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: AppColors.fg,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const Spacer(),
                        AnimatedOpacity(
                          duration: const Duration(milliseconds: 200),
                          opacity: _monthMode ? 1.0 : 0.0,
                          child: Row(
                            children: [
                              _SmallIconBtn(
                                icon: Icons.chevron_left,
                                onTap: () => setState(
                                  () => _displayMonth = DateTime(
                                    _displayMonth.year,
                                    _displayMonth.month - 1,
                                  ),
                                ),
                              ),
                              _SmallIconBtn(
                                icon: Icons.chevron_right,
                                onTap: () => setState(
                                  () => _displayMonth = DateTime(
                                    _displayMonth.year,
                                    _displayMonth.month + 1,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        _SmallIconBtn(
                          icon: _monthMode
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          onTap: _toggle,
                        ),
                      ],
                    ),
                  ),
                  // Weekday labels
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Row(
                      children: weekDayLabels
                          .map(
                            (lbl) => Expanded(
                              child: Center(
                                child: Text(
                                  lbl,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                  const SizedBox(height: 2),
                  // Animated calendar grid
                  _CalendarGrid(
                    expandAnim: _expandAnim,
                    displayMonth: _displayMonth,
                    selectedDate: _selectedDate,
                    today: today,
                    dotMap: dotMap,
                    rows: rows,
                    weekRowIndex: weekRowIdx,
                    onSelectDate: (date) {
                      if (_selectedDate != date) {
                        _selectedDateTasksCache = null;
                      }
                      setState(() {
                        _selectedDate = date;
                        if (_monthMode) {
                          _displayMonth = DateTime(date.year, date.month);
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 6),
                ],
              ),
            ),
          ),

          // ── Date label ───────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 6),
            child: Row(
              children: [
                Text(
                  TaskFormat.dateLabel(l10n, _selectedDate, today),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.accent,
                  ),
                ),
                const SizedBox(width: 8),
                if (_selectedDateTasks.isNotEmpty) ...[
                  _LegendDot(color: AppColors.accentGreen),
                  const SizedBox(width: 3),
                  Text(
                    '${_selectedDateTasks.where((t) => t.isDone).length}',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.accentGreen,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _LegendDot(color: AppColors.accentOrange),
                  const SizedBox(width: 3),
                  Text(
                    '${_selectedDateTasks.where((t) => !t.isDone).length}',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.accentOrange,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),

          // ── Event list ───────────────────────────────────────────────────────
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _selectedDateTasks.isEmpty
                ? _EmptyDay(
                    date: _selectedDate,
                    today: today,
                    locale: l10n.localeName,
                    l10n: l10n,
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 100),
                    itemCount: _selectedDateTasks.length,
                    itemBuilder: (ctx, i) {
                      final t = _selectedDateTasks[i];
                      return _EventCard(
                        task: t,
                        locale: l10n.localeName,
                        onTap: () => _openDetail(t),
                        onToggle: () => _toggleTask(t),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

// ── Calendar grid ─────────────────────────────────────────────────────────────

enum _DotStatus { done, pending, both }

class _CalendarGrid extends StatelessWidget {
  final Animation<double> expandAnim;
  final DateTime displayMonth;
  final DateTime selectedDate;
  final DateTime today;
  final Map<String, _DotStatus> dotMap;
  final List<List<DateTime>> rows;
  final int weekRowIndex;
  final void Function(DateTime) onSelectDate;

  const _CalendarGrid({
    required this.expandAnim,
    required this.displayMonth,
    required this.selectedDate,
    required this.today,
    required this.dotMap,
    required this.rows,
    required this.weekRowIndex,
    required this.onSelectDate,
  });

  String _dk(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  bool _same(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    const rowH = 44.0;
    final numRows = rows.length;

    return AnimatedBuilder(
      animation: expandAnim,
      builder: (_, __) {
        final t = expandAnim.value;
        final height = rowH + t * ((numRows - 1) * rowH);

        return ClipRect(
          child: SizedBox(
            height: height,
            child: Stack(
              children: List.generate(numRows, (ri) {
                final row = rows[ri];
                final naturalTop = ri * rowH;
                final weekTop = (ri - weekRowIndex) * rowH;
                final top = weekTop + t * (naturalTop - weekTop);
                final opacity = ri == weekRowIndex ? 1.0 : t.clamp(0.0, 1.0);

                return Positioned(
                  top: top,
                  left: 6,
                  right: 6,
                  height: rowH,
                  child: Opacity(
                    opacity: opacity,
                    child: Row(
                      children: row.map((date) {
                        final isSelected = _same(date, selectedDate);
                        final isToday = _same(date, today);
                        final isCurrent = date.month == displayMonth.month;
                        final status = dotMap[_dk(date)];

                        return Expanded(
                          child: GestureDetector(
                            onTap: () => onSelectDate(date),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: isSelected
                                        ? AppColors.accent
                                        : isToday
                                        ? AppColors.accent.withValues(
                                            alpha: 0.13,
                                          )
                                        : Colors.transparent,
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    '${date.day}',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: isSelected || isToday
                                          ? FontWeight.w700
                                          : FontWeight.w400,
                                      color: isSelected
                                          ? Colors.white
                                          : isToday
                                          ? AppColors.accent
                                          : isCurrent
                                          ? AppColors.fg
                                          : AppColors.muted.withValues(
                                              alpha: 0.35,
                                            ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                // Dot row: green + orange, or single
                                SizedBox(
                                  height: 6,
                                  child: status == null
                                      ? null
                                      : Row(
                                          mainAxisSize: MainAxisSize.min,
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            if (status == _DotStatus.done ||
                                                status == _DotStatus.both)
                                              _dot(
                                                isSelected
                                                    ? Colors.white.withValues(
                                                        alpha: 0.8,
                                                      )
                                                    : AppColors.accentGreen,
                                              ),
                                            if (status == _DotStatus.both)
                                              const SizedBox(width: 2),
                                            if (status == _DotStatus.pending ||
                                                status == _DotStatus.both)
                                              _dot(
                                                isSelected
                                                    ? Colors.white.withValues(
                                                        alpha: 0.6,
                                                      )
                                                    : AppColors.accentOrange,
                                              ),
                                          ],
                                        ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                );
              }),
            ),
          ),
        );
      },
    );
  }

  Widget _dot(Color color) => Container(
    width: 5,
    height: 5,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
  );
}

// ── Event card (calendar-style, distinct from Today's glass cards) ────────────

class _EventCard extends StatelessWidget {
  final TaskModel task;
  final String locale;
  final VoidCallback onTap;
  final VoidCallback onToggle;

  const _EventCard({
    required this.task,
    required this.locale,
    required this.onTap,
    required this.onToggle,
  });

  String _timeStr(DateTime dt, String locale) {
    if (locale.startsWith('zh')) {
      final h = dt.hour;
      final m = dt.minute.toString().padLeft(2, '0');
      if (h < 6) return '凌晨 $h:$m';
      if (h < 12) return '上午 $h:$m';
      if (h == 12) return '中午 12:$m';
      if (h < 18) return '下午 ${h - 12}:$m';
      return '晚上 ${h - 12}:$m';
    }
    final h = dt.hour;
    final m = dt.minute.toString().padLeft(2, '0');
    final period = h >= 12 ? 'PM' : 'AM';
    final hour = h > 12 ? h - 12 : (h == 0 ? 12 : h);
    return '$hour:$m $period';
  }

  @override
  Widget build(BuildContext context) {
    final isDone = task.isDone;
    final groupColor = task.groupName != null
        ? task.groupColor
        : AppColors.accent;
    final dueDate = task.dueDate;
    final timeLabel = dueDate == null
        ? null
        : TaskFormat.isDateOnly(dueDate)
        ? TaskFormat.allDayLabel(context.l10n)
        : _timeStr(dueDate, locale);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 9),
        decoration: BoxDecoration(
          color: isDone ? const Color(0xFFF7F7F7) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border(
            left: BorderSide(
              color: isDone ? groupColor.withValues(alpha: 0.3) : groupColor,
              width: 3.5,
            ),
          ),
          boxShadow: isDone
              ? null
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.055),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Time column
              if (timeLabel != null)
                SizedBox(
                  width: 68,
                  child: Text(
                    timeLabel,
                    style: TextStyle(
                      fontSize: 12,
                      color: isDone
                          ? AppColors.muted.withValues(alpha: 0.6)
                          : AppColors.muted,
                      fontWeight: FontWeight.w500,
                      height: 1.2,
                    ),
                  ),
                )
              else
                const SizedBox(width: 68),
              // Divider
              Container(
                width: 1,
                height: 32,
                color: AppColors.border.withValues(alpha: 0.25),
                margin: const EdgeInsets.only(right: 12),
              ),
              // Title + meta
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w500,
                        color: isDone
                            ? AppColors.muted.withValues(alpha: 0.7)
                            : AppColors.fg,
                        decoration: isDone
                            ? TextDecoration.lineThrough
                            : TextDecoration.none,
                        decorationColor: AppColors.muted,
                        letterSpacing: -0.1,
                      ),
                    ),
                    if (task.groupName != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: groupColor.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              task.groupName!,
                              style: TextStyle(
                                fontSize: 11,
                                color: isDone
                                    ? groupColor.withValues(alpha: 0.5)
                                    : groupColor,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isDone
                                  ? task.priorityColor.withValues(alpha: 0.35)
                                  : task.priorityColor,
                            ),
                          ),
                        ],
                      ),
                    ] else ...[
                      const SizedBox(height: 4),
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isDone
                              ? task.priorityColor.withValues(alpha: 0.35)
                              : task.priorityColor,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Status toggle icon
              GestureDetector(
                onTap: onToggle,
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: isDone
                        ? Icon(
                            Icons.check_circle_rounded,
                            key: const ValueKey('done'),
                            size: 24,
                            color: AppColors.accentGreen,
                          )
                        : Icon(
                            Icons.radio_button_unchecked_rounded,
                            key: const ValueKey('pending'),
                            size: 24,
                            color: AppColors.muted.withValues(alpha: 0.45),
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Helpers ──────────────────────────────────────────────────────────────────

class _SmallIconBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _SmallIconBtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.all(7),
      child: Icon(icon, size: 22, color: AppColors.muted),
    ),
  );
}

class _LegendDot extends StatelessWidget {
  final Color color;
  const _LegendDot({required this.color});

  @override
  Widget build(BuildContext context) => Container(
    width: 7,
    height: 7,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
  );
}

class _EmptyDay extends StatelessWidget {
  final DateTime date;
  final DateTime today;
  final String locale;
  final dynamic l10n;

  const _EmptyDay({
    required this.date,
    required this.today,
    required this.locale,
    required this.l10n,
  });

  @override
  Widget build(BuildContext context) {
    final isToday =
        date.year == today.year &&
        date.month == today.month &&
        date.day == today.day;
    final isChinese = locale.startsWith('zh');
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.07),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.calendar_today_rounded,
              size: 36,
              color: AppColors.accent.withValues(alpha: 0.3),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            isToday
                ? (isChinese ? '今天没有安排' : 'Nothing scheduled today')
                : (isChinese
                      ? '这天没有安排'
                      : l10n.noTasksFor(
                          TaskFormat.dateLabel(l10n, date, today),
                        )),
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: AppColors.fg,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            isChinese ? '放松一下吧 ✨' : 'Enjoy your free time ✨',
            style: TextStyle(fontSize: 13, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}
