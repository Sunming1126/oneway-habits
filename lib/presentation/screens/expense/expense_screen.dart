import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/locale/l10n_extension.dart';
import '../../../l10n/app_localizations.dart';
import '../../../data/models/expense_model.dart';
import '../../../data/services/cloud_service.dart';
import '../../../data/services/database_service.dart';
import '../../../data/services/session_service.dart';
import '../../widgets/glass_container.dart';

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

  double _monthExpense = 0;
  double _monthIncome = 0;
  double _dayExpense = 0;
  double _dayIncome = 0;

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
    try {
      // 1. Load local data first (instant, offline-safe)
      final localExpenses = await _db.getExpenses();
      if (!mounted) return;

      // Show local data immediately
      final mergedFromLocal = _buildMergedList(localExpenses, []);
      _updateExpensesState(mergedFromLocal, isFirstLoad: _loading);

      // 2. Fetch server data in background
      try {
        final serverExpenses = await CloudService.instance
            .fetchExpenses()
            .timeout(
              const Duration(seconds: 8),
              onTimeout: () => <Map<String, dynamic>>[],
            );
        if (!mounted) return;
        final mergedFinal = _buildMergedList(localExpenses, serverExpenses);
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
      _recalcMonthStats();
      _recalcDayStats();
    });
  }

  void _recalcDayStats() {
    if (_selectedDay == null) {
      _dayExpense = 0;
      _dayIncome = 0;
      return;
    }
    double exp = 0, inc = 0;
    for (final e in _expensesForDay) {
      if (e.amount < 0) {
        exp += e.amount.abs();
      } else {
        inc += e.amount;
      }
    }
    _dayExpense = exp;
    _dayIncome = inc;
  }

  List<ExpenseModel> get _expensesForMonth {
    return _expenses.where((e) {
      return e.expenseDate.year == _selectedMonth.year &&
          e.expenseDate.month == _selectedMonth.month;
    }).toList();
  }

  List<ExpenseModel> get _expensesForDay {
    if (_selectedDay == null) return _expensesForMonth;
    return _expenses.where((e) {
      return e.expenseDate.year == _selectedDay!.year &&
          e.expenseDate.month == _selectedDay!.month &&
          e.expenseDate.day == _selectedDay!.day;
    }).toList();
  }

  Map<DateTime, List<ExpenseModel>> get _groupedByDay {
    final map = <DateTime, List<ExpenseModel>>{};
    for (final e in _expensesForMonth) {
      final day = DateTime(
        e.expenseDate.year,
        e.expenseDate.month,
        e.expenseDate.day,
      );
      map.putIfAbsent(day, () => []).add(e);
    }
    return map;
  }

  void _selectDay(DateTime? day) {
    setState(() {
      _selectedDay = day == null
          ? null
          : DateTime(day.year, day.month, day.day);
      _recalcMonthStats();
      _recalcDayStats();
    });
  }

  void _previousMonth() {
    setState(() {
      _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month - 1);
      _selectedDay = null;
      _recalcMonthStats();
      _recalcDayStats();
    });
  }

  void _nextMonth() {
    final now = DateTime.now();
    final next = DateTime(_selectedMonth.year, _selectedMonth.month + 1);
    if (next.isBefore(DateTime(now.year, now.month + 1))) {
      setState(() {
        _selectedMonth = next;
        _selectedDay = null;
        _recalcMonthStats();
        _recalcDayStats();
      });
    }
  }

  void _openMonthPicker() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedMonth,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDatePickerMode: DatePickerMode.year,
    );
    if (picked != null) {
      setState(() {
        _selectedMonth = DateTime(picked.year, picked.month);
        _selectedDay = null;
        _recalcMonthStats();
        _recalcDayStats();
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
              _recalcDayStats();
              _recalcMonthStats();
            });
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(l10n.expenseRecordSaved),
                behavior: SnackBarBehavior.floating,
              ),
            );
          } catch (e) {
            debugPrint('[ExpenseScreen] Failed to save expense: $e');
          }
        },
      ),
    );
  }

  void _recalcMonthStats() {
    double expense = 0, income = 0;
    for (final e in _expensesForMonth) {
      if (e.amount < 0) {
        expense += e.amount.abs();
      } else {
        income += e.amount;
      }
    }
    _monthExpense = expense;
    _monthIncome = income;
  }

  Future<void> _deleteExpense(ExpenseModel e) async {
    await _db.deleteExpense(e.id);
    CloudService.instance.deleteExpense(e.id);
    setState(() {
      _expenses.removeWhere((x) => x.id == e.id);
      _recalcMonthStats();
      _recalcDayStats();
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
                if (_selectedDay != null) ...[
                  SliverToBoxAdapter(child: _buildDayStats()),
                ],
                if (_expensesForDay.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _buildEmpty(),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate((ctx, i) {
                        final e = _expensesForDay[i];
                        return _ExpenseCard(
                          expense: e,
                          onDelete: () => _deleteExpense(e),
                          onEdit: () => _openEditExpense(e),
                        );
                      }, childCount: _expensesForDay.length),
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
              _recalcMonthStats();
              _recalcDayStats();
            });
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(l10n.expenseRecordUpdated),
                behavior: SnackBarBehavior.floating,
              ),
            );
          } catch (err) {
            debugPrint('[ExpenseScreen] Failed to update expense: $err');
          }
        },
      ),
    );
  }

  Widget _buildHeader() {
    final l10n = context.l10n;
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        MediaQuery.of(context).padding.top + 10,
        16,
        8,
      ),
      child: Row(
        children: [
          Expanded(
            child: _StatCard(
              label: _selectedDay != null
                  ? l10n.expenseDayExpense
                  : l10n.expenseMonthExpense,
              amount: _selectedDay != null ? _dayExpense : _monthExpense,
              isNegative: true,
              color: AppColors.accentOrange,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _StatCard(
              label: _selectedDay != null
                  ? l10n.expenseDayIncome
                  : l10n.expenseMonthIncome,
              amount: _selectedDay != null ? _dayIncome : _monthIncome,
              isNegative: false,
              color: AppColors.accentGreen,
            ),
          ),
        ],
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
    final daysWithData = _groupedByDay.keys.toSet();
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
                        DateFormat.yMMM(l10n.localeName).format(_selectedMonth),
                        style: const TextStyle(
                          fontSize: 17,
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
                _ExpenseCalendarIconButton(
                  icon: Icons.calendar_view_week_rounded,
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
            daysWithData: daysWithData,
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  Widget _buildExpenseCalendarGrid({
    required List<List<DateTime>> rows,
    required int weekRowIndex,
    required DateTime today,
    required DateTime? selectedDay,
    required Set<DateTime> daysWithData,
  }) {
    const rowHeight = 44.0;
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
                          daysWithData: daysWithData,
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
      _recalcMonthStats();
      _recalcDayStats();
    });
  }

  Widget _buildExpenseCalendarDay({
    required DateTime date,
    required DateTime today,
    required DateTime? selectedDay,
    required Set<DateTime> daysWithData,
  }) {
    final isSelected = selectedDay != null && _isSameDate(date, selectedDay);
    final isToday = _isSameDate(date, today);
    final isCurrent =
        date.year == _selectedMonth.year && date.month == _selectedMonth.month;
    final hasData = daysWithData.contains(
      DateTime(date.year, date.month, date.day),
    );

    return Expanded(
      child: GestureDetector(
        onTap: () => _selectCalendarDate(date),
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
                    ? AppColors.accent.withValues(alpha: 0.13)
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
                      : AppColors.muted.withValues(alpha: 0.35),
                ),
              ),
            ),
            const SizedBox(height: 2),
            SizedBox(
              height: 6,
              child: hasData
                  ? Center(
                      child: Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          color: isSelected
                              ? Colors.white.withValues(alpha: 0.82)
                              : AppColors.accentOrange,
                          shape: BoxShape.circle,
                        ),
                      ),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDayStats() {
    final l10n = context.l10n;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.15)),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => _selectDay(null),
            child: Icon(
              Icons.arrow_back_ios,
              size: 14,
              color: AppColors.accent,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            _dayLabel(_selectedDay!),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.accent,
            ),
          ),
          const Spacer(),
          Text(
            l10n.expenseRecordsCount(_expensesForDay.length),
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ],
      ),
    );
  }

  String _dayLabel(DateTime d) {
    final l10n = context.l10n;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dayDate = DateTime(d.year, d.month, d.day);
    if (dayDate == today) return l10n.today;
    if (dayDate == today.subtract(const Duration(days: 1))) {
      return l10n.yesterday;
    }
    return DateFormat.yMMMd(l10n.localeName).format(d);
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

class _StatCard extends StatelessWidget {
  final String label;
  final double amount;
  final bool isNegative;
  final Color color;

  const _StatCard({
    required this.label,
    required this.amount,
    required this.isNegative,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${isNegative ? '-' : '+'}¥${amount.toStringAsFixed(2)}',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: color,
              letterSpacing: -0.5,
            ),
          ),
        ],
      ),
    );
  }
}

