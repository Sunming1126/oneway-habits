import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/locale/l10n_extension.dart';
import '../../../core/locale/locale_service.dart';
import '../../../core/locale/task_format.dart';
import '../../../data/models/task_model.dart';
import '../../../data/models/habit_model.dart';
import '../../../data/services/database_service.dart';
import '../../../data/services/notification_service.dart';
import '../../../data/services/session_service.dart';
import '../../../data/services/theme_service.dart';
import '../../widgets/task_card.dart';
import '../../widgets/task_detail_sheet.dart';
import '../../widgets/add_task_sheet.dart';
import '../../widgets/add_habit_sheet.dart';
import '../../widgets/habit_checkin_sheet.dart';
import '../../widgets/glass_container.dart';
import 'schedule_view.dart';

enum _ViewMode { list, schedule }

enum _HomeTab { habits, tasks }

class HomeScreen extends StatefulWidget {
  final ValueNotifier<int>? reloadTrigger;
  final void Function(bool isTasksTab)? onSubTabChanged;
  const HomeScreen({super.key, this.reloadTrigger, this.onSubTabChanged});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _db = DatabaseService.instance;

  // tasks
  List<TaskModel> _tasks = [];
  _ViewMode _viewMode = _ViewMode.list;
  DateTime _selectedDate = DateTime.now();
  bool _loading = true;

  // habits
  List<HabitModel> _habits = [];
  List<String> _habitOrder = [];
  Map<String, HabitCheckIn> _checkInsMap = {};
  Map<String, int> _streaks = {};
  Map<String, List<HabitCheckIn>> _weekCheckIns = {};
  bool _habitsLoading = true;

  _HomeTab _currentTab = _HomeTab.habits;

  static const _prefKeyViewMode = 'home_view_mode';
  static const _prefKeyTab = 'home_tab_v1';
  static const _prefKeyHabitOrder = 'habit_order_v1';

