import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import '../../core/constants/app_colors.dart';
import '../../core/locale/l10n_extension.dart';
import '../../data/models/journal_model.dart';
import '../../data/services/cloud_service.dart';
import '../../data/services/database_service.dart';
import '../../data/services/session_service.dart';

class JournalConfirmSheet extends StatefulWidget {
  final String content;
  final DateTime journalDate;
  final void Function()? onSaved;

  const JournalConfirmSheet({
    super.key,
    required this.content,
    required this.journalDate,
    this.onSaved,
  });

  static Future<bool?> show(
    BuildContext context, {
    required String content,
    DateTime? journalDate,
    void Function()? onSaved,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.22),
      builder: (_) => JournalConfirmSheet(
        content: content,
        journalDate: journalDate ?? DateTime.now(),
        onSaved: onSaved,
      ),
    );
  }

  @override
  State<JournalConfirmSheet> createState() => _JournalConfirmSheetState();
}

class _JournalConfirmSheetState extends State<JournalConfirmSheet> {
  late TextEditingController _contentCtrl;
  late DateTime _journalDate;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _contentCtrl = TextEditingController(text: widget.content);
    _journalDate = widget.journalDate;
  }

  @override
  void dispose() {
    _contentCtrl.dispose();
    super.dispose();
  }

  Future<void> _save({bool auto = false}) async {
    if (_saving) return;
    final content = _contentCtrl.text.trim();
    if (content.isEmpty) return;

    _saving = true;
    final userId = SessionService.instance.currentUserId;
    final id = 'jnl_${DateTime.now().millisecondsSinceEpoch}';
    final journal = JournalModel(
      id: id,
      userId: userId,
      content: content,
      journalDate: _journalDate,
    );

    debugPrint('[JournalConfirmSheet] _save: content=${journal.content.length} chars');

    await DatabaseService.instance.insertJournal(journal);

    CloudService.instance.createJournal(journal.toMap()).then((ok) {
      if (ok) DatabaseService.instance.markJournalSynced(journal.id);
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
          auto ? 'Auto saved' : 'Journal saved',
          style: const TextStyle(color: Colors.white),
        ),
      ),
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _journalDate,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() => _journalDate = picked);
    }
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
          Row(
            children: [
              Icon(Icons.auto_awesome, color: AppColors.accent, size: 20),
              const SizedBox(width: 8),
              Text(context.l10n.journalTitle,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.fg)),
              const Spacer(),
              GestureDetector(
                onTap: _pickDate,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.accent.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.calendar_today, size: 14, color: AppColors.accent),
                      const SizedBox(width: 4),
                      Text(_dateLabel(_journalDate),
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.accent)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _contentCtrl,
            maxLines: 6,
            autofocus: false,
            style: TextStyle(fontSize: 15, height: 1.6, color: AppColors.fg),
            decoration: InputDecoration(
              hintText: 'Write your thoughts...',
              hintStyle: TextStyle(color: AppColors.muted),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: AppColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: AppColors.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: AppColors.accent, width: 1.5),
              ),
              contentPadding: const EdgeInsets.all(14),
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => _save(),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accent,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: const Text('Save Journal',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white)),
            ),
          ),
        ],
      ),
    );
  }

  String _dateLabel(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dateDay = DateTime(d.year, d.month, d.day);
    if (dateDay == today) return 'Today';
    if (dateDay == today.subtract(const Duration(days: 1))) return 'Yesterday';
    return '${d.month}/${d.day}';
  }
}
