import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/constants/app_colors.dart';
import '../../core/locale/l10n_extension.dart';
import '../../core/locale/locale_service.dart';
import '../../core/locale/task_format.dart';
import '../../data/models/task_model.dart';
import '../../data/models/group_model.dart';
import '../../data/services/stt_service.dart';
import 'app_toast.dart';
import 'glass_datetime_picker_sheet.dart';
import 'sheet_surface.dart';

class AddTaskSheet extends StatefulWidget {
  final List<GroupModel> groups;
  final void Function(
    String title,
    TaskPriority priority,
    String? groupId,
    DateTime? dueDate,
  )
  onAdd;
  final String? prefillText;

  const AddTaskSheet({
    super.key,
    required this.groups,
    required this.onAdd,
    this.prefillText,
  });

  @override
  State<AddTaskSheet> createState() => _AddTaskSheetState();
}

class _AddTaskSheetState extends State<AddTaskSheet>
    with SingleTickerProviderStateMixin {
  final _ctrl = TextEditingController();
  TaskPriority _priority = TaskPriority.medium;
  String? _selectedGroupId;
  DateTime? _dueDate;
  bool _isListening = false;
  bool _isProcessing = false; // DashScope ASR 处理中
  late AnimationController _pulseCtrl;

  SttSession? _session;
  StreamSubscription<String>? _textSub;
  StreamSubscription<double>? _ampSub;

  Future<bool> _hasVoiceNetwork() async {
    try {
      final addresses = await InternetAddress.lookup(
        'dashscope.aliyuncs.com',
      ).timeout(const Duration(milliseconds: 1800));
      return addresses.any((address) => address.rawAddress.isNotEmpty);
    } on SocketException {
      return false;
    } on TimeoutException {
      return true;
    } catch (_) {
      return true;
    }
  }

  bool _looksLikeNetworkError(Object error) {
    final text = error.toString().toLowerCase();
    return text.contains('socketexception') ||
        text.contains('failed host lookup') ||
        text.contains('network is unreachable') ||
        text.contains('network unreachable') ||
        text.contains('connection refused') ||
        text.contains('connection failed') ||
        text.contains('connection closed') ||
        text.contains('websocket');
  }

  void _showVoiceToast(String message, {required IconData icon}) {
    if (!mounted) return;
    showAppToast(
      context,
      message: message,
      icon: icon,
      duration: const Duration(milliseconds: 2200),
    );
  }

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..repeat(reverse: true);
    if (widget.prefillText != null) {
      _ctrl.text = widget.prefillText!;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _pulseCtrl.dispose();
    _textSub?.cancel();
    _ampSub?.cancel();
    _session?.cancel();
    super.dispose();
  }

  Future<void> _startVoice() async {
    if (!await _hasVoiceNetwork()) {
      HapticFeedback.lightImpact();
      if (mounted) {
        _showVoiceToast(
          context.l10n.voiceNoNetwork,
          icon: Icons.wifi_off_rounded,
        );
      }
      return;
    }

    HapticFeedback.mediumImpact();
    setState(() {
      _isListening = false;
      _isProcessing = true;
      _ctrl.clear();
    });
    try {
      final session = await DefaultSttService.instance.start(
        LocaleService.instance.localeCode,
      );
      if (!mounted) {
        await session.cancel();
        return;
      }
      _session = session;
      setState(() {
        _isListening = true;
        _isProcessing = false;
      });
      // 实时字幕流入输入框
      _textSub = session.partialText.listen((text) {
        if (!mounted) return;
        if (text == '[processing]') {
          setState(() => _isProcessing = true);
        } else if (text.isNotEmpty) {
          setState(() {
            _isProcessing = false;
            _ctrl.text = text;
            _ctrl.selection = TextSelection.collapsed(offset: text.length);
          });
        }
      });
      // 振幅订阅（供 UI 脉冲动画驱动，实际显示用 _pulseCtrl）
      _ampSub = session.amplitude.listen((_) {});
    } catch (e) {
      debugPrint('[AddTask] STT start error: $e');
      if (!mounted) return;
      setState(() {
        _isListening = false;
        _isProcessing = false;
      });
      final isNetworkError =
          _looksLikeNetworkError(e) || !await _hasVoiceNetwork();
      if (!mounted) return;
      _showVoiceToast(
        isNetworkError
            ? context.l10n.voiceNoNetwork
            : context.l10n.recognitionFailed,
        icon: isNetworkError
            ? Icons.wifi_off_rounded
            : Icons.error_outline_rounded,
      );
    }
  }

  Future<void> _stopVoice() async {
    if (!_isListening) return;
    HapticFeedback.lightImpact();
    setState(() => _isProcessing = true);
    try {
      final transcript = await _session?.stop() ?? '';
      await _textSub?.cancel();
      await _ampSub?.cancel();
      _session = null;
      if (!mounted) return;
      setState(() {
        _isListening = false;
        _isProcessing = false;
        if (transcript.isNotEmpty) {
          _ctrl.text = transcript;
          _ctrl.selection = TextSelection.collapsed(offset: transcript.length);
        }
      });
    } catch (e) {
      debugPrint('[AddTask] STT stop error: $e');
      await _textSub?.cancel();
      await _ampSub?.cancel();
      _session = null;
      if (mounted) {
        setState(() {
          _isListening = false;
          _isProcessing = false;
        });
        final isNetworkError =
            _looksLikeNetworkError(e) || !await _hasVoiceNetwork();
        if (!mounted) return;
        _showVoiceToast(
          isNetworkError
              ? context.l10n.voiceNoNetwork
              : context.l10n.recognitionFailed,
          icon: isNetworkError
              ? Icons.wifi_off_rounded
              : Icons.error_outline_rounded,
        );
      }
    }
  }

  void _submit() {
    final title = _ctrl.text.trim();
    if (title.isEmpty) return;
    HapticFeedback.mediumImpact();
    widget.onAdd(title, _priority, _selectedGroupId, _dueDate);
    Navigator.of(context).pop();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await GlassDateTimePickerSheet.pickDateTime(
      context,
      initialDateTime: _dueDate ?? now.add(const Duration(hours: 1)),
      firstDate: now,
      lastDate: DateTime(2040, 12, 31),
      initialAllDay: _dueDate != null && TaskFormat.isDateOnly(_dueDate!),
      title: context.l10n.addDateTime,
    );
    if (picked != null) {
      setState(() => _dueDate = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.only(bottom: bottom),
      child: SheetSurface(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Handle
              Center(
                child: Container(
                  width: 36,
                  height: 5,
                  margin: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              // Title input row with voice button
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      autofocus: false,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: AppColors.fg,
                      ),
                      decoration: InputDecoration(
                        hintText: _isProcessing
                            ? l10n.recognizing
                            : _isListening
                            ? l10n.listening
                            : l10n.whatToDo,
                        hintStyle: TextStyle(
                          color: _isListening || _isProcessing
                              ? AppColors.accent
                              : const Color(0xFFBBB5C8),
                          fontWeight: FontWeight.w400,
                          fontSize: 18,
                        ),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Voice button — 点击开始/停止录音，接入 DefaultSttService (DashScope ASR)
                  GestureDetector(
                    onTap: () {
                      if (_isListening) {
                        _stopVoice();
                      } else if (!_isProcessing) {
                        _startVoice();
                      }
                    },
                    child: AnimatedBuilder(
                      animation: _pulseCtrl,
                      builder: (_, __) => Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _isListening
                              ? Colors.red
                              : _isProcessing
                              ? AppColors.accent.withValues(alpha: 0.15)
                              : const Color(0xFFECE8F5),
                          boxShadow: _isListening
                              ? [
                                  BoxShadow(
                                    color: Colors.red.withValues(
                                      alpha: 0.2 + _pulseCtrl.value * 0.35,
                                    ),
                                    blurRadius: 10 + _pulseCtrl.value * 16,
                                    spreadRadius: _pulseCtrl.value * 6,
                                  ),
                                ]
                              : [],
                        ),
                        child: _isProcessing
                            ? SizedBox(
                                width: 20,
                                height: 20,
                                child: Padding(
                                  padding: const EdgeInsets.all(10),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.accent,
                                  ),
                                ),
                              )
                            : Icon(
                                _isListening
                                    ? Icons.mic_rounded
                                    : Icons.mic_none_rounded,
                                color: _isListening
                                    ? Colors.white
                                    : AppColors.muted,
                                size: 20,
                              ),
                      ),
                    ),
                  ),
                ],
              ),
              const Divider(height: 20, color: AppColors.border),
              // Date/time row
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: const Color(0xFFECE8F5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: _pickDate,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 20,
                          color: _dueDate != null
                              ? AppColors.accent
                              : AppColors.muted,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _dueDate != null
                                ? TaskFormat.dateTimePickerLabel(
                                    l10n,
                                    _dueDate!,
                                  )
                                : l10n.addDateTime,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: _dueDate != null
                                  ? AppColors.fg
                                  : AppColors.muted,
                            ),
                          ),
                        ),
                        if (_dueDate != null)
                          GestureDetector(
                            onTap: () => setState(() => _dueDate = null),
                            child: const Icon(
                              Icons.close,
                              size: 18,
                              color: AppColors.muted,
                            ),
                          )
                        else
                          const Icon(
                            Icons.chevron_right,
                            size: 18,
                            color: AppColors.muted,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              // Group selector
              Text(
                l10n.groupSection,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.muted,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _GroupChip(
                      label: l10n.personal,
                      color: AppColors.accent,
                      isSelected: _selectedGroupId == null,
                      onTap: () => setState(() => _selectedGroupId = null),
                    ),
                    ...widget.groups.map(
                      (g) => _GroupChip(
                        label: g.name,
                        color: g.color,
                        isSelected: _selectedGroupId == g.id,
                        onTap: () => setState(() => _selectedGroupId = g.id),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              // Priority
              Text(
                l10n.prioritySection,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.muted,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _PriorityChip(
                    label:
                        '🔴  ${TaskFormat.priorityName(l10n, TaskPriority.high)}',
                    color: AppColors.accentRed,
                    isSelected: _priority == TaskPriority.high,
                    onTap: () => setState(() => _priority = TaskPriority.high),
                  ),
                  const SizedBox(width: 8),
                  _PriorityChip(
                    label:
                        '🟡  ${TaskFormat.priorityName(l10n, TaskPriority.medium)}',
                    color: AppColors.accentOrange,
                    isSelected: _priority == TaskPriority.medium,
                    onTap: () =>
                        setState(() => _priority = TaskPriority.medium),
                  ),
                  const SizedBox(width: 8),
                  _PriorityChip(
                    label:
                        '🟢  ${TaskFormat.priorityName(l10n, TaskPriority.low)}',
                    color: AppColors.accentGreen,
                    isSelected: _priority == TaskPriority.low,
                    onTap: () => setState(() => _priority = TaskPriority.low),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              // Submit
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _ctrl.text.trim().isNotEmpty ? _submit : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    l10n.addReminder,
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
      ),
    );
  }
}

// Solid light border used inside the opaque SheetSurface (transparent-white border is invisible there)
const _kChipBorderIdle = Color(0xFFD4CDE4);

class _GroupChip extends StatelessWidget {
  final String label;
  final Color color;
  final bool isSelected;
  final VoidCallback onTap;

  const _GroupChip({
    required this.label,
    required this.color,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected
              ? color.withValues(alpha: 0.10)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? color : _kChipBorderIdle,
            width: isSelected ? 1.8 : 1.2,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? color : AppColors.muted,
          ),
        ),
      ),
    );
  }
}

class _PriorityChip extends StatelessWidget {
  final String label;
  final Color color;
  final bool isSelected;
  final VoidCallback onTap;

  const _PriorityChip({
    required this.label,
    required this.color,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected
              ? color.withValues(alpha: 0.10)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? color : _kChipBorderIdle,
            width: isSelected ? 1.8 : 1.2,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? color : AppColors.muted,
          ),
        ),
      ),
    );
  }
}