  @override
  void initState() {
    super.initState();
    _loadPrefs();
    _load();
    _loadHabits();
    _loadWeekCheckIns();
    widget.reloadTrigger?.addListener(_onReload);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await NotificationService.instance.requestPermissionsIfNeeded();
      NotificationService.instance.rescheduleAllFromDatabase();
    });
  }

  @override
  void dispose() {
    widget.reloadTrigger?.removeListener(_onReload);
    super.dispose();
  }

  List<DateTime> _getWeekDays(DateTime centerDate) {
    final sun = centerDate.subtract(Duration(days: centerDate.weekday % 7));
    return List.generate(7, (i) => sun.add(Duration(days: i)));
  }

  Future<void> _loadWeekCheckIns() async {
    try {
      final days = _getWeekDays(_selectedDate);
      final start = days.first;
      final end = days.last;
      final checkIns = await _db.getCheckInsInDateRange(start, end);
      final Map<String, List<HabitCheckIn>> map = {};
      for (final c in checkIns) {
        final key = '${c.date.year}-${c.date.month}-${c.date.day}';
        map.putIfAbsent(key, () => []).add(c);
      }
      if (mounted) {
        setState(() {
          _weekCheckIns = map;
        });
      }
    } catch (e) {
      debugPrint('[HomeScreen] _loadWeekCheckIns error: $e');
    }
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final savedMode = prefs.getString(_prefKeyViewMode);
    final savedTab = prefs.getString(_prefKeyTab);
    final savedOrder = prefs.getStringList(_prefKeyHabitOrder);
    if (mounted) {
      setState(() {
        if (savedMode == 'schedule') _viewMode = _ViewMode.schedule;
        if (savedTab == 'tasks') _currentTab = _HomeTab.tasks;
        if (savedOrder != null) _habitOrder = savedOrder;
      });
      widget.onSubTabChanged?.call(_currentTab == _HomeTab.tasks);
    }
  }

  List<HabitModel> get _sortedHabits {
    if (_habitOrder.isEmpty) return _habits;
    final seen = <String>{};
    final ordered = <HabitModel>[];
    for (final id in _habitOrder) {
      final matches = _habits.where((h) => h.id == id);
      if (matches.isNotEmpty && seen.add(id)) ordered.add(matches.first);
    }
    for (final h in _habits) {
      if (seen.add(h.id)) ordered.add(h);
    }
    return ordered;
  }

  void _onReorderHabits(String slot, int oldIdx, int newIdx) {
    const slots = ['morning', 'afternoon', 'evening', 'anytime'];
    final groupHabits = _sortedHabits
        .where((h) => h.timeSlot == slot && h.isActiveOnDate(_selectedDate))
        .toList();
    if (oldIdx >= groupHabits.length) return;
    newIdx = newIdx.clamp(0, groupHabits.length - 1);
    final moved = groupHabits.removeAt(oldIdx);
    groupHabits.insert(newIdx, moved);
    final newOrder = <String>[];
    for (final s in slots) {
      if (s == slot) {
        newOrder.addAll(groupHabits.map((h) => h.id));
      } else {
        newOrder.addAll(_sortedHabits.where((h) => h.timeSlot == s).map((h) => h.id));
      }
    }
    for (final h in _sortedHabits) {
      if (!newOrder.contains(h.id)) newOrder.add(h.id);
    }
    setState(() => _habitOrder = newOrder);
    _saveHabitOrder(newOrder);
  }

  Future<void> _saveHabitOrder(List<String> order) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_prefKeyHabitOrder, order);
  }

  Future<void> _saveViewPreference(_ViewMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _prefKeyViewMode, mode == _ViewMode.schedule ? 'schedule' : 'list');
  }

  Future<void> _saveTabPreference(_HomeTab tab) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _prefKeyTab, tab == _HomeTab.tasks ? 'tasks' : 'habits');
  }

  void _onReload() {
    _load();
    _loadHabits();
    _loadWeekCheckIns();
  }

  Future<void> _load() async {
    try {
      final tasks = await _db.getTasks();
      if (!mounted) return;
      setState(() {
        _tasks = tasks;
        _loading = false;
      });
    } catch (e) {
      debugPrint('[HomeScreen] _load error: $e');
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadHabits() async {
    if (mounted) setState(() => _habitsLoading = true);
    try {
      final habits = await _db.getHabits();
      final checkInsMap = await _db.getCheckInsMapForDate(_selectedDate);
      final streaks = <String, int>{};
      for (final h in habits) {
        try {
          streaks[h.id] = await _db.getHabitStreak(h.id, DateTime.now());
        } catch (_) {
          streaks[h.id] = 0;
        }
      }
      if (!mounted) return;
      setState(() {
        _habits = habits;
        _checkInsMap = checkInsMap;
        _streaks = streaks;
        _habitsLoading = false;
      });
      _loadWeekCheckIns();
    } catch (e) {
      debugPrint('[HomeScreen] _loadHabits error: $e');
      if (mounted) setState(() => _habitsLoading = false);
    }
  }

  Future<void> _reloadCheckIns() async {
    try {
      final checkInsMap = await _db.getCheckInsMapForDate(_selectedDate);
      if (!mounted) return;
      setState(() => _checkInsMap = checkInsMap);
      _loadWeekCheckIns();
    } catch (e) {
      debugPrint('[HomeScreen] _reloadCheckIns error: $e');
    }
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  List<TaskModel> get _allVisibleTasks {
    final seen = <String>{};
    final dated = _tasks.where((t) {
      if (t.dueDate == null) return false;
      return _isSameDay(t.dueDate!, _selectedDate);
    });
    final undated = _tasks.where((t) {
      if (t.dueDate != null) return false;
      return _isSameDay(t.createdAt, _selectedDate);
    });
    final all = [...dated, ...undated].where((t) => seen.add(t.id)).toList();
    all.sort((a, b) {
      if (a.dueDate == null && b.dueDate == null) return 0;
      if (a.dueDate == null) return 1;
      if (b.dueDate == null) return -1;
      return a.dueDate!.compareTo(b.dueDate!);
    });
    return all;
  }

  int get _doneCount => _allVisibleTasks.where((t) => t.isDone).length;
  int get _totalCount => _allVisibleTasks.length;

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
    setState(() {
      final idx = _tasks.indexWhere((t) => t.id == task.id);
      if (idx != -1) _tasks[idx] = task.copyWith(status: newStatus);
    });
  }

  Future<void> _deleteTask(TaskModel task) async {
    await _db.deleteTask(task.id);
    NotificationService.instance.cancelTaskReminder(task.id);
    setState(() => _tasks.removeWhere((t) => t.id == task.id));
  }

  void _openTaskDetail(TaskModel task) {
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
        builder: (_, ctrl) => StatefulBuilder(
          builder: (ctx, setSheetState) {
            final current =
                _tasks.firstWhere((t) => t.id == taskId, orElse: () => task);
            return TaskDetailSheet(
              task: current,
              onToggle: () async {
                final newStatus =
                    current.isDone ? TaskStatus.pending : TaskStatus.done;
                await _db.updateTaskStatus(taskId, newStatus);
                setSheetState(() {});
                setState(() {
                  final idx = _tasks.indexWhere((t) => t.id == taskId);
                  if (idx != -1) {
                    _tasks[idx] = current.copyWith(status: newStatus);
                  }
                });
              },
            );
          },
        ),
      ),
    );
  }

  void _openAddTask() {
    HapticFeedback.mediumImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.22),
      builder: (_) => AddTaskSheet(
        groups: const [],
        onAdd: (title, priority, groupId, dueDate) async {
          final task = TaskModel(
            id: const Uuid().v4(),
            title: title,
            priority: priority,
            dueDate: dueDate,
            createdBy: SessionService.instance.currentUserId,
            createdAt: DateTime.now(),
          );
          await _db.insertTask(task);
          if (task.dueDate != null) {
            NotificationService.instance.scheduleTaskReminder(
              taskId: task.id,
              taskTitle: task.title,
              dueDate: task.dueDate!,
            );
          }
          setState(() => _tasks.insert(0, task));
        },
      ),
    );
  }

  void _openAddHabit() async {
    HapticFeedback.mediumImpact();
    final habit = await AddHabitSheet.show(context);
    if (habit == null || !mounted) return;
    try {
      await _db.insertHabit(habit);
    } catch (e) {
      debugPrint('[HomeScreen] insertHabit error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('创建失败: $e'), behavior: SnackBarBehavior.floating),
        );
      }
      return;
    }
    await _loadHabits();
  }

  Future<void> _refreshStreak(HabitModel habit) async {
    final streak = await _db.getHabitStreak(habit.id, DateTime.now());
    if (mounted) setState(() => _streaks[habit.id] = streak);
  }

  void _openCheckIn(HabitModel habit) async {
    HapticFeedback.mediumImpact();
    final existing = _checkInsMap[habit.id];

    if (habit.type == HabitType.boolean) {
      // Boolean: single-tap toggle
      if (existing != null && existing.isCompleted) {
        await _db.deleteCheckIn(habit.id, _selectedDate);
        if (!mounted) return;
        setState(() => _checkInsMap.remove(habit.id));
        await _refreshStreak(habit);
      } else {
        final checkIn = HabitCheckIn(
          id: const Uuid().v4(),
          habitId: habit.id,
          date: _selectedDate,
          isCompleted: true,
          createdAt: DateTime.now(),
        );
        await _db.upsertCheckIn(checkIn);
        if (!mounted) return;
        setState(() => _checkInsMap[habit.id] = checkIn);
        await _refreshStreak(habit);
      }
      _loadWeekCheckIns();
      return;
    }

    // Quantifiable: open sheet to enter quantity
    final checkIn = await HabitCheckInSheet.show(
      context,
      habit: habit,
      existing: existing,
      date: _selectedDate,
    );
    if (!mounted) return;
    if (checkIn == null) {
      if (existing != null) {
        await _db.deleteCheckIn(habit.id, _selectedDate);
        if (!mounted) return;
        setState(() => _checkInsMap.remove(habit.id));
        await _refreshStreak(habit);
      }
      _loadWeekCheckIns();
      return;
    }
    await _db.upsertCheckIn(checkIn);
    if (!mounted) return;
    setState(() => _checkInsMap[habit.id] = checkIn);
    await _refreshStreak(habit);
    _loadWeekCheckIns();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
      await _reloadCheckIns();
    }
  }

  void _goToToday() async {
    setState(() => _selectedDate = DateTime.now());
    await _reloadCheckIns();
  }

  void _goPrevDay() async {
    setState(() => _selectedDate =
        _selectedDate.subtract(const Duration(days: 1)));
    await _reloadCheckIns();
  }

  void _goNextDay() async {
    setState(() =>
        _selectedDate = _selectedDate.add(const Duration(days: 1)));
    await _reloadCheckIns();
  }

  String _dateLabel(BuildContext context, DateTime d) {
    return TaskFormat.dateLabel(context.l10n, d, DateTime.now());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // App bar with date nav
                _AppBar(
                  selectedDate: _selectedDate,
                  onDateSelected: (day) async {
                    setState(() => _selectedDate = day);
                    await _reloadCheckIns();
                  },
                  habits: _habits,
                  weekCheckIns: _weekCheckIns,
                  streak: _streaks.values.fold(0, (max, val) => val > max ? val : max),
                  dateLabel: _dateLabel(context, _selectedDate),
                  isToday: _isSameDay(_selectedDate, DateTime.now()),
                  onPickDate: _pickDate,
                  onPrevDay: _goPrevDay,
                  onNextDay: _goNextDay,
                  onGoToday: _goToToday,
                  doneCount: _doneCount,
                  totalCount: _totalCount,
                  viewMode: _viewMode,
                  onToggleView: () {
                    final next = _viewMode == _ViewMode.list
                        ? _ViewMode.schedule
                        : _ViewMode.list;
                    setState(() => _viewMode = next);
                    _saveViewPreference(next);
                  },
                  currentTab: _currentTab,
                  showViewToggle: _currentTab == _HomeTab.tasks,
                ),
                // Sub-tab switcher
                _TabBar(
                  currentTab: _currentTab,
                  onTabChanged: (tab) {
                    setState(() => _currentTab = tab);
                    _saveTabPreference(tab);
                    widget.onSubTabChanged?.call(tab == _HomeTab.tasks);
                  },
                ),
                // Content
                Expanded(
                  child: _currentTab == _HomeTab.habits
                      ? _HabitsView(
                          habits: _sortedHabits,
                          checkInsMap: _checkInsMap,
                          streaks: _streaks,
                          loading: _habitsLoading,
                          selectedDate: _selectedDate,
                          onCheckIn: _openCheckIn,
                          onEditHabit: (habit) async {
                            final updated = await AddHabitSheet.show(
                              context,
                              existing: habit,
                            );
                            if (updated == null || !mounted) return;
                            await _db.updateHabit(updated);
                            await _loadHabits();
                          },
                          onDeleteHabit: (habit) async {
                            await _db.deleteHabit(habit.id);
                            await _loadHabits();
                          },
                          onAddHabit: _openAddHabit,
                          onReorderGroup: _onReorderHabits,
                        )
                      : _TasksView(
                          tasks: _allVisibleTasks,
                          viewMode: _viewMode,
                          allTasks: _tasks,
                          selectedDate: _selectedDate,
                          loading: _loading,
                          onTap: _openTaskDetail,
                          onToggle: _toggleTask,
                          onDelete: _deleteTask,
                          onAdd: _openAddTask,
                          dateLabel: _dateLabel(context, _selectedDate),
                        ),
                ),
              ],
            ),
    );
  }
}

