import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/locale/expense_format.dart';
import '../../../core/locale/l10n_extension.dart';
import '../../../l10n/app_localizations.dart';
import '../../../data/models/expense_model.dart';
import '../../../data/services/cloud_service.dart';
import '../../../data/services/database_service.dart';
import '../../../data/services/session_service.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/glass_datetime_picker_sheet.dart';
import '../../widgets/glass_container.dart';
import '../../widgets/swipe_delete_background.dart';

class ExpenseScreen extends StatefulWidget {
  final ValueNotifier<int>? reloadTrigger;
  final ValueNotifier<int>? addTrigger;

  const ExpenseScreen({super.key, this.reloadTrigger, this.addTrigger});

  @override
  State<ExpenseScreen> createState() => _ExpenseScreenState();
}

class _ExpenseScreenState extends State<ExpenseScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  final _db = DatabaseService.instance;
  List<ExpenseModel> _expenses = [];
  bool _loading = true;
  bool _isLoading = false; // Guard against concurrent calls
  DateTime _selectedMonth = DateTime.now();
  DateTime? _selectedDay;
  late final AnimationController _calendarExpandController;
  late final Animation<double> _calendarExpandAnim;
  bool _calendarMonthMode = false;
  bool _categorySummaryExpenseMode = true;

  @override
  void initState() {
    super.initState();
    _calendarExpandController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _calendarExpandAnim = CurvedAnimation(
      parent: _calendarExpandController,
      curve: Curves.easeOutCubic,
    );
    WidgetsBinding.instance.addObserver(this);
    widget.reloadTrigger?.addListener(_loadExpenses);
    widget.addTrigger?.addListener(_openAddExpense);
    _loadExpenses();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.reloadTrigger?.removeListener(_loadExpenses);
    widget.addTrigger?.removeListener(_openAddExpense);
    _calendarExpandController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadExpenses();
    }
  }

  Future<void> _loadExpenses() async {
    if (_isLoading) return;
    _isLoading = true;
    final hadExpensesBeforeLoad = _expenses.isNotEmpty;
    final isFirstLoad = _loading;
    try {
      // 1. Load local data first (instant, offline-safe)
      final localExpenses = await _db.getExpenses();
      if (!mounted) return;

      // Show local data immediately, but do not flash an empty local snapshot
      // over already-visible cloud data while a background refresh is running.
      final mergedFromLocal = _buildMergedList(localExpenses, []);
      final shouldApplyLocalSnapshot =
          isFirstLoad || mergedFromLocal.isNotEmpty || !hadExpensesBeforeLoad;
      if (shouldApplyLocalSnapshot) {
        _updateExpensesState(mergedFromLocal, isFirstLoad: isFirstLoad);
      } else if (_loading) {
        setState(() => _loading = false);
      }

      // 2. Fetch server data in background
      try {
        final serverExpenses = await CloudService.instance
            .fetchExpenses()
            .timeout(
              const Duration(seconds: 8),
              onTimeout: () => <Map<String, dynamic>>[],
            );
        if (!mounted) return;
        final baseLocal = localExpenses.isEmpty && hadExpensesBeforeLoad
            ? _expenses
            : localExpenses;
        final mergedFinal = _buildMergedList(baseLocal, serverExpenses);
        _updateExpensesState(mergedFinal, isFirstLoad: false);
      } catch (_) {
        // Network failure: local data already shown above
      }
    } catch (_) {
      // DB query failure: ensure state resets so user can still add expenses
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    } finally {
      _isLoading = false;
    }
  }

  List<ExpenseModel> _buildMergedList(
    List<ExpenseModel> local,
    List<Map<String, dynamic>> server,
  ) {
    final serverMap = {for (final m in server) m['id'] as String: m};
    final localIds = local.map((e) => e.id).toSet();
    final merged = <ExpenseModel>[...local];
    for (final entry in serverMap.entries) {
      if (!localIds.contains(entry.key)) {
        merged.add(ExpenseModel.fromMap(entry.value));
      }
    }
    merged.sort((a, b) => b.expenseDate.compareTo(a.expenseDate));
    return merged;
  }

  void _updateExpensesState(
    List<ExpenseModel> merged, {
    required bool isFirstLoad,
  }) {
    setState(() {
      _expenses = merged;
      if (isFirstLoad) _loading = false;
    });
  }

  List<ExpenseModel> get _expensesForMonth {
    return _expenses.where((e) {
      return e.expenseDate.year == _selectedMonth.year &&
          e.expenseDate.month == _selectedMonth.month;
    }).toList();
  }

  Map<DateTime, double> get _dailyExpenseTotals {
    final map = <DateTime, double>{};
    for (final e in _expensesForMonth) {
      if (e.amount >= 0) continue;
      final day = DateTime(
        e.expenseDate.year,
        e.expenseDate.month,
        e.expenseDate.day,
      );
      map[day] = (map[day] ?? 0) + e.amount.abs();
    }
    return map;
  }

  List<ExpenseModel> get _timelineExpenses {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final isCurrentMonth =
        _selectedMonth.year == today.year &&
        _selectedMonth.month == today.month;
    final anchor =
        _selectedDay ??
        (isCurrentMonth
            ? today
            : DateTime(_selectedMonth.year, _selectedMonth.month + 1, 0));
    final anchorDay = DateTime(anchor.year, anchor.month, anchor.day);
    final list = _expensesForMonth.where((e) {
      final day = DateTime(
        e.expenseDate.year,
        e.expenseDate.month,
        e.expenseDate.day,
      );
      return !day.isAfter(anchorDay);
    }).toList();
    list.sort((a, b) {
      final dayCompare = b.expenseDate.compareTo(a.expenseDate);
      if (dayCompare != 0) return dayCompare;
      return b.createdAt.compareTo(a.createdAt);
    });
    return list;
  }

  List<_ExpenseDayGroup> get _timelineGroups {
    final byDay = <DateTime, List<ExpenseModel>>{};
    for (final expense in _timelineExpenses) {
      final day = DateTime(
        expense.expenseDate.year,
        expense.expenseDate.month,
        expense.expenseDate.day,
      );
      byDay.putIfAbsent(day, () => []).add(expense);
    }
    final groups = byDay.entries.map((entry) {
      var expenseTotal = 0.0;
      var incomeTotal = 0.0;
      for (final item in entry.value) {
        if (item.amount < 0) {
          expenseTotal += item.amount.abs();
        } else {
          incomeTotal += item.amount;
        }
      }
      return _ExpenseDayGroup(
        day: entry.key,
        items: entry.value,
        expenseTotal: expenseTotal,
        incomeTotal: incomeTotal,
      );
    }).toList();
    groups.sort((a, b) => b.day.compareTo(a.day));
    return groups;
  }

  List<_ExpenseCategoryShare> get _categoryShares {
    final isExpense = _categorySummaryExpenseMode;
    final totals = <String, double>{};
    for (final e in _expensesForMonth) {
      if (isExpense && e.amount >= 0) continue;
      if (!isExpense && e.amount < 0) continue;
      totals[e.category] = (totals[e.category] ?? 0) + e.amount.abs();
    }
    final entries = totals.entries.where((entry) => entry.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final total = entries.fold<double>(0, (sum, entry) => sum + entry.value);
    if (total <= 0) return const [];
    // 返回完整排序列表，由 _CategoryShareCard 自己决定折叠/展开。
    return entries.map((entry) {
      final info = ExpenseCategory.findById(entry.key);
      return _ExpenseCategoryShare(
        id: entry.key,
        name: _expenseCategoryName(context.l10n, entry.key),
        amount: entry.value,
        percent: entry.value / total,
        color: info?.color ?? AppColors.muted,
      );
    }).toList();
  }

  void _previousMonth() {
    setState(() {
      _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month - 1);
      _selectedDay = null;
    });
  }

  void _nextMonth() {
    final now = DateTime.now();
    final next = DateTime(_selectedMonth.year, _selectedMonth.month + 1);
    if (next.isBefore(DateTime(now.year, now.month + 1))) {
      setState(() {
        _selectedMonth = next;
        _selectedDay = null;
      });
    }
  }

  void _openMonthPicker() async {
    final picked = await GlassDateTimePickerSheet.pickDate(
      context,
      initialDate: _selectedMonth,
      firstDate: DateTime(2020),
      lastDate: DateTime(2040, 12, 31),
      title: context.l10n.expenseDate,
    );
    if (picked != null) {
      setState(() {
        _selectedMonth = DateTime(picked.year, picked.month);
        _selectedDay = null;
      });
    }
  }

  void _toggleCalendarMode() {
    HapticFeedback.selectionClick();
    setState(() => _calendarMonthMode = !_calendarMonthMode);
    if (_calendarMonthMode) {
      _calendarExpandController.forward();
    } else {
      _calendarExpandController.reverse();
    }
  }

  DateTime _initialExpenseDate() {
    if (_selectedDay != null) return _selectedDay!;
    final now = DateTime.now();
    if (_selectedMonth.year == now.year && _selectedMonth.month == now.month) {
      return now;
    }
    return DateTime(_selectedMonth.year, _selectedMonth.month);
  }

  void _openAddExpense() {
    HapticFeedback.mediumImpact();
    final l10n = context.l10n;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.22),
      builder: (_) => _AddExpenseSheet(
        initialDate: _initialExpenseDate(),
        onSave: (expense) async {
          final userId = SessionService.instance.currentUserId;
          final id = 'exp_${DateTime.now().millisecondsSinceEpoch}';
          final newExpense = ExpenseModel(
            id: id,
            userId: userId,
            amount: expense['amount'] as double,
            currency: expense['currency'] as String? ?? 'CNY',
            category: expense['category'] as String,
            description: expense['description'] as String? ?? '',
            expenseDate: expense['expenseDate'] as DateTime? ?? DateTime.now(),
            isAsset: expense['isAsset'] as bool? ?? false,
            assetName: expense['assetName'] as String?,
            assetValue: expense['assetValue'] as double?,
            notes: expense['notes'] as String? ?? '',
            tags: expense['tags'] as List<String>? ?? [],
          );

          try {
            await _db.insertExpense(newExpense);
            CloudService.instance.createExpense(newExpense.toMap()).then((ok) {
              if (ok) _db.markExpenseSynced(newExpense.id);
            });
            if (!mounted) return;
            setState(() {
              _expenses.insert(0, newExpense);
            });
            showAppToast(context, message: l10n.expenseRecordSaved);
          } catch (e) {
            debugPrint('[ExpenseScreen] Failed to save expense: $e');
          }
        },
      ),
    );
  }

  Future<void> _deleteExpense(ExpenseModel e) async {
    await _db.deleteExpense(e.id);
    CloudService.instance.deleteExpense(e.id);
    setState(() {
      _expenses.removeWhere((x) => x.id == e.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : CustomScrollView(
              slivers: [
                SliverToBoxAdapter(child: _buildHeader()),
                SliverToBoxAdapter(child: _buildExpenseCalendarCard()),
                if (_timelineGroups.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _buildTimelineSummary(_timelineGroups.first),
                  ),
                if (_timelineGroups.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _buildEmpty(),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([
                        for (final group in _timelineGroups)
                          _ExpenseDaySection(
                            group: group,
                            onDelete: _deleteExpense,
                            onEdit: _openEditExpense,
                          ),
                      ]),
                    ),
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 100)),
              ],
            ),
    );
  }

  void _openEditExpense(ExpenseModel e) {
    HapticFeedback.mediumImpact();
    final l10n = context.l10n;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.22),
      builder: (_) => _EditExpenseSheet(
        expense: e,
        onSave: (updated) async {
          try {
            await _db.updateExpense(updated);
            CloudService.instance
                .updateExpense(updated.id, updated.toMap())
                .then((ok) {
                  if (ok) _db.markExpenseSynced(updated.id);
                });
            if (!mounted) return;
            setState(() {
              final idx = _expenses.indexWhere((x) => x.id == updated.id);
              if (idx >= 0) _expenses[idx] = updated;
            });
            showAppToast(context, message: l10n.expenseRecordUpdated);
          } catch (err) {
            debugPrint('[ExpenseScreen] Failed to update expense: $err');
          }
        },
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        MediaQuery.of(context).padding.top + 10,
        16,
        8,
      ),
      child: _CategoryShareCard(
        shares: _categoryShares,
        isExpenseMode: _categorySummaryExpenseMode,
        onModeChanged: (value) {
          HapticFeedback.selectionClick();
          setState(() => _categorySummaryExpenseMode = value);
        },
      ),
    );
  }

  Widget _buildExpenseCalendarCard() {
    final l10n = context.l10n;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final selectedDayKey = _selectedDay != null
        ? DateTime(_selectedDay!.year, _selectedDay!.month, _selectedDay!.day)
        : null;
    final rows = _calendarRows(_selectedMonth);
    final focusDay =
        selectedDayKey ??
        (_selectedMonth.year == today.year &&
                _selectedMonth.month == today.month
            ? today
            : DateTime(_selectedMonth.year, _selectedMonth.month, 1));
    final weekRowIndex = rows.indexWhere(
      (row) => row.any((date) => _isSameDate(date, focusDay)),
    );
    final dailyExpenseTotals = _dailyExpenseTotals;
    final maxDailyExpense = dailyExpenseTotals.values.fold<double>(
      0,
      (max, value) => math.max(max, value),
    );
    final canGoNext =
        _selectedMonth.year < now.year ||
        (_selectedMonth.year == now.year && _selectedMonth.month < now.month);
    final weekDayLabels = [
      l10n.weekMon,
      l10n.weekTue,
      l10n.weekWed,
      l10n.weekThu,
      l10n.weekFri,
      l10n.weekSat,
      l10n.weekSun,
    ];

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.93),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.72)),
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
                  onTap: _openMonthPicker,
                  behavior: HitTestBehavior.opaque,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _heatmapTitle(l10n),
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          color: AppColors.fg,
                          letterSpacing: -0.3,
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
                if (_calendarMonthMode) ...[
                  _ExpenseCalendarIconButton(
                    icon: Icons.chevron_left_rounded,
                    onTap: _previousMonth,
                  ),
                  _ExpenseCalendarIconButton(
                    icon: Icons.chevron_right_rounded,
                    color: canGoNext
                        ? AppColors.muted
                        : AppColors.muted.withValues(alpha: 0.28),
                    onTap: canGoNext ? _nextMonth : null,
                  ),
                ],
                _ExpenseCalendarModeButton(
                  label: context.l10n.calendarLabel,
                  onTap: _toggleCalendarMode,
                ),
                _ExpenseCalendarIconButton(
                  icon: _calendarMonthMode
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
              children: weekDayLabels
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
          _buildExpenseCalendarGrid(
            rows: rows,
            weekRowIndex: weekRowIndex < 0 ? 0 : weekRowIndex,
            today: today,
            selectedDay: selectedDayKey,
            dailyExpenseTotals: dailyExpenseTotals,
            maxDailyExpense: maxDailyExpense,
          ),
          if (_calendarMonthMode) const SizedBox(height: 6),
          if (_calendarMonthMode) _buildHeatLegend(),
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  String _heatmapTitle(AppLocalizations l10n) {
    final month = DateFormat.M(l10n.localeName).format(_selectedMonth);
    return l10n.heatmapExpense(month);
  }

  Widget _buildExpenseCalendarGrid({
    required List<List<DateTime>> rows,
    required int weekRowIndex,
    required DateTime today,
    required DateTime? selectedDay,
    required Map<DateTime, double> dailyExpenseTotals,
    required double maxDailyExpense,
  }) {
    const rowHeight = 56.0;
    final rowCount = rows.length;

    return AnimatedBuilder(
      animation: _calendarExpandAnim,
      builder: (_, __) {
        final t = _calendarExpandAnim.value;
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
                        return _buildExpenseCalendarDay(
                          date: date,
                          today: today,
                          selectedDay: selectedDay,
                          dailyExpenseTotals: dailyExpenseTotals,
                          maxDailyExpense: maxDailyExpense,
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

  List<List<DateTime>> _calendarRows(DateTime month) {
    final firstDay = DateTime(month.year, month.month, 1);
    final lastDay = DateTime(month.year, month.month + 1, 0);
    final start = firstDay.subtract(
      Duration(days: firstDay.weekday - DateTime.monday),
    );
    final end = lastDay.add(Duration(days: DateTime.sunday - lastDay.weekday));
    final rows = <List<DateTime>>[];
    var cursor = start;
    while (!cursor.isAfter(end)) {
      rows.add(
        List.generate(7, (i) {
          final date = cursor.add(Duration(days: i));
          return DateTime(date.year, date.month, date.day);
        }),
      );
      cursor = cursor.add(const Duration(days: 7));
    }
    return rows;
  }

  bool _isSameDate(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  void _selectCalendarDate(DateTime date) {
    final normalized = DateTime(date.year, date.month, date.day);
    final selectedDayKey = _selectedDay == null
        ? null
        : DateTime(_selectedDay!.year, _selectedDay!.month, _selectedDay!.day);
    setState(() {
      if (selectedDayKey != null && _isSameDate(selectedDayKey, normalized)) {
        _selectedDay = null;
      } else {
        _selectedDay = normalized;
        _selectedMonth = DateTime(normalized.year, normalized.month);
      }
    });
  }

  Widget _buildExpenseCalendarDay({
    required DateTime date,
    required DateTime today,
    required DateTime? selectedDay,
    required Map<DateTime, double> dailyExpenseTotals,
    required double maxDailyExpense,
  }) {
    final isSelected = selectedDay != null && _isSameDate(date, selectedDay);
    final isToday = _isSameDate(date, today);
    final isCurrent =
        date.year == _selectedMonth.year && date.month == _selectedMonth.month;
    final dayKey = DateTime(date.year, date.month, date.day);
    final amount = dailyExpenseTotals[dayKey] ?? 0;
    final intensity = maxDailyExpense <= 0
        ? 0.0
        : (amount / maxDailyExpense).clamp(0.0, 1.0);
    final heatColor = Color.lerp(
      const Color(0xFFF8EEF1),
      const Color(0xFFD99A94),
      0.20 + intensity * 0.80,
    )!;
    final cellColor = amount > 0
        ? heatColor.withValues(alpha: isCurrent ? 1 : 0.28)
        : const Color(0xFFF8F1F3).withValues(alpha: isCurrent ? 1 : 0.45);

    return Expanded(
      child: GestureDetector(
        onTap: () => _selectCalendarDate(date),
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              color: isSelected ? const Color(0xFFD79A93) : cellColor,
              borderRadius: BorderRadius.circular(12),
              border: isSelected
                  ? Border.all(color: const Color(0xFFBF6255), width: 2)
                  : isToday
                  ? Border.all(
                      color: AppColors.accent.withValues(alpha: 0.28),
                      width: 1.2,
                    )
                  : null,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${date.day}',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: isSelected
                        ? Colors.white
                        : isCurrent
                        ? AppColors.fg
                        : AppColors.muted.withValues(alpha: 0.35),
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  amount > 0 ? _compactMoney(amount) : '',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: isSelected
                        ? Colors.white.withValues(alpha: 0.92)
                        : AppColors.muted.withValues(alpha: 0.82),
                    height: 1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeatLegend() {
    final l10n = context.l10n;
    final less = l10n.heatmapLow;
    final more = l10n.heatmapHigh;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
      child: Row(
        children: [
          Text(
            less,
            style: TextStyle(
              color: AppColors.muted.withValues(alpha: 0.76),
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 8),
          for (var i = 0; i < 4; i++) ...[
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: Color.lerp(
                  const Color(0xFFF8EEF1),
                  const Color(0xFFD99A94),
                  0.2 + i * 0.22,
                ),
                borderRadius: BorderRadius.circular(5),
              ),
            ),
            if (i < 3) const SizedBox(width: 5),
          ],
          const SizedBox(width: 8),
          Text(
            more,
            style: TextStyle(
              color: AppColors.muted.withValues(alpha: 0.76),
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  String _moneyText(double value, {bool signed = false}) {
    final prefix = signed
        ? value >= 0
              ? '+'
              : '-'
        : '';
    final abs = value.abs();
    return '$prefix${_compactMoney(abs)}';
  }

  Widget _buildTimelineSummary(_ExpenseDayGroup group) {
    final l10n = context.l10n;
    final categories = group.items
        .where((item) => item.amount < 0)
        .map((item) => _expenseCategoryName(l10n, item.category))
        .toSet()
        .take(3)
        .join(' / ');
    final dayNumber = group.day.day;
    final title =
        _isSameDate(
          group.day,
          DateTime(
            DateTime.now().year,
            DateTime.now().month,
            DateTime.now().day,
          ),
        )
        ? l10n.dayExpenseTodayFormat(dayNumber)
        : l10n.dayExpenseFormat(dayNumber);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        color: const Color(0xFFD9B8BE).withValues(alpha: 0.38),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFFC36A5E).withValues(alpha: 0.24),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.muted.withValues(alpha: 0.92),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${group.items.length} 笔${categories.isEmpty ? '' : ' · $categories'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.muted.withValues(alpha: 0.72),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            _moneyText(group.expenseTotal),
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w900,
              color: Color(0xFFC05C4E),
              letterSpacing: -0.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty() {
    final l10n = context.l10n;
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(top: 32),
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
                Icons.receipt_long_rounded,
                size: 36,
                color: AppColors.accent.withValues(alpha: 0.3),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _selectedDay != null
                  ? l10n.expenseNoRecordsDay
                  : l10n.expenseNoRecordsMonth,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: AppColors.fg,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              l10n.expenseAddRecord,
              style: TextStyle(fontSize: 13, color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExpenseDayGroup {
  final DateTime day;
  final List<ExpenseModel> items;
  final double expenseTotal;
  final double incomeTotal;

  const _ExpenseDayGroup({
    required this.day,
    required this.items,
    required this.expenseTotal,
    required this.incomeTotal,
  });
}

class _ExpenseCategoryShare {
  final String id;
  final String name;
  final double amount;
  final double percent;
  final Color color;

  const _ExpenseCategoryShare({
    required this.id,
    required this.name,
    required this.amount,
    required this.percent,
    required this.color,
  });
}

class _ExpenseCalendarIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final Color color;

  const _ExpenseCalendarIconButton({
    required this.icon,
    required this.onTap,
    this.color = AppColors.muted,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 34,
        height: 34,
        child: Icon(icon, color: color, size: 22),
      ),
    );
  }
}

class _ExpenseCalendarModeButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _ExpenseCalendarModeButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 13),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.86),
          borderRadius: BorderRadius.circular(13),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: AppColors.fg,
            fontSize: 13,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

class _CategoryShareCard extends StatefulWidget {
  final List<_ExpenseCategoryShare> shares;
  final bool isExpenseMode;
  final ValueChanged<bool> onModeChanged;

  const _CategoryShareCard({
    required this.shares,
    required this.isExpenseMode,
    required this.onModeChanged,
  });

  @override
  State<_CategoryShareCard> createState() => _CategoryShareCardState();
}

class _CategoryShareCardState extends State<_CategoryShareCard> {
  static const _collapsedLimit = 5;
  bool _expanded = false;

  /// 折叠态：前 5 类 + 把剩余合并为「其他」一行；展开态：完整列表。
  List<_ExpenseCategoryShare> _visibleShares() {
    final all = widget.shares;
    if (_expanded || all.length <= _collapsedLimit + 1) return all;
    final top = all.take(_collapsedLimit).toList();
    final remaining = all
        .skip(_collapsedLimit)
        .fold<double>(0, (sum, s) => sum + s.amount);
    final remainingPercent = all
        .skip(_collapsedLimit)
        .fold<double>(0, (sum, s) => sum + s.percent);
    if (remaining > 0) {
      top.add(
        _ExpenseCategoryShare(
          id: 'other_grouped',
          name: context.l10n.expenseCategoryOther,
          amount: remaining,
          percent: remainingPercent,
          color: const Color(0xFFFF6B93),
        ),
      );
    }
    return top;
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visibleShares();
    final total = widget.shares.fold<double>(
      0,
      (sum, share) => sum + share.amount,
    );
    final canExpand = widget.shares.length > _collapsedLimit + 1;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.90),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: 0.72)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  context.l10n.categoryShareTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.fg,
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              _ShareModeSwitch(
                isExpenseMode: widget.isExpenseMode,
                onChanged: widget.onModeChanged,
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (visible.isEmpty)
            SizedBox(
              height: 134,
              child: Center(
                child: Text(
                  widget.isExpenseMode
                      ? context.l10n.noExpenseThisMonth
                      : context.l10n.noIncomeThisMonth,
                  style: TextStyle(
                    color: AppColors.muted.withValues(alpha: 0.78),
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 126,
                  height: 126,
                  child: CustomPaint(
                    painter: _CategoryDonutPainter(visible),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            context.l10n.totalCategories(widget.shares.length),
                            style: TextStyle(
                              color: AppColors.muted.withValues(alpha: 0.78),
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            _compactMoney(total),
                            style: const TextStyle(
                              color: AppColors.fg,
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.7,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    children: [
                      for (final share in visible)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 9),
                          child: Row(
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: share.color,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  share.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.fg,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                _compactMoney(share.amount),
                                style: const TextStyle(
                                  color: AppColors.fg,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(width: 10),
                              SizedBox(
                                width: 38,
                                child: Text(
                                  '${(share.percent * 100).round()}%',
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    color: AppColors.muted.withValues(
                                      alpha: 0.78,
                                    ),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (canExpand)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _expanded = !_expanded);
                            },
                            behavior: HitTestBehavior.opaque,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _expanded
                                        ? context.l10n.collapseLabel
                                        : context.l10n.expandAllCategories(
                                            widget.shares.length,
                                          ),
                                    style: TextStyle(
                                      color: AppColors.accent,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(width: 2),
                                  Icon(
                                    _expanded
                                        ? Icons.expand_less_rounded
                                        : Icons.expand_more_rounded,
                                    size: 16,
                                    color: AppColors.accent,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _ShareModeSwitch extends StatelessWidget {
  final bool isExpenseMode;
  final ValueChanged<bool> onChanged;

  const _ShareModeSwitch({
    required this.isExpenseMode,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.muted.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        children: [
          _ShareModeSegment(
            label: context.l10n.expenseLabel,
            selected: isExpenseMode,
            onTap: () => onChanged(true),
          ),
          _ShareModeSegment(
            label: context.l10n.incomeLabel,
            selected: !isExpenseMode,
            onTap: () => onChanged(false),
          ),
        ],
      ),
    );
  }
}

class _ShareModeSegment extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ShareModeSegment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? AppColors.fg : AppColors.muted,
            fontSize: 13,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
    );
  }
}

class _CategoryDonutPainter extends CustomPainter {
  final List<_ExpenseCategoryShare> shares;

  const _CategoryDonutPainter(this.shares);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final strokeWidth = size.width * 0.24;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt;
    var start = -math.pi / 2;
    for (final share in shares) {
      final sweep = math.pi * 2 * share.percent;
      paint.color = share.color;
      canvas.drawArc(
        rect.deflate(strokeWidth / 2),
        start,
        math.max(0.035, sweep),
        false,
        paint,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _CategoryDonutPainter oldDelegate) {
    return oldDelegate.shares != shares;
  }
}

String _expenseCategoryName(AppLocalizations l10n, String id) {
  return ExpenseFormat.categoryName(l10n, id);
}

String _expenseTimeLabel(DateTime date) {
  return '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
}

class _ExpenseDaySection extends StatelessWidget {
  final _ExpenseDayGroup group;
  final ValueChanged<ExpenseModel> onDelete;
  final ValueChanged<ExpenseModel> onEdit;

  const _ExpenseDaySection({
    required this.group,
    required this.onDelete,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final incomeText = group.incomeTotal > 0
        ? ' · ${l10n.incomeLabel} ${_compactMoney(group.incomeTotal)}'
        : '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 4, 2, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _expenseGroupTitle(l10n, group.day),
                    style: const TextStyle(
                      color: AppColors.fg,
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
                Text(
                  '${l10n.expenseLabel} ${_compactMoney(group.expenseTotal)}$incomeText',
                  style: TextStyle(
                    color: AppColors.muted.withValues(alpha: 0.78),
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          for (final expense in group.items)
            _ExpenseCard(
              expense: expense,
              onDelete: () => onDelete(expense),
              onEdit: () => onEdit(expense),
            ),
        ],
      ),
    );
  }

  String _expenseGroupTitle(AppLocalizations l10n, DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(date.year, date.month, date.day);
    final dateText = l10n.monthDayFormat(date.day, date.month);
    if (day == today) return '${l10n.today} · $dateText';
    if (day == today.subtract(const Duration(days: 1))) {
      return '${l10n.yesterday} · $dateText';
    }
    return DateFormat.MMMMd(l10n.localeName).format(date);
  }
}

class _ExpenseCard extends StatefulWidget {
  final ExpenseModel expense;
  final VoidCallback onDelete;
  final VoidCallback onEdit;

  const _ExpenseCard({
    required this.expense,
    required this.onDelete,
    required this.onEdit,
  });

  @override
  State<_ExpenseCard> createState() => _ExpenseCardState();
}

class _ExpenseCardState extends State<_ExpenseCard> {
  bool _showSwipeCornerFill = false;

  void _handleDismissUpdate(DismissUpdateDetails details) {
    final active =
        details.direction == DismissDirection.endToStart &&
        details.progress > 0.002;
    if (active == _showSwipeCornerFill) return;
    setState(() => _showSwipeCornerFill = active);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isIncome = widget.expense.amount >= 0;
    final color = widget.expense.categoryColor;
    final catInfo = widget.expense.categoryInfo;
    final categoryName = _expenseCategoryName(l10n, widget.expense.category);

    return Dismissible(
      key: Key(widget.expense.id),
      direction: DismissDirection.endToStart,
      dismissThresholds: const {DismissDirection.endToStart: 0.34},
      movementDuration: const Duration(milliseconds: 220),
      resizeDuration: const Duration(milliseconds: 160),
      confirmDismiss: (_) async => true,
      onUpdate: _handleDismissUpdate,
      onDismissed: (_) => widget.onDelete(),
      background: SwipeDeleteBackground(
        label: l10n.delete,
        margin: const EdgeInsets.only(bottom: 10),
        borderRadius: 16,
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        child: Stack(
          children: [
            if (_showSwipeCornerFill) ...[
              Positioned(
                top: 0,
                right: 0,
                width: 30,
                height: 24,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.accentRed.withValues(alpha: 0.30),
                  ),
                ),
              ),
              Positioned(
                right: 0,
                bottom: 0,
                width: 30,
                height: 24,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.accentRed.withValues(alpha: 0.30),
                  ),
                ),
              ),
            ],
            GlassContainer(
              margin: EdgeInsets.zero,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              borderRadius: 16,
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      catInfo?.iconData ?? Icons.receipt,
                      color: color,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.expense.description.isNotEmpty
                              ? widget.expense.description
                              : categoryName,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.fg,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Text(
                              '$categoryName · ${_expenseTimeLabel(widget.expense.expenseDate)}',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Text(
                    widget.expense.amountLabel,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: isIncome
                          ? AppColors.accentGreen
                          : AppColors.accentOrange,
                    ),
                  ),
                  const SizedBox(width: 4),
                  PopupMenuButton<String>(
                    icon: Icon(
                      Icons.more_vert,
                      size: 20,
                      color: AppColors.muted,
                    ),
                    padding: EdgeInsets.zero,
                    onSelected: (val) {
                      if (val == 'edit') widget.onEdit();
                      if (val == 'delete') widget.onDelete();
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'edit',
                        height: 40,
                        child: Row(
                          children: [
                            Icon(
                              Icons.edit_outlined,
                              size: 18,
                              color: AppColors.accentBlue,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              l10n.expenseEditRecord,
                              style: TextStyle(
                                fontSize: 14,
                                color: AppColors.fg,
                              ),
                            ),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        height: 40,
                        child: Row(
                          children: [
                            Icon(
                              Icons.delete_outline,
                              size: 18,
                              color: AppColors.accentRed,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              l10n.delete,
                              style: TextStyle(
                                fontSize: 14,
                                color: AppColors.accentRed,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 金额缩略显示：>=1w 用万 ,>=1k 用 k,其余原值。
String _compactMoney(double value) {
  if (value >= 10000) return '${(value / 10000).toStringAsFixed(1)}w';
  if (value >= 1000) return '${(value / 1000).toStringAsFixed(1)}k';
  return value.toStringAsFixed(value % 1 == 0 ? 0 : 1);
}

// ── Add expense sheet ─────────────────────────────────────────────────────────

class _AddExpenseSheet extends StatefulWidget {
  final Future<void> Function(Map<String, dynamic> data) onSave;
  final DateTime? initialDate;

  const _AddExpenseSheet({required this.onSave, this.initialDate});

  @override
  State<_AddExpenseSheet> createState() => _AddExpenseSheetState();
}

class _AddExpenseSheetState extends State<_AddExpenseSheet> {
  final _descCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  String _category = 'other';
  final String _currency = 'CNY';
  late DateTime _date;
  bool _isExpense = true;

  @override
  void initState() {
    super.initState();
    _date = widget.initialDate ?? DateTime.now();
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final l10n = context.l10n;
    final amountText = _amountCtrl.text.trim();
    if (amountText.isEmpty) return;

    double? parsedAmount = double.tryParse(amountText.replaceAll(',', '.'));
    if (parsedAmount == null || parsedAmount <= 0) {
      showAppToast(
        context,
        message: l10n.expenseInvalidAmount,
        icon: Icons.info_outline_rounded,
        accent: AppColors.accentOrange,
      );
      return;
    }
    double amount = parsedAmount;
    if (!_isExpense) amount = amount.abs();
    if (_isExpense) amount = -amount.abs();

    widget.onSave({
      'id': 'exp_${DateTime.now().millisecondsSinceEpoch}',
      'amount': amount,
      'currency': _currency,
      'category': _category,
      'description': _descCtrl.text.trim(),
      'expenseDate': _date,
      'isAsset': false,
      'notes': _notesCtrl.text.trim(),
      'tags': <String>[],
    });
    Navigator.pop(context);
  }

  Future<void> _pickDate() async {
    final picked = await GlassDateTimePickerSheet.pickDate(
      context,
      initialDate: _date,
      firstDate: DateTime.now().subtract(const Duration(days: 365 * 5)),
      lastDate: DateTime(2040, 12, 31),
      title: context.l10n.expenseDate,
    );
    if (picked != null && mounted) {
      setState(() => _date = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        top: false,
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.86,
          ),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  l10n.expenseAddRecord,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.fg,
                  ),
                ),
                const SizedBox(height: 16),

                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() {
                          _isExpense = true;
                        }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: _isExpense
                                ? AppColors.accentOrange.withValues(alpha: 0.12)
                                : AppColors.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: _isExpense
                                  ? AppColors.accentOrange
                                  : AppColors.border,
                            ),
                          ),
                          child: Center(
                            child: Text(
                              l10n.expenseTypeExpense,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: _isExpense
                                    ? AppColors.accentOrange
                                    : AppColors.muted,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() {
                          _isExpense = false;
                        }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: !_isExpense
                                ? AppColors.accentGreen.withValues(alpha: 0.12)
                                : AppColors.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: !_isExpense
                                  ? AppColors.accentGreen
                                  : AppColors.border,
                            ),
                          ),
                          child: Center(
                            child: Text(
                              l10n.expenseTypeIncome,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: !_isExpense
                                    ? AppColors.accentGreen
                                    : AppColors.muted,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                TextField(
                  controller: _amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: AppColors.fg,
                  ),
                  decoration: InputDecoration(
                    prefixText: null,
                    prefixStyle: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: _isExpense
                          ? AppColors.accentOrange
                          : AppColors.accentGreen,
                    ),
                    hintText: '0.00',
                    labelText: l10n.expenseAmount,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                TextField(
                  controller: _descCtrl,
                  decoration: InputDecoration(
                    labelText: l10n.expenseDescription,
                    hintText: l10n.expenseDescriptionHint,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                _DateField(
                  label: l10n.expenseDate,
                  value: DateFormat.yMMMd(l10n.localeName).format(_date),
                  onTap: _pickDate,
                ),
                const SizedBox(height: 14),

                Text(
                  l10n.expenseCategory,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.fg,
                  ),
                ),
                const SizedBox(height: 8),

                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ...ExpenseCategory.defaultCategories.map((cat) {
                      final isSelected = _category == cat.id;
                      return GestureDetector(
                        onTap: () => setState(() => _category = cat.id),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? cat.color.withValues(alpha: 0.15)
                                : AppColors.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: isSelected ? cat.color : AppColors.border,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                cat.iconData,
                                size: 14,
                                color: isSelected ? cat.color : AppColors.muted,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                _expenseCategoryName(l10n, cat.id),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: isSelected
                                      ? cat.color
                                      : AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                ),
                const SizedBox(height: 18),

                TextField(
                  controller: _notesCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: l10n.expenseNotes,
                    hintText: l10n.expenseNotesHint,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: _isExpense
                          ? AppColors.accentOrange
                          : AppColors.accentGreen,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      l10n.expenseSaveRecord,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;

  const _DateField({
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Icon(
              Icons.calendar_today_rounded,
              size: 18,
              color: AppColors.muted,
            ),
            const SizedBox(width: 10),
            Text(label, style: TextStyle(fontSize: 13, color: AppColors.muted)),
            const Spacer(),
            Text(
              value,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Edit expense sheet ────────────────────────────────────────────────────────

class _EditExpenseSheet extends StatefulWidget {
  final ExpenseModel expense;
  final Future<void> Function(ExpenseModel) onSave;

  const _EditExpenseSheet({required this.expense, required this.onSave});

  @override
  State<_EditExpenseSheet> createState() => _EditExpenseSheetState();
}

class _EditExpenseSheetState extends State<_EditExpenseSheet> {
  late TextEditingController _descCtrl;
  late TextEditingController _amountCtrl;
  late TextEditingController _notesCtrl;
  late String _category;
  late String _currency;
  late DateTime _date;
  late bool _isExpense;

  @override
  void initState() {
    super.initState();
    _descCtrl = TextEditingController(text: widget.expense.description);
    _notesCtrl = TextEditingController(text: widget.expense.notes);
    final absAmt = widget.expense.amount.abs();
    _amountCtrl = TextEditingController(text: absAmt.toStringAsFixed(2));
    _category = widget.expense.category;
    _currency = widget.expense.currency;
    _date = widget.expense.expenseDate;
    _isExpense = widget.expense.amount < 0;
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = context.l10n;
    final amountText = _amountCtrl.text.trim();
    if (amountText.isEmpty) return;
    final parsedAmount = double.tryParse(amountText.replaceAll(',', '.'));
    if (parsedAmount == null || parsedAmount <= 0) {
      showAppToast(
        context,
        message: l10n.expenseInvalidAmount,
        icon: Icons.info_outline_rounded,
        accent: AppColors.accentOrange,
      );
      return;
    }
    double amount = parsedAmount;
    if (_isExpense) amount = -amount.abs();
    if (!_isExpense) amount = amount.abs();
    final updated = widget.expense.copyWith(
      amount: amount,
      currency: _currency,
      category: _category,
      description: _descCtrl.text.trim(),
      expenseDate: _date,
      isAsset: false,
      notes: _notesCtrl.text.trim(),
    );
    await widget.onSave(updated);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _pickDate() async {
    final picked = await GlassDateTimePickerSheet.pickDate(
      context,
      initialDate: _date,
      firstDate: DateTime.now().subtract(const Duration(days: 365 * 5)),
      lastDate: DateTime(2040, 12, 31),
      title: context.l10n.expenseDate,
    );
    if (picked != null && mounted) {
      setState(() => _date = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        top: false,
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.86,
          ),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  l10n.expenseEditRecord,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.fg,
                  ),
                ),
                const SizedBox(height: 16),

                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() {
                          _isExpense = true;
                        }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: _isExpense
                                ? AppColors.accentOrange.withValues(alpha: 0.12)
                                : AppColors.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: _isExpense
                                  ? AppColors.accentOrange
                                  : AppColors.border,
                            ),
                          ),
                          child: Center(
                            child: Text(
                              l10n.expenseTypeExpense,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: _isExpense
                                    ? AppColors.accentOrange
                                    : AppColors.muted,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() {
                          _isExpense = false;
                        }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: !_isExpense
                                ? AppColors.accentGreen.withValues(alpha: 0.12)
                                : AppColors.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: !_isExpense
                                  ? AppColors.accentGreen
                                  : AppColors.border,
                            ),
                          ),
                          child: Center(
                            child: Text(
                              l10n.expenseTypeIncome,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: !_isExpense
                                    ? AppColors.accentGreen
                                    : AppColors.muted,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                TextField(
                  controller: _amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: AppColors.fg,
                  ),
                  decoration: InputDecoration(
                    prefixText: null,
                    prefixStyle: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: _isExpense
                          ? AppColors.accentOrange
                          : AppColors.accentGreen,
                    ),
                    hintText: '0.00',
                    labelText: l10n.expenseAmount,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                TextField(
                  controller: _descCtrl,
                  decoration: InputDecoration(
                    labelText: l10n.expenseDescription,
                    hintText: l10n.expenseDescriptionHint,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                _DateField(
                  label: l10n.expenseDate,
                  value: DateFormat.yMMMd(l10n.localeName).format(_date),
                  onTap: _pickDate,
                ),
                const SizedBox(height: 14),

                Text(
                  l10n.expenseCategory,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.fg,
                  ),
                ),
                const SizedBox(height: 8),

                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ...ExpenseCategory.defaultCategories.map((cat) {
                      final isSelected = _category == cat.id;
                      return GestureDetector(
                        onTap: () => setState(() => _category = cat.id),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? cat.color.withValues(alpha: 0.15)
                                : AppColors.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: isSelected ? cat.color : AppColors.border,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                cat.iconData,
                                size: 14,
                                color: isSelected ? cat.color : AppColors.muted,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                _expenseCategoryName(l10n, cat.id),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: isSelected
                                      ? cat.color
                                      : AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                ),
                const SizedBox(height: 18),

                TextField(
                  controller: _notesCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: l10n.expenseNotes,
                    hintText: l10n.expenseNotesHint,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: _isExpense
                          ? AppColors.accentOrange
                          : AppColors.accentGreen,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      l10n.expenseSaveChanges,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
