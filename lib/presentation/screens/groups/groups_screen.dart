import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/locale/app_localizations_lookup.dart';
import '../../../core/locale/l10n_extension.dart';
import '../../../data/models/group_model.dart';
import '../../../data/models/task_model.dart';
import '../../../data/models/user_model.dart';
import '../../../data/services/database_service.dart';
import '../../../data/services/cloud_service.dart';
import '../../../data/services/session_service.dart';
import '../../widgets/glass_datetime_picker_sheet.dart';
import '../../widgets/glass_container.dart';
import '../../widgets/sheet_surface.dart';

class GroupsScreen extends StatefulWidget {
  final UserModel? user;

  /// Called whenever the group list changes (create / join / leave).
  /// HomeScreen listens to this to refresh its group list and WS subscriptions.
  final VoidCallback? onGroupsChanged;

  const GroupsScreen({super.key, this.user, this.onGroupsChanged});

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  final _db = DatabaseService.instance;
  List<GroupModel> _groups = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final session = SessionService.instance;
    final userId = session.currentUserId;

    // Fetch from server and sync to local cache, in parallel
    final cloudGroups = await CloudService.instance.fetchUserGroups(userId);
    await Future.wait(
      cloudGroups.map((sg) => _db.insertJoinedGroup(sg, currentUserId: userId)),
    );

    // Sync membersCanCreate from server for each group concurrently (source of truth).
    final rowsForSync = await _db.getGroupRows(userId: userId);
    await Future.wait(
      rowsForSync.map((r) async {
        final gid = r['id'] as String;
        final serverVal = await CloudService.instance
            .fetchGroupMembersCanCreate(gid);
        if (serverVal != null) {
          await _db.updateGroupPermission(gid, serverVal);
        }
      }),
    );

