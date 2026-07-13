import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/locale/locale_service.dart';
import '../../../data/models/habit_model.dart';
import '../../../data/services/database_service.dart';
import '../../widgets/glass_container.dart';

class HabitStatsScreen extends StatefulWidget {
  final ValueNotifier<int>? reloadTrigger;
  const HabitStatsScreen({super.key, this.reloadTrigger});

  @override
  State<HabitStatsScreen> createState() => _HabitStatsScreenState();
}

class _HabitStatsScreenState extends State<HabitStatsScreen> {
  final _db = DatabaseService.instance;
  List<HabitModel> _habits = [];
  Map<String, int> _streaks = {};
  Map<String, Map<String, bool>> _heatmaps = {};
  bool _loading = true;
  String? _selectedHabitId;

  @override
  void initState() {
    super.initState();
    _load();
    widget.reloadTrigger?.addListener(_load);
  }

  @override
  void dispose() {
    widget.reloadTrigger?.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    try {
      final habits = await _db.getHabits();
      if (!mounted) return;
      final now = DateTime.now();
      final streaks = <String, int>{};
      final heatmaps = <String, Map<String, bool>>{};
      for (final h in habits) {
        streaks[h.id] = await _db.getHabitStreak(h.id, now);
        heatmaps[h.id] = await _db.getHabitHeatmap(h.id, daysBack: 364);
      }
      if (!mounted) return;
      setState(() {
        _habits = habits;
        _streaks = streaks;
        _heatmaps = heatmaps;
        _selectedHabitId = habits.isNotEmpty ? habits.first.id : null;
        _loading = false;
      });
    } catch (e) {
      debugPrint('[HabitStats] _load error: $e');
      if (mounted) setState(() => _loading = false);
    }
  }

