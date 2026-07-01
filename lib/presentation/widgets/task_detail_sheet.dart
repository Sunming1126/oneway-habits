import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../core/constants/app_colors.dart';
import '../../core/locale/l10n_extension.dart';
import '../../core/locale/task_format.dart';
import '../../data/models/task_model.dart';
import '../../data/services/cloud_service.dart';
import '../../data/services/database_service.dart';
import '../../data/services/session_service.dart';
import 'sheet_surface.dart';

class TaskDetailSheet extends StatefulWidget {
  final TaskModel task;
  final VoidCallback onToggle;

  const TaskDetailSheet({
    super.key,
    required this.task,
    required this.onToggle,
  });

  @override
  State<TaskDetailSheet> createState() => _TaskDetailSheetState();
}

class _TaskDetailSheetState extends State<TaskDetailSheet> {
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _db = DatabaseService.instance;
  List<MessageModel> _messages = [];
  bool _canSend = false;
  bool _loadingMessages = true;
  late bool _isDone;

  /// WebSocket channel key for this task's comments, for example `task_123`.
  String get _taskChannelKey => 'task_${widget.task.id}';

  @override
  void initState() {
    super.initState();
    _isDone = widget.task.isDone;
    _loadMessages();
    // Subscribe to real-time comment events only for group tasks.
    if (widget.task.groupId != null) {
      CloudService.instance.subscribeChannel(_taskChannelKey, _onWsEvent);
    }
  }

