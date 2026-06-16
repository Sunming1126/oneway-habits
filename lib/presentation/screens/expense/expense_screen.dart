import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../../../core/constants/app_colors.dart';
import '../../../data/models/expense_model.dart';
import '../../../data/services/cloud_service.dart';
import '../../../data/services/database_service.dart';
import '../../../data/services/session_service.dart';
import '../../widgets/glass_container.dart';

class ExpenseScreen extends StatefulWidget {
  final ValueNotifier<int>? reloadTrigger;

  const ExpenseScreen({super.key, this.reloadTrigger});

  @override
  State<ExpenseScreen> createState() => _ExpenseScreenState();
}

class _ExpenseScreenState extends State<ExpenseScreen> with WidgetsBindingObserver {
  final _db = DatabaseService.instance;
  List<ExpenseModel> _expenses = [];
  bool _loading = true;
  bool _isLoading = false; // Guard against concurrent calls
  DateTime _selectedMonth = DateTime.now();
  DateTime? _selectedDay;

  double _monthExpense = 0;
  double _monthIncome = 0;
  double _dayExpense = 0;
  double _dayIncome = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.reloadTrigger?.addListener(_loadExpenses);
    _loadExpenses();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.reloadTrigger?.removeListener(_loadExpenses);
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
            .timeout(const Duration(seconds: 8), onTimeout: () => <Map<String, dynamic>>[]);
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
      List<ExpenseModel> local, List<Map<String, dynamic>> server) {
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

  void _updateExpensesState(List<ExpenseModel> merged, {required bool isFirstLoad}) {
    double expense = 0, income = 0;
    for (final e in merged) {
      if (e.amount < 0) {
        expense += e.amount.abs();
      } else {
        income += e.amount;
      }
    }
    setState(() {
      _expenses = merged;
      _monthExpense = expense;
      _monthIncome = income;
      if (isFirstLoad) _loading = false;
      _recalcDayStats();
    });
  }

  void _recalcDayStats() {
    if (_selectedDay == null) return;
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
      final day = DateTime(e.expenseDate.year, e.expenseDate.month, e.expenseDate.day);
      map.putIfAbsent(day, () => []).add(e);
    }
    return map;
  }

  Set<int> get _daysWithExpenses {
    return _groupedByDay.keys.map((d) => d.day).toSet();
  }

  void _selectDay(DateTime? day) {
    setState(() {
      _selectedDay = day;
      _recalcDayStats();
    });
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
      });
    }
  }

  void _openAddExpense() {
    HapticFeedback.mediumImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.22),
      builder: (_) => _AddExpenseSheet(
        initialDate: _selectedDay ?? DateTime.now(),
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
          } catch (e) {
            debugPrint('[ExpenseScreen] Failed to save expense: $e');
          }
        },
      ),
    );
  }

  void _recalcMonthStats() {
    double expense = 0, income = 0;
    for (final e in _expenses) {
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
                SliverToBoxAdapter(child: _buildMonthNav()),
                SliverToBoxAdapter(child: _buildCalendarGrid()),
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
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (ctx, i) {
                          final e = _expensesForDay[i];
                          return _ExpenseCard(
                            expense: e,
                            onDelete: () => _deleteExpense(e),
                            onEdit: () => _openEditExpense(e),
                          );
                        },
                        childCount: _expensesForDay.length,
                      ),
                    ),
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 100)),
              ],
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: _openAddExpense,
        backgroundColor: AppColors.accent,
        child: const Icon(Icons.add, color: Colors.white),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    );
  }

  void _openEditExpense(ExpenseModel e) {
    HapticFeedback.mediumImpact();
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
            CloudService.instance.updateExpense(updated.id, updated.toMap()).then((ok) {
              if (ok) _db.markExpenseSynced(updated.id);
            });
            if (!mounted) return;
            setState(() {
              final idx = _expenses.indexWhere((x) => x.id == updated.id);
              if (idx >= 0) _expenses[idx] = updated;
              _recalcDayStats();
            });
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
          20, MediaQuery.of(context).padding.top + 12, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Bills & Assets',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: AppColors.fg,
                  letterSpacing: -0.5,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: _loadExpenses,
                child: Icon(Icons.refresh, color: AppColors.muted, size: 22),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _StatCard(
                  label: _selectedDay != null ? 'Day Expense' : 'Month Expense',
                  amount: _selectedDay != null ? _dayExpense : _monthExpense,
                  isNegative: true,
                  color: AppColors.accentOrange,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _StatCard(
                  label: _selectedDay != null ? 'Day Income' : 'Month Income',
                  amount: _selectedDay != null ? _dayIncome : _monthIncome,
                  isNegative: false,
                  color: AppColors.accentGreen,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMonthNav() {
    final months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    final now = DateTime.now();
    final canGoNext = _selectedMonth.year < now.year ||
        (_selectedMonth.year == now.year && _selectedMonth.month < now.month);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          GestureDetector(
            onTap: _previousMonth,
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.chevron_left, color: AppColors.fg, size: 20),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: _openMonthPicker,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.accent.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${months[_selectedMonth.month - 1]} ${_selectedMonth.year}',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.accent,
                    ),
                  ),
                ),
              ),
            ),
          ),
          GestureDetector(
            onTap: canGoNext ? _nextMonth : null,
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: canGoNext ? AppColors.surface : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.chevron_right,
                color: canGoNext ? AppColors.fg : AppColors.muted.withValues(alpha: 0.3),
                size: 20,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCalendarGrid() {
    final firstDay = DateTime(_selectedMonth.year, _selectedMonth.month, 1);
    final lastDay = DateTime(_selectedMonth.year, _selectedMonth.month + 1, 0);
    final startWeekday = firstDay.weekday % 7;
    final daysInMonth = lastDay.day;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final selectedDayKey = _selectedDay != null
        ? DateTime(_selectedDay!.year, _selectedDay!.month, _selectedDay!.day)
        : null;

    final weeks = <List<int?>>[];
    var week = List<int?>.filled(7, null);
    for (int i = 0; i < startWeekday; i++) {
      week[i] = null;
    }
    int day = 1;
    for (int col = startWeekday; col < 7; col++) {
      week[col] = day++;
    }
    weeks.add(week);

    while (day <= daysInMonth) {
      week = List<int?>.filled(7, null);
      for (int col = 0; col < 7 && day <= daysInMonth; col++) {
        week[col] = day++;
      }
      weeks.add(week);
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.5)),
      ),
      child: Column(
        children: [
          Row(
            children: ['S', 'M', 'T', 'W', 'T', 'F', 'S'].map((d) {
              return Expanded(
                child: Center(
                  child: Text(d, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.muted)),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 8),
          ...weeks.map((wk) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: wk.map((d) {
                  if (d == null) {
                    return const Expanded(child: SizedBox(height: 36));
                  }
                  final date = DateTime(_selectedMonth.year, _selectedMonth.month, d);
                  final isToday = date == today;
                  final isSelected = date == selectedDayKey;
                  final hasData = _daysWithExpenses.contains(d);
                  final isFuture = date.isAfter(today);

                  return Expanded(
                    child: GestureDetector(
                      onTap: () => _selectDay(isSelected ? null : date),
                      child: Container(
                        height: 36,
                        decoration: BoxDecoration(
                          color: isSelected
                              ? AppColors.accent
                              : isToday
                                  ? AppColors.accent.withValues(alpha: 0.1)
                                  : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                          border: isToday && !isSelected
                              ? Border.all(color: AppColors.accent.withValues(alpha: 0.4))
                              : null,
                        ),
                        child: Center(
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Text(
                                '$d',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: isSelected || isToday ? FontWeight.w700 : FontWeight.w500,
                                  color: isSelected
                                      ? Colors.white
                                      : isFuture
                                          ? AppColors.muted.withValues(alpha: 0.4)
                                          : AppColors.fg,
                                ),
                              ),
                              if (hasData && !isSelected)
                                Positioned(
                                  bottom: 4,
                                  child: Container(
                                    width: 5,
                                    height: 5,
                                    decoration: BoxDecoration(
                                      color: AppColors.accentOrange,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildDayStats() {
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
            child: Icon(Icons.arrow_back_ios, size: 14, color: AppColors.accent),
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
            '${_expensesForDay.length} records',
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ],
      ),
    );
  }

  String _dayLabel(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dayDate = DateTime(d.year, d.month, d.day);
    if (dayDate == today) return 'Today';
    if (dayDate == today.subtract(const Duration(days: 1))) return 'Yesterday';
    return '${d.month}/${d.day}/${d.year}';
  }

  Widget _buildEmpty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(top: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80, height: 80,
              decoration: BoxDecoration(
                color: AppColors.accent.withValues(alpha: 0.07),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.receipt_long_rounded,
                  size: 36, color: AppColors.accent.withValues(alpha: 0.3)),
            ),
            const SizedBox(height: 16),
            Text(
              _selectedDay != null ? 'No records this day' : 'No expenses this month',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: AppColors.fg),
            ),
            const SizedBox(height: 6),
            Text(
              'Long press mic to voice record',
              style: TextStyle(fontSize: 13, color: AppColors.muted),
            ),
          ],
        ),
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
          Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color)),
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

class _ExpenseCard extends StatelessWidget {
  final ExpenseModel expense;
  final VoidCallback onDelete;
  final VoidCallback onEdit;

  const _ExpenseCard({required this.expense, required this.onDelete, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    final isIncome = expense.amount >= 0;
    final color = expense.categoryColor;
    final catInfo = expense.categoryInfo;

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
            Text('Delete', style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 10)),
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
                width: 44, height: 44,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(catInfo?.iconData ?? Icons.receipt,
                    color: color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      expense.description.isNotEmpty ? expense.description : catInfo?.name ?? 'Expense',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.fg),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Text(expense.dateLabel,
                            style: TextStyle(fontSize: 12, color: AppColors.muted)),
                        if (expense.isAsset) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: AppColors.accentBlue.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text('Asset',
                                style: TextStyle(fontSize: 10, color: AppColors.accentBlue, fontWeight: FontWeight.w600)),
                          ),
                        ],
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
                  color: isIncome ? AppColors.accentGreen : AppColors.accentOrange,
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
                  PopupMenuItem(value: 'edit', height: 40, child: Row(children: [
                    Icon(Icons.edit_outlined, size: 18, color: AppColors.accentBlue),
                    const SizedBox(width: 8),
                    Text('Edit', style: TextStyle(fontSize: 14, color: AppColors.fg)),
                  ])),
                  PopupMenuItem(value: 'delete', height: 40, child: Row(children: [
                    Icon(Icons.delete_outline, size: 18, color: AppColors.accentRed),
                    const SizedBox(width: 8),
                    Text('Delete', style: TextStyle(fontSize: 14, color: AppColors.accentRed)),
                  ])),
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

  String _category = 'other';
  String _currency = 'CNY';
  late DateTime _date;
  bool _isAsset = false;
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
    super.dispose();
  }

  void _submit() {
    final amountText = _amountCtrl.text.trim();
    if (amountText.isEmpty) return;

    double amount = double.tryParse(amountText) ?? 0;
    if (!_isExpense) amount = amount.abs();
    if (_isExpense) amount = -amount.abs();

    widget.onSave({
      'id': 'exp_${DateTime.now().millisecondsSinceEpoch}',
      'amount': amount,
      'currency': _currency,
      'category': _category,
      'description': _descCtrl.text.trim(),
      'expenseDate': _date,
      'isAsset': _isAsset,
      'notes': '',
      'tags': <String>[],
    });
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        left: 20, right: 20, top: 14,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(width: 40, height: 4,
              decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 14),
          const Text('Add Expense',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.fg)),
          const SizedBox(height: 16),

          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() { _isExpense = true; }),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: _isExpense ? AppColors.accentOrange.withValues(alpha: 0.12) : AppColors.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _isExpense ? AppColors.accentOrange : AppColors.border),
                    ),
                    child: Center(child: Text('Expense',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600,
                            color: _isExpense ? AppColors.accentOrange : AppColors.muted))),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() { _isExpense = false; }),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: !_isExpense ? AppColors.accentGreen.withValues(alpha: 0.12) : AppColors.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: !_isExpense ? AppColors.accentGreen : AppColors.border),
                    ),
                    child: Center(child: Text('Income',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600,
                            color: !_isExpense ? AppColors.accentGreen : AppColors.muted))),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          TextField(
            controller: _amountCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: AppColors.fg),
            decoration: InputDecoration(
              prefixText: _currency == 'CNY' ? '¥ ' : '\$ ',
              prefixStyle: TextStyle(fontSize: 28, fontWeight: FontWeight.w800,
                  color: _isExpense ? AppColors.accentOrange : AppColors.accentGreen),
              hintText: '0.00',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            ),
          ),
          const SizedBox(height: 14),

          TextField(
            controller: _descCtrl,
            decoration: InputDecoration(
              labelText: 'Description (optional)',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
          ),
          const SizedBox(height: 14),

          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ...ExpenseCategory.defaultCategories.map((cat) {
                final isSelected = _category == cat.id;
                return GestureDetector(
                  onTap: () => setState(() => _category = cat.id),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: isSelected ? cat.color.withValues(alpha: 0.15) : AppColors.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: isSelected ? cat.color : AppColors.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(cat.iconData, size: 14, color: isSelected ? cat.color : AppColors.muted),
                        const SizedBox(width: 5),
                        Text(cat.name,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500,
                                color: isSelected ? cat.color : AppColors.muted)),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
          const SizedBox(height: 18),

          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _submit,
              style: FilledButton.styleFrom(
                backgroundColor: _isExpense ? AppColors.accentOrange : AppColors.accentGreen,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: const Text('Save', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
          ),
        ],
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
  late String _category;
  late String _currency;
  late DateTime _date;
  late bool _isAsset;
  late bool _isExpense;

  @override
  void initState() {
    super.initState();
    _descCtrl = TextEditingController(text: widget.expense.description);
    final absAmt = widget.expense.amount.abs();
    _amountCtrl = TextEditingController(text: absAmt.toStringAsFixed(2));
    _category = widget.expense.category;
    _currency = widget.expense.currency;
    _date = widget.expense.expenseDate;
    _isAsset = widget.expense.isAsset;
    _isExpense = widget.expense.amount < 0;
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amountText = _amountCtrl.text.trim();
    if (amountText.isEmpty) return;
    double amount = double.tryParse(amountText) ?? 0;
    if (_isExpense) amount = -amount.abs();
    final updated = widget.expense.copyWith(
      amount: amount,
      currency: _currency,
      category: _category,
      description: _descCtrl.text.trim(),
      expenseDate: _date,
      isAsset: _isAsset,
    );
    await widget.onSave(updated);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        left: 20, right: 20, top: 14,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(width: 40, height: 4,
              decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 14),
          const Text('Edit Expense',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.fg)),
          const SizedBox(height: 16),

          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() { _isExpense = true; }),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: _isExpense ? AppColors.accentOrange.withValues(alpha: 0.12) : AppColors.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _isExpense ? AppColors.accentOrange : AppColors.border),
                    ),
                    child: Center(child: Text('Expense',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600,
                            color: _isExpense ? AppColors.accentOrange : AppColors.muted))),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() { _isExpense = false; }),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: !_isExpense ? AppColors.accentGreen.withValues(alpha: 0.12) : AppColors.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: !_isExpense ? AppColors.accentGreen : AppColors.border),
                    ),
                    child: Center(child: Text('Income',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600,
                            color: !_isExpense ? AppColors.accentGreen : AppColors.muted))),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          TextField(
            controller: _amountCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: AppColors.fg),
            decoration: InputDecoration(
              prefixText: _currency == 'CNY' ? '¥ ' : '\$ ',
              prefixStyle: TextStyle(fontSize: 28, fontWeight: FontWeight.w800,
                  color: _isExpense ? AppColors.accentOrange : AppColors.accentGreen),
              hintText: '0.00',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            ),
          ),
          const SizedBox(height: 14),

          TextField(
            controller: _descCtrl,
            decoration: InputDecoration(
              labelText: 'Description (optional)',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
          ),
          const SizedBox(height: 14),

          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ...ExpenseCategory.defaultCategories.map((cat) {
                final isSelected = _category == cat.id;
                return GestureDetector(
                  onTap: () => setState(() => _category = cat.id),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: isSelected ? cat.color.withValues(alpha: 0.15) : AppColors.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: isSelected ? cat.color : AppColors.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(cat.iconData, size: 14, color: isSelected ? cat.color : AppColors.muted),
                        const SizedBox(width: 5),
                        Text(cat.name,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500,
                                color: isSelected ? cat.color : AppColors.muted)),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
          const SizedBox(height: 18),

          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _submit,
              style: FilledButton.styleFrom(
                backgroundColor: _isExpense ? AppColors.accentOrange : AppColors.accentGreen,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: const Text('Save Changes', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }
}
