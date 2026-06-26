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
import '../../widgets/task_card.dart';
import '../../widgets/task_detail_sheet.dart';
import '../../widgets/add_task_sheet.dart';
import '../../widgets/add_habit_sheet.dart';
import '../../widgets/habit_checkin_sheet.dart';
import '../../widgets/glass_container.dart';
import 'schedule_view.dart';

enum _ViewMode { list, schedule }

enum _HomeTab { habits, tasks }

enum _TaskTimeSection { noTime, morning, afternoon }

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

  _HomeTab _currentTab = _HomeTab.tasks;

  bool get _habitEntryEnabled => false;

  static const _prefKeyViewMode = 'home_view_mode';
  static const _prefKeyTab = 'home_tab_v1';
  static const _prefKeyHabitOrder = 'habit_order_v1';

  @override
  void initState() {
    super.initState();
    _loadPrefs();
    _load();
    if (_habitEntryEnabled) {
      _loadHabits();
      _loadWeekCheckIns();
    }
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
    final savedOrder = prefs.getStringList(_prefKeyHabitOrder);
    if (mounted) {
      setState(() {
        if (savedMode == 'schedule') _viewMode = _ViewMode.schedule;
        _currentTab = _HomeTab.tasks;
        if (savedOrder != null) _habitOrder = savedOrder;
      });
      widget.onSubTabChanged?.call(true);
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
        newOrder.addAll(
          _sortedHabits.where((h) => h.timeSlot == s).map((h) => h.id),
        );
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
      _prefKeyViewMode,
      mode == _ViewMode.schedule ? 'schedule' : 'list',
    );
  }

  Future<void> _saveTabPreference(_HomeTab tab) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefKeyTab,
      tab == _HomeTab.tasks ? 'tasks' : 'habits',
    );
  }

  void _onReload() {
    _load();
    if (_habitEntryEnabled) {
      _loadHabits();
      _loadWeekCheckIns();
    }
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
            final current = _tasks.firstWhere(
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
          SnackBar(
            content: Text('创建失败: $e'),
            behavior: SnackBarBehavior.floating,
          ),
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
      if (_habitEntryEnabled) await _reloadCheckIns();
    }
  }

  void _goToToday() async {
    setState(() => _selectedDate = DateTime.now());
    if (_habitEntryEnabled) await _reloadCheckIns();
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
                    if (_habitEntryEnabled) await _reloadCheckIns();
                  },
                  tasks: _tasks,
                  isToday: _isSameDay(_selectedDate, DateTime.now()),
                  onPickDate: _pickDate,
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
                  showViewToggle: true,
                ),
                if (_habitEntryEnabled)
                  _TabBar(
                    currentTab: _currentTab,
                    onTabChanged: (tab) {
                      setState(() => _currentTab = tab);
                      _saveTabPreference(tab);
                      widget.onSubTabChanged?.call(tab == _HomeTab.tasks);
                    },
                  ),
                // Tasks only
                Expanded(
                  child: _habitEntryEnabled && _currentTab == _HomeTab.habits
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

  const _TabItem({
    required this.label,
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
            child: Text(
              _slotLabel(entry.key),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.muted,
              ),
            ),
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
              proxyDecorator: (child, index, animation) =>
                  Material(color: Colors.transparent, child: child),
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
    _confetti = ConfettiController(duration: const Duration(milliseconds: 900));
  }

  @override
  void didUpdateWidget(_HabitRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final wasNotDone = oldWidget.checkIn?.isCompleted != true;
    final isDoneNow = widget.checkIn?.isCompleted == true;
    final isSameDate = DateUtils.isSameDay(
      oldWidget.selectedDate,
      widget.selectedDate,
    );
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
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.muted.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
                child: Row(
                  children: [
                    Text(
                      widget.habit.emoji,
                      style: const TextStyle(fontSize: 22),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        widget.habit.title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              Divider(
                height: 1,
                color: AppColors.border.withValues(alpha: 0.5),
                indent: 16,
                endIndent: 16,
              ),
              InkWell(
                onTap: () {
                  Navigator.pop(ctx);
                  widget.onEdit();
                },
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(0),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: AppColors.accentBlue.withValues(alpha: 0.10),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.edit_outlined,
                          color: AppColors.accentBlue,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 14),
                      const Text(
                        '编辑',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Divider(
                height: 1,
                color: AppColors.border.withValues(alpha: 0.3),
                indent: 16,
                endIndent: 16,
              ),
              InkWell(
                onTap: () {
                  Navigator.pop(ctx);
                  widget.onDelete();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: AppColors.accentRed.withValues(alpha: 0.10),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.delete_outline,
                          color: AppColors.accentRed,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Text(
                        '删除',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: AppColors.accentRed,
                        ),
                      ),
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
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: color.withValues(alpha: isDone ? 0.2 : 0.1),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(
                  widget.habit.emoji,
                  style: const TextStyle(fontSize: 16),
                ),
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
                      style: TextStyle(
                        fontSize: 11,
                        color: color,
                        fontWeight: FontWeight.w600,
                      ),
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
                    width: 32,
                    height: 32,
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
                child: Icon(
                  Icons.more_vert,
                  size: 18,
                  color: AppColors.muted.withValues(alpha: 0.5),
                ),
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
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.07),
              shape: BoxShape.circle,
            ),
            child: const Center(
              child: Text('🎯', style: TextStyle(fontSize: 36)),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            emptyTitle,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.fg,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            emptySub,
            style: TextStyle(fontSize: 13, color: AppColors.muted),
          ),
          const SizedBox(height: 20),
          GestureDetector(
            onTap: onAdd,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.accent,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                btnText,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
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
  final List<TaskModel> tasks;
  final bool isToday;
  final VoidCallback onPickDate;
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
    required this.tasks,
    required this.isToday,
    required this.onPickDate,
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

class _AppBarState extends State<_AppBar> with SingleTickerProviderStateMixin {
  late DateTime _displayMonth;
  bool _monthMode = false;
  late AnimationController _expandCtrl;
  late Animation<double> _expandAnim;
  double _dragAccum = 0;

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  void initState() {
    super.initState();
    _displayMonth = DateTime(
      widget.selectedDate.year,
      widget.selectedDate.month,
    );
    _expandCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _expandAnim = CurvedAnimation(parent: _expandCtrl, curve: Curves.easeInOut);
  }

  @override
  void didUpdateWidget(_AppBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isSameDay(oldWidget.selectedDate, widget.selectedDate)) {
      _displayMonth = DateTime(
        widget.selectedDate.year,
        widget.selectedDate.month,
      );
    }
  }

  @override
  void dispose() {
    _expandCtrl.dispose();
    super.dispose();
  }

  String _formatYearMonth(DateTime date) {
    final lang = LocaleService.instance.localeCode;
    final monthsEn = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final monthsEs = [
      'Ene',
      'Feb',
      'Mar',
      'Abr',
      'May',
      'Jun',
      'Jul',
      'Ago',
      'Sep',
      'Oct',
      'Nov',
      'Dic',
    ];
    final monthsJa = [
      '1月',
      '2月',
      '3月',
      '4月',
      '5月',
      '6月',
      '7月',
      '8月',
      '9月',
      '10月',
      '11月',
      '12月',
    ];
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

  DateTime _dayOnly(DateTime date) => DateTime(date.year, date.month, date.day);

  String _dateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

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
    for (var i = 0; i < dates.length; i += 7) {
      rows.add(dates.skip(i).take(7).toList());
    }
    return rows;
  }

  int _weekRowIndex(List<List<DateTime>> rows, DateTime date) {
    for (var i = 0; i < rows.length; i++) {
      if (rows[i].any((d) => _isSameDay(d, date))) return i;
    }
    return 0;
  }

  _TaskDayStatus _mergeStatus(
    _TaskDayStatus? oldStatus,
    _TaskDayStatus newStatus,
  ) {
    if (oldStatus == null || oldStatus == newStatus) return newStatus;
    return _TaskDayStatus.both;
  }

  Map<String, _TaskDayStatus> get _taskStatusByDate {
    final map = <String, _TaskDayStatus>{};
    for (final task in widget.tasks) {
      final day = _dayOnly(task.dueDate ?? task.createdAt);
      final status = task.isDone ? _TaskDayStatus.done : _TaskDayStatus.pending;
      final key = _dateKey(day);
      map[key] = _mergeStatus(map[key], status);
    }
    return map;
  }

  void _toggleCalendarMode() {
    if (_monthMode) {
      setState(() {
        _monthMode = false;
        _displayMonth = DateTime(
          widget.selectedDate.year,
          widget.selectedDate.month,
        );
      });
      _expandCtrl.reverse();
    } else {
      setState(() => _monthMode = true);
      _expandCtrl.forward();
    }
  }

  void _shiftMonth(int offset) {
    setState(() {
      _displayMonth = DateTime(
        _displayMonth.year,
        _displayMonth.month + offset,
      );
    });
  }

  void _onDragUpdate(DragUpdateDetails details) {
    _dragAccum += details.delta.dy;
    if (_dragAccum > 14 && !_monthMode) {
      setState(() => _monthMode = true);
      _expandCtrl.forward();
    }
    if (_dragAccum < -14 && _monthMode) {
      setState(() {
        _monthMode = false;
        _displayMonth = DateTime(
          widget.selectedDate.year,
          widget.selectedDate.month,
        );
      });
      _expandCtrl.reverse();
    }
  }

  void _onDragEnd(DragEndDetails _) => _dragAccum = 0;

  String _emptyTaskSummary(String locale) {
    if (locale.startsWith('zh')) return '暂无待办';
    if (locale.startsWith('ja')) return '予定なし';
    if (locale.startsWith('es')) return 'Sin tareas';
    return 'No tasks';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final selectedDate = _dayOnly(widget.selectedDate);
    final today = _dayOnly(DateTime.now());
    final rows = _calendarRows(_displayMonth);
    final weekRowIndex = _weekRowIndex(rows, selectedDate);
    final dateText = TaskFormat.dateLabel(l10n, selectedDate, today);
    final statusText = widget.totalCount > 0
        ? l10n.doneProgress(widget.doneCount, widget.totalCount)
        : _emptyTaskSummary(l10n.localeName);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        14,
        MediaQuery.of(context).padding.top + 4,
        14,
        8,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.navToday,
                  style: const TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    color: AppColors.fg,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '$dateText · $statusText',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AppColors.muted.withValues(alpha: 0.82),
                  ),
                ),
              ],
            ),
          ),
          GestureDetector(
            onVerticalDragUpdate: _onDragUpdate,
            onVerticalDragEnd: _onDragEnd,
            child: Container(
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
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 8, 4),
                    child: Row(
                      children: [
                        GestureDetector(
                          onTap: widget.onPickDate,
                          behavior: HitTestBehavior.opaque,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _formatYearMonth(_displayMonth),
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.fg,
                                ),
                              ),
                              const SizedBox(width: 3),
                              const Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 18,
                                color: AppColors.muted,
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        if (!widget.isToday)
                          _CalendarTextButton(
                            label: l10n.today,
                            onTap: widget.onGoToday,
                          ),
                        if (widget.showViewToggle)
                          _CalendarIconButton(
                            icon: widget.viewMode == _ViewMode.schedule
                                ? Icons.view_list_rounded
                                : Icons.calendar_view_week_rounded,
                            color: widget.viewMode == _ViewMode.schedule
                                ? AppColors.accent
                                : AppColors.muted,
                            onTap: widget.onToggleView,
                          ),
                        if (_monthMode)
                          Row(
                            children: [
                              _CalendarIconButton(
                                icon: Icons.chevron_left_rounded,
                                onTap: () => _shiftMonth(-1),
                              ),
                              _CalendarIconButton(
                                icon: Icons.chevron_right_rounded,
                                onTap: () => _shiftMonth(1),
                              ),
                            ],
                          ),
                        _CalendarIconButton(
                          icon: _monthMode
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          onTap: _toggleCalendarMode,
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Row(
                      children: TaskFormat.weekdayShort(l10n)
                          .map(
                            (label) => Expanded(
                              child: Center(
                                child: Text(
                                  label,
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
                  _TaskCalendarGrid(
                    expandAnim: _expandAnim,
                    displayMonth: _displayMonth,
                    selectedDate: selectedDate,
                    today: today,
                    statusMap: _taskStatusByDate,
                    rows: rows,
                    weekRowIndex: weekRowIndex,
                    onSelectDate: (date) {
                      setState(() {
                        _displayMonth = DateTime(date.year, date.month);
                      });
                      widget.onDateSelected(date);
                    },
                  ),
                  const SizedBox(height: 6),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum _TaskDayStatus { done, pending, both }

class _TaskCalendarGrid extends StatelessWidget {
  final Animation<double> expandAnim;
  final DateTime displayMonth;
  final DateTime selectedDate;
  final DateTime today;
  final Map<String, _TaskDayStatus> statusMap;
  final List<List<DateTime>> rows;
  final int weekRowIndex;
  final void Function(DateTime) onSelectDate;

  const _TaskCalendarGrid({
    required this.expandAnim,
    required this.displayMonth,
    required this.selectedDate,
    required this.today,
    required this.statusMap,
    required this.rows,
    required this.weekRowIndex,
    required this.onSelectDate,
  });

  String _dateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    const rowHeight = 44.0;
    final rowCount = rows.length;

    return AnimatedBuilder(
      animation: expandAnim,
      builder: (_, __) {
        final t = expandAnim.value;
        final height = rowHeight + t * ((rowCount - 1) * rowHeight);

        return ClipRect(
          child: SizedBox(
            height: height,
            child: Stack(
              children: List.generate(rowCount, (rowIndex) {
                final row = rows[rowIndex];
                final naturalTop = rowIndex * rowHeight;
                final weekTop = (rowIndex - weekRowIndex) * rowHeight;
                final top = weekTop + t * (naturalTop - weekTop);
                final opacity = rowIndex == weekRowIndex
                    ? 1.0
                    : t.clamp(0.0, 1.0);

                return Positioned(
                  top: top,
                  left: 6,
                  right: 6,
                  height: rowHeight,
                  child: Opacity(
                    opacity: opacity,
                    child: Row(
                      children: row.map((date) {
                        final isSelected = _sameDay(date, selectedDate);
                        final isToday = _sameDay(date, today);
                        final isCurrent = date.month == displayMonth.month;
                        final status = statusMap[_dateKey(date)];

                        return Expanded(
                          child: GestureDetector(
                            onTap: () => onSelectDate(date),
                            behavior: HitTestBehavior.opaque,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 160),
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
                                SizedBox(
                                  height: 6,
                                  child: status == null
                                      ? null
                                      : Row(
                                          mainAxisSize: MainAxisSize.min,
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            if (status == _TaskDayStatus.done ||
                                                status == _TaskDayStatus.both)
                                              _CalendarDot(
                                                color: isSelected
                                                    ? Colors.white.withValues(
                                                        alpha: 0.82,
                                                      )
                                                    : AppColors.accentGreen,
                                              ),
                                            if (status == _TaskDayStatus.both)
                                              const SizedBox(width: 2),
                                            if (status ==
                                                    _TaskDayStatus.pending ||
                                                status == _TaskDayStatus.both)
                                              _CalendarDot(
                                                color: isSelected
                                                    ? Colors.white.withValues(
                                                        alpha: 0.62,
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
}

class _CalendarIconButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _CalendarIconButton({
    required this.icon,
    this.color = AppColors.muted,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.all(7),
        child: Icon(icon, size: 22, color: color),
      ),
    );
  }
}

class _CalendarTextButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _CalendarTextButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.only(left: 2),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.accent.withValues(alpha: 0.09),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AppColors.accent.withValues(alpha: 0.85),
          ),
        ),
      ),
    );
  }
}

class _CalendarDot extends StatelessWidget {
  final Color color;

  const _CalendarDot({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 5,
      height: 5,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color),
    );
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

  _TaskTimeSection _sectionFor(TaskModel task) {
    final dueDate = task.dueDate;
    if (dueDate == null || !TaskFormat.hasSpecificDueTime(task)) {
      return _TaskTimeSection.noTime;
    }
    return TaskFormat.isMorning(dueDate)
        ? _TaskTimeSection.morning
        : _TaskTimeSection.afternoon;
  }

  List<TaskModel> _sectionTasks(_TaskTimeSection section) {
    final list = tasks
        .where((task) => !task.isDone && _sectionFor(task) == section)
        .toList();
    list.sort((a, b) {
      if (section == _TaskTimeSection.noTime) {
        return b.createdAt.compareTo(a.createdAt);
      }
      final aDate = a.dueDate;
      final bDate = b.dueDate;
      if (aDate == null && bDate == null) return 0;
      if (aDate == null) return 1;
      if (bDate == null) return -1;
      return aDate.compareTo(bDate);
    });
    return list;
  }

  List<TaskModel> get _completedTasks {
    final list = tasks.where((task) => task.isDone).toList();
    list.sort((a, b) {
      final aDate = a.dueDate ?? a.updatedAt;
      final bDate = b.dueDate ?? b.updatedAt;
      return bDate.compareTo(aDate);
    });
    return list;
  }

  String _sectionLabel(BuildContext context, _TaskTimeSection section) {
    final locale = context.l10n.localeName;
    switch (section) {
      case _TaskTimeSection.noTime:
        if (locale.startsWith('zh')) return '未设时间';
        if (locale.startsWith('ja')) return '時間未設定';
        if (locale.startsWith('es')) return 'Sin hora';
        return 'No time';
      case _TaskTimeSection.morning:
        if (locale.startsWith('zh')) return '上午';
        if (locale.startsWith('ja')) return '午前';
        if (locale.startsWith('es')) return 'Mañana';
        return 'Morning';
      case _TaskTimeSection.afternoon:
        if (locale.startsWith('zh')) return '下午';
        if (locale.startsWith('ja')) return '午後';
        if (locale.startsWith('es')) return 'Tarde';
        return 'Afternoon';
    }
  }

  String _sectionCountLabel(BuildContext context, int count) {
    final locale = context.l10n.localeName;
    if (locale.startsWith('zh')) return '$count项';
    if (locale.startsWith('ja')) return '$count件';
    if (locale.startsWith('es')) {
      return count == 1 ? '1 elemento' : '$count elementos';
    }
    return count == 1 ? '1 item' : '$count items';
  }

  String _completedTitle(BuildContext context) {
    final locale = context.l10n.localeName;
    if (locale.startsWith('zh')) return '今日已完成';
    if (locale.startsWith('ja')) return '今日の完了';
    if (locale.startsWith('es')) return 'Completado hoy';
    return 'Completed today';
  }

  @override
  Widget build(BuildContext context) {
    const sectionOrder = [
      _TaskTimeSection.noTime,
      _TaskTimeSection.morning,
      _TaskTimeSection.afternoon,
    ];
    final sections = <Widget>[];
    for (final section in sectionOrder) {
      final sectionTasks = _sectionTasks(section);
      if (sectionTasks.isEmpty) continue;
      sections.add(
        _TaskSection(
          title: _sectionLabel(context, section),
          countLabel: _sectionCountLabel(context, sectionTasks.length),
          tasks: sectionTasks,
          onTap: onTap,
          onToggle: onToggle,
          onDelete: onDelete,
        ),
      );
    }
    final completedTasks = _completedTasks;
    if (completedTasks.isNotEmpty) {
      sections.add(
        _TaskSection(
          title: _completedTitle(context),
          countLabel: _sectionCountLabel(context, completedTasks.length),
          tasks: completedTasks,
          onTap: onTap,
          onToggle: onToggle,
          onDelete: onDelete,
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverList(delegate: SliverChildListDelegate(sections)),
    );
  }
}

class _TaskSection extends StatelessWidget {
  final String title;
  final String countLabel;
  final List<TaskModel> tasks;
  final void Function(TaskModel) onTap;
  final void Function(TaskModel) onToggle;
  final void Function(TaskModel) onDelete;

  const _TaskSection({
    required this.title,
    required this.countLabel,
    required this.tasks,
    required this.onTap,
    required this.onToggle,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
            child: Row(
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.fg,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  countLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.muted.withValues(alpha: 0.75),
                  ),
                ),
              ],
            ),
          ),
          ...tasks.map((task) {
            return Dismissible(
              key: Key(task.id),
              direction: DismissDirection.endToStart,
              confirmDismiss: (_) async => true,
              onDismissed: (_) => onDelete(task),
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
                    const Icon(
                      Icons.delete_outline,
                      color: Colors.white,
                      size: 22,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      context.l10n.delete,
                      style: const TextStyle(color: Colors.white, fontSize: 10),
                    ),
                  ],
                ),
              ),
              child: TaskCard(
                key: ValueKey(task.id),
                task: task,
                onTap: () => onTap(task),
                onToggle: () => onToggle(task),
              ),
            );
          }),
        ],
      ),
    );
  }
}
