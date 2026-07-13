import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import '../../core/constants/app_colors.dart';
import '../../core/locale/l10n_extension.dart';
import '../../core/locale/locale_service.dart';
import '../../core/locale/task_format.dart';
import '../../data/models/journal_model.dart';
import '../../data/services/cloud_service.dart';
import '../../data/services/dashscope_service.dart';
import '../../data/services/database_service.dart';
import '../../data/services/llm_service.dart';
import '../../data/services/session_service.dart';
import 'app_toast.dart';
import 'glass_datetime_picker_sheet.dart';
import 'mood_picker.dart';
import 'sheet_surface.dart';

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
  final _audioRecorder = AudioRecorder();
  final _imagePicker = ImagePicker();
  final List<JournalAttachment> _attachments = [];
  String? _mood;
  bool _recordingAudio = false;
  DateTime? _recordingStartedAt;
  bool _saving = false;
  // AI 美化相关状态
  bool _polishing = false;
  String? _originalContent;
  bool _canUndo = false;

  @override
  void initState() {
    super.initState();
    _contentCtrl = TextEditingController(text: widget.content);
    _journalDate = widget.journalDate;
  }

  @override
  void dispose() {
    _contentCtrl.dispose();
    _audioRecorder.dispose();
    super.dispose();
  }

  Future<void> _save({bool auto = false}) async {
    if (_saving) return;
    if (_recordingAudio) {
      await _stopAudioRecording();
    }
    final rawContent = _contentCtrl.text.trim();
    if (rawContent.isEmpty && _attachments.isEmpty && _mood == null) return;
    final content = rawContent.isEmpty ? _fallbackContent() : rawContent;

    _saving = true;
    final userId = SessionService.instance.currentUserId;
    final id = 'jnl_${DateTime.now().millisecondsSinceEpoch}';
    final journal = JournalModel(
      id: id,
      userId: userId,
      content: content,
      mood: _mood,
      attachments: List.unmodifiable(_attachments),
      journalDate: _journalDate,
    );

    debugPrint(
      '[JournalConfirmSheet] _save: content=${journal.content.length} chars',
    );

    await DatabaseService.instance.insertJournal(journal);

    CloudService.instance.createJournal(journal.toMap()).then((ok) {
      if (ok) DatabaseService.instance.markJournalSynced(journal.id);
    });

    if (!mounted) return;
    showAppToast(
      context,
      message: auto ? '已自动保存' : '记事已保存',
      icon: Icons.check_rounded,
    );
    Navigator.of(context).pop(true);
    widget.onSaved?.call();
  }

  Future<void> _pickDate() async {
    final picked = await GlassDateTimePickerSheet.pickDate(
      context,
      initialDate: _journalDate,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime(2040, 12, 31),
      title: context.l10n.journalTitle,
    );
    if (picked != null) {
      setState(() => _journalDate = picked);
    }
  }

  String _fallbackContent() {
    if (_mood != null) return '记录了心情：$_mood';
    if (_attachments.any((a) => a.isAudio)) return '添加了一段录音';
    if (_attachments.any((a) => a.isImage)) return '添加了照片';
    return '新的记事';
  }

  Future<Directory> _mediaDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'journal_media'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<void> _addImage(ImageSource source) async {
    try {
      final picked = await _imagePicker.pickImage(
        source: source,
        imageQuality: 88,
        maxWidth: 2200,
      );
      if (picked == null) return;
      final dir = await _mediaDir();
      final now = DateTime.now();
      final id = 'img_${now.microsecondsSinceEpoch}';
      final ext = p.extension(picked.path).toLowerCase();
      final fileName = '$id${ext.isEmpty ? '.jpg' : ext}';
      final targetPath = p.join(dir.path, fileName);
      await File(picked.path).copy(targetPath);
      if (!mounted) return;
      // 存相对路径（journal_media/xxx.jpg），避免 iOS 容器 UUID 变化后绝对路径失效。
      setState(() {
        _attachments.add(
          JournalAttachment(
            id: 'att_${now.microsecondsSinceEpoch}',
            type: 'image',
            path: p.join('journal_media', fileName),
            label: source == ImageSource.camera ? '拍照' : '照片',
            createdAt: now,
          ),
        );
      });
    } catch (e) {
      debugPrint('[JournalConfirmSheet] pick image error: $e');
      if (!mounted) return;
      showAppToast(
        context,
        message: '照片添加失败，请稍后重试',
        icon: Icons.error_outline_rounded,
        accent: AppColors.accentRed,
      );
    }
  }

  Future<void> _toggleAudioRecording() async {
    if (_recordingAudio) {
      await _stopAudioRecording();
      return;
    }
    try {
      final hasPermission = await _audioRecorder.hasPermission();
      if (!hasPermission) {
        if (!mounted) return;
        showAppToast(
          context,
          message: '需要麦克风权限才能添加录音',
          icon: Icons.mic_off_outlined,
          accent: AppColors.accentOrange,
        );
        return;
      }
      final dir = await _mediaDir();
      final id = 'aud_${DateTime.now().millisecondsSinceEpoch}';
      final fileName = '$id.m4a';
      final path = p.join(dir.path, fileName);
      await _audioRecorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc),
        path: path,
      );
      if (!mounted) return;
      setState(() {
        _recordingAudio = true;
        _recordingStartedAt = DateTime.now();
      });
    } catch (e) {
      debugPrint('[JournalConfirmSheet] start audio error: $e');
      if (!mounted) return;
      showAppToast(
        context,
        message: '录音启动失败，请稍后重试',
        icon: Icons.error_outline_rounded,
        accent: AppColors.accentRed,
      );
    }
  }

  Future<void> _stopAudioRecording() async {
    try {
      final startedAt = _recordingStartedAt;
      final path = await _audioRecorder.stop();
      if (!mounted) return;
      setState(() {
        _recordingAudio = false;
        _recordingStartedAt = null;
        if (path != null && path.isNotEmpty) {
          final id = 'att_${DateTime.now().millisecondsSinceEpoch}';
          // recorder 返回的是容器绝对路径，存相对路径避免 UUID 变化后失效。
          _attachments.add(
            JournalAttachment(
              id: id,
              type: 'audio',
              path: p.join('journal_media', p.basename(path)),
              label: '录音',
              durationMs: startedAt == null
                  ? null
                  : DateTime.now().difference(startedAt).inMilliseconds,
              createdAt: DateTime.now(),
            ),
          );
        }
      });
    } catch (e) {
      debugPrint('[JournalConfirmSheet] stop audio error: $e');
      if (!mounted) return;
      setState(() {
        _recordingAudio = false;
        _recordingStartedAt = null;
      });
    }
  }

  void _pickMood() {
    showMoodPickerSheet(context, selected: _mood).then((value) {
      if (value != null && mounted) setState(() => _mood = value);
    });
  }

  // ─── AI 美化 ──────────────────────────────────────────────────

  /// 弹出美化力度选择 sheet；选中即执行 [_applyPolish]，取消则什么都不做。
  Future<void> _showPolishPicker() async {
    if (_polishing || _saving) return;
    final current = _contentCtrl.text.trim();
    if (current.isEmpty) {
      showAppToast(
        context,
        message: context.l10n.polishEmpty,
        icon: Icons.error_outline_rounded,
        accent: AppColors.accentOrange,
      );
      return;
    }
    HapticFeedback.selectionClick();
    final level = await showModalBottomSheet<PolishLevel>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const _PolishPickerSheet(),
    );
    if (level == null || !mounted) return;
    await _applyPolish(level);
  }

  Future<void> _applyPolish(PolishLevel level) async {
    final current = _contentCtrl.text.trim();
    if (current.isEmpty) return;
    // 仅在第一次美化时锚定「最初的原文」；之后美化不再覆盖，
    // 这样多次美化（轻度->重度）后撤销仍能回到最初的转写原文。
    _originalContent ??= current;
    setState(() {
      _polishing = true;
      _canUndo = false;
    });
    String? result;
    try {
      result = await DashScopeLlmService.instance.polishContent(
        current,
        level,
        locale: LocaleService.instance.localeCode,
      );
    } catch (e) {
      debugPrint('[JournalConfirmSheet] polish error: $e');
    }
    if (!mounted) return;
    setState(() => _polishing = false);
    if (result == null || result.trim().isEmpty) {
      // 失败时正文未改动，保持原样，仅提示。
      showAppToast(
        context,
        message: context.l10n.polishFailed,
        icon: Icons.error_outline_rounded,
        accent: AppColors.accentRed,
      );
      return;
    }
    _contentCtrl.text = result.trim();
    // 美化后把光标移到末尾，方便用户续写（否则光标停在开头）。
    _contentCtrl.selection = TextSelection.fromPosition(
      TextPosition(offset: _contentCtrl.text.length),
    );
    setState(() => _canUndo = true);
    showAppToast(context, message: context.l10n.polishDone);
  }

  void _undoPolish() {
    final original = _originalContent;
    if (original == null) return;
    _contentCtrl.text = original;
    setState(() {
      _canUndo = false;
      _originalContent = null;
    });
  }

  String _durationLabel(int? ms) {
    if (ms == null) return '录音';
    final seconds = (ms / 1000).round();
    final min = seconds ~/ 60;
    final sec = seconds % 60;
    return min > 0 ? '$min:${sec.toString().padLeft(2, '0')}' : '${sec}s';
  }

  String _timeLabel(DateTime date) =>
      '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';

  String _audioPreviewLabel(JournalAttachment attachment) {
    final date = TaskFormat.dateLabel(
      context.l10n,
      attachment.createdAt,
      DateTime.now(),
    );
    return '$date ${_timeLabel(attachment.createdAt)} · ${_durationLabel(attachment.durationMs)}';
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardAwareSheet(
      keyboardGapColor: Colors.white,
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
                    Icon(Icons.auto_awesome, color: AppColors.accent, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      context.l10n.journalTitle,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.fg,
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: _pickDate,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.accent.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.calendar_today,
                              size: 14,
                              color: AppColors.accent,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _dateLabel(_journalDate),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.accent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Stack(
                  children: [
                    TextField(
                      controller: _contentCtrl,
                      maxLines: 6,
                      autofocus: false,
                      enabled: !_polishing,
                      style: TextStyle(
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
                    if (_polishing)
                      Positioned.fill(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            color: Colors.white.withValues(alpha: 0.78),
                            alignment: Alignment.center,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.accent,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  context.l10n.polishPolishing,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _JournalActionChip(
                      icon: Icons.photo_camera_outlined,
                      label: '拍照',
                      onTap: () => _addImage(ImageSource.camera),
                    ),
                    _JournalActionChip(
                      icon: Icons.photo_library_outlined,
                      label: '选择照片',
                      onTap: () => _addImage(ImageSource.gallery),
                    ),
                    _JournalActionChip(
                      icon: _recordingAudio
                          ? Icons.stop_circle_outlined
                          : Icons.mic_none_rounded,
                      label: _recordingAudio ? '停止录音' : '添加录音',
                      active: _recordingAudio,
                      onTap: _toggleAudioRecording,
                    ),
                    _JournalActionChip(
                      icon: Icons.mood_outlined,
                      label: _mood == null
                          ? context.l10n.addMood
                          : moodLabelFor(context.l10n, _mood!),
                      active: _mood != null,
                      onTap: _pickMood,
                    ),
                    _JournalActionChip(
                      icon: Icons.auto_fix_high,
                      label: context.l10n.polishChip,
                      active: _polishing,
                      onTap: _polishing ? () {} : _showPolishPicker,
                    ),
                  ],
                ),
                if (_canUndo)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: _JournalMetaChip(
                      icon: Icons.undo_rounded,
                      label: context.l10n.polishUndo,
                      onDeleted: _undoPolish,
                    ),
                  ),
                if (_mood != null || _attachments.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (_mood != null)
                        _JournalMetaChip(
                          icon: Icons.mood_rounded,
                          label: moodLabelFor(context.l10n, _mood!),
                          onDeleted: () => setState(() => _mood = null),
                        ),
                      ..._attachments.map(
                        (attachment) => _JournalMetaChip(
                          icon: attachment.isAudio
                              ? Icons.graphic_eq_rounded
                              : Icons.image_outlined,
                          label: attachment.isAudio
                              ? _audioPreviewLabel(attachment)
                              : attachment.label.isEmpty
                              ? context.l10n.photoLabel
                              : attachment.label,
                          onDeleted: () =>
                              setState(() => _attachments.remove(attachment)),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: (_saving || _polishing) ? null : () => _save(),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      context.l10n.journalSaveButton,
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

  String _dateLabel(DateTime d) {
    final l10n = context.l10n;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dateDay = DateTime(d.year, d.month, d.day);
    if (dateDay == today) return l10n.todayLabel;
    if (dateDay == today.subtract(const Duration(days: 1))) {
      return l10n.yesterdayLabel;
    }
    return '${d.month}/${d.day}';
  }
}

class _JournalActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _JournalActionChip({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        decoration: BoxDecoration(
          color: active
              ? AppColors.accent.withValues(alpha: 0.12)
              : AppColors.bg,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: active
                ? AppColors.accent.withValues(alpha: 0.38)
                : AppColors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 17,
              color: active ? AppColors.accent : AppColors.muted,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: active ? AppColors.accent : AppColors.fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _JournalMetaChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onDeleted;

  const _JournalMetaChip({
    required this.icon,
    required this.label,
    required this.onDeleted,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 7, 6, 7),
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: AppColors.accent),
          const SizedBox(width: 5),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width - 120,
            ),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: AppColors.accent,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 2),
          GestureDetector(
            onTap: onDeleted,
            child: Icon(Icons.close_rounded, size: 15, color: AppColors.accent),
          ),
        ],
      ),
    );
  }
}

// ─── AI 美化力度选择 sheet ──────────────────────────────────────

class _PolishPickerSheet extends StatelessWidget {
  const _PolishPickerSheet();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 18),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 24,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.polishPickerTitle,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.fg,
            ),
          ),
          const SizedBox(height: 6),
          _PolishOption(
            icon: Icons.auto_fix_high,
            title: l10n.polishLightTitle,
            desc: l10n.polishLightDesc,
            onTap: () => Navigator.pop(context, PolishLevel.light),
          ),
          _PolishOption(
            icon: Icons.auto_awesome,
            title: l10n.polishDeepTitle,
            desc: l10n.polishDeepDesc,
            onTap: () => Navigator.pop(context, PolishLevel.deep),
          ),
        ],
      ),
    );
  }
}

class _PolishOption extends StatelessWidget {
  final IconData icon;
  final String title;
  final String desc;
  final VoidCallback onTap;

  const _PolishOption({
    required this.icon,
    required this.title,
    required this.desc,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppColors.accent.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 19, color: AppColors.accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.fg,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    desc,
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: AppColors.muted,
            ),
          ],
        ),
      ),
    );
  }
}
