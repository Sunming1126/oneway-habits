import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/locale/l10n_extension.dart';
import '../../../data/models/journal_model.dart';
import '../../../data/services/cloud_service.dart';
import '../../../data/services/database_service.dart';
import '../../widgets/glass_datetime_picker_sheet.dart';
import '../../widgets/glass_container.dart';

class JournalScreen extends StatefulWidget {
  final ValueNotifier<int>? reloadTrigger;

  const JournalScreen({super.key, this.reloadTrigger});

  @override
  State<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends State<JournalScreen>
    with AutomaticKeepAliveClientMixin {
  final _db = DatabaseService.instance;
  List<JournalModel> _journals = [];
  bool _loading = true;
  DateTime _selectedMonth = DateTime.now();

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _loadJournals();
    widget.reloadTrigger?.addListener(_onReload);
  }

  @override
  void dispose() {
    widget.reloadTrigger?.removeListener(_onReload);
    super.dispose();
  }

  void _onReload() {
    _loadJournals();
  }

  Future<void> _loadJournals() async {
    final local = await _db.getJournals();
    if (!mounted) return;

    final server = await CloudService.instance.fetchJournals();
    if (!mounted) return;

    final serverMap = {for (final m in server) m['id'] as String: m};
    final localIds = local.map((j) => j.id).toSet();

    final merged = <JournalModel>[...local];
    for (final entry in serverMap.entries) {
      if (!localIds.contains(entry.key)) {
        merged.add(JournalModel.fromMap(entry.value));
      }
    }
    merged.sort((a, b) => b.journalDate.compareTo(a.journalDate));

    setState(() {
      _journals = merged;
      _loading = false;
    });
  }

  List<JournalModel> get _filteredJournals {
    return _journals.where((j) {
      return j.journalDate.year == _selectedMonth.year &&
          j.journalDate.month == _selectedMonth.month;
    }).toList();
  }

  Map<DateTime, List<JournalModel>> get _groupedByDay {
    final map = <DateTime, List<JournalModel>>{};
    for (final j in _filteredJournals) {
      final day = DateTime(
        j.journalDate.year,
        j.journalDate.month,
        j.journalDate.day,
      );
      map.putIfAbsent(day, () => []).add(j);
    }
    return map;
  }

  void _openMonthPicker() async {
    final picked = await GlassDateTimePickerSheet.pickDate(
      context,
      initialDate: _selectedMonth,
      firstDate: DateTime(2020),
      lastDate: DateTime(2040, 12, 31),
      title: '选择日期',
    );
    if (picked != null) {
      setState(() => _selectedMonth = picked);
    }
  }