String _expenseCategoryName(AppLocalizations l10n, String id) {
  switch (id) {
    case 'food':
      return l10n.expenseCategoryFood;
    case 'transport':
      return l10n.expenseCategoryTransport;
    case 'shopping':
      return l10n.expenseCategoryShopping;
    case 'housing':
      return l10n.expenseCategoryHousing;
    case 'entertain':
      return l10n.expenseCategoryEntertainment;
    case 'health':
      return l10n.expenseCategoryHealth;
    case 'education':
      return l10n.expenseCategoryEducation;
    case 'travel':
      return l10n.expenseCategoryTravel;
    case 'utilities':
      return l10n.expenseCategoryUtilities;
    case 'salary':
      return l10n.expenseCategorySalary;
    case 'investment':
      return l10n.expenseCategoryInvestment;
    default:
      return l10n.expenseCategoryOther;
  }
}

String _expenseDateLabel(AppLocalizations l10n, DateTime date) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(date.year, date.month, date.day);
  if (day == today) return l10n.today;
  if (day == today.subtract(const Duration(days: 1))) return l10n.yesterday;
  return DateFormat.MMMd(l10n.localeName).format(date);
}

class _ExpenseCard extends StatelessWidget {
  final ExpenseModel expense;
  final VoidCallback onDelete;
  final VoidCallback onEdit;

