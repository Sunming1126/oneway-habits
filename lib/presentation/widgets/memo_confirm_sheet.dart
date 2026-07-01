import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/locale/app_localizations_lookup.dart';
import '../../core/locale/l10n_extension.dart';
import '../../core/locale/task_format.dart';
import '../../data/models/task_model.dart';
import '../../data/services/cloud_service.dart';
import '../../data/services/database_service.dart';
import '../../data/services/llm_service.dart';
import '../../data/services/session_service.dart';
import 'app_toast.dart';
import 'glass_datetime_picker_sheet.dart';
import 'sheet_surface.dart';
import '../../data/services/notification_service.dart';

/// LLM 解析后呈现给用户的备忘录草稿确认弹层。
///
/// 行为：
/// - 显示一个 60 秒倒计时进度条
/// - 用户可编辑标题 / 截止时间 / 优先级 / 群组
/// - 用户主动 Save，或 60 秒内无操作则自动 Save
/// - Save 时写入 tasks + activities + 触发 Widget 数据更新，并通过 SnackBar 通知
class MemoConfirmSheet extends StatefulWidget {
  final ParsedMemo draft;
  const MemoConfirmSheet({super.key, required this.draft});

  static Future<bool> show(BuildContext context, ParsedMemo draft) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.22),
      isDismissible: false,
      enableDrag: false,
      builder: (_) => MemoConfirmSheet(draft: draft),
    );
    return saved ?? false;
  }

  @override
  State<MemoConfirmSheet> createState() => _MemoConfirmSheetState();
}

class _MemoConfirmSheetState extends State<MemoConfirmSheet> {
  static const _totalSeconds = 60;