  HabitModel? get _selectedHabit {
    if (_selectedHabitId == null) return null;
    try {
      return _habits.firstWhere((h) => h.id == _selectedHabitId);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _habits.isEmpty
              ? _EmptyState(onRefresh: _load)
              : CustomScrollView(
                  slivers: [
                    _buildAppBar(),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Column(
                          children: [
                            const SizedBox(height: 16),
                            // Overall summary cards
                            _buildSummaryRow(),
                            const SizedBox(height: 20),
                            // Habit selector chips
                            _buildHabitChips(),
                            const SizedBox(height: 20),
                            // Heatmap (Only shown for quantifiable habits)
                            if (_selectedHabit != null) ...[
                              if (_selectedHabit!.type == HabitType.quantifiable) ...[
                                _buildHeatmapCard(),
                                const SizedBox(height: 16),
                              ],
                              // Streak + Stats for selected habit
                              _buildSelectedHabitStats(),
                              const SizedBox(height: 20),
                            ],
                            // All habits list with streaks
                            _buildAllHabitsList(),
                            const SizedBox(height: 100),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _buildAppBar() {
    final lang = LocaleService.instance.localeCode;
    String titleText = '习惯统计';
    String habitsCountText = '${_habits.length} 个习惯';
    if (lang == 'en') {
      titleText = 'Habit Stats';
      habitsCountText = '${_habits.length} habits';
    } else if (lang == 'ja') {
      titleText = '習慣統計';
      habitsCountText = '${_habits.length}個の習慣';
    } else if (lang == 'es') {
      titleText = 'Estadísticas';
      habitsCountText = '${_habits.length} hábitos';
    }

    return SliverToBoxAdapter(
      child: Container(
        padding: EdgeInsets.fromLTRB(
            20, MediaQuery.of(context).padding.top + 8, 20, 4),
        child: Row(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titleText,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppColors.fg,
                    letterSpacing: -0.5,
                  ),
                ),
                Text(
                  habitsCountText,
                  style: TextStyle(fontSize: 13, color: AppColors.muted),
                ),
              ],
            ),
            const Spacer(),
            GestureDetector(
              onTap: _load,
              child: Container(
                width: 36, height: 36,
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.refresh_rounded,
                    size: 18, color: AppColors.accent),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryRow() {
    final totalStreaks = _streaks.values.fold(0, (a, b) => a + b);
    final totalCheckedToday = _heatmaps.values.where((m) {
      final today = DateTime.now();
      final key = '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
      return m[key] == true;
    }).length;

    final lang = LocaleService.instance.localeCode;
    String labelStreaks = '总连续天数';
    String labelToday = '今日完成';
    String labelTotal = '习惯总数';
    if (lang == 'en') {
      labelStreaks = 'Total Streak';
      labelToday = 'Done Today';
      labelTotal = 'Total Habits';
    } else if (lang == 'ja') {
      labelStreaks = '総継続日数';
      labelToday = '今日完了';
      labelTotal = '総習慣数';
    } else if (lang == 'es') {
      labelStreaks = 'Racha Total';
      labelToday = 'Hoy completado';
      labelTotal = 'Total Hábitos';
    }

    return Row(
      children: [
        Expanded(
          child: _SummaryCard(
            icon: '🔥',
            value: '$totalStreaks',
            label: labelStreaks,
            color: AppColors.accentOrange,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _SummaryCard(
            icon: '✅',
            value: '$totalCheckedToday/${_habits.length}',
            label: labelToday,
            color: AppColors.accentGreen,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _SummaryCard(
            icon: '⭐',
            value: '${_habits.length}',
            label: labelTotal,
            color: AppColors.accent,
          ),
        ),
      ],
    );
  }

  Widget _buildHabitChips() {
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _habits.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final h = _habits[i];
          final isActive = _selectedHabitId == h.id;
          return GestureDetector(
            onTap: () => setState(() => _selectedHabitId = h.id),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: isActive
                    ? h.color.withValues(alpha: 0.15)
                    : AppColors.surface,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: isActive
                      ? h.color.withValues(alpha: 0.5)
                      : AppColors.border,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(h.emoji, style: const TextStyle(fontSize: 14)),
                  const SizedBox(width: 6),
                  Text(h.title,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isActive ? h.color : AppColors.muted,
                      )),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildHeatmapCard() {
    final habit = _selectedHabit!;
    final heatmap = _heatmaps[habit.id] ?? {};
    final lang = LocaleService.instance.localeCode;

    String heatmapSuffix = '· 热力图';
    String labelLess = '少';
    String labelMore = '多';

    if (lang == 'en') {
      heatmapSuffix = '· Heatmap';
      labelLess = 'Less';
      labelMore = 'More';
    } else if (lang == 'ja') {
      heatmapSuffix = '· ヒートマップ';
      labelLess = '少';
      labelMore = '多';
    } else if (lang == 'es') {
      heatmapSuffix = '· Mapa de calor';
      labelLess = 'Poco';
      labelMore = 'Mucho';
    }

    return GlassContainer(
      padding: const EdgeInsets.all(16),
      borderRadius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(habit.emoji, style: const TextStyle(fontSize: 20)),
              const SizedBox(width: 8),
              Text('${habit.title} $heatmapSuffix',
                  style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.fg)),
            ],
          ),
          const SizedBox(height: 12),
          _HeatmapGrid(heatmap: heatmap, color: habit.color),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              _HeatDot(color: habit.color.withValues(alpha: 0.15), label: labelLess),
              const SizedBox(width: 4),
              _HeatDot(color: habit.color.withValues(alpha: 0.4)),
              const SizedBox(width: 4),
              _HeatDot(color: habit.color.withValues(alpha: 0.7)),
              const SizedBox(width: 4),
              _HeatDot(color: habit.color, label: labelMore),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSelectedHabitStats() {
    final habit = _selectedHabit!;
    final streak = _streaks[habit.id] ?? 0;
    final heatmap = _heatmaps[habit.id] ?? {};
    final totalDone = heatmap.values.where((v) => v).length;
    final totalDays = heatmap.length;
    final rate = totalDays > 0 ? (totalDone / totalDays * 100).round() : 0;

    final lang = LocaleService.instance.localeCode;
    String labelStreak = '当前连续';
    String labelTotalDone = '总打卡';
    String labelRate = '完成率';
    String unitDay = '天';
    String unitTimes = '次';

    if (lang == 'en') {
      labelStreak = 'Current Streak';
      labelTotalDone = 'Total Check-ins';
      labelRate = 'Completion Rate';
      unitDay = 'days';
      unitTimes = 'times';
    } else if (lang == 'ja') {
      labelStreak = '現在の継続';
      labelTotalDone = '総記録数';
      labelRate = '完了率';
      unitDay = '日';
      unitTimes = '回';
    } else if (lang == 'es') {
      labelStreak = 'Racha Actual';
      labelTotalDone = 'Total Registros';
      labelRate = 'Tasa de Éxito';
      unitDay = 'días';
      unitTimes = 'veces';
    }

    return Row(
      children: [
        Expanded(
          child: _StatCard(
            label: labelStreak,
            value: '$streak',
            unit: unitDay,
            color: habit.color,
            icon: '🔥',
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _StatCard(
            label: labelTotalDone,
            value: '$totalDone',
            unit: unitTimes,
            color: AppColors.accentGreen,
            icon: '✅',
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _StatCard(
            label: labelRate,
            value: '$rate',
            unit: '%',
            color: AppColors.accentOrange,
            icon: '📊',
          ),
        ),
      ],
    );
  }

  Widget _buildAllHabitsList() {
    final lang = LocaleService.instance.localeCode;
    String labelAllHabits = '所有习惯';
    String labelQuantifiable = '可量化';
    String labelYesNo = '完成与否';
    if (lang == 'en') {
      labelAllHabits = 'All Habits';
      labelQuantifiable = 'Quantifiable';
      labelYesNo = 'Yes/No';
    } else if (lang == 'ja') {
      labelAllHabits = 'すべての習慣';
      labelQuantifiable = '数値目標';
      labelYesNo = '完了のみ';
    } else if (lang == 'es') {
      labelAllHabits = 'Todos los hábitos';
      labelQuantifiable = 'Cuantificable';
      labelYesNo = 'Sí/No';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(labelAllHabits,
            style: const TextStyle(
                fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.fg)),
        const SizedBox(height: 12),
        ..._habits.map((h) {
          final streak = _streaks[h.id] ?? 0;
          final heatmap = _heatmaps[h.id] ?? {};
          final totalDone = heatmap.values.where((v) => v).length;
          final today = DateTime.now();
          final todayKey =
              '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
          final doneToday = heatmap[todayKey] == true;
          
          String subText = h.type == HabitType.quantifiable
              ? '$labelQuantifiable · ${h.unit ?? ''}'
              : labelYesNo;
              
          String countText = '共 $totalDone 次';
          if (lang == 'en') {
            countText = 'Total $totalDone times';
          } else if (lang == 'ja') {
            countText = '合計 $totalDone 回';
          } else if (lang == 'es') {
            countText = '$totalDone veces';
          }

          return GestureDetector(
            onTap: () => setState(() => _selectedHabitId = h.id),
            child: GlassContainer(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              borderRadius: 16,
              child: Row(
                children: [
                  Container(
                    width: 44, height: 44,
                    decoration: BoxDecoration(
                      color: h.color.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      child: Text(h.emoji,
                          style: const TextStyle(fontSize: 22)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(h.title,
                            style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppColors.fg)),
                        const SizedBox(height: 2),
                        Text(
                          subText,
                          style: TextStyle(
                              fontSize: 11, color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('🔥',
                              style: const TextStyle(fontSize: 14)),
                          const SizedBox(width: 2),
                          Text('$streak',
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: streak > 0
                                      ? AppColors.accentOrange
                                      : AppColors.muted)),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(countText,
                          style: TextStyle(
                              fontSize: 10, color: AppColors.muted)),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Container(
                    width: 28, height: 28,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: doneToday
                          ? h.color.withValues(alpha: 0.15)
                          : Colors.transparent,
                      border: Border.all(
                        color: doneToday
                            ? h.color
                            : AppColors.muted.withValues(alpha: 0.3),
                        width: 1.5,
                      ),
                    ),
                    child: doneToday
                        ? Icon(Icons.check_rounded,
                            size: 16, color: h.color)
                        : null,
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ],
    );
  }
}

// ─── Heatmap Grid ─────────────────────────────────────────────────────────────

class _HeatmapGrid extends StatefulWidget {
  final Map<String, bool> heatmap;
  final Color color;

  const _HeatmapGrid({required this.heatmap, required this.color});

  @override
  State<_HeatmapGrid> createState() => _HeatmapGridState();
}

class _HeatmapGridState extends State<_HeatmapGrid> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollToEnd();
  }

  @override
  void didUpdateWidget(_HeatmapGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 当切换习惯导致热力图数据更新时，也自动滚动至最新打卡点
    _scrollToEnd();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final days = <DateTime>[];
    for (int i = 363; i >= 0; i--) {
      days.add(DateTime(now.year, now.month, now.day)
          .subtract(Duration(days: i)));
    }

    final weeks = <List<DateTime?>>[];
    // Pad start to Sunday
    final firstDay = days.first;
    final padStart = firstDay.weekday % 7; // Mon=1..Sun=0 → Sun=0 weekday
    final padded = <DateTime?>[...List.filled(padStart, null), ...days];
    for (int i = 0; i < padded.length; i += 7) {
      weeks.add(padded.sublist(i, math.min(i + 7, padded.length)));
    }

    return SingleChildScrollView(
      controller: _scrollController,
      scrollDirection: Axis.horizontal,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: weeks.map((week) {
          return Padding(
            padding: const EdgeInsets.only(right: 3),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: week.map((day) {
                if (day == null) {
                  return const SizedBox(width: 12, height: 12 + 3);
                }
                final key =
                    '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
                final done = widget.heatmap[key] ?? false;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Container(
                    width: 12, height: 12,
                    decoration: BoxDecoration(
                      color: done
                          ? widget.color.withValues(alpha: 0.85)
                          : widget.color.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                );
              }).toList(),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _HeatDot extends StatelessWidget {
  final Color color;
  final String? label;
  const _HeatDot({required this.color, this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Text(label!,
              style: TextStyle(fontSize: 10, color: AppColors.muted)),
          const SizedBox(width: 4),
        ],
        Container(
          width: 10, height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ],
    );
  }
}

// ─── Summary Card ─────────────────────────────────────────────────────────────

class _SummaryCard extends StatelessWidget {
  final String icon;
  final String value;
  final String label;
  final Color color;

  const _SummaryCard({
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      padding: const EdgeInsets.all(14),
      borderRadius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(icon, style: const TextStyle(fontSize: 20)),
          const SizedBox(height: 6),
          Text(value,
              style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: color)),
          Text(label,
              style: TextStyle(fontSize: 11, color: AppColors.muted)),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final String unit;
  final Color color;
  final String icon;

  const _StatCard({
    required this.label,
    required this.value,
    required this.unit,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      padding: const EdgeInsets.all(12),
      borderRadius: 14,
      child: Column(
        children: [
          Text(icon, style: const TextStyle(fontSize: 18)),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(value,
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: color)),
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(unit,
                    style: TextStyle(fontSize: 11, color: color)),
              ),
            ],
          ),
          Text(label,
              style: TextStyle(fontSize: 10, color: AppColors.muted)),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final VoidCallback onRefresh;
  const _EmptyState({required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    final lang = LocaleService.instance.localeCode;
    String emptyTitle = '还没有习惯数据';
    String emptySub = '切到「习惯」页，创建你的第一个习惯吧';
    if (lang == 'en') {
      emptyTitle = 'No habit data yet';
      emptySub = 'Switch to the Habits tab and create your first habit';
    } else if (lang == 'ja') {
      emptyTitle = '習慣データがありません';
      emptySub = '「習慣」タブに切り替えて最初の習慣を作成しましょう';
    } else if (lang == 'es') {
      emptyTitle = 'Sin datos de hábitos';
      emptySub = 'Ve a la pestaña Hábitos y crea tu primer hábito';
    }

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 90, height: 90,
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.07),
              shape: BoxShape.circle,
            ),
            child: const Center(
              child: Text('📊', style: TextStyle(fontSize: 44)),
            ),
          ),
          const SizedBox(height: 20),
          Text(emptyTitle,
              style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: AppColors.fg)),
          const SizedBox(height: 8),
          Text(emptySub,
              style: TextStyle(fontSize: 13, color: AppColors.muted)),
        ],
      ),
    );
  }
}
