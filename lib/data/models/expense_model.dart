import 'package:flutter/material.dart';

class ExpenseCategory {
  final String id;
  final String name;
  final String icon;
  final Color color;

  const ExpenseCategory({
    required this.id,
    required this.name,
    required this.icon,
    required this.color,
  });

  static const defaultCategories = [
    ExpenseCategory(id: 'food',       name: 'Food & Dining',     icon: 'restaurant',          color: Color(0xFFFF9500)),
    ExpenseCategory(id: 'transport',   name: 'Transportation',    icon: 'directions_car',     color: Color(0xFF007AFF)),
    ExpenseCategory(id: 'shopping',   name: 'Shopping',          icon: 'shopping_bag',       color: Color(0xFFFF2D55)),
    ExpenseCategory(id: 'housing',    name: 'Housing',           icon: 'home',               color: Color(0xFF34C759)),
    ExpenseCategory(id: 'entertain',  name: 'Entertainment',     icon: 'movie',              color: Color(0xFFAF52DE)),
    ExpenseCategory(id: 'health',     name: 'Health',            icon: 'favorite',           color: Color(0xFFFF3B30)),
    ExpenseCategory(id: 'education',   name: 'Education',         icon: 'school',             color: Color(0xFF5856D6)),
    ExpenseCategory(id: 'travel',     name: 'Travel',            icon: 'flight',             color: Color(0xFF00C7BE)),
    ExpenseCategory(id: 'utilities',  name: 'Utilities',         icon: 'bolt',               color: Color(0xFFFFCC00)),
    ExpenseCategory(id: 'salary',     name: 'Salary/Income',    icon: 'account_balance_wallet', color: Color(0xFF30D158)),
    ExpenseCategory(id: 'investment',  name: 'Investment',        icon: 'trending_up',       color: Color(0xFF0A84FF)),
    ExpenseCategory(id: 'other',      name: 'Other',            icon: 'more_horiz',         color: Color(0xFF8E8E93)),
  ];

  static ExpenseCategory? findById(String id) {
    try {
      return defaultCategories.firstWhere((c) => c.id == id);
    } catch (_) {
      return null;
    }
  }

  IconData get iconData {
    switch (icon) {
      case 'restaurant':          return Icons.restaurant;
      case 'directions_car':      return Icons.directions_car;
      case 'shopping_bag':        return Icons.shopping_bag;
      case 'home':                return Icons.home;
      case 'movie':               return Icons.movie;
      case 'favorite':            return Icons.favorite;
      case 'school':              return Icons.school;
      case 'flight':              return Icons.flight;
      case 'bolt':                return Icons.bolt;
      case 'account_balance_wallet': return Icons.account_balance_wallet;
      case 'trending_up':         return Icons.trending_up;
      default:                    return Icons.more_horiz;
    }
  }
}

class ExpenseModel {
  final String id;
  final String userId;
  final double amount;
  final String currency;
  final String category;
  final String description;
  final DateTime expenseDate;
  final String? assetName;
  final double? assetValue;
  final bool isAsset;
  final String notes;
  final List<String> tags;
  final DateTime createdAt;
  final DateTime? updatedAt;

  ExpenseModel({
    required this.id,
    this.userId = '',
    required this.amount,
    this.currency = 'CNY',
    required this.category,
    this.description = '',
    DateTime? expenseDate,
    this.assetName,
    this.assetValue,
    this.isAsset = false,
    this.notes = '',
    this.tags = const [],
    DateTime? createdAt,
    this.updatedAt,
  })  : expenseDate = expenseDate ?? DateTime.now(),
        createdAt = createdAt ?? DateTime.now();

  bool get isIncome => category == 'salary' || amount > 0;

  ExpenseCategory? get categoryInfo => ExpenseCategory.findById(category);

  Color get categoryColor =>
      categoryInfo?.color ?? const Color(0xFF8E8E93);

  IconData get categoryIcon =>
      categoryInfo?.iconData ?? Icons.more_horiz;

  String get amountLabel {
    final prefix = amount >= 0 ? '+' : '-';
    final v = amount.abs();
    // 不带货币符,由 UI 层按 locale 处理
    if (v >= 10000) return '$prefix${(v / 10000).toStringAsFixed(1)}w';
    if (v >= 1000) return '$prefix${(v / 1000).toStringAsFixed(1)}k';
    return '$prefix${v.toStringAsFixed(v % 1 == 0 ? 0 : 1)}';
  }

  String get dateLabel {
    final d = expenseDate;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final expDay = DateTime(d.year, d.month, d.day);
    if (expDay == today) return 'Today';
    if (expDay == today.subtract(const Duration(days: 1))) return 'Yesterday';
    return '${d.month}/${d.day}';
  }

  ExpenseModel copyWith({
    double? amount,
    String? currency,
    String? category,
    String? description,
    DateTime? expenseDate,
    String? assetName,
    double? assetValue,
    bool? isAsset,
    String? notes,
    List<String>? tags,
  }) {
    return ExpenseModel(
      id: id,
      userId: userId,
      amount: amount ?? this.amount,
      currency: currency ?? this.currency,
      category: category ?? this.category,
      description: description ?? this.description,
      expenseDate: expenseDate ?? this.expenseDate,
      assetName: assetName ?? this.assetName,
      assetValue: assetValue ?? this.assetValue,
      isAsset: isAsset ?? this.isAsset,
      notes: notes ?? this.notes,
      tags: tags ?? this.tags,
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'userId': userId,
    'amount': amount,
    'currency': currency,
    'category': category,
    'description': description,
    'expenseDate': expenseDate.toIso8601String().substring(0, 10),
    'assetName': assetName,
    'assetValue': assetValue,
    'isAsset': isAsset,
    'notes': notes,
    'tags': tags,
  };

  factory ExpenseModel.fromMap(Map<String, dynamic> m) {
    return ExpenseModel(
      id: m['id'] as String,
      userId: m['userId'] as String? ?? '',
      amount: (m['amount'] as num).toDouble(),
      currency: m['currency'] as String? ?? 'CNY',
      category: m['category'] as String? ?? 'other',
      description: m['description'] as String? ?? '',
      expenseDate: m['expenseDate'] != null
          ? DateTime.tryParse(m['expenseDate'] as String)
          : null,
      assetName: m['assetName'] as String?,
      assetValue: m['assetValue'] != null
          ? (m['assetValue'] as num).toDouble()
          : null,
      isAsset: m['isAsset'] == true,
      notes: m['notes'] as String? ?? '',
      tags: (m['tags'] as List<dynamic>?)?.cast<String>() ?? [],
      createdAt: m['createdAt'] != null
          ? DateTime.tryParse(m['createdAt'] as String)
          : null,
      updatedAt: m['updatedAt'] != null
          ? DateTime.tryParse(m['updatedAt'] as String)
          : null,
    );
  }
}
