import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import '../../core/constants/app_colors.dart';
import '../../data/models/expense_model.dart';
import '../../data/services/cloud_service.dart';
import '../../data/services/database_service.dart';
import '../../data/services/session_service.dart';

class ExpenseConfirmSheet extends StatefulWidget {
  final double amount;
  final String currency;
  final String category;
  final String? description;
  final DateTime? expenseDate;
  final bool isAsset;
  final String? assetName;
  final double? assetValue;
  final String notes;
  final VoidCallback? onSaved;

  const ExpenseConfirmSheet({
    super.key,
    required this.amount,
    required this.currency,
    required this.category,
    this.description,
    this.expenseDate,
    this.isAsset = false,
    this.assetName,
    this.assetValue,
    required this.notes,
    this.onSaved,
  });

  static Future<bool> show(
    BuildContext context, {
    required double amount,
    required String currency,
    required String category,
    String? description,
    DateTime? expenseDate,
    bool isAsset = false,
    String? assetName,
    double? assetValue,
    required String notes,
    VoidCallback? onSaved,
  }) async {
    return await showModalBottomSheet<bool>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          barrierColor: Colors.black.withValues(alpha: 0.22),
          isDismissible: false,
          enableDrag: false,
          builder: (_) => ExpenseConfirmSheet(
            amount: amount,
            currency: currency,
            category: category,
            description: description,
            expenseDate: expenseDate,
            isAsset: isAsset,
            assetName: assetName,
            assetValue: assetValue,
            notes: notes,
            onSaved: onSaved,
          ),
        ) ??
        false;
  }

  @override
  State<ExpenseConfirmSheet> createState() => _ExpenseConfirmSheetState();
}

class _ExpenseConfirmSheetState extends State<ExpenseConfirmSheet> {
  static const _totalSeconds = 60;

  late double _amount;
  late String _currency;
  late String _category;
  late String _description;
  late DateTime _expenseDate;
  late bool _isAsset;
  String? _assetName;
  double? _assetValue;

