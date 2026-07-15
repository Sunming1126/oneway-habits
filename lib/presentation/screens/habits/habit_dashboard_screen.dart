import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/locale/locale_service.dart';
import '../../../data/models/habit_model.dart';
import '../../../data/services/database_service.dart';
import '../../widgets/add_habit_sheet.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/glass_container.dart';
import '../../widgets/glass_datetime_picker_sheet.dart';
import '../../widgets/habit_checkin_sheet.dart';
import 'habit_stats_screen.dart';

/// 习惯仪表盘：合并「习惯」（打卡列表）与「统计」为单页。
///
/// 习惯段：按时段分组的打卡列表，支持打卡、拖拽排序、编辑/删除、添加。
/// 统计段：直接复用 [HabitStatsScreen]（热力图 / 连续天数 / 完成率）。
/// 数据全部本地（sqflite），不触达后端。
enum _DashSegment { habits, stats }

String _localizedHabitLabel() {
  final lang = LocaleService.instance.localeCode;
  if (lang == 'en') return 'Habits';
  if (lang == 'ja') return '習慣';
  if (lang == 'es') return 'Hábitos';
  return '习惯';
}

class HabitDashboardScreen extends StatefulWidget {
  final ValueNotifier<int>? reloadTrigger;
  final ValueNotifier<int>? addTrigger;

  const HabitDashboardScreen({
    super.key,
    this.reloadTrigger,
    this.addTrigger,
  });

  @override
  State<HabitDashboardScreen> createState() => _HabitDashboardScreenState();
}

class _HabitDashboardScreenState extends State<HabitDashboardScreen> {
  final _db = DatabaseService.instance;

  _DashSegment _segment = _DashSegment.habits;

  // habits
  List<HabitModel> _habits = [];
  List<String> _habitOrder = [];
  Map<String, HabitCheckIn> _checkInsMap = {};
  Map<String, int> _streaks = {};
  bool _habitsLoading = true;
  DateTime _selectedDate = DateTime.now();

  static const _prefKeyHabitOrder = 'habit_order_v1';

  @override
  void initState() {
    super.initState();
    _loadHabitOrder();
    _loadHabits();
    widget.reloadTrigger?.addListener(_onReload);
    widget.addTrigger?.addListener(_onAddTrigger);
  }

  @override
  void dispose() {
    widget.reloadTrigger?.removeListener(_onReload);
    widget.addTrigger?.removeListener(_onAddTrigger);
    super.dispose();
  }

  Future<void> _loadHabitOrder() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(_prefKeyHabitOrder);
    if (saved != null && mounted) setState(() => _habitOrder = saved);
  }

  void _onReload() => _loadHabits();

  void _onAddTrigger() {
    if (!mounted) return;
    _openAddHabit();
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
    } catch (e) {
      debugPrint('[HabitDashboard] _loadHabits error: $e');
      if (mounted) setState(() => _habitsLoading = false);
    }
  }

  Future<void> _refreshStreak(HabitModel habit) async {
    final streak = await _db.getHabitStreak(habit.id, DateTime.now());
    if (mounted) setState(() => _streaks[habit.id] = streak);
  }

  void _openAddHabit() async {
    HapticFeedback.mediumImpact();
    final habit = await AddHabitSheet.show(context);
    if (habit == null || !mounted) return;
    try {
      await _db.insertHabit(habit);
    } catch (e) {
      debugPrint('[HabitDashboard] insertHabit error: $e');
      if (mounted) {
        showAppToast(
          context,
          message: '创建失败: $e',
          icon: Icons.error_outline_rounded,
          accent: AppColors.accentRed,
        );
      }
      return;
    }
    await _loadHabits();
  }

  Future<void> _openEditHabit(HabitModel habit) async {
    final updated = await AddHabitSheet.show(context, existing: habit);
    if (updated == null || !mounted) return;
    await _db.updateHabit(updated);
    await _loadHabits();
  }

  Future<void> _deleteHabit(HabitModel habit) async {
    await _db.deleteHabit(habit.id);
    await _loadHabits();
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
      return;
    }
    await _db.upsertCheckIn(checkIn);
    if (!mounted) return;
    setState(() => _checkInsMap[habit.id] = checkIn);
    await _refreshStreak(habit);
  }

  // ─── Date navigation ──────────────────────────────────────────

  bool get _isToday => DateUtils.isSameDay(_selectedDate, DateTime.now());

  void _goPrevDay() {
    setState(() => _selectedDate = _selectedDate.subtract(const Duration(days: 1)));
    _loadHabits();
  }

  void _goNextDay() {
    setState(() => _selectedDate = _selectedDate.add(const Duration(days: 1)));
    _loadHabits();
  }

  void _goToToday() {
    setState(() => _selectedDate = DateTime.now());
    _loadHabits();
  }

  Future<void> _pickDate() async {
    final picked = await GlassDateTimePickerSheet.pickDate(
      context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
      _loadHabits();
    }
  }

  String get _dateLabel {
    final lang = LocaleService.instance.localeCode;
    final d = _selectedDate;
    if (_isToday) {
      if (lang == 'en') return 'Today';
      if (lang == 'ja') return '今日';
      if (lang == 'es') return 'Hoy';
      return '今天';
    }
    if (lang == 'en') return '${d.month}/${d.day}';
    if (lang == 'es') return '${d.day}/${d.month}';
    return '${d.month}月${d.day}日';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const _HabitHeader(),
            _SegmentedBar(
              segment: _segment,
              onChanged: (s) => setState(() => _segment = s),
            ),
            if (_segment == _DashSegment.habits)
              _DateNavRow(
                label: _dateLabel,
                isToday: _isToday,
                onPrev: _goPrevDay,
                onNext: _goNextDay,
                onToday: _goToToday,
                onPick: _pickDate,
              ),
            Expanded(
              child: _segment == _DashSegment.habits
                  ? _HabitsView(
                      habits: _sortedHabits,
                      checkInsMap: _checkInsMap,
                      streaks: _streaks,
                      loading: _habitsLoading,
                      selectedDate: _selectedDate,
                      onCheckIn: _openCheckIn,
                      onEditHabit: _openEditHabit,
                      onDeleteHabit: _deleteHabit,
                      onAddHabit: _openAddHabit,
                      onReorderGroup: _onReorderHabits,
                    )
                  : HabitStatsScreen(reloadTrigger: widget.reloadTrigger),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Segmented control ───────────────────────────────────────────────────────

class _HabitHeader extends StatelessWidget {
  const _HabitHeader();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 14, 0),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          _localizedHabitLabel(),
          style: const TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w800,
            color: AppColors.fg,
          ),
        ),
      ),
    );
  }
}

