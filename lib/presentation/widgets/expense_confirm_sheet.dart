import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/locale/expense_format.dart';
import '../../core/locale/l10n_extension.dart';
import '../../data/models/expense_model.dart';
import '../../data/services/cloud_service.dart';
import '../../data/services/database_service.dart';
import '../../data/services/session_service.dart';
import 'app_toast.dart';
import 'glass_datetime_picker_sheet.dart';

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
    final prefix = _amount >= 0 ? '+' : '-';
    final v = _amount.abs();
    if (v >= 10000) return '$prefix${(v / 10000).toStringAsFixed(1)}w';
    if (v >= 1000) return '$prefix${(v / 1000).toStringAsFixed(1)}k';
    return '$prefix${v.toStringAsFixed(v % 1 == 0 ? 0 : 1)}';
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
      notes: widget.notes,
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
    showAppToast(
      context,
      message: auto
          ? context.l10n.expenseAutoSaved
          : context.l10n.expenseRecordSaved,
      icon: Icons.check_rounded,
    );
    Navigator.of(context).pop(true);
    widget.onSaved?.call();
  }

  Future<void> _pickDate() async {
    final date = await GlassDateTimePickerSheet.pickDate(
      context,
      initialDate: _expenseDate,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime(2040, 12, 31),
      title: context.l10n.expenseDate,
    );
    if (date != null && mounted) {
      setState(() => _expenseDate = date);
    }
  }

  void _showCategoryPicker() {
    final l10n = context.l10n;
    final categories = ExpenseCategory.defaultCategories;

    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.55,
        minChildSize: 0.35,
        maxChildSize: 0.85,
        expand: false,
        builder: (_, controller) => Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Text(
                  l10n.expenseSelectCategory,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.fg,
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  controller: controller,
                  children: categories
                      .map(
                        (c) => ListTile(
                          leading: Icon(c.iconData, color: c.color),
                          title: Text(ExpenseFormat.categoryName(l10n, c.id)),
                          onTap: () {
                            setState(() => _category = c.id);
                            Navigator.pop(ctx);
                          },
                        ),
                      )
                      .toList(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final progress = _remaining / _totalSeconds;
    final isIncome = _amount >= 0;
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
                      isIncome
                          ? l10n.expenseConfirmIncomeTitle
                          : l10n.expenseConfirmExpenseTitle,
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
                        (isIncome
                                ? AppColors.accentGreen
                                : AppColors.accentOrange)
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
                          l10n.expenseTapEditAmount,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
                          ),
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
                            ExpenseFormat.categoryName(l10n, _category),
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
                      Icon(Icons.notes, size: 18, color: AppColors.muted),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _description.isNotEmpty
                              ? _description
                              : l10n.expenseNoDescription,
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
                        child: Text(
                          l10n.discard,
                          style: const TextStyle(color: AppColors.fg),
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
                        child: Text(
                          l10n.expenseSaveRecord,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showAmountEdit() {
    final ctrl = TextEditingController(text: _amount.abs().toStringAsFixed(2));
    final l10n = context.l10n;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.expenseEditAmount),
        content: TextField(
          controller: ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            prefixText: null,
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () {
              final v = double.tryParse(ctrl.text);
              if (v != null) {
                setState(() => _amount = _amount < 0 ? -v : v);
              }
              Navigator.pop(ctx);
            },
            child: Text(l10n.save),
          ),
        ],
      ),
    );
  }
}