// ─── Tab Bar ────────────────────────────────────────────────────────────────

class _TabBar extends StatelessWidget {
  final _HomeTab currentTab;
  final void Function(_HomeTab) onTabChanged;

  const _TabBar({required this.currentTab, required this.onTabChanged});

  @override
  Widget build(BuildContext context) {
    final lang = LocaleService.instance.localeCode;
    String habitsLabel = '习惯';
    String tasksLabel = '待办';
    if (lang == 'en') {
      habitsLabel = 'Habits';
      tasksLabel = 'Tasks';
    } else if (lang == 'ja') {
      habitsLabel = '習慣';
      tasksLabel = '予定';
    } else if (lang == 'es') {
      habitsLabel = 'Hábitos';
      tasksLabel = 'Tareas';
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      height: 36,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          _TabItem(
            label: habitsLabel,
            isActive: currentTab == _HomeTab.habits,
            onTap: () => onTabChanged(_HomeTab.habits),
          ),
          _TabItem(
            label: tasksLabel,
            isActive: currentTab == _HomeTab.tasks,
            onTap: () => onTabChanged(_HomeTab.tasks),
          ),
        ],
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const _TabItem(
      {required this.label, required this.isActive, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          margin: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: isActive ? AppColors.accent : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: isActive ? Colors.white : AppColors.muted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Habits View ───────────────────────────────────────────────────────────

class _HabitsView extends StatelessWidget {
  final List<HabitModel> habits;
  final Map<String, HabitCheckIn> checkInsMap;
  final Map<String, int> streaks;
  final bool loading;
  final DateTime selectedDate;
  final void Function(HabitModel) onCheckIn;
  final void Function(HabitModel) onEditHabit;
  final void Function(HabitModel) onDeleteHabit;
  final VoidCallback onAddHabit;
  final void Function(String slot, int oldIdx, int newIdx) onReorderGroup;

  const _HabitsView({
    required this.habits,
    required this.checkInsMap,
    required this.streaks,
    required this.loading,
    required this.selectedDate,
    required this.onCheckIn,
    required this.onEditHabit,
    required this.onDeleteHabit,
    required this.onAddHabit,
    required this.onReorderGroup,
  });

  Map<String, List<HabitModel>> _groupedForDate(DateTime date) {
    const order = ['morning', 'afternoon', 'evening', 'anytime'];
    final map = <String, List<HabitModel>>{};
    for (final h in habits) {
      if (!h.isActiveOnDate(date)) continue;
      map.putIfAbsent(h.timeSlot, () => []).add(h);
    }
    final sorted = <String, List<HabitModel>>{};
    for (final k in order) {
      if (map.containsKey(k)) sorted[k] = map[k]!;
    }
    return sorted;
  }

  String _slotLabel(String slot) {
    final lang = LocaleService.instance.localeCode;
    switch (slot) {
      case 'morning':
        if (lang == 'en') return '🌅 Morning';
        if (lang == 'ja') return '🌅 朝';
        if (lang == 'es') return '🌅 Mañana';
        return '🌅 早上';
      case 'afternoon':
        if (lang == 'en') return '☀️ Afternoon';
        if (lang == 'ja') return '☀️ 昼';
        if (lang == 'es') return '☀️ Tarde';
        return '☀️ 午后';
      case 'evening':
        if (lang == 'en') return '🌙 Evening';
        if (lang == 'ja') return '🌙 夜';
        if (lang == 'es') return '🌙 Noche';
        return '🌙 晚上';
      default:
        if (lang == 'en') return '⚡ Anytime';
        if (lang == 'ja') return '⚡ いつでも';
        if (lang == 'es') return '⚡ Cualquier hora';
        return '⚡ 任意时间';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    final grouped = _groupedForDate(selectedDate);
    if (habits.isEmpty || grouped.isEmpty) {
      return _HabitsEmpty(onAdd: onAddHabit);
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
      children: [
        for (final entry in grouped.entries) ...[
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 2, left: 4),
            child: Text(_slotLabel(entry.key),
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted)),
          ),
          GlassContainer(
            padding: EdgeInsets.zero,
            borderRadius: 18,
            child: ReorderableListView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              onReorder: (oldIdx, newIdx) {
                if (newIdx > oldIdx) newIdx -= 1;
                onReorderGroup(entry.key, oldIdx, newIdx);
              },
              proxyDecorator: (child, index, animation) => Material(
                color: Colors.transparent,
                child: child,
              ),
              children: [
                for (int i = 0; i < entry.value.length; i++)
                  ReorderableDelayedDragStartListener(
                    key: Key('habit_${entry.value[i].id}'),
                    index: i,
                    child: _HabitRow(
                      number: i + 1,
                      habit: entry.value[i],
                      checkIn: checkInsMap[entry.value[i].id],
                      streak: streaks[entry.value[i].id] ?? 0,
                      isLast: i == entry.value.length - 1,
                      onTap: () => onCheckIn(entry.value[i]),
                      onEdit: () => onEditHabit(entry.value[i]),
                      onDelete: () => onDeleteHabit(entry.value[i]),
                      selectedDate: selectedDate,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

// ─── Habit Row ──────────────────────────────────────────────────────────────

class _HabitRow extends StatefulWidget {
  final int number;
  final HabitModel habit;
  final HabitCheckIn? checkIn;
  final int streak;
  final bool isLast;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final DateTime selectedDate;

  const _HabitRow({
    required this.number,
    required this.habit,
    this.checkIn,
    required this.streak,
    required this.isLast,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
    required this.selectedDate,
  });

  @override
  State<_HabitRow> createState() => _HabitRowState();
}

class _HabitRowState extends State<_HabitRow> {
  late final ConfettiController _confetti;

  @override
  void initState() {
    super.initState();
    _confetti = ConfettiController(
      duration: const Duration(milliseconds: 900),
    );
  }

  @override
  void didUpdateWidget(_HabitRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final wasNotDone = oldWidget.checkIn?.isCompleted != true;
    final isDoneNow = widget.checkIn?.isCompleted == true;
    final isSameDate = DateUtils.isSameDay(oldWidget.selectedDate, widget.selectedDate);
    if (isSameDate && wasNotDone && isDoneNow) {
      _confetti.play();
    }
  }

  @override
  void dispose() {
    _confetti.dispose();
    super.dispose();
  }

  void _showHabitActions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.18),
      builder: (ctx) => SafeArea(
        child: Container(
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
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
            children: [
              const SizedBox(height: 12),
              Container(
                width: 36, height: 4,
                decoration: BoxDecoration(
                  color: AppColors.muted.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
                child: Row(
                  children: [
                    Text(widget.habit.emoji, style: const TextStyle(fontSize: 22)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        widget.habit.title,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: AppColors.border.withValues(alpha: 0.5), indent: 16, endIndent: 16),
              InkWell(
                onTap: () { Navigator.pop(ctx); widget.onEdit(); },
                borderRadius: const BorderRadius.vertical(top: Radius.circular(0)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  child: Row(
                    children: [
                      Container(
                        width: 36, height: 36,
                        decoration: BoxDecoration(
                          color: AppColors.accentBlue.withValues(alpha: 0.10),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.edit_outlined, color: AppColors.accentBlue, size: 18),
                      ),
                      const SizedBox(width: 14),
                      const Text('编辑', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
                    ],
                  ),
                ),
              ),
              Divider(height: 1, color: AppColors.border.withValues(alpha: 0.3), indent: 16, endIndent: 16),
              InkWell(
                onTap: () { Navigator.pop(ctx); widget.onDelete(); },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  child: Row(
                    children: [
                      Container(
                        width: 36, height: 36,
                        decoration: BoxDecoration(
                          color: AppColors.accentRed.withValues(alpha: 0.10),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.delete_outline, color: AppColors.accentRed, size: 18),
                      ),
                      const SizedBox(width: 14),
                      Text('删除', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.accentRed)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDone = widget.checkIn?.isCompleted == true;
    final color = widget.habit.color;

    return GestureDetector(
      onTap: widget.onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          border: widget.isLast
              ? null
              : Border(
                  bottom: BorderSide(
                    color: AppColors.border.withValues(alpha: 0.5),
                    width: 0.8,
                  ),
                ),
        ),
        child: Row(
          children: [
            // Row number
            SizedBox(
              width: 20,
              child: Text(
                '${widget.number}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted.withValues(alpha: 0.5),
                ),
              ),
            ),
            const SizedBox(width: 8),
            // Emoji in colored circle
            Container(
              width: 32, height: 32,
              decoration: BoxDecoration(
                color: color.withValues(alpha: isDone ? 0.2 : 0.1),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(widget.habit.emoji, style: const TextStyle(fontSize: 16)),
              ),
            ),
            const SizedBox(width: 10),
            // Title + subtitle
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    widget.habit.title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: isDone ? AppColors.muted : AppColors.fg,
                      decoration: isDone ? TextDecoration.lineThrough : null,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (widget.habit.type == HabitType.quantifiable &&
                      widget.checkIn?.quantity != null) ...[
                    const SizedBox(height: 1),
                    Text(
                      '${widget.checkIn!.quantity!.toStringAsFixed(widget.checkIn!.quantity! % 1 == 0 ? 0 : 1)} ${widget.habit.unit ?? ''}',
                      style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600),
                    ),
                  ],
                ],
              ),
            ),
            // Streak
            if (widget.streak > 0) ...[
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('🔥', style: TextStyle(fontSize: 12)),
                  Text(
                    '${widget.streak}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.accentOrange,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(width: 10),
            // Check button + confetti overlay
            Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                GestureDetector(
                  onTap: widget.onTap,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 32, height: 32,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isDone ? color : color.withValues(alpha: 0.10),
                      border: isDone
                          ? null
                          : Border.all(
                              color: color.withValues(alpha: 0.45),
                              width: 1.5,
                            ),
                    ),
                    child: Center(
                      child: AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 200),
                        style: TextStyle(fontSize: isDone ? 16 : 13),
                        child: Text(widget.habit.emoji),
                      ),
                    ),
                  ),
                ),
                ConfettiWidget(
                  confettiController: _confetti,
                  blastDirectionality: BlastDirectionality.explosive,
                  numberOfParticles: 22,
                  maxBlastForce: 30,
                  minBlastForce: 12,
                  emissionFrequency: 0.30,
                  gravity: 0.42,
                  shouldLoop: false,
                  colors: const [
                    Color(0xFFFB923C),
                    Color(0xFF60A5FA),
                    Color(0xFF34D399),
                    Color(0xFFA78BFA),
                    Color(0xFFF472B6),
                    Color(0xFFFBBF24),
                  ],
                  minimumSize: const Size(3, 3),
                  maximumSize: const Size(7, 7),
                ),
              ],
            ),
            // More menu → custom bottom sheet
            GestureDetector(
              onTap: () => _showHabitActions(context),
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(Icons.more_vert,
                    size: 18, color: AppColors.muted.withValues(alpha: 0.5)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HabitsEmpty extends StatelessWidget {
  final VoidCallback onAdd;
  const _HabitsEmpty({required this.onAdd});

  @override
  Widget build(BuildContext context) {
    final lang = LocaleService.instance.localeCode;
    String emptyTitle = '还没有习惯';
    String emptySub = '点击右上角 + 创建你的第一个习惯';
    String btnText = '创建习惯';

    if (lang == 'en') {
      emptyTitle = 'No habits yet';
      emptySub = 'Tap the + in the top right to start';
      btnText = 'Create Habit';
    } else if (lang == 'ja') {
      emptyTitle = '習慣がまだありません';
      emptySub = '右上の「+」をタップして始めましょう';
      btnText = '習慣を作成';
    } else if (lang == 'es') {
      emptyTitle = 'Sin hábitos aún';
      emptySub = 'Toca el + arriba para empezar';
      btnText = 'Crear Hábito';
    }

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 80, height: 80,
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.07),
              shape: BoxShape.circle,
            ),
            child: const Center(
              child: Text('🎯', style: TextStyle(fontSize: 36)),
            ),
          ),
          const SizedBox(height: 16),
          Text(emptyTitle,
              style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.fg)),
          const SizedBox(height: 6),
          Text(emptySub,
              style: TextStyle(fontSize: 13, color: AppColors.muted)),
          const SizedBox(height: 20),
          GestureDetector(
            onTap: onAdd,
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.accent,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(btnText,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Tasks View ─────────────────────────────────────────────────────────────

class _TasksView extends StatelessWidget {
  final List<TaskModel> tasks;
  final _ViewMode viewMode;
  final List<TaskModel> allTasks;
  final DateTime selectedDate;
  final bool loading;
  final void Function(TaskModel) onTap;
  final void Function(TaskModel) onToggle;
  final void Function(TaskModel) onDelete;
  final VoidCallback onAdd;
  final String dateLabel;

  const _TasksView({
    required this.tasks,
    required this.viewMode,
    required this.allTasks,
    required this.selectedDate,
    required this.loading,
    required this.onTap,
    required this.onToggle,
    required this.onDelete,
    required this.onAdd,
    required this.dateLabel,
  });

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (viewMode == _ViewMode.schedule) {
      return ScheduleView(
        allTasks: allTasks,
        onTapTask: onTap,
        initialDate: selectedDate,
      );
    }
    return CustomScrollView(
      slivers: [
        if (tasks.isNotEmpty)
          _TaskList(
            tasks: tasks,
            onTap: onTap,
            onToggle: onToggle,
            onDelete: onDelete,
          ),
        if (tasks.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 60),
              child: Center(
                child: Text(
                  context.l10n.noTasksFor(dateLabel),
                  style: const TextStyle(color: AppColors.muted),
                ),
              ),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 100)),
      ],
    );
  }
}

// ─── App Bar ────────────────────────────────────────────────────────────────

class _AppBar extends StatefulWidget {
  final DateTime selectedDate;
  final void Function(DateTime) onDateSelected;
  final List<HabitModel> habits;
  final Map<String, List<HabitCheckIn>> weekCheckIns;
  final int streak;

  final String dateLabel;
  final bool isToday;
  final VoidCallback onPickDate;
  final VoidCallback onPrevDay;
  final VoidCallback onNextDay;
  final VoidCallback onGoToday;
  final int doneCount;
  final int totalCount;
  final _ViewMode viewMode;
  final VoidCallback onToggleView;
  final _HomeTab currentTab;
  final bool showViewToggle;

  const _AppBar({
    required this.selectedDate,
    required this.onDateSelected,
    required this.habits,
    required this.weekCheckIns,
    required this.streak,
    required this.dateLabel,
    required this.isToday,
    required this.onPickDate,
    required this.onPrevDay,
    required this.onNextDay,
    required this.onGoToday,
    required this.doneCount,
    required this.totalCount,
    required this.viewMode,
    required this.onToggleView,
    required this.currentTab,
    required this.showViewToggle,
  });

  @override
  State<_AppBar> createState() => _AppBarState();
}

class _AppBarState extends State<_AppBar> {
  static final DateTime _anchorSunday = DateTime(2026, 1, 4); // 2026年第一个周日作为基准锚点
  late PageController _pageController;
  bool _isUserScrolling = false;

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  DateTime _getSunday(DateTime d) {
    return d.subtract(Duration(days: d.weekday % 7));
  }

  int _getPageIndex(DateTime d) {
    final sun = _getSunday(d);
    final diffDays = sun.difference(_anchorSunday).inDays;
    return 10000 + (diffDays / 7).round();
  }

  DateTime _getSundayFromPage(int p) {
    final weekDiff = p - 10000;
    return _anchorSunday.add(Duration(days: weekDiff * 7));
  }

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: _getPageIndex(widget.selectedDate));
  }

  @override
  void didUpdateWidget(_AppBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final targetPage = _getPageIndex(widget.selectedDate);
    if (targetPage != _getPageIndex(oldWidget.selectedDate)) {
      if (_pageController.hasClients && _pageController.page?.round() != targetPage) {
        _pageController.jumpToPage(targetPage);
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  String _formatYearMonth(DateTime date) {
    final lang = LocaleService.instance.localeCode;
    final monthsEn = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final monthsEs = ['Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun', 'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic'];
    final monthsJa = ['1月', '2月', '3月', '4月', '5月', '6月', '7月', '8月', '9月', '10月', '11月', '12月'];
    final monthIdx = (date.month - 1).clamp(0, 11);
    if (lang == 'en') {
      return '${monthsEn[monthIdx]} ${date.year}';
    } else if (lang == 'es') {
      return '${monthsEs[monthIdx]} ${date.year}';
    } else if (lang == 'ja') {
      return '${date.year}年 ${monthsJa[monthIdx]}';
    } else {
      return '${date.year}年${date.month}月';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = ThemeService.instance.isDarkBackground;
    final textFg = isDark ? const Color(0xFFF3F4F6) : AppColors.fg;
    final textMuted = isDark ? const Color(0xFF9CA3AF) : AppColors.muted;
    final viewToggleBg = isDark ? Colors.black.withValues(alpha: 0.3) : Colors.white.withValues(alpha: 0.5);

    return Container(
      color: Colors.transparent,
      padding: EdgeInsets.fromLTRB(
          16, MediaQuery.of(context).padding.top + 4, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 顶部：[2026年5月 v]                     [🔥1]  [视图切换]  [+]
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              GestureDetector(
                onTap: widget.onPickDate,
                behavior: HitTestBehavior.opaque,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _formatYearMonth(widget.selectedDate),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.fg,
                      ),
                    ),
                    const SizedBox(width: 3),
                    const Icon(Icons.keyboard_arrow_down_rounded,
                        size: 18, color: AppColors.fg),
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.streak > 0) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.orange.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Text('🔥', style: TextStyle(fontSize: 12)),
                          const SizedBox(width: 3),
                          Text(
                            '${widget.streak}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Colors.orange,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (widget.showViewToggle) ...[
                    GestureDetector(
                      onTap: widget.onToggleView,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: widget.viewMode == _ViewMode.schedule
                              ? AppColors.accent.withValues(alpha: 0.15)
                              : Colors.white.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: widget.viewMode == _ViewMode.schedule
                                ? AppColors.accent
                                : AppColors.muted.withValues(alpha: 0.2),
                            width: 1.0,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              widget.viewMode == _ViewMode.schedule
                                  ? Icons.view_list_rounded
                                  : Icons.calendar_view_week_rounded,
                              color: widget.viewMode == _ViewMode.schedule
                                  ? AppColors.accent
                                  : AppColors.fg,
                              size: 14,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '视图',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: widget.viewMode == _ViewMode.schedule
                                    ? AppColors.accent
                                    : AppColors.fg,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  // Inline progress badge (tasks tab, list view only)
                  if (widget.showViewToggle &&
                      widget.viewMode == _ViewMode.list &&
                      widget.totalCount > 0) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.accent.withValues(alpha: 0.09),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        context.l10n.doneProgress(widget.doneCount, widget.totalCount),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.accent.withValues(alpha: 0.85),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          // 第二行：具有物理滑动动效的 PageView.builder 横向周历
          NotificationListener<ScrollNotification>(
            onNotification: (scrollNotification) {
              if (scrollNotification is ScrollStartNotification) {
                _isUserScrolling = true;
              } else if (scrollNotification is ScrollEndNotification) {
                _isUserScrolling = false;
              }
              return false;
            },
            child: SizedBox(
              height: 64, // 更宽裕的高度，确保圆环不被底部裁剪
              child: PageView.builder(
                controller: _pageController,
                onPageChanged: (pageIndex) {
                  if (!_isUserScrolling) return; // 只响应用户物理滑动引发的切页
                  final pageSunday = _getSundayFromPage(pageIndex);
                  
                  // 保持原来的星期偏移量（比如周四 -> 切页后还是周四）
                  final weekdayOffset = widget.selectedDate.difference(_getSunday(widget.selectedDate)).inDays;
                  final newDate = pageSunday.add(Duration(days: weekdayOffset));
                  
                  if (!_isSameDay(newDate, widget.selectedDate)) {
                    widget.onDateSelected(newDate);
                  }
                },
                itemBuilder: (context, pageIndex) {
                  final pageSunday = _getSundayFromPage(pageIndex);
                  final days = List.generate(7, (i) => pageSunday.add(Duration(days: i)));
                  
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: days.map((day) {
                      final isSelected = _isSameDay(day, widget.selectedDate);
                      final isToday = _isSameDay(day, DateTime.now());
                      final lang = LocaleService.instance.localeCode;
                      List<String> labels = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
                      if (lang == 'en') {
                        labels = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
                      } else if (lang == 'es') {
                        labels = ['Dom', 'Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb'];
                      } else if (lang == 'ja') {
                        labels = ['日', '月', '火', '水', '木', '金', '土'];
                      }
                      final dayOfWeekLabel = labels[day.weekday % 7];

                      final activeHabits =
                          widget.habits.where((h) => h.isActiveOnDate(day)).toList();
                      final dayKey = '${day.year}-${day.month}-${day.day}';
                      final checkedInCount = widget.weekCheckIns[dayKey]?.length ?? 0;
                      final progress = activeHabits.isEmpty
                          ? 0.0
                          : (checkedInCount / activeHabits.length).clamp(0.0, 1.0);

                      final dayBgColor = isSelected
                          ? (isDark ? Colors.white.withValues(alpha: 0.16) : Colors.white.withValues(alpha: 0.5))
                          : Colors.transparent;

                      return Expanded(
                        child: GestureDetector(
                          onTap: () {
                            if (!_isSameDay(day, widget.selectedDate)) {
                              widget.onDateSelected(day);
                            }
                          },
                          behavior: HitTestBehavior.opaque,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            decoration: BoxDecoration(
                              color: dayBgColor,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isSelected
                                    ? (isDark ? Colors.white.withValues(alpha: 0.25) : Colors.white.withValues(alpha: 0.7))
                                    : Colors.transparent,
                                width: 1.0,
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  dayOfWeekLabel,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                    color: isSelected
                                        ? textFg
                                        : textMuted.withValues(alpha: 0.7),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                _buildDayCircle(progress, '${day.day}', isSelected, isToday, activeHabits.isNotEmpty, isDark),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDayCircle(
      double progress, String dayStr, bool isSelected, bool isToday, bool hasHabits, bool isDark) {
    final Color activeColor = progress >= 0.999
        ? const Color(0xFF10B981) // 100% 满额用漂亮的翡翠绿
        : const Color(0xFFFBBF24); // 部分完成用金橙黄色

    final Color bgColor = isSelected
        ? (isDark ? Colors.white.withValues(alpha: 0.12) : Colors.black.withValues(alpha: 0.12))
        : (isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.05));

    final textFg = isDark ? const Color(0xFFF3F4F6) : AppColors.fg;
    final textMuted = isDark ? const Color(0xFF9CA3AF) : AppColors.muted;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: progress),
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOut,
      builder: (context, value, _) {
        final showFullSolid = value >= 0.999 && hasHabits;
        return CustomPaint(
          painter: _ProgressCirclePainter(
            progress: hasHabits ? value : 0.0,
            activeColor: activeColor,
            backgroundColor: bgColor,
            isFull: showFullSolid,
          ),
          child: Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: isToday && !showFullSolid
                ? BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.accent.withValues(alpha: 0.5),
                      width: 1.2,
                    ),
                  )
                : null,
            child: Text(
              dayStr,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: showFullSolid
                    ? Colors.white
                    : (isSelected ? AppColors.fg : AppColors.muted),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ─── Progress Circle Painter ──────────────────────────────────────────────────

class _ProgressCirclePainter extends CustomPainter {
  final double progress;
  final Color activeColor;
  final Color backgroundColor;
  final bool isFull;

  _ProgressCirclePainter({
    required this.progress,
    required this.activeColor,
    required this.backgroundColor,
    required this.isFull,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    // Background circle
    final bgPaint = Paint()
      ..color = backgroundColor
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius, bgPaint);

    if (progress > 0) {
      if (isFull) {
        // Fully complete: Solid active color
        final fullPaint = Paint()
          ..color = activeColor
          ..style = PaintingStyle.fill;
        canvas.drawCircle(center, radius, fullPaint);
      } else {
        // Partial: Draw a sector (pie segment) starting from top (-90 degrees)
        final arcPaint = Paint()
          ..color = activeColor
          ..style = PaintingStyle.fill;

        final rect = Rect.fromCircle(center: center, radius: radius);
        canvas.drawArc(
          rect,
          -3.1415926 / 2, // Start from top (-90 degrees)
          2 * 3.1415926 * progress, // Sweep angle
          true, // Draw sector (pie slice)
          arcPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ProgressCirclePainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.isFull != isFull;
  }
}

// ─── Task List ───────────────────────────────────────────────────────────────

class _TaskList extends StatelessWidget {
  final List<TaskModel> tasks;
  final void Function(TaskModel) onTap;
  final void Function(TaskModel) onToggle;
  final void Function(TaskModel) onDelete;

  const _TaskList({
    required this.tasks,
    required this.onTap,
    required this.onToggle,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate(
          (ctx, i) {
            final t = tasks[i];
            return Dismissible(
              key: Key(t.id),
              direction: DismissDirection.endToStart,
              confirmDismiss: (_) async => true,
              onDismissed: (_) => onDelete(t),
              background: Container(
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: AppColors.accentRed,
                  borderRadius: BorderRadius.circular(18),
                ),
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 22),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.delete_outline,
                        color: Colors.white, size: 22),
                    const SizedBox(height: 2),
                    Text(context.l10n.delete,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 10)),
                  ],
                ),
              ),
              child: TaskCard(
                key: ValueKey(t.id),
                task: t,
                onTap: () => onTap(t),
                onToggle: () => onToggle(t),
              ),
            );
          },
          childCount: tasks.length,
        ),
      ),
    );
  }
}