class _SegmentedBar extends StatelessWidget {
  final _DashSegment segment;
  final ValueChanged<_DashSegment> onChanged;

  const _SegmentedBar({required this.segment, required this.onChanged});

  String _label(_DashSegment s) {
    final lang = LocaleService.instance.localeCode;
    if (s == _DashSegment.habits) return _localizedHabitLabel();
    if (lang == 'en') return 'Stats';
    if (lang == 'ja') return '統計';
    if (lang == 'es') return 'Estadísticas';
    return '统计';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 46,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.48),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.72)),
      ),
      child: Row(
        children: [
          _Segment(
            label: _label(_DashSegment.habits),
            selected: segment == _DashSegment.habits,
            onTap: () => onChanged(_DashSegment.habits),
          ),
          const SizedBox(width: 6),
          _Segment(
            label: _label(_DashSegment.stats),
            selected: segment == _DashSegment.stats,
            onTap: () => onChanged(_DashSegment.stats),
          ),
        ],
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _Segment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          decoration: BoxDecoration(
            color: selected ? Colors.white.withValues(alpha: 0.92) : null,
            borderRadius: BorderRadius.circular(12),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                      spreadRadius: -8,
                    ),
                  ]
                : null,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: selected ? AppColors.fg : AppColors.muted,
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Date nav row ────────────────────────────────────────────────────────────

class _DateNavRow extends StatelessWidget {
  final String label;
  final bool isToday;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onToday;
  final VoidCallback onPick;

  const _DateNavRow({
    required this.label,
    required this.isToday,
    required this.onPrev,
    required this.onNext,
    required this.onToday,
    required this.onPick,
  });

  String _todayLabel() {
    final lang = LocaleService.instance.localeCode;
    if (lang == 'en') return 'Today';
    if (lang == 'ja') return '今日';
    if (lang == 'es') return 'Hoy';
    return '今天';
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 16, 4),
      child: Row(
        children: [
          _NavArrow(icon: Icons.chevron_left_rounded, onTap: onPrev),
          GestureDetector(
            onTap: onPick,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.fg,
                ),
              ),
            ),
          ),
          _NavArrow(icon: Icons.chevron_right_rounded, onTap: onNext),
          if (!isToday) ...[
            const SizedBox(width: 8),
            GestureDetector(
              onTap: onToday,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _todayLabel(),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.accent,
                  ),
                ),
              ),
            ),
          ],
          const Spacer(),
          GestureDetector(
            onTap: onPick,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                Icons.calendar_month_rounded,
                size: 22,
                color: AppColors.muted.withValues(alpha: 0.7),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavArrow extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _NavArrow({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Icon(icon, size: 26, color: AppColors.fg),
      ),
    );
  }
}

// ─── Habits View ─────────────────────────────────────────────────────────────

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
            // More menu -> custom bottom sheet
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
    String emptySub = '点击右下角 + 创建你的第一个习惯';
    String btnText = '创建习惯';

    if (lang == 'en') {
      emptyTitle = 'No habits yet';
      emptySub = 'Tap the + button to start';
      btnText = 'Create Habit';
    } else if (lang == 'ja') {
      emptyTitle = '習慣がまだありません';
      emptySub = '右下の「+」をタップして始めましょう';
      btnText = '習慣を作成';
    } else if (lang == 'es') {
      emptyTitle = 'Sin hábitos aún';
      emptySub = 'Toca el botón + para empezar';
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