  @override
  void dispose() {
    if (widget.task.groupId != null) {
      CloudService.instance.unsubscribeChannel(_taskChannelKey, _onWsEvent);
    }
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  /// Handle incoming WebSocket events for this task's comment channel.
  void _onWsEvent(Map<String, dynamic> event) async {
    if (!mounted) return;
    if (event['type'] != 'new_message') return;
    final m = event['data'] as Map<String, dynamic>?;
    if (m == null) return;
    final session = SessionService.instance;
    if (m['senderId'] == session.currentUserId) return;
    final msgId = (m['id'] as String?) ?? '';
    if (_messages.any((msg) => msg.id == msgId)) return;

    final rawText = (m['text'] as String?) ?? '';
    final encKey = widget.task.groupId ?? widget.task.id;
    final decrypted = session.isEncrypted(rawText)
        ? session.decryptMessage(rawText, encKey)
        : rawText;

    // Persist to local DB so comments survive app restarts.
    await _db.insertMessage(
      MessageModel(
        id: msgId,
        text: rawText,
        senderId: (m['senderId'] as String?) ?? '',
        senderName: (m['senderName'] as String?) ?? '',
        senderColor: Color((m['senderColor'] as int?) ?? 0xFF5E5CE6),
        isMe: false,
        createdAt:
            DateTime.tryParse((m['createdAt'] as String?) ?? '') ??
            DateTime.now(),
      ),
      taskId: widget.task.id,
    );

    if (!mounted) return;
    setState(() {
      _messages.add(
        MessageModel(
          id: msgId,
          text: decrypted,
          senderId: (m['senderId'] as String?) ?? '',
          senderName: (m['senderName'] as String?) ?? '',
          senderColor: Color((m['senderColor'] as int?) ?? 0xFF5E5CE6),
          isMe: false,
          createdAt:
              DateTime.tryParse((m['createdAt'] as String?) ?? '') ??
              DateTime.now(),
        ),
      );
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  /// Load existing comments — local DB first, then merge from server for group tasks.
  Future<void> _loadMessages() async {
    final session = SessionService.instance;
    final key = widget.task.groupId != null
        ? 'task_${widget.task.id}'
        : widget.task.id;
    // For group tasks, fetch from server and merge so history survives reinstall.
    if (widget.task.groupId != null) {
      try {
        final serverMsgs = await CloudService.instance.fetchGroupMessages(key);
        final localRows = await _db.getTaskMessageRows(widget.task.id);
        final localIds = localRows.map((r) => r['id'] as String).toSet();
        for (final m in serverMsgs) {
          if (!localIds.contains(m.id)) {
            await _db.insertMessage(m, taskId: widget.task.id);
          }
        }
      } catch (_) {}
    }
    final rows = await _db.getTaskMessageRows(widget.task.id);
    if (!mounted) return;
    final encKey = widget.task.groupId ?? widget.task.id;
    setState(() {
      _messages = rows.map((r) {
        final encrypted = (r['encrypted'] as int?) == 1;
        final text = encrypted
            ? session.decryptMessage(r['text'] as String, encKey)
            : (r['text'] as String?) ?? '';
        return MessageModel(
          id: r['id'] as String,
          text: text,
          senderId: (r['sender_id'] as String?) ?? '',
          senderName: (r['sender_name'] as String?) ?? '',
          senderColor: Color(r['sender_color'] as int? ?? 0xFF5E5CE6),
          isMe: (r['sender_id'] as String?) == session.currentUserId,
          createdAt: DateTime.fromMillisecondsSinceEpoch(
            r['created_at'] as int,
          ),
        );
      }).toList();
      _loadingMessages = false;
    });
  }

  void _sendMessage() async {
    final text = _inputCtrl.text.trim();
    if (text.isEmpty) return;
    HapticFeedback.lightImpact();
    final session = SessionService.instance;
    final userId = session.currentUserId;
    final key = widget.task.groupId ?? widget.task.id;
    final encrypted = session.encryptMessage(text, key);
    final msg = MessageModel(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      text: encrypted,
      senderId: userId,
      senderName: session.currentUser?.username ?? context.l10n.me,
      senderColor: session.currentUser?.avatarColor ?? AppColors.accent,
      isMe: true,
      createdAt: DateTime.now(),
    );
    await _db.insertMessage(msg, taskId: widget.task.id);
    // Push to server so other group members receive the comment in real-time.
    if (widget.task.groupId != null) {
      CloudService.instance
          .sendGroupMessage(groupId: _taskChannelKey, msg: msg)
          .catchError((_) => false);
    }
    if (!mounted) return;
    final displayMsg = MessageModel(
      id: msg.id,
      text: text,
      senderId: msg.senderId,
      senderName: msg.senderName,
      senderColor: msg.senderColor,
      isMe: true,
      createdAt: msg.createdAt,
    );
    setState(() {
      _messages.add(displayMsg);
      _inputCtrl.clear();
      _canSend = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    final l10n = context.l10n;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return SizedBox.expand(
      child: AnimatedPadding(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.only(bottom: bottomInset),
        child: SheetSurface(
          child: Column(
            mainAxisSize: MainAxisSize.max,
            children: [
              // Handle
              Container(
                width: 36,
                height: 5,
                margin: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              // Header
              Container(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: AppColors.border)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: task.groupColor,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        task.groupInitial,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 18,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            task.title,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: AppColors.fg,
                              height: 1.3,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Text(
                                task.groupName ?? l10n.personal,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: task.groupColor,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (task.assignedTo != null) ...[
                                const Text(
                                  ' · ',
                                  style: TextStyle(color: AppColors.muted),
                                ),
                                const Text(
                                  'from Sarah',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                              if (task.dueDate != null) ...[
                                const Text(
                                  ' · ',
                                  style: TextStyle(color: AppColors.muted),
                                ),
                                Text(
                                  TaskFormat.isDateOnly(task.dueDate!)
                                      ? '${DateFormat.yMMMd(l10n.localeName).format(task.dueDate!)} ${TaskFormat.allDayLabel(l10n)}'
                                      : DateFormat.yMMMd(
                                          l10n.localeName,
                                        ).add_jm().format(task.dueDate!),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: task.isOverdue
                                        ? AppColors.accentRed
                                        : AppColors.muted,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        widget.onToggle();
                        setState(() => _isDone = !_isDone);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _isDone
                              ? AppColors.accentGreen
                              : Colors.transparent,
                          border: Border.all(
                            color: _isDone
                                ? AppColors.accentGreen
                                : AppColors.border,
                            width: 2,
                          ),
                        ),
                        child: _isDone
                            ? const Icon(
                                Icons.check,
                                size: 18,
                                color: Colors.white,
                              )
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
              // Chat thread — Expanded forces it to fill remaining space so input stays at bottom
              Expanded(
                child: _loadingMessages
                    ? const Center(child: CircularProgressIndicator())
                    : _messages.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          l10n.noComments,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 14,
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollCtrl,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                        itemCount: _messages.length,
                        itemBuilder: (_, i) {
                          final msg = _messages[i];
                          final showTime =
                              i == 0 ||
                              _messages[i].createdAt
                                      .difference(_messages[i - 1].createdAt)
                                      .inMinutes >
                                  10;
                          return Column(
                            children: [
                              if (showTime)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 6,
                                  ),
                                  child: Text(
                                    DateFormat.jm(
                                      l10n.localeName,
                                    ).format(msg.createdAt),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ),
                              _ChatBubble(message: msg),
                              const SizedBox(height: 6),
                            ],
                          );
                        },
                      ),
              ),
              // Input bar
              Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                decoration: const BoxDecoration(
                  color: AppColors.bg,
                  border: Border(top: BorderSide(color: AppColors.border)),
                ),
                child: SafeArea(
                  top: false,
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _inputCtrl,
                          onChanged: (v) =>
                              setState(() => _canSend = v.trim().isNotEmpty),
                          onSubmitted: (_) => _sendMessage(),
                          style: const TextStyle(fontSize: 15),
                          decoration: InputDecoration(
                            hintText: l10n.addComment,
                            hintStyle: const TextStyle(color: AppColors.muted),
                            filled: true,
                            fillColor: AppColors.surface,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(22),
                              borderSide: BorderSide.none,
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: _canSend ? _sendMessage : null,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _canSend
                                ? AppColors.accent
                                : AppColors.accent.withValues(alpha: 0.3),
                          ),
                          child: const Icon(
                            Icons.send_rounded,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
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

class _ChatBubble extends StatelessWidget {
  final MessageModel message;
  const _ChatBubble({required this.message});

  @override
  Widget build(BuildContext context) {
    final isMe = message.isMe;
    return Row(
      mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (!isMe) ...[
          CircleAvatar(
            radius: 12,
            backgroundColor: message.senderColor,
            child: Text(
              message.senderName[0],
              style: const TextStyle(
                fontSize: 10,
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
        Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.65,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: isMe ? AppColors.accent : AppColors.surface,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(isMe ? 18 : 4),
              bottomRight: Radius.circular(isMe ? 4 : 18),
            ),
          ),
          child: Text(
            message.text,
            style: TextStyle(
              fontSize: 14.5,
              color: isMe ? Colors.white : AppColors.fg,
              height: 1.4,
            ),
          ),
        ),
        if (isMe) ...[
          const SizedBox(width: 6),
          CircleAvatar(
            radius: 12,
            backgroundColor: AppColors.accent,
            child: const Text(
              'M',
              style: TextStyle(
                fontSize: 10,
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