  late ParsedMemo _memo;
  late final TextEditingController _titleCtrl;
  Timer? _timer;
  int _remaining = _totalSeconds;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _memo = widget.draft;
    _titleCtrl = TextEditingController(text: _memo.title);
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
    _titleCtrl.dispose();
    super.dispose();
  }

  Future<void> _save({bool auto = false}) async {
    if (_saving) return;
    _saving = true;
    _timer?.cancel();

    final db = DatabaseService.instance;
    final id = 'v_${DateTime.now().millisecondsSinceEpoch}';

    String? groupId = _memo.groupId;
    String? groupName = _memo.groupName;
    Color groupColor = AppColors.accent;
    String groupInitial = 'P';
    if (groupId != null || (groupName != null && groupName.isNotEmpty)) {
      final rows = await db.getGroupRows(
        userId: SessionService.instance.currentUserId,
      );
      Map<String, dynamic>? row;
      if (groupId != null) {
        for (final r in rows) {
          if (r['id'] == groupId) {
            row = r;
            break;
          }
        }
      }
      if (row == null && groupName != null) {
        for (final r in rows) {
          if (r['name'] == groupName) {
            row = r;
            break;
          }
        }
      }
      if (row != null) {
        groupId = row['id'] as String;
        groupName = row['name'] as String;
        groupColor = Color(row['color'] as int);
        groupInitial = row['initial'] as String;
      }
    }

    final task = TaskModel(
      id: id,
      title: _titleCtrl.text.trim().isEmpty
          ? _memo.title
          : _titleCtrl.text.trim(),
      dueDate: _memo.dueDate,
      priority: _memo.priority,
      createdBy: SessionService.instance.currentUserId,
      groupId: groupId,
      groupName: groupName,
      groupColor: groupColor,
      groupInitial: groupInitial,
      createdAt: DateTime.now(),
    );
    await db.insertTask(task);
    if (task.groupId != null) {
      CloudService.instance.publishGroupTask(task).catchError((_) => false);
    }
    if (task.dueDate != null && !task.isDone) {
      NotificationService.instance.scheduleTaskReminder(
        taskId: task.id,
        taskTitle: task.title,
        dueDate: task.dueDate!,
      );
    }
    final l10n = appL10n();
    await db.insertActivity({
      'id': 'act_$id',
      'type': 'voice',
      'actor_name': l10n.you,
      'actor_color': AppColors.accent.value,
      'message': auto
          ? l10n.activityVoiceAuto(l10n.you, task.title)
          : l10n.activityVoiceSaved(l10n.you, task.title),
      'group_name': _memo.groupName,
      'is_system': 1,
      'is_read': 0,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
    if (auto) {
      await NotificationService.instance.showAutoSaved(task.title);
    }

    if (!mounted) return;
    showAppToast(
      context,
      message: auto ? l10n.autoSaved(task.title) : l10n.memoSaved(task.title),
      icon: Icons.check_rounded,
    );
    Navigator.of(context).pop(true);
  }

  Future<void> _pickDate() async {
    final base = _memo.dueDate ?? DateTime.now().add(const Duration(hours: 1));
    final picked = await GlassDateTimePickerSheet.pickDateTime(
      context,
      initialDateTime: base,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime(2040, 12, 31),
      initialAllDay:
          _memo.dueDate != null && TaskFormat.isDateOnly(_memo.dueDate!),
      title: context.l10n.addDateTime,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _memo = _memo.copyWith(dueDate: picked);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final progress = _remaining / _totalSeconds;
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
          child: SheetSurface(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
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
                        Icons.auto_awesome,
                        size: 18,
                        color: AppColors.accent,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        l10n.aiDraftedMemo,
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
                        _remaining <= 10
                            ? AppColors.accentRed
                            : AppColors.accent,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    controller: _titleCtrl,
                    maxLines: null,
                    decoration: InputDecoration(
                      labelText: l10n.title,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _row(
                    icon: Icons.schedule,
                    label: _memo.dueDate == null
                        ? l10n.noDueTime
                        : TaskFormat.dateTimePickerLabel(l10n, _memo.dueDate!),
                    onTap: _pickDate,
                    trailing: _memo.dueDate == null
                        ? null
                        : IconButton(
                            icon: const Icon(
                              Icons.close,
                              size: 16,
                              color: AppColors.muted,
                            ),
                            onPressed: () => setState(
                              () => _memo = _memo.copyWith(clearDueDate: true),
                            ),
                          ),
                  ),
                  const SizedBox(height: 8),
                  _row(
                    icon: Icons.flag_outlined,
                    label: l10n.priorityLabel(
                      TaskFormat.priorityName(l10n, _memo.priority),
                    ),
                    onTap: () async {
                      final p = await showModalBottomSheet<TaskPriority>(
                        context: context,
                        builder: (ctx) => SafeArea(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: TaskPriority.values
                                .map(
                                  (p) => ListTile(
                                    title: Text(
                                      TaskFormat.priorityName(l10n, p),
                                    ),
                                    onTap: () => Navigator.pop(ctx, p),
                                  ),
                                )
                                .toList(),
                          ),
                        ),
                      );
                      if (p != null) {
                        setState(() => _memo = _memo.copyWith(priority: p));
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  _row(
                    icon: Icons.group_outlined,
                    label: _memo.groupName == null
                        ? l10n.noGroup
                        : l10n.groupLabel(_memo.groupName!),
                    onTap: () async {
                      final groups = await DatabaseService.instance
                          .getGroupRows(
                            userId: SessionService.instance.currentUserId,
                          );
                      if (!mounted) return;
                      final name = await showModalBottomSheet<String>(
                        context: context,
                        builder: (ctx) => SafeArea(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ListTile(
                                leading: const Icon(Icons.block),
                                title: Text(l10n.noGroup),
                                onTap: () => Navigator.pop(ctx, ''),
                              ),
                              ...groups.map(
                                (g) => ListTile(
                                  title: Text(g['name'] as String),
                                  onTap: () =>
                                      Navigator.pop(ctx, g['name'] as String),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                      if (name == null) return;
                      if (name.isEmpty) {
                        setState(
                          () => _memo = _memo.copyWith(clearGroup: true),
                        );
                        return;
                      }
                      String? pickedId;
                      for (final g in groups) {
                        if (g['name'] == name) {
                          pickedId = g['id'] as String;
                          break;
                        }
                      }
                      setState(() {
                        _memo = _memo.copyWith(
                          groupName: name,
                          groupId: pickedId,
                        );
                      });
                    },
                  ),
                  const SizedBox(height: 18),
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
                            backgroundColor: AppColors.accent,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: Text(
                            l10n.saveNow,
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
      ),
    );
  }

  Widget _row({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Widget? trailing,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: AppColors.muted),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontSize: 14, color: AppColors.fg),
              ),
            ),
            if (trailing != null) trailing,
            const Icon(Icons.chevron_right, size: 18, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}