  const _ExpenseCard({
    required this.expense,
    required this.onDelete,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isIncome = expense.amount >= 0;
    final color = expense.categoryColor;
    final catInfo = expense.categoryInfo;
    final categoryName = _expenseCategoryName(l10n, expense.category);

    return Dismissible(
      key: Key(expense.id),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) async => true,
      onDismissed: (_) => onDelete(),
      background: Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: AppColors.accentRed,
          borderRadius: BorderRadius.circular(16),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 22),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.delete_outline, color: Colors.white, size: 22),
            const SizedBox(height: 2),
            Text(
              l10n.delete,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.8),
                fontSize: 10,
              ),
            ),
          ],
        ),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        child: GlassContainer(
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
                      expense.description.isNotEmpty
                          ? expense.description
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
                          _expenseDateLabel(l10n, expense.expenseDate),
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
                expense.amountLabel,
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
                icon: Icon(Icons.more_vert, size: 20, color: AppColors.muted),
                padding: EdgeInsets.zero,
                onSelected: (val) {
                  if (val == 'edit') onEdit();
                  if (val == 'delete') onDelete();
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
                          style: TextStyle(fontSize: 14, color: AppColors.fg),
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
      ),
    );
  }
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.expenseInvalidAmount),
          behavior: SnackBarBehavior.floating,
        ),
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
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime.now().subtract(const Duration(days: 365 * 5)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      setState(() => _date = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Container(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 14,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SingleChildScrollView(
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
                prefixText: _currency == 'CNY' ? '¥ ' : '\$ ',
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
                              color: isSelected ? cat.color : AppColors.muted,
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.expenseInvalidAmount),
          behavior: SnackBarBehavior.floating,
        ),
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
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime.now().subtract(const Duration(days: 365 * 5)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      setState(() => _date = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Container(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 14,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SingleChildScrollView(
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
                prefixText: _currency == 'CNY' ? '¥ ' : '\$ ',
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
                              color: isSelected ? cat.color : AppColors.muted,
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
    );
  }
}