  void _previousMonth() {
    setState(() {
      _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month - 1);
    });
  }

  void _nextMonth() {
    final now = DateTime.now();
    final next = DateTime(_selectedMonth.year, _selectedMonth.month + 1);
    if (next.isBefore(DateTime(now.year, now.month + 1))) {
      setState(() => _selectedMonth = next);
    }
  }

  Future<void> _deleteJournal(JournalModel journal) async {
    await _db.deleteJournal(journal.id);
    CloudService.instance.deleteJournal(journal.id);
    setState(() => _journals.removeWhere((j) => j.id == journal.id));
  }

  void _openEditJournal(JournalModel j) {
    HapticFeedback.mediumImpact();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.22),
      builder: (_) => _EditJournalSheet(
        journal: j,
        onSave: (updated) async {
          await _db.updateJournal(updated);
          CloudService.instance.updateJournal(updated.id, updated.toMap());
          setState(() {
            final idx = _journals.indexWhere((x) => x.id == updated.id);
            if (idx >= 0) _journals[idx] = updated;
          });
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : CustomScrollView(
              slivers: [
                SliverToBoxAdapter(child: _buildHeader()),
                SliverToBoxAdapter(child: _buildMonthNav()),
                if (_filteredJournals.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _buildEmpty(),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate((ctx, i) {
                        final days = _groupedByDay.keys.toList();
                        final day = days[i];
                        final dayJournals = _groupedByDay[day]!;
                        return _buildDaySection(day, dayJournals);
                      }, childCount: _groupedByDay.length),
                    ),
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 100)),
              ],
            ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        MediaQuery.of(context).padding.top + 12,
        20,
        8,
      ),
      child: Row(
        children: [
          const Text(
            'Journal',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: AppColors.fg,
              letterSpacing: -0.5,
            ),
          ),
          const Spacer(),
          GestureDetector(
            onTap: _loadJournals,
            child: Icon(Icons.refresh, color: AppColors.muted, size: 22),
          ),
        ],
      ),
    );
  }

  Widget _buildMonthNav() {
    final months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final now = DateTime.now();
    final canGoNext =
        _selectedMonth.year < now.year ||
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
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
                color: canGoNext
                    ? AppColors.fg
                    : AppColors.muted.withValues(alpha: 0.3),
                size: 20,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDaySection(DateTime day, List<JournalModel> journals) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 8),
          child: Text(
            _dayLabel(day),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.muted,
            ),
          ),
        ),
        ...journals.map(
          (j) => _JournalCard(
            journal: j,
            onDelete: () => _deleteJournal(j),
            onEdit: () => _openEditJournal(j),
          ),
        ),
      ],
    );
  }

  String _dayLabel(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dayDate = DateTime(d.year, d.month, d.day);
    if (dayDate == today) return 'Today';
    if (dayDate == today.subtract(const Duration(days: 1))) return 'Yesterday';
    return '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
  }

  Widget _buildEmpty() {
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
            child: Icon(
              Icons.auto_stories_rounded,
              size: 36,
              color: AppColors.accent.withValues(alpha: 0.3),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            context.l10n.journalEmpty,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: AppColors.fg,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            context.l10n.journalHint,
            style: TextStyle(fontSize: 13, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}

class _JournalCard extends StatelessWidget {
  final JournalModel journal;
  final VoidCallback onDelete;
  final VoidCallback onEdit;

  const _JournalCard({
    required this.journal,
    required this.onDelete,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: Key(journal.id),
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
              context.l10n.delete,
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
          padding: const EdgeInsets.all(14),
          borderRadius: 16,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      journal.content,
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.5,
                        color: AppColors.fg,
                      ),
                      maxLines: 5,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  PopupMenuButton<String>(
                    icon: Icon(
                      Icons.more_vert,
                      size: 20,
                      color: AppColors.muted,
                    ),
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
                              context.l10n.editAction,
                              style: const TextStyle(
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
                              context.l10n.delete,
                              style: const TextStyle(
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
              const SizedBox(height: 8),
              Text(
                _timeLabel(journal.createdAt),
                style: TextStyle(fontSize: 11, color: AppColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _timeLabel(DateTime dt) {
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }
}

// ── Edit journal sheet ───────────────────────────────────────────────────────

class _EditJournalSheet extends StatefulWidget {
  final JournalModel journal;
  final Future<void> Function(JournalModel) onSave;

  const _EditJournalSheet({required this.journal, required this.onSave});

  @override
  State<_EditJournalSheet> createState() => _EditJournalSheetState();
}

class _EditJournalSheetState extends State<_EditJournalSheet> {
  late TextEditingController _contentCtrl;

  @override
  void initState() {
    super.initState();
    _contentCtrl = TextEditingController(text: widget.journal.content);
  }

  @override
  void dispose() {
    _contentCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final content = _contentCtrl.text.trim();
    if (content.isEmpty) return;
    final updated = widget.journal.copyWith(content: content);
    await widget.onSave(updated);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        top: false,
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.78,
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
                  context.l10n.journalEditTitle,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.fg,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _contentCtrl,
                  maxLines: 6,
                  autofocus: false,
                  style: const TextStyle(
                    fontSize: 15,
                    height: 1.6,
                    color: AppColors.fg,
                  ),
                  decoration: InputDecoration(
                    hintText: context.l10n.writeSomething,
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
                      borderSide: BorderSide(
                        color: AppColors.accent,
                        width: 1.5,
                      ),
                    ),
                    contentPadding: const EdgeInsets.all(14),
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _submit,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      context.l10n.saveChanges,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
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