    final rows = await _db.getGroupRows(userId: userId);
    if (!mounted) return;
    setState(() {
      _groups = rows.map((r) {
        final memberIds = List<String>.from(
          (jsonDecode((r['member_ids'] as String?) ?? '[]') as List).map(
            (e) => e.toString(),
          ),
        );
        return GroupModel(
          id: r['id'] as String,
          name: r['name'] as String,
          color: Color(r['color'] as int),
          initial: r['initial'] as String,
          members: const [],
          taskCount: r['task_count'] as int,
          completedCount: r['completed_count'] as int,
          joinCode: (r['join_code'] as String?) ?? '',
          hasPassword: ((r['password_hash'] as String?) ?? '').isNotEmpty,
          maxMembers: (r['max_members'] as int?) ?? 10,
          memberIds: memberIds,
          isOwner: ((r['is_owner'] as int?) ?? 1) == 1,
          memberCanCreate: ((r['members_can_create'] as int?) ?? 0) == 1,
        );
      }).toList();
      _loading = false;
    });
    // Notify HomeScreen so it can refresh its groups list and WS subscriptions.
    widget.onGroupsChanged?.call();
  }

  void _openGroupDetail(GroupModel group) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.22),
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.88,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (_, __) => _GroupDetailSheet(group: group, onLeft: _load),
      ),
    );
  }

  bool get _requireLogin {
    if (SessionService.instance.isLoggedIn) return true;
    _showLoginRequired();
    return false;
  }

  void _showLoginRequired() {
    final l10n = context.l10n;
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(l10n.loginRequired),
        content: Text(l10n.loginRequiredBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.later),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              _openLoginSheet();
            },
            child: Text(l10n.signIn),
          ),
        ],
      ),
    );
  }

  void _openLoginSheet() {
    final emailCtrl = TextEditingController();
    final pwCtrl = TextEditingController();
    String? sheetError;
    bool isLoading = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.22),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
          return AnimatedPadding(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            padding: EdgeInsets.only(bottom: bottomInset),
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: const BoxDecoration(
                    color: AppColors.bg,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(28),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 36,
                          height: 5,
                          margin: const EdgeInsets.only(bottom: 20),
                          decoration: BoxDecoration(
                            color: AppColors.border,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                      Text(
                        context.l10n.signIn,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: emailCtrl,
                        enabled: !isLoading,
                        onChanged: (_) =>
                            setSheetState(() => sheetError = null),
                        decoration: InputDecoration(
                          hintText: context.l10n.email,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: pwCtrl,
                        obscureText: true,
                        enabled: !isLoading,
                        onChanged: (_) =>
                            setSheetState(() => sheetError = null),
                        decoration: InputDecoration(
                          hintText: context.l10n.password,
                        ),
                      ),
                      const SizedBox(height: 20),
                      if (sheetError != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Text(
                            sheetError!,
                            style: const TextStyle(
                              color: AppColors.accentRed,
                              fontSize: 13,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      FilledButton(
                        onPressed: isLoading
                            ? null
                            : () async {
                                final email = emailCtrl.text.trim();
                                final pw = pwCtrl.text;
                                if (email.isEmpty || pw.isEmpty) {
                                  setSheetState(
                                    () =>
                                        sheetError = context.l10n.fillAllFields,
                                  );
                                  return;
                                }
                                setSheetState(() {
                                  isLoading = true;
                                  sheetError = null;
                                });
                                try {
                                  await SessionService.instance.login(
                                    email,
                                    pw,
                                  );
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  _load();
                                } catch (e) {
                                  setSheetState(() {
                                    sheetError = e.toString().replaceFirst(
                                      'Exception: ',
                                      '',
                                    );
                                    isLoading = false;
                                  });
                                }
                              },
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.accent,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: isLoading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation(
                                    Colors.white,
                                  ),
                                ),
                              )
                            : Text(context.l10n.signIn),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _openJoinGroup() {
    if (!_requireLogin) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.22),
      builder: (_) => _JoinGroupSheet(onJoined: _load),
    );
  }

  void _openCreateGroup() {
    if (!_requireLogin) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.22),
      builder: (_) => _CreateGroupSheet(
        onCreated: (name, color, initial, password, maxMembers) async {
          final now = DateTime.now().millisecondsSinceEpoch;
          final id = const Uuid().v4();
          final pwHash = password.isNotEmpty ? _db.hashPassword(password) : '';
          final joinCode = _db.genJoinCode();
          final session = SessionService.instance;
          final ownerId = session.currentUserId;
          await _db.insertGroup({
            'id': id,
            'name': name,
            'color': color.value,
            'initial': initial,
            'task_count': 0,
            'completed_count': 0,
            'created_at': now,
            'join_code': joinCode,
            'password_hash': pwHash,
            'max_members': maxMembers,
            'member_ids': jsonEncode([ownerId]),
            'is_owner': 1,
            'creator_id': ownerId,
          });
          // Register on server so other devices can find it by join code.
          CloudService.instance.registerGroup(
            id: id,
            name: name,
            color: color.value,
            initial: initial,
            joinCode: joinCode,
            passwordHash: pwHash,
            maxMembers: maxMembers,
            ownerId: ownerId,
            ownerName: session.currentUser?.username ?? appL10n().unknown,
          );
          final l10n = appL10n();
          await _db.insertActivity({
            'id': 'act_group_$id',
            'type': 'join',
            'actor_name': l10n.you,
            'actor_color': AppColors.accent.value,
            'message': l10n.activityCreatedGroup(l10n.you, name),
            'group_name': name,
            'is_system': 1,
            'is_read': 0,
            'created_at': DateTime.now().millisecondsSinceEpoch,
          });
          await _load();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(20, top + 14, 20, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            context.l10n.groups,
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w700,
                              color: AppColors.fg,
                              letterSpacing: -0.5,
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: _openJoinGroup,
                          child: Container(
                            width: 34,
                            height: 34,
                            margin: const EdgeInsets.only(right: 8),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Icon(
                              Icons.person_add_alt,
                              color: AppColors.accent,
                              size: 18,
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: _openCreateGroup,
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: AppColors.accent,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.add,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate((_, i) {
                      if (i == _groups.length) {
                        return _EmptyGroupHint(onTap: _openCreateGroup);
                      }
                      return _GroupCard(
                        group: _groups[i],
                        onTap: () => _openGroupDetail(_groups[i]),
                      );
                    }, childCount: _groups.length + 1),
                  ),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 100)),
              ],
            ),
    );
  }
}

class _GroupCard extends StatelessWidget {
  final GroupModel group;
  final VoidCallback onTap;

  const _GroupCard({required this.group, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: GlassContainer(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        borderRadius: 22,
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: group.color,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    group.initial,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 20,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        group.name,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.fg,
                        ),
                      ),
                      Text(
                        context.l10n.membersTasks(
                          group.currentMemberCount,
                          group.taskCount,
                        ),
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right,
                  color: AppColors.muted,
                  size: 20,
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Progress
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: group.progress,
                backgroundColor: AppColors.surfaceStrong,
                valueColor: AlwaysStoppedAnimation(group.color),
                minHeight: 5,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  context.l10n.completedCount(
                    group.completedCount,
                    group.taskCount,
                  ),
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
                _ProgressLabel(group: group),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyGroupHint extends StatelessWidget {
  final VoidCallback onTap;
  const _EmptyGroupHint({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: GlassContainer(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(vertical: 24),
        borderRadius: 22,
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.surface,
              ),
              child: Icon(Icons.add, color: AppColors.accent, size: 22),
            ),
            const SizedBox(height: 8),
            Text(
              context.l10n.createNewGroup,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.accent,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              context.l10n.inviteFriends,
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgressLabel extends StatelessWidget {
  final GroupModel group;
  const _ProgressLabel({required this.group});

  @override
  Widget build(BuildContext context) {
    return Text(
      context.l10n.doneCount(group.completedCount, group.taskCount),
      style: const TextStyle(fontSize: 12, color: AppColors.muted),
    );
  }
}

// ── Group Detail Sheet ──
class _GroupDetailSheet extends StatefulWidget {
  final GroupModel group;
  final VoidCallback? onLeft;
  const _GroupDetailSheet({required this.group, this.onLeft});

  @override
  State<_GroupDetailSheet> createState() => _GroupDetailSheetState();
}

class _GroupDetailSheetState extends State<_GroupDetailSheet> {
  final _ctrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final List<MessageModel> _messages = [];
  bool _canSend = false;
  bool _membersCanCreate = false;
  DateTime? _selectedDate;

  final _db = DatabaseService.instance;
  List<TaskModel> _tasks = [];
  bool _tasksLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
    // Subscribe to real-time WebSocket events for this group channel.
    CloudService.instance.subscribeChannel(widget.group.id, _onWsEvent);
  }

  @override
  void dispose() {
    CloudService.instance.unsubscribeChannel(widget.group.id, _onWsEvent);
    _ctrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  /// Handle incoming WebSocket events for this group channel.
  void _onWsEvent(Map<String, dynamic> event) {
    if (!mounted) return;
    final type = event['type'] as String?;
    if (type == 'new_message') {
      final m = event['data'] as Map<String, dynamic>?;
      if (m == null) return;
      final session = SessionService.instance;
      if (m['senderId'] == session.currentUserId) return;
      if (_messages.any((msg) => msg.id == m['id'])) return;
      final rawText = (m['text'] as String?) ?? '';
      final decrypted = session.isEncrypted(rawText)
          ? session.decryptMessage(rawText, widget.group.id)
          : rawText;
      final msg = MessageModel(
        id: (m['id'] as String?) ?? '',
        text: rawText,
        senderId: (m['senderId'] as String?) ?? '',
        senderName: (m['senderName'] as String?) ?? '',
        senderColor: Color((m['senderColor'] as int?) ?? 0xFF5E5CE6),
        isMe: false,
        createdAt:
            DateTime.tryParse((m['createdAt'] as String?) ?? '') ??
            DateTime.now(),
      );
      _db.insertMessage(msg, groupId: widget.group.id).catchError((_) {});
      setState(
        () => _messages.add(
          MessageModel(
            id: msg.id,
            text: decrypted,
            senderId: msg.senderId,
            senderName: msg.senderName,
            senderColor: msg.senderColor,
            isMe: false,
            createdAt: msg.createdAt,
          ),
        ),
      );
    }
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() => _tasksLoading = true);
    // Sync group tasks from server first (preserving local status).
    try {
      final serverTasks = await CloudService.instance.fetchGroupTasks(
        widget.group.id,
      );
      final userId = SessionService.instance.currentUserId;
      for (final t in serverTasks) {
        await _db.insertTaskFromServer(t, userId: userId);
      }
    } catch (_) {}
    final allTasks = await _db.getTasks();
    // Fetch from server to restore history after reinstall, then merge into local DB.
    try {
      final serverMsgs = await CloudService.instance.fetchGroupMessages(
        widget.group.id,
      );
      final localMsgs = await _db.getGroupMessages(widget.group.id);
      final localIds = localMsgs.map((m) => m.id).toSet();
      for (final m in serverMsgs) {
        if (!localIds.contains(m.id)) {
          await _db.insertMessage(m, groupId: widget.group.id);
        }
      }
    } catch (_) {}
    final msgs = await _db.getGroupMessages(widget.group.id);
    // Read permission from DB (source of truth) to avoid stale widget.group value.
    final groupRows = await _db.getGroupRows(
      userId: SessionService.instance.currentUserId,
    );
    final latestMembersCanCreate =
        groupRows
            .where((r) => r['id'] == widget.group.id)
            .map((r) => ((r['members_can_create'] as int?) ?? 0) == 1)
            .firstOrNull ??
        widget.group.memberCanCreate;
    if (!mounted) return;
    final session = SessionService.instance;
    setState(() {
      _tasksLoading = false;
      _tasks = allTasks.where((t) => t.groupId == widget.group.id).toList();
      _membersCanCreate = latestMembersCanCreate;
      _messages.addAll(
        msgs.map((m) {
          final decrypted = session.isEncrypted(m.text)
              ? session.decryptMessage(m.text, widget.group.id)
              : m.text;
          return MessageModel(
            id: m.id,
            text: decrypted,
            senderId: m.senderId,
            senderName: m.senderName,
            senderColor: m.senderColor,
            isMe: m.senderId == session.currentUserId,
            createdAt: m.createdAt,
          );
        }).toList(),
      );
    });
  }

  static void _showOverlayToast(BuildContext context, String message) {
    final overlay = Navigator.of(context, rootNavigator: true).overlay;
    if (overlay == null) return;
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => Positioned(
        bottom: 48,
        left: 24,
        right: 24,
        child: Material(
          color: Colors.transparent,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.0, end: 1.0),
            duration: const Duration(milliseconds: 220),
            builder: (_, v, child) => Opacity(opacity: v, child: child),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFF2C2C2E),
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.25),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    overlay.insert(entry);
    Future.delayed(const Duration(seconds: 2), entry.remove);
  }

  Future<void> _toggleGroupTask(TaskModel task) async {
    final newStatus = task.isDone ? TaskStatus.pending : TaskStatus.done;
    await _db.updateTaskStatus(task.id, newStatus);
    setState(() {
      final idx = _tasks.indexWhere((t) => t.id == task.id);
      if (idx != -1) _tasks[idx] = task.copyWith(status: newStatus);
    });
  }

  Future<void> _deleteGroupTask(TaskModel task) async {
    final l10n = context.l10n;
    final userId = SessionService.instance.currentUserId;
    if (task.createdBy != userId) {
      _showOverlayToast(context, l10n.onlyCreatorCanDelete);
      return;
    }
    await _db.deleteTask(task.id);
    CloudService.instance
        .deleteGroupTask(widget.group.id, task.id)
        .catchError((_) => false);
    setState(() => _tasks.removeWhere((t) => t.id == task.id));
  }

  Future<void> _leaveGroup(GroupModel g) async {
    final l10n = context.l10n;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(l10n.leaveGroupTitle),
        content: Text(l10n.leaveGroupBody(g.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              l10n.leave,
              style: const TextStyle(color: AppColors.accentRed),
            ),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final userId = SessionService.instance.currentUserId;
    // Remove from server registry first.
    CloudService.instance.leaveGroupOnServer(g.joinCode, userId);
    // Delete from local cache.
    await _db.leaveGroup(g.id);
    if (!mounted) return;
    Navigator.of(context).pop();
    widget.onLeft?.call();
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    final session = SessionService.instance;
    final userId = session.currentUserId;
    final encrypted = session.encryptMessage(text, widget.group.id);
    final msg = MessageModel(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      text: encrypted,
      senderId: userId,
      senderName: session.currentUser?.username ?? context.l10n.me,
      senderColor: session.currentUser?.avatarColor ?? AppColors.accent,
      isMe: true,
      createdAt: DateTime.now(),
    );
    await _db.insertMessage(msg, groupId: widget.group.id);
    final displayMsg = MessageModel(
      id: msg.id,
      text: text,
      senderId: msg.senderId,
      senderName: msg.senderName,
      senderColor: msg.senderColor,
      isMe: msg.isMe,
      createdAt: msg.createdAt,
    );
    setState(() {
      _messages.add(displayMsg);
      _ctrl.clear();
      _canSend = false;
    });
    // 推送到服务器供组员同步
    CloudService.instance
        .sendGroupMessage(groupId: widget.group.id, msg: msg)
        .catchError((_) => false); // 网络失败不影响本地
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
    final g = widget.group;
    final l10n = context.l10n;
    return SheetSurface(
      child: Column(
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
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: g.color,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    g.initial,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 20,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        g.name,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppColors.fg,
                        ),
                      ),
                      Text(
                        '${l10n.tasksCount(g.taskCount)} · ${l10n.doneCount(g.completedCount, g.taskCount)}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.muted,
                        ),
                      ),
                      if (g.joinCode.isNotEmpty)
                        Text(
                          l10n.codeLabel(g.joinCode),
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.accent,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ),
                if (g.isOwner)
                  GestureDetector(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: g.joinCode));
                      _showOverlayToast(
                        context,
                        l10n.joinCodeCopied(g.joinCode),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        l10n.share,
                        style: TextStyle(
                          color: AppColors.accent,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  )
                else
                  TextButton(
                    onPressed: () => _leaveGroup(g),
                    child: Text(
                      l10n.leave,
                      style: const TextStyle(
                        color: AppColors.accentRed,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          // Permission settings (owner only)
          if (g.isOwner)
            Container(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.membersCanCreate,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                  ),
                  Switch.adaptive(
                    value: _membersCanCreate,
                    onChanged: (v) async {
                      setState(() => _membersCanCreate = v);
                      await DatabaseService.instance.updateGroupPermission(
                        g.id,
                        v,
                      );
                      CloudService.instance.updateGroupSettings(
                        g.id,
                        membersCanCreateTasks: v,
                      );
                    },
                    activeTrackColor: AppColors.accentGreen,
                  ),
                ],
              ),
            ),
          // Tabs: Tasks | Chat
          Expanded(
            child: DefaultTabController(
              length: 2,
              child: Column(
                children: [
                  TabBar(
                    labelColor: AppColors.accent,
                    unselectedLabelColor: AppColors.muted,
                    indicatorColor: AppColors.accent,
                    indicatorSize: TabBarIndicatorSize.label,
                    tabs: [
                      Tab(text: l10n.tabTasks),
                      Tab(text: l10n.tabGroupChat),
                    ],
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        // Tasks tab
                        _GroupTasksTab(
                          tasks: _tasks,
                          loading: _tasksLoading,
                          selectedDate: _selectedDate,
                          onDateChanged: (d) =>
                              setState(() => _selectedDate = d),
                          onToggle: _toggleGroupTask,
                          onDelete: _deleteGroupTask,
                        ),
                        // Chat tab
                        Column(
                          children: [
                            Expanded(
                              child: ListView.builder(
                                controller: _scrollCtrl,
                                padding: const EdgeInsets.all(16),
                                itemCount: _messages.length,
                                itemBuilder: (_, i) {
                                  final m = _messages[i];
                                  return _BubbleRow(message: m);
                                },
                              ),
                            ),
                            Container(
                              padding: EdgeInsets.fromLTRB(
                                14,
                                10,
                                14,
                                10 + MediaQuery.of(context).viewInsets.bottom,
                              ),
                              decoration: const BoxDecoration(
                                border: Border(
                                  top: BorderSide(color: AppColors.border),
                                ),
                              ),
                              child: SafeArea(
                                top: false,
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: _ctrl,
                                        onChanged: (v) => setState(
                                          () => _canSend = v.trim().isNotEmpty,
                                        ),
                                        onSubmitted: (_) => _send(),
                                        decoration: InputDecoration(
                                          hintText: l10n.messageGroupHint,
                                          hintStyle: const TextStyle(
                                            color: AppColors.muted,
                                          ),
                                          filled: true,
                                          fillColor: AppColors.surface,
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              22,
                                            ),
                                            borderSide: BorderSide.none,
                                          ),
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                horizontal: 16,
                                                vertical: 10,
                                              ),
                                          isDense: true,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    GestureDetector(
                                      onTap: _canSend ? _send : null,
                                      child: AnimatedContainer(
                                        duration: const Duration(
                                          milliseconds: 180,
                                        ),
                                        width: 34,
                                        height: 34,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: _canSend
                                              ? AppColors.accent
                                              : AppColors.accent.withValues(
                                                  alpha: 0.3,
                                                ),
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
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Group Tasks Tab (with date picker filter) ──
class _GroupTasksTab extends StatelessWidget {
  final List<TaskModel> tasks;
  final bool loading;
  final DateTime? selectedDate;
  final void Function(DateTime?) onDateChanged;
  final void Function(TaskModel)? onToggle;
  final void Function(TaskModel)? onDelete;

  const _GroupTasksTab({
    required this.tasks,
    required this.loading,
    required this.selectedDate,
    required this.onDateChanged,
    this.onToggle,
    this.onDelete,
  });

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  List<TaskModel> get _filtered {
    if (selectedDate == null) return tasks;
    // Mirror HomeScreen semantics: dated tasks matching the day + all undated tasks
    final dated = tasks.where(
      (t) => t.dueDate != null && _isSameDay(t.dueDate!, selectedDate!),
    );
    final undated = tasks.where((t) => t.dueDate == null);
    final seen = <String>{};
    return [...dated, ...undated].where((t) => seen.add(t.id)).toList();
  }

  String _formatDate(BuildContext context, DateTime d) {
    final now = DateTime.now();
    if (_isSameDay(d, now)) return context.l10n.groupTasksFilterToday;
    final tomorrow = now.add(const Duration(days: 1));
    if (_isSameDay(d, tomorrow)) return context.l10n.tomorrow;
    return '${d.month}/${d.day}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final filtered = _filtered;
    final hasFilter = selectedDate != null;

    return Column(
      children: [
        // Date filter bar
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Row(
            children: [
              // "All" chip
              GestureDetector(
                onTap: hasFilter ? () => onDateChanged(null) : null,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: !hasFilter ? AppColors.accent : AppColors.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: !hasFilter ? AppColors.accent : AppColors.border,
                    ),
                  ),
                  child: Text(
                    l10n.groupTasksFilterAll,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: !hasFilter ? Colors.white : AppColors.muted,
                    ),
                  ),
                ),
              ),
              // Date picker chip
              GestureDetector(
                onTap: () async {
                  final picked = await GlassDateTimePickerSheet.pickDate(
                    context,
                    initialDate: selectedDate ?? DateTime.now(),
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2040, 12, 31),
                    title: l10n.activityTab,
                  );
                  if (picked != null) onDateChanged(picked);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: hasFilter ? AppColors.accent : AppColors.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: hasFilter ? AppColors.accent : AppColors.border,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.calendar_today_outlined,
                        size: 13,
                        color: hasFilter ? Colors.white : AppColors.muted,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        hasFilter
                            ? _formatDate(context, selectedDate!)
                            : l10n.groupTasksFilterToday,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: hasFilter ? Colors.white : AppColors.muted,
                        ),
                      ),
                      if (hasFilter) ...[
                        const SizedBox(width: 4),
                        GestureDetector(
                          onTap: () => onDateChanged(null),
                          child: const Icon(
                            Icons.close,
                            size: 13,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        // Task list
        Expanded(
          child: loading
              ? _TaskSkeletonList()
              : filtered.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(
                      l10n.noGroupTasks,
                      style: const TextStyle(color: AppColors.muted),
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  children: filtered
                      .map(
                        (t) => _TaskRow(
                          task: t,
                          onToggle: onToggle != null
                              ? () => onToggle!(t)
                              : null,
                          onDelete: onDelete != null
                              ? () => onDelete!(t)
                              : null,
                        ),
                      )
                      .toList(),
                ),
        ),
      ],
    );
  }
}

// ── Skeleton loading placeholder ──
class _TaskSkeletonList extends StatefulWidget {
  const _TaskSkeletonList();
  @override
  State<_TaskSkeletonList> createState() => _TaskSkeletonListState();
}

class _TaskSkeletonListState extends State<_TaskSkeletonList>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _anim = CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (_, __) {
        final alpha = (0.04 + _anim.value * 0.08).clamp(0.04, 0.12);
        final base = AppColors.muted.withValues(alpha: alpha);
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          itemCount: 4,
          itemBuilder: (_, i) => Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: base,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: base,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: 13,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: base,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      if (i % 2 == 0) ...[
                        const SizedBox(height: 6),
                        Container(
                          height: 10,
                          width: 80,
                          decoration: BoxDecoration(
                            color: base,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: base,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _TaskRow extends StatefulWidget {
  final TaskModel task;
  final VoidCallback? onToggle;
  final VoidCallback? onDelete;
  const _TaskRow({required this.task, this.onToggle, this.onDelete});

  @override
  State<_TaskRow> createState() => _TaskRowState();
}

class _TaskRowState extends State<_TaskRow> {
  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    final row = GlassContainer(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      borderRadius: 16,
      child: Row(
        children: [
          GestureDetector(
            onTap: widget.onToggle,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: task.isDone ? AppColors.accent : Colors.transparent,
                border: Border.all(
                  color: task.isDone
                      ? AppColors.accent
                      : Colors.white.withValues(alpha: 0.5),
                  width: 1.5,
                ),
              ),
              child: task.isDone
                  ? const Icon(
                      Icons.check_rounded,
                      size: 14,
                      color: Colors.white,
                    )
                  : null,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              task.title,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: task.isDone ? AppColors.muted : AppColors.fg,
                decoration: task.isDone ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: task.priorityColor,
            ),
          ),
        ],
      ),
    );

    if (widget.onDelete == null) return row;
    return Dismissible(
      key: ValueKey(task.id),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: AppColors.accentRed.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(16),
        ),
        alignment: Alignment.centerRight,
        child: const Icon(
          Icons.delete_outline_rounded,
          color: Colors.white,
          size: 22,
        ),
      ),
      confirmDismiss: (_) async {
        widget.onDelete?.call();
        return false;
      },
      child: row,
    );
  }
}

class _BubbleRow extends StatelessWidget {
  final MessageModel message;
  const _BubbleRow({required this.message});

  String _timeLabel(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  @override
  Widget build(BuildContext context) {
    final isMe = message.isMe;
    final initial = message.senderName.isNotEmpty
        ? message.senderName[0].toUpperCase()
        : '?';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: isMe
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isMe) ...[
            CircleAvatar(
              radius: 14,
              backgroundColor: message.senderColor,
              child: Text(
                initial,
                style: const TextStyle(
                  fontSize: 11,
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Column(
            crossAxisAlignment: isMe
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              if (!isMe)
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 3),
                  child: Text(
                    message.senderName,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.muted,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              Container(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.of(context).size.width * 0.62,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  // "me": warm accent-soft with border (reference .bubble.me)
                  // "them": white glass (reference .bubble.them)
                  color: isMe
                      ? AppColors.accentSoft
                      : Colors.white.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(18),
                    topRight: const Radius.circular(18),
                    bottomLeft: Radius.circular(isMe ? 18 : 4),
                    bottomRight: Radius.circular(isMe ? 4 : 18),
                  ),
                  border: Border.all(
                    color: isMe
                        ? AppColors.accent.withValues(alpha: 0.18)
                        : Colors.white.withValues(alpha: 0.5),
                    width: 1,
                  ),
                ),
                child: Text(
                  message.text,
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.fg,
                    height: 1.45,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 3, left: 4, right: 4),
                child: Text(
                  '${message.senderName} · ${_timeLabel(message.createdAt)}',
                  style: TextStyle(
                    fontSize: 10,
                    color: AppColors.muted.withValues(alpha: 0.7),
                  ),
                ),
              ),
            ],
          ),
          if (isMe) ...[
            const SizedBox(width: 8),
            CircleAvatar(
              radius: 14,
              backgroundColor: message.senderColor,
              child: Text(
                initial,
                style: const TextStyle(
                  fontSize: 11,
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Create Group Sheet ──
class _CreateGroupSheet extends StatefulWidget {
  final void Function(
    String name,
    Color color,
    String initial,
    String password,
    int maxMembers,
  )
  onCreated;
  const _CreateGroupSheet({required this.onCreated});

  @override
  State<_CreateGroupSheet> createState() => _CreateGroupSheetState();
}

class _CreateGroupSheetState extends State<_CreateGroupSheet> {
  final _nameCtrl = TextEditingController();
  final _pwCtrl = TextEditingController();
  Color _selectedColor = AppColors.accent;
  int _maxMembers = 10;

  static final _palette = [
    AppColors.accentRed,
    AppColors.accentOrange,
    AppColors.accentGreen,
    AppColors.accentBlue,
    AppColors.accent,
    AppColors.accentPurple,
  ];

  @override
  void dispose() {
    _nameCtrl.dispose();
    _pwCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    final initial = name[0].toUpperCase();
    widget.onCreated(
      name,
      _selectedColor,
      initial,
      _pwCtrl.text.trim(),
      _maxMembers,
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            decoration: const BoxDecoration(
              color: AppColors.bg,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                Text(
                  l10n.newGroup,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppColors.fg,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _nameCtrl,
                  autofocus: false,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(hintText: l10n.groupNameHint),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _pwCtrl,
                  decoration: InputDecoration(hintText: l10n.passwordOptional),
                  style: const TextStyle(fontSize: 14),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text(
                      l10n.maxMembers,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.muted,
                      ),
                    ),
                    DropdownButton<int>(
                      value: _maxMembers,
                      items: [5, 10, 20, 50]
                          .map(
                            (n) =>
                                DropdownMenuItem(value: n, child: Text('$n')),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => _maxMembers = v ?? 10),
                      underline: const SizedBox(),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.color,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.muted,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: _palette.map((c) {
                    final sel = c == _selectedColor;
                    return GestureDetector(
                      onTap: () => setState(() => _selectedColor = c),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        width: 36,
                        height: 36,
                        margin: const EdgeInsets.only(right: 10),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: c,
                          border: sel
                              ? Border.all(color: AppColors.fg, width: 3)
                              : null,
                        ),
                        child: sel
                            ? const Icon(
                                Icons.check,
                                color: Colors.white,
                                size: 16,
                              )
                            : null,
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _nameCtrl.text.trim().isNotEmpty
                        ? _submit
                        : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      l10n.createGroup,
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
      ),
    );
  }
}

// ── Join Group Sheet ──
class _JoinGroupSheet extends StatefulWidget {
  final VoidCallback onJoined;
  const _JoinGroupSheet({required this.onJoined});

  @override
  State<_JoinGroupSheet> createState() => _JoinGroupSheetState();
}

class _JoinGroupSheetState extends State<_JoinGroupSheet> {
  final _codeCtrl = TextEditingController();
  final _pwCtrl = TextEditingController();
  String? _error;
  bool _loading = false;

  @override
  void dispose() {
    _codeCtrl.dispose();
    _pwCtrl.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final code = _codeCtrl.text.trim().toUpperCase();
    final pw = _pwCtrl.text.trim();
    if (code.isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
    });

    final db = DatabaseService.instance;
    final session = SessionService.instance;
    final userId = session.currentUserId;
    final userName = session.currentUser?.username ?? appL10n().user;

    try {
      // Try server first: works across devices.
      final serverGroup = await CloudService.instance.lookupAndJoinGroup(
        joinCode: code,
        groupPassword: pw.isNotEmpty ? db.hashPassword(pw) : '',
        userId: userId,
        userName: userName,
      );

      if (serverGroup != null) {
        // Group found on server → insert/update locally so it appears in the list.
        await db.insertJoinedGroup(serverGroup, currentUserId: userId);
        if (!mounted) return;
        Navigator.of(context).pop();
        widget.onJoined();
        return;
      }
    } catch (e) {
      // Server returned a real error (wrong password, group full, etc.).
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
      return;
    }

    // Server unreachable – fall back to local lookup (same-device groups).
    final err = await db.joinGroup(code, pw, currentUserId: userId);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _error = err;
        _loading = false;
      });
    } else {
      Navigator.of(context).pop();
      widget.onJoined();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            decoration: const BoxDecoration(
              color: AppColors.bg,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                Text(
                  l10n.joinGroup,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppColors.fg,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _codeCtrl,
                  autofocus: false,
                  onChanged: (_) => setState(() => _error = null),
                  decoration: InputDecoration(hintText: l10n.enterJoinCode),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _pwCtrl,
                  onChanged: (_) => setState(() => _error = null),
                  decoration: InputDecoration(
                    hintText: l10n.passwordIfRequired,
                  ),
                  style: const TextStyle(fontSize: 14),
                  obscureText: true,
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        color: AppColors.accentRed,
                        fontSize: 13,
                      ),
                    ),
                  ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _loading ? null : _join,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: _loading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation(Colors.white),
                            ),
                          )
                        : Text(
                            l10n.joinGroup,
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
      ),
    );
  }
}