  Timer? _timer;
  int _remaining = _totalSeconds;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _amount = widget.amount;
    _currency = widget.currency;
    _category = widget.category;
    _description = widget.description ?? '';
    _expenseDate = widget.expenseDate ?? DateTime.now();
    _isAsset = widget.isAsset;
    _assetName = widget.assetName;
    _assetValue = widget.assetValue;

    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _remaining--);
      if (_remaining <= 0) {
        _timer?.cancel();
        _save(auto: true);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String get _amountLabel {
    final absAmount = _amount.abs();
    final prefix = _amount >= 0 ? '+' : '-';
    final sym = _currency == 'CNY' ? '¥' : _currency;
    return '$prefix$sym${absAmount.toStringAsFixed(2)}';
  }

  Future<void> _save({bool auto = false}) async {
    if (_saving) return;
    _saving = true;
    _timer?.cancel();

    final userId = SessionService.instance.currentUserId;
    final id = 'exp_${DateTime.now().millisecondsSinceEpoch}';
    final expense = ExpenseModel(
      id: id,
      userId: userId,
      amount: _amount,
      currency: _currency,
      category: _category,
      description: _description,
      expenseDate: _expenseDate,
      isAsset: _isAsset,
      assetName: _assetName,
      assetValue: _assetValue,
      notes: '',
      tags: [],
    );

    debugPrint(
      '[ExpenseConfirmSheet] _save called, userId=$userId, amount=$_amount, category=$_category',
    );

    // Save to local DB first
    debugPrint('[ExpenseConfirmSheet] Saving to local DB...');
    await DatabaseService.instance.insertExpense(expense);
    debugPrint('[ExpenseConfirmSheet] Local DB save done, id=$id');

    // Try to sync to server (non-blocking)
    CloudService.instance.createExpense(expense.toMap()).then((ok) {
      debugPrint('[ExpenseConfirmSheet] Server sync result: $ok');
      if (ok) DatabaseService.instance.markExpenseSynced(expense.id);
    });

    if (!mounted) return;
    Navigator.of(context).pop(true);
    widget.onSaved?.call();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 92),
        backgroundColor: AppColors.fg,
        content: Text(
          auto ? 'Auto saved' : 'Expense saved',
          style: const TextStyle(color: Colors.white),
        ),
      ),
    );
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _expenseDate,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );
    if (date != null && mounted) {
      setState(() => _expenseDate = date);
    }
  }

  void _showCategoryPicker() {
    final categories = [
      ('food', 'Food & Dining', Icons.restaurant, const Color(0xFFFF9500)),
      (
        'transport',
        'Transportation',
        Icons.directions_car,
        const Color(0xFF007AFF),
      ),
      ('shopping', 'Shopping', Icons.shopping_bag, const Color(0xFFFF2D55)),
      ('housing', 'Housing', Icons.home, const Color(0xFF34C759)),
      ('entertain', 'Entertainment', Icons.movie, const Color(0xFFAF52DE)),
      ('health', 'Health', Icons.favorite, const Color(0xFFFF3B30)),
      ('education', 'Education', Icons.school, const Color(0xFF5856D6)),
      ('travel', 'Travel', Icons.flight, const Color(0xFF00C7BE)),
      ('utilities', 'Utilities', Icons.bolt, const Color(0xFFFFCC00)),
      (
        'salary',
        'Salary/Income',
        Icons.account_balance_wallet,
        const Color(0xFF30D158),
      ),
      ('investment', 'Investment', Icons.trending_up, const Color(0xFF0A84FF)),
      ('other', 'Other', Icons.more_horiz, const Color(0xFF8E8E93)),
    ];

    showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Text(
                'Select Category',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.fg,
                ),
              ),
            ),
            ...categories.map(
              (c) => ListTile(
                leading: Icon(c.$3, color: c.$4),
                title: Text(c.$2),
                onTap: () {
                  setState(() => _category = c.$1);
                  Navigator.pop(ctx);
                },
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final progress = _remaining / _totalSeconds;
    final isIncome = _amount >= 0;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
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
            Row(
              children: [
                Icon(
                  Icons.receipt_long,
                  size: 18,
                  color: isIncome
                      ? AppColors.accentGreen
                      : AppColors.accentOrange,
                ),
                const SizedBox(width: 6),
                Text(
                  isIncome ? 'Income Recorded' : 'Expense Recorded',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.fg,
                  ),
                ),
                const Spacer(),
                Text(
                  '${_remaining}s',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _remaining <= 10
                        ? AppColors.accentRed
                        : AppColors.muted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 4,
                backgroundColor: AppColors.surfaceStrong,
                valueColor: AlwaysStoppedAnimation(
                  _remaining <= 10 ? AppColors.accentRed : AppColors.accent,
                ),
              ),
            ),
            const SizedBox(height: 20),
            // Amount display
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 16),
              decoration: BoxDecoration(
                color:
                    (isIncome ? AppColors.accentGreen : AppColors.accentOrange)
                        .withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color:
                      (isIncome
                              ? AppColors.accentGreen
                              : AppColors.accentOrange)
                          .withValues(alpha: 0.2),
                ),
              ),
              child: Column(
                children: [
                  Text(
                    _amountLabel,
                    style: TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.w800,
                      color: isIncome
                          ? AppColors.accentGreen
                          : AppColors.accentOrange,
                      letterSpacing: -1,
                    ),
                  ),
                  const SizedBox(height: 4),
                  GestureDetector(
                    onTap: () {
                      // Allow amount editing via simple dialog
                      _showAmountEdit();
                    },
                    child: Text(
                      'Tap to edit amount',
                      style: TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            // Category row
            GestureDetector(
              onTap: _showCategoryPicker,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.category_outlined,
                      size: 18,
                      color: AppColors.muted,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _getCategoryName(_category),
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.fg,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right,
                      size: 18,
                      color: AppColors.muted,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            // Date row
            GestureDetector(
              onTap: _pickDate,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.calendar_today,
                      size: 18,
                      color: AppColors.muted,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '${_expenseDate.year}-${_expenseDate.month.toString().padLeft(2, '0')}-${_expenseDate.day.toString().padLeft(2, '0')}',
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.fg,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right,
                      size: 18,
                      color: AppColors.muted,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            // Description row
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.notes, size: 18, color: AppColors.muted),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _description.isNotEmpty ? _description : 'No description',
                      style: TextStyle(
                        fontSize: 14,
                        color: _description.isNotEmpty
                            ? AppColors.fg
                            : AppColors.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            // Buttons
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      _timer?.cancel();
                      Navigator.of(context).pop(false);
                    },
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      side: const BorderSide(color: AppColors.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'Discard',
                      style: TextStyle(color: AppColors.fg),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    onPressed: _save,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isIncome
                          ? AppColors.accentGreen
                          : AppColors.accentOrange,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'Save',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showAmountEdit() {
    final ctrl = TextEditingController(text: _amount.abs().toStringAsFixed(2));
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Amount'),
        content: TextField(
          controller: ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            prefixText: _currency == 'CNY' ? '¥' : '\$',
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final v = double.tryParse(ctrl.text);
              if (v != null) {
                setState(() => _amount = _amount < 0 ? -v : v);
              }
              Navigator.pop(ctx);
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  String _getCategoryName(String id) {
    const names = {
      'food': 'Food & Dining',
      'transport': 'Transportation',
      'shopping': 'Shopping',
      'housing': 'Housing',
      'entertain': 'Entertainment',
      'health': 'Health',
      'education': 'Education',
      'travel': 'Travel',
      'utilities': 'Utilities',
      'salary': 'Salary/Income',
      'investment': 'Investment',
      'other': 'Other',
    };
    return names[id] ?? 'Other';
  }
}
