import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';
import '../models/task_model.dart';
import 'session_service.dart';
import '../../core/constants/app_colors.dart';

/// 自有服务器群组同步服务。
/// 使用前调用 [configure] 设置服务器地址和 API Key。
class CloudService {
  CloudService._();
  static final CloudService instance = CloudService._();

  String? _baseUrl;
  String? _apiKey;
  int _reconnectDelaySec = 2;
  final _random = Random();

  /// 配置服务器地址，形如 https://your-server.com
  void configure({required String baseUrl, String apiKey = ''}) {
    _baseUrl = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    _apiKey = apiKey;
  }

  bool get isConfigured => _baseUrl != null && _baseUrl!.isNotEmpty;
  String? get baseUrl => _baseUrl;

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    if (_apiKey != null && _apiKey!.isNotEmpty)
      'Authorization': 'Bearer $_apiKey',
  };

  Map<String, String>? get _currentUserHeaders {
    final userId = SessionService.instance.currentUserId;
    if (userId.isEmpty || userId == 'anonymous') return null;
    return {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $userId',
    };
  }

  // ─── Group Messages ─────────────────────────────────────────

  /// 发送群组消息到服务器
  Future<bool> sendGroupMessage({
    required String groupId,
    required MessageModel msg,
  }) async {
    if (!isConfigured) return false;
    try {
      final resp = await http.post(
        Uri.parse('$_baseUrl/api/groups/$groupId/messages'),
        headers: _headers,
        body: jsonEncode({
          'id': msg.id,
          'text': msg.text,
          'senderId': msg.senderId,
          'senderName': msg.senderName,
          'senderColor': msg.senderColor.toARGB32(),
          'createdAt': msg.createdAt.toIso8601String(),
        }),
      );
      return resp.statusCode == 200 || resp.statusCode == 201;
    } catch (_) {
      return false;
    }
  }

  /// 轮询拉取群组新消息（上次拉取之后的消息）
  Future<List<MessageModel>> fetchGroupMessages(
    String groupId, {
    DateTime? since,
  }) async {
    if (!isConfigured) return [];
    try {
      final uri = Uri.parse('$_baseUrl/api/groups/$groupId/messages').replace(
        queryParameters: {if (since != null) 'since': since.toIso8601String()},
      );
      final resp = await http.get(uri, headers: _headers);
      if (resp.statusCode != 200) return [];
      final list = jsonDecode(resp.body) as List<dynamic>;
      final session = SessionService.instance;
      return list.map((item) {
        final m = item as Map<String, dynamic>;
        return MessageModel(
          id: m['id'] as String? ?? '',
          text: (m['text'] as String?) ?? '',
          senderId: (m['senderId'] as String?) ?? '',
          senderName: (m['senderName'] as String?) ?? '',
          senderColor: Color((m['senderColor'] as int?) ?? 0xFF5E5CE6),
          isMe: m['senderId'] == session.currentUserId,
          createdAt:
              DateTime.tryParse((m['createdAt'] as String?) ?? '') ??
              DateTime.now(),
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  // ─── Group Tasks ────────────────────────────────────────────

  /// 发布群组待办到服务器供组员同步
  Future<bool> publishGroupTask(TaskModel task) async {
    if (!isConfigured || task.groupId == null) return false;
    try {
      final resp = await http.post(
        Uri.parse('$_baseUrl/api/groups/${task.groupId}/tasks'),
        headers: _headers,
        body: jsonEncode({
          'id': task.id,
          'title': task.title,
          'dueDate': task.dueDate?.millisecondsSinceEpoch,
          'priority': task.priority.name,
          'status': task.status.name,
          'createdBy': task.createdBy,
          'groupId': task.groupId,
          'groupName': task.groupName,
          'groupColor': task.groupColor.toARGB32(),
          'groupInitial': task.groupInitial,
          'showOnLockScreen': task.showOnLockScreen ? 1 : 0,
          'createdAt': task.createdAt.millisecondsSinceEpoch,
        }),
      );
      return resp.statusCode == 200 || resp.statusCode == 201;
    } catch (_) {
      return false;
    }
  }

  /// 拉取某群组的所有待办（供组员同步）
  Future<List<TaskModel>> fetchGroupTasks(String groupId) async {
    if (!isConfigured) return [];
    try {
      final resp = await http.get(
        Uri.parse('$_baseUrl/api/groups/$groupId/tasks'),
        headers: _headers,
      );
      if (resp.statusCode != 200) return [];
      final list = jsonDecode(resp.body) as List<dynamic>;
      return list.map((item) {
        final m = item as Map<String, dynamic>;
        final priority = TaskPriority.values.firstWhere(
          (p) => p.name == (m['priority'] as String? ?? 'medium'),
          orElse: () => TaskPriority.medium,
        );
        final status = TaskStatus.values.firstWhere(
          (s) => s.name == (m['status'] as String? ?? 'pending'),
          orElse: () => TaskStatus.pending,
        );
        final dueMs = m['dueDate'];
        final createdMs = m['createdAt'];
        return TaskModel(
          id: m['id'] as String,
          title: m['title'] as String,
          dueDate: dueMs != null
              ? DateTime.fromMillisecondsSinceEpoch((dueMs as num).toInt())
              : null,
          priority: priority,
          status: status,
          createdBy: (m['createdBy'] as String?) ?? '',
          groupId: (m['groupId'] as String?) ?? groupId,
          groupName: m['groupName'] as String?,
          groupColor: m['groupColor'] != null
              ? Color((m['groupColor'] as num).toInt())
              : AppColors.accent,
          groupInitial: (m['groupInitial'] as String?) ?? 'G',
          showOnLockScreen: (m['showOnLockScreen'] as int? ?? 1) == 1,
          createdAt: createdMs != null
              ? DateTime.fromMillisecondsSinceEpoch((createdMs as num).toInt())
              : DateTime.now(),
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  /// 从服务端删除群组任务（仅创建者有权限在客户端调用）。
  Future<bool> deleteGroupTask(String groupId, String taskId) async {
    if (!isConfigured) return false;
    try {
      final resp = await http.delete(
        Uri.parse('$_baseUrl/api/groups/$groupId/tasks/$taskId'),
        headers: _headers,
      );
      return resp.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // ─── Group Settings ─────────────────────────────────────────

  /// 更新群组权限设置
  Future<bool> updateGroupSettings(
    String groupId, {
    bool? membersCanCreateTasks,
  }) async {
    if (!isConfigured) return false;
    try {
      final resp = await http.put(
        Uri.parse('$_baseUrl/api/groups/$groupId/settings'),
        headers: _headers,
        body: jsonEncode({
          if (membersCanCreateTasks != null)
            'membersCanCreateTasks': membersCanCreateTasks,
        }),
      );
      return resp.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// 拉取群组设置（membersCanCreate 等），用于启动时同步到本地 DB。
  Future<bool?> fetchGroupMembersCanCreate(String groupId) async {
    if (!isConfigured) return null;
    try {
      final resp = await http.get(
        Uri.parse('$_baseUrl/api/groups/$groupId/settings'),
        headers: _headers,
      );
      if (resp.statusCode != 200) return null;
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      return data['membersCanCreate'] == true;
    } catch (_) {
      return null;
    }
  }

  /// 检查组员是否有创建待办权限
  Future<bool> canCreateTask(String groupId, String userId) async {
    if (!isConfigured) return true;
    try {
      final resp = await http.get(
        Uri.parse('$_baseUrl/api/groups/$groupId/permissions?userId=$userId'),
        headers: _headers,
      );
      if (resp.statusCode != 200) return true;
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      return data['canCreateTask'] == true;
    } catch (_) {
      return true;
    }
  }

  // ─── User Auth ──────────────────────────────────────────────

  String _authErrorMessage(http.Response resp, String fallback) {
    try {
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      return (data['error'] as String?) ?? fallback;
    } catch (_) {
      return fallback;
    }
  }

  /// 在服务器注册用户。返回服务器返回的用户数据，失败返回 null（离线时回退本地）。
  Future<Map<String, dynamic>?> registerUser({
    required String userId,
    required String email,
    required String passwordHash,
    required String username,
    required int avatarColor,
    String inviteCode = '888999',
    String? emailCode,
  }) async {
    if (!isConfigured) return null;
    try {
      final resp = await http.post(
        Uri.parse('$_baseUrl/api/auth/register'),
        headers: _headers,
        body: jsonEncode({
          'userId': userId,
          'email': email,
          'passwordHash': passwordHash,
          'username': username,
          'avatarColor': avatarColor,
          'inviteCode': inviteCode,
          if (emailCode != null) 'emailCode': emailCode,
        }),
      );
      if (resp.statusCode == 201) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        return data['user'] as Map<String, dynamic>?;
      }
      if (resp.statusCode == 409) {
        throw Exception('Email already registered');
      }
      if (resp.statusCode == 400 ||
          resp.statusCode == 403 ||
          resp.statusCode == 410 ||
          resp.statusCode == 429) {
        throw Exception(_authErrorMessage(resp, 'Registration failed'));
      }
      return null;
    } catch (e) {
      if (e is Exception &&
          (e.toString().contains('already registered') ||
              e.toString().contains('Invalid') ||
              e.toString().contains('Verification') ||
              e.toString().contains('Incorrect') ||
              e.toString().contains('expired') ||
              e.toString().contains('frequently') ||
              e.toString().contains('limit') ||
              e.toString().contains('Registration'))) {
        rethrow;
      }
      return null;
    }
  }

  Future<EmailCodeSendResult?> sendEmailCode({
    required String email,
    required String purpose,
  }) async {
    if (!isConfigured) return null;
    try {
      final resp = await http.post(
        Uri.parse('$_baseUrl/api/auth/email-code/send'),
        headers: _headers,
        body: jsonEncode({'email': email, 'purpose': purpose}),
      );
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        return EmailCodeSendResult(
          expiresIn: (data['expiresIn'] as num?)?.toInt() ?? 600,
          debugCode: data['debugCode'] as String?,
        );
      }
      if (resp.statusCode == 400 ||
          resp.statusCode == 404 ||
          resp.statusCode == 409 ||
          resp.statusCode == 429) {
        throw Exception(_authErrorMessage(resp, 'Failed to send code'));
      }
      return null;
    } catch (e) {
      if (e is Exception &&
          (e.toString().contains('email') ||
              e.toString().contains('Account') ||
              e.toString().contains('registered') ||
              e.toString().contains('frequently') ||
              e.toString().contains('limit') ||
              e.toString().contains('code'))) {
        rethrow;
      }
      return null;
    }
  }

  Future<Map<String, dynamic>?> loginWithEmailCode({
    required String email,
    required String code,
  }) async {
    if (!isConfigured) return null;
    try {
      final resp = await http.post(
        Uri.parse('$_baseUrl/api/auth/email-code/login'),
        headers: _headers,
        body: jsonEncode({'email': email, 'code': code}),
      );
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        return data['user'] as Map<String, dynamic>?;
      }
      if (resp.statusCode == 400 ||
          resp.statusCode == 404 ||
          resp.statusCode == 410 ||
          resp.statusCode == 429) {
        throw Exception(_authErrorMessage(resp, 'Email code login failed'));
      }
      return null;
    } catch (e) {
      if (e is Exception &&
          (e.toString().contains('Account') ||
              e.toString().contains('Verification') ||
              e.toString().contains('Incorrect') ||
              e.toString().contains('expired') ||
              e.toString().contains('attempts'))) {
        rethrow;
      }
      return null;
    }
  }

  Future<Map<String, dynamic>?> resetPassword({
    required String email,
    required String code,
    required String newPasswordHash,
  }) async {
    if (!isConfigured) return null;
    try {
      final resp = await http.post(
        Uri.parse('$_baseUrl/api/auth/password/reset'),
        headers: _headers,
        body: jsonEncode({
          'email': email,
          'code': code,
          'newPasswordHash': newPasswordHash,
        }),
      );
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        return data['user'] as Map<String, dynamic>?;
      }
      if (resp.statusCode == 400 ||
          resp.statusCode == 404 ||
          resp.statusCode == 410 ||
          resp.statusCode == 429) {
        throw Exception(_authErrorMessage(resp, 'Password reset failed'));
      }
      return null;
    } catch (e) {
      if (e is Exception &&
          (e.toString().contains('Account') ||
              e.toString().contains('Verification') ||
              e.toString().contains('Incorrect') ||
              e.toString().contains('expired') ||
              e.toString().contains('attempts') ||
              e.toString().contains('Password reset'))) {
        rethrow;
      }
      return null;
    }
  }

  /// 在服务器登录，返回用户数据；账号不存在或密码错返回 Exception；网络失败返回 null。
  Future<Map<String, dynamic>?> loginUser(
    String email,
    String passwordHash,
  ) async {
    if (!isConfigured) return null;
    final uri = Uri.parse('$_baseUrl/api/auth/login');
    final body = jsonEncode({'email': email, 'passwordHash': passwordHash});
    http.Response? resp;
    for (var attempt = 1; attempt <= 3; attempt++) {
      try {
        resp = await http
            .post(uri, headers: _headers, body: body)
            .timeout(const Duration(seconds: 10));
        break;
      } catch (e) {
        debugPrint('[CloudService] login attempt $attempt error: $e');
        if (attempt < 3) {
          await Future.delayed(const Duration(seconds: 1));
          continue;
        }
        return null;
      }
    }
    if (resp == null) return null;
    if (resp.statusCode == 200) {
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      return data['user'] as Map<String, dynamic>?;
    }
    if (resp.statusCode == 404) throw Exception('Account not found');
    if (resp.statusCode == 401) throw Exception('Incorrect password');
    return null;
  }

  /// 在服务器通过 Google 登录。传入 Google ID token 的解码信息。
  /// 成功返回用户数据；网络失败返回 null。
  Future<Map<String, dynamic>?> loginWithGoogle({
    required String googleId,
    required String email,
    required String name,
    String? photo,
  }) async {
    if (!isConfigured) return null;
    try {
      final resp = await http.post(
        Uri.parse('$_baseUrl/api/auth/google'),
        headers: _headers,
        body: jsonEncode({
          'googleId': googleId,
          'email': email,
          'name': name,
          if (photo != null) 'photo': photo,
        }),
      );
      if (resp.statusCode == 200 || resp.statusCode == 201) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        return data['user'] as Map<String, dynamic>?;
      }
      debugPrint(
        '[CloudService] Google auth sync failed: ${resp.statusCode} ${resp.body}',
      );
      return null;
    } catch (e) {
      debugPrint('[CloudService] Google auth sync error: $e');
      return null;
    }
  }

  /// 在服务器通过 Apple 登录。成功返回用户数据；网络失败返回 null。
  Future<Map<String, dynamic>?> loginWithApple({
    required String appleId,
    required String email,
    required String name,
  }) async {
    if (!isConfigured) return null;
    try {
      final resp = await http.post(
        Uri.parse('$_baseUrl/api/auth/apple'),
        headers: _headers,
        body: jsonEncode({'appleId': appleId, 'email': email, 'name': name}),
      );
      if (resp.statusCode == 200 || resp.statusCode == 201) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        return data['user'] as Map<String, dynamic>?;
      }
      debugPrint(
        '[CloudService] Apple auth sync failed: ${resp.statusCode} ${resp.body}',
      );
      return null;
    } catch (e) {
      debugPrint('[CloudService] Apple auth sync error: $e');
      return null;
    }
  }

  // ─── Group Registry ──────────────────────────────────────────

  /// 创建群组后同步到服务端，使其他设备可通过 join code 找到该群。
  Future<bool> registerGroup({
    required String id,
    required String name,
    required int color,
    required String initial,
    required String joinCode,
    required String passwordHash,
    required int maxMembers,
    required String ownerId,
    required String ownerName,
  }) async {
    if (!isConfigured) return false;
    try {
      final resp = await http.post(
        Uri.parse('$_baseUrl/api/groups/register'),
        headers: _headers,
        body: jsonEncode({
          'id': id,
          'name': name,
          'color': color,
          'initial': initial,
          'joinCode': joinCode,
          'passwordHash': passwordHash,
          'maxMembers': maxMembers,
          'ownerId': ownerId,
          'ownerName': ownerName,
        }),
      );
      return resp.statusCode == 201;
    } catch (_) {
      return false;
    }
  }

  /// 通过 join code 在服务端查找并加入群组。
  /// 成功返回群组的 Map 数据；失败（密码错/code不存在）抛出 Exception；网络失败返回 null。
  Future<Map<String, dynamic>?> lookupAndJoinGroup({
    required String joinCode,
    required String groupPassword,
    required String userId,
    required String userName,
  }) async {
    if (!isConfigured) return null;
    try {
      final resp = await http.post(
        Uri.parse('$_baseUrl/api/groups/join'),
        headers: _headers,
        body: jsonEncode({
          'joinCode': joinCode,
          'groupPassword': groupPassword,
          'userId': userId,
          'userName': userName,
        }),
      );
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        return data['group'] as Map<String, dynamic>?;
      }
      final body = jsonDecode(resp.body) as Map<String, dynamic>;
      throw Exception((body['error'] as String?) ?? 'Join failed');
    } catch (e) {
      if (e is Exception &&
          !e.toString().contains('SocketException') &&
          !e.toString().contains('ClientException')) {
        rethrow;
      }
      return null;
    }
  }

  /// 拉取用户所属的所有群组（从服务端 group_registry）。
  Future<List<Map<String, dynamic>>> fetchUserGroups(String userId) async {
    if (!isConfigured || userId == 'anonymous') return [];
    try {
      final resp = await http.get(
        Uri.parse('$_baseUrl/api/groups/user/$userId'),
        headers: _headers,
      );
      if (resp.statusCode != 200) return [];
      return List<Map<String, dynamic>>.from(
        (jsonDecode(resp.body) as List).map((e) => e as Map<String, dynamic>),
      );
    } catch (_) {
      return [];
    }
  }

  /// 从服务端群组成员列表中移除用户。
  Future<bool> leaveGroupOnServer(String joinCode, String userId) async {
    if (!isConfigured) return false;
    try {
      final resp = await http.delete(
        Uri.parse(
          '$_baseUrl/api/groups/${joinCode.toUpperCase()}/members/$userId',
        ),
        headers: _headers,
      );
      return resp.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // ─── WebSocket real-time push ────────────────────────────────
  //
  // Channel naming convention (same as server):
  //   group chat + tasks  →  "<groupId>"
  //   task comments       →  "task_<taskId>"
  //
  // Callers register a handler with [subscribeChannel] and remove it
  // with [unsubscribeChannel]. A single shared WS connection is kept
  // alive with auto-reconnect; all subscriptions are replayed after
  // every reconnect.

  WebSocketChannel? _ws;
  StreamSubscription<dynamic>? _wsSub;
  bool _wsConnecting = false;

  // handlers per channel; using List so the same handler can be added
  // multiple times (one per open screen) and removed individually.
  final Map<String, List<void Function(Map<String, dynamic>)>> _wsHandlers = {};

  String get _wsUrl {
    final base = _baseUrl!
        .replaceFirst(RegExp(r'^https'), 'wss')
        .replaceFirst(RegExp(r'^http'), 'ws');
    return '$base/ws';
  }

  /// Subscribe [handler] to [channel]. Auto-connects the WS if needed.
  void subscribeChannel(
    String channel,
    void Function(Map<String, dynamic>) handler,
  ) {
    _wsHandlers.putIfAbsent(channel, () => []).add(handler);
    _ensureWsConnected();
    // If already connected, send subscribe immediately.
    if (_ws != null) {
      _wsSend({'action': 'subscribe', 'channel': channel});
    }
  }

  /// Remove [handler] from [channel]. Does not disconnect the WS.
  void unsubscribeChannel(
    String channel,
    void Function(Map<String, dynamic>) handler,
  ) {
    _wsHandlers[channel]?.remove(handler);
    if (_wsHandlers[channel]?.isEmpty == true) {
      _wsHandlers.remove(channel);
    }
  }

  void _wsSend(Map<String, dynamic> msg) {
    try {
      _ws?.sink.add(jsonEncode(msg));
    } catch (_) {}
  }

  void _ensureWsConnected() {
    if (!isConfigured) return;
    if (_ws != null || _wsConnecting) return;
    _wsConnecting = true;
    try {
      _ws = WebSocketChannel.connect(Uri.parse(_wsUrl));
      _wsSub = _ws!.stream.listen(
        _onWsData,
        onDone: _onWsDisconnect,
        onError: (_) => _onWsDisconnect(),
      );
      // Re-subscribe all registered channels after (re)connect.
      for (final ch in _wsHandlers.keys) {
        _wsSend({'action': 'subscribe', 'channel': ch});
      }
    } catch (_) {
      _ws = null;
    } finally {
      _wsConnecting = false;
    }
  }

  void _onWsData(dynamic raw) {
    _reconnectDelaySec = 2; // 收到数据，重置指数退避计数
    try {
      final event = jsonDecode(raw as String) as Map<String, dynamic>;
      final channel = event['channel'] as String?;
      if (channel == null) return;
      final handlers = _wsHandlers[channel];
      if (handlers == null || handlers.isEmpty) return;
      for (final h in List.of(handlers)) {
        h(event);
      }
    } catch (_) {}
  }

  void _onWsDisconnect() {
    _wsSub?.cancel();
    _ws = null;
    _wsSub = null;
    _wsConnecting = false;

    // 带有随机抖动的指数退避重连 (Exponential Backoff with Jitter)
    // 保护客户端电池和服务器端连接池，防止重试风暴
    if (_wsHandlers.isNotEmpty) {
      final delay = _reconnectDelaySec;
      final jitterMs = _random.nextInt(500); // 0-500ms 随机抖动

      Future.delayed(
        Duration(seconds: delay, milliseconds: jitterMs),
        _ensureWsConnected,
      );

      _reconnectDelaySec = (_reconnectDelaySec * 2).clamp(2, 30);
    }
  }

  // ─── Expenses ────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> fetchExpenses() async {
    if (!isConfigured) return [];
    final headers = _currentUserHeaders;
    if (headers == null) return [];
    try {
      final resp = await http.get(
        Uri.parse('$_baseUrl/api/expenses'),
        headers: headers,
      );
      if (resp.statusCode != 200) return [];
      return List<Map<String, dynamic>>.from(
        (jsonDecode(resp.body) as List).map((e) => e as Map<String, dynamic>),
      );
    } catch (_) {
      return [];
    }
  }

  Future<bool> createExpense(Map<String, dynamic> expenseData) async {
    if (!isConfigured) return false;
    final headers = _currentUserHeaders;
    if (headers == null) return false;
    try {
      final resp = await http.post(
        Uri.parse('$_baseUrl/api/expenses'),
        headers: headers,
        body: jsonEncode(expenseData),
      );
      return resp.statusCode == 201;
    } catch (_) {
      return false;
    }
  }

  Future<bool> updateExpense(String id, Map<String, dynamic> data) async {
    if (!isConfigured) return false;
    final headers = _currentUserHeaders;
    if (headers == null) return false;
    try {
      final resp = await http.put(
        Uri.parse('$_baseUrl/api/expenses/$id'),
        headers: headers,
        body: jsonEncode(data),
      );
      return resp.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> deleteExpense(String id) async {
    if (!isConfigured) return false;
    final headers = _currentUserHeaders;
    if (headers == null) return false;
    try {
      final resp = await http.delete(
        Uri.parse('$_baseUrl/api/expenses/$id'),
        headers: headers,
      );
      return resp.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>?> fetchExpenseStats({String? month}) async {
    if (!isConfigured) return null;
    final headers = _currentUserHeaders;
    if (headers == null) return null;
    try {
      final uri = Uri.parse(
        '$_baseUrl/api/expenses/stats',
      ).replace(queryParameters: month != null ? {'month': month} : null);
      final resp = await http.get(uri, headers: headers);
      if (resp.statusCode != 200) return null;
      return jsonDecode(resp.body) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> fetchExpenseCategories() async {
    if (!isConfigured) return [];
    try {
      final resp = await http.get(
        Uri.parse('$_baseUrl/api/expenses/categories'),
        headers: _headers,
      );
      if (resp.statusCode != 200) return [];
      return List<Map<String, dynamic>>.from(
        (jsonDecode(resp.body) as List).map((e) => e as Map<String, dynamic>),
      );
    } catch (_) {
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> fetchJournals() async {
    if (!isConfigured) return [];
    final headers = _currentUserHeaders;
    if (headers == null) return [];
    try {
      final resp = await http.get(
        Uri.parse('$_baseUrl/api/journals'),
        headers: headers,
      );
      if (resp.statusCode != 200) return [];
      return List<Map<String, dynamic>>.from(
        (jsonDecode(resp.body) as List).map((e) => e as Map<String, dynamic>),
      );
    } catch (_) {
      return [];
    }
  }

  Future<bool> createJournal(Map<String, dynamic> journalData) async {
    if (!isConfigured) return false;
    final headers = _currentUserHeaders;
    if (headers == null) return false;
    try {
      final resp = await http.post(
        Uri.parse('$_baseUrl/api/journals'),
        headers: headers,
        body: jsonEncode(journalData),
      );
      return resp.statusCode == 201;
    } catch (_) {
      return false;
    }
  }

  Future<bool> deleteJournal(String id) async {
    if (!isConfigured) return false;
    final headers = _currentUserHeaders;
    if (headers == null) return false;
    try {
      final resp = await http.delete(
        Uri.parse('$_baseUrl/api/journals/$id'),
        headers: headers,
      );
      return resp.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> updateJournal(String id, Map<String, dynamic> data) async {
    if (!isConfigured) return false;
    final headers = _currentUserHeaders;
    if (headers == null) return false;
    try {
      final resp = await http.put(
        Uri.parse('$_baseUrl/api/journals/$id'),
        headers: headers,
        body: jsonEncode(data),
      );
      return resp.statusCode == 200;
    } catch (_) {
      return false;
    }
  }
}

class EmailCodeSendResult {
  final int expiresIn;
  final String? debugCode;

  const EmailCodeSendResult({required this.expiresIn, this.debugCode});
}
