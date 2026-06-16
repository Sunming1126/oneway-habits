import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../data/models/expense_model.dart';

class JournalModel {
  final String id;
  final String userId;
  final String content;
  final DateTime journalDate;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final bool synced;

  JournalModel({
    required this.id,
    this.userId = '',
    required this.content,
    DateTime? journalDate,
    DateTime? createdAt,
    this.updatedAt,
    this.synced = false,
  })  : journalDate = journalDate ?? DateTime.now(),
        createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toMap() => {
    'id': id,
    'userId': userId,
    'content': content,
    'journalDate': journalDate.toIso8601String().substring(0, 10),
    'createdAt': createdAt.toIso8601String(),
  };

  factory JournalModel.fromMap(Map<String, dynamic> m) {
    return JournalModel(
      id: m['id'] as String,
      userId: m['userId'] as String? ?? '',
      content: m['content'] as String? ?? '',
      journalDate: m['journalDate'] != null
          ? DateTime.tryParse(m['journalDate'] as String)
          : null,
      createdAt: m['createdAt'] != null
          ? DateTime.tryParse(m['createdAt'] as String)
          : null,
      updatedAt: m['updatedAt'] != null
          ? DateTime.tryParse(m['updatedAt'] as String)
          : null,
    );
  }

  JournalModel copyWith({
    String? content,
    DateTime? journalDate,
  }) {
    return JournalModel(
      id: id,
      userId: userId,
      content: content ?? this.content,
      journalDate: journalDate ?? this.journalDate,
      createdAt: createdAt,
      updatedAt: DateTime.now(),
      synced: synced,
    );
  }
}
