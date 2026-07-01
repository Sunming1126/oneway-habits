import 'dart:async';
import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/task_model.dart';
import '../models/user_model.dart';
import '../models/expense_model.dart';
import '../models/journal_model.dart';
import '../models/habit_model.dart';
import '../../core/constants/app_colors.dart';
import '../../core/locale/app_localizations_lookup.dart';
import 'lock_screen_live_activity_service.dart';
import 'package:flutter/material.dart';

class DatabaseService {
  DatabaseService._();
  static final DatabaseService instance = DatabaseService._();

  Database? _db;

  Future<Database> get db async {
    _db ??= await _initDb();
    return _db!;
  }

  Future<Database> _initDb() async {
    final String path;
    if (kIsWeb) {
      // Web：固定名称，存储在 IndexedDB
      path = 'screenremind_web.db';
    } else {
      // Android / iOS：存储在本地文件系统
      final dbPath = await getDatabasesPath();
      path = join(dbPath, 'screenremind.db');
    }
    return openDatabase(
      path,
      version: 19,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE tasks (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        due_date INTEGER,
        priority TEXT NOT NULL DEFAULT 'medium',
        status TEXT NOT NULL DEFAULT 'pending',
        user_id TEXT NOT NULL DEFAULT 'anonymous',
        created_by TEXT NOT NULL DEFAULT 'me',
        assigned_to TEXT,
        group_id TEXT,
        group_name TEXT,
        group_color INTEGER,
        group_initial TEXT,
        show_on_lock_screen INTEGER NOT NULL DEFAULT 1,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE groups (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        color INTEGER NOT NULL,
        initial TEXT NOT NULL,
        task_count INTEGER NOT NULL DEFAULT 0,
        completed_count INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL,
        join_code TEXT NOT NULL DEFAULT '',
        password_hash TEXT NOT NULL DEFAULT '',
        max_members INTEGER NOT NULL DEFAULT 10,
        member_ids TEXT NOT NULL DEFAULT '[]',
        is_owner INTEGER NOT NULL DEFAULT 1,
        members_can_create INTEGER NOT NULL DEFAULT 0,
        creator_id TEXT NOT NULL DEFAULT ''
      )
    ''');

    await db.execute('''
      CREATE TABLE messages (
        id TEXT PRIMARY KEY,
        task_id TEXT,
        group_id TEXT,
        text TEXT NOT NULL,
        sender_id TEXT NOT NULL,
        sender_name TEXT NOT NULL,
        sender_color INTEGER NOT NULL,
        is_me INTEGER NOT NULL DEFAULT 0,
        encrypted INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE activities (
        id TEXT PRIMARY KEY,
        type TEXT NOT NULL,
        actor_name TEXT NOT NULL,
        actor_color INTEGER NOT NULL,
        message TEXT NOT NULL,
        group_name TEXT,
        is_system INTEGER NOT NULL DEFAULT 0,
        is_read INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE users (
        id TEXT PRIMARY KEY,
        email TEXT NOT NULL UNIQUE,
        password_hash TEXT NOT NULL,
        username TEXT NOT NULL,
        avatar_color INTEGER NOT NULL DEFAULT 4280391411,
        google_id TEXT,
        apple_id TEXT,
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE user_profile (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE expenses (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL DEFAULT '',
        amount REAL NOT NULL,
        currency TEXT NOT NULL DEFAULT 'CNY',
        category TEXT NOT NULL DEFAULT 'other',
        description TEXT NOT NULL DEFAULT '',
        expense_date INTEGER NOT NULL,
        is_asset INTEGER NOT NULL DEFAULT 0,
        asset_name TEXT,
        asset_value REAL,
        notes TEXT NOT NULL DEFAULT '',
        tags TEXT NOT NULL DEFAULT '[]',
        created_at INTEGER NOT NULL,
        updated_at INTEGER,
        synced INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE journals (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL DEFAULT '',
        content TEXT NOT NULL DEFAULT '',
        mood TEXT,
        attachments TEXT NOT NULL DEFAULT '[]',
        journal_date INTEGER NOT NULL,
        is_favorite INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL,
        updated_at INTEGER,
        synced INTEGER NOT NULL DEFAULT 0
      )
    ''');

    // 索引优化
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_tasks_group ON tasks(group_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_tasks_status ON tasks(status)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_tasks_due ON tasks(due_date)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_tasks_status_due ON tasks(status, due_date)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_tasks_user ON tasks(user_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_messages_task ON messages(task_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_messages_group ON messages(group_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_activities_read ON activities(is_read)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_users_email ON users(email)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_users_apple ON users(apple_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_expenses_user ON expenses(user_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_expenses_date ON expenses(expense_date)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_journals_user ON journals(user_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_journals_date ON journals(journal_date)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS habits (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        emoji TEXT NOT NULL DEFAULT '⭐',
        color_value INTEGER NOT NULL DEFAULT 6243782,
        type TEXT NOT NULL DEFAULT 'boolean',
        unit TEXT,
        target_qty REAL,
        deadline INTEGER,
        reminder_hour INTEGER,
        reminder_minute INTEGER,
        repeat_type TEXT NOT NULL DEFAULT 'daily',
        repeat_days TEXT,
        notes TEXT,
        time_slot TEXT NOT NULL DEFAULT 'anytime',
        sort_order INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL,
        is_archived INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS habit_checkins (
        id TEXT PRIMARY KEY,
        habit_id TEXT NOT NULL,
        date INTEGER NOT NULL,
        is_completed INTEGER NOT NULL DEFAULT 1,
        quantity REAL,
        photo_path TEXT,
        note TEXT,
        created_at INTEGER NOT NULL,
        UNIQUE(habit_id, date)
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_habits_archived ON habits(is_archived)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_checkins_habit ON habit_checkins(habit_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_checkins_date ON habit_checkins(date)',
    );
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS activities (
          id TEXT PRIMARY KEY,
          type TEXT NOT NULL,
          actor_name TEXT NOT NULL,
          actor_color INTEGER NOT NULL,
          message TEXT NOT NULL,
          group_name TEXT,
          is_system INTEGER NOT NULL DEFAULT 0,
          is_read INTEGER NOT NULL DEFAULT 0,
          created_at INTEGER NOT NULL
        )
      ''');
      await db.execute('''
        CREATE TABLE IF NOT EXISTS user_profile (
          key TEXT PRIMARY KEY,
          value TEXT NOT NULL
        )
      ''');
    }
    if (oldVersion < 4) {
      // 清空所有种子数据
      await db.delete('tasks');
      await db.delete('groups');
      await db.delete('messages');
      await db.delete('activities');
      await db.delete('user_profile');
    }
    if (oldVersion < 5) {
      await db.execute(
        "ALTER TABLE groups ADD COLUMN join_code TEXT NOT NULL DEFAULT ''",
      );
      await db.execute(
        "ALTER TABLE groups ADD COLUMN password_hash TEXT NOT NULL DEFAULT ''",
      );
      await db.execute(
        "ALTER TABLE groups ADD COLUMN max_members INTEGER NOT NULL DEFAULT 10",
      );
      await db.execute(
        "ALTER TABLE groups ADD COLUMN member_ids TEXT NOT NULL DEFAULT '[]'",
      );
      await db.execute(
        'ALTER TABLE groups ADD COLUMN is_owner INTEGER NOT NULL DEFAULT 1',
      );
    }
    if (oldVersion < 6) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS users (
          id TEXT PRIMARY KEY,
          email TEXT NOT NULL UNIQUE,
          password_hash TEXT NOT NULL,
          username TEXT NOT NULL,
          avatar_color INTEGER NOT NULL DEFAULT 4280391411,
          google_id TEXT,
          apple_id TEXT,
          created_at INTEGER NOT NULL
        )
      ''');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_tasks_group ON tasks(group_id)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_tasks_status ON tasks(status)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_tasks_due ON tasks(due_date)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_tasks_status_due ON tasks(status, due_date)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_messages_task ON messages(task_id)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_messages_group ON messages(group_id)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_activities_read ON activities(is_read)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_users_email ON users(email)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_users_apple ON users(apple_id)',
      );
    }
    if (oldVersion < 7) {
      await db.execute(
        "ALTER TABLE groups ADD COLUMN members_can_create INTEGER NOT NULL DEFAULT 0",
      );
    }
    if (oldVersion < 8) {
      await db.execute(
        "ALTER TABLE messages ADD COLUMN encrypted INTEGER NOT NULL DEFAULT 0",
      );
    }
    if (oldVersion < 9) {
      await db.execute(
        "ALTER TABLE groups ADD COLUMN creator_id TEXT NOT NULL DEFAULT ''",
      );
    }
    if (oldVersion < 10) {
      try {
        await db.execute("ALTER TABLE tasks ADD COLUMN updated_at INTEGER");
        await db.execute(
          "UPDATE tasks SET updated_at = created_at WHERE updated_at IS NULL",
        );
      } catch (_) {}
    }
    if (oldVersion < 11) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS expenses (
          id TEXT PRIMARY KEY,
          user_id TEXT NOT NULL DEFAULT '',
          amount REAL NOT NULL,
          currency TEXT NOT NULL DEFAULT 'CNY',
          category TEXT NOT NULL DEFAULT 'other',
          description TEXT NOT NULL DEFAULT '',
          expense_date INTEGER NOT NULL,
          is_asset INTEGER NOT NULL DEFAULT 0,
          asset_name TEXT,
          asset_value REAL,
          notes TEXT NOT NULL DEFAULT '',
          tags TEXT NOT NULL DEFAULT '[]',
          created_at INTEGER NOT NULL,
          updated_at INTEGER,
          synced INTEGER NOT NULL DEFAULT 0
        )
      ''');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_expenses_user ON expenses(user_id)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_expenses_date ON expenses(expense_date)',
      );
    }
    if (oldVersion < 12) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS journals (
          id TEXT PRIMARY KEY,
          user_id TEXT NOT NULL DEFAULT '',
          content TEXT NOT NULL DEFAULT '',
          journal_date INTEGER NOT NULL,
          created_at INTEGER NOT NULL,
          updated_at INTEGER,
          synced INTEGER NOT NULL DEFAULT 0
        )
      ''');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_journals_user ON journals(user_id)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_journals_date ON journals(journal_date)',
      );
    }
    if (oldVersion < 13) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS habits (
          id TEXT PRIMARY KEY,
          title TEXT NOT NULL,
          emoji TEXT NOT NULL DEFAULT '⭐',
          color_value INTEGER NOT NULL DEFAULT 6243782,
          type TEXT NOT NULL DEFAULT 'boolean',
          unit TEXT,
          is_archived INTEGER NOT NULL DEFAULT 0,
          sort_order INTEGER NOT NULL DEFAULT 0,
          time_slot TEXT NOT NULL DEFAULT 'anytime',
          repeat_type TEXT NOT NULL DEFAULT 'daily',
          notes TEXT,
          created_at INTEGER NOT NULL
        )
      ''');
      await db.execute('''
        CREATE TABLE IF NOT EXISTS habit_checkins (
          id TEXT PRIMARY KEY,
          habit_id TEXT NOT NULL,
          date INTEGER NOT NULL,
          is_completed INTEGER NOT NULL DEFAULT 1,
          quantity REAL,
          note TEXT,
          created_at INTEGER NOT NULL,
          UNIQUE(habit_id, date)
        )
      ''');
    }
    if (oldVersion < 14) {
      // Drop and recreate habits tables to fix missing columns
      await db.execute('DROP TABLE IF EXISTS habit_checkins');
      await db.execute('DROP TABLE IF EXISTS habits');
      await db.execute('''
        CREATE TABLE habits (
          id TEXT PRIMARY KEY,
          title TEXT NOT NULL,
          emoji TEXT NOT NULL DEFAULT '⭐',
          color_value INTEGER NOT NULL DEFAULT 6243782,
          type TEXT NOT NULL DEFAULT 'boolean',
          unit TEXT,
          target_qty REAL,
          deadline INTEGER,
          reminder_hour INTEGER,
          reminder_minute INTEGER,
          repeat_type TEXT NOT NULL DEFAULT 'daily',
          repeat_days TEXT,
          notes TEXT,
          time_slot TEXT NOT NULL DEFAULT 'anytime',
          sort_order INTEGER NOT NULL DEFAULT 0,
          created_at INTEGER NOT NULL,
          is_archived INTEGER NOT NULL DEFAULT 0
        )
      ''');
      await db.execute('''
        CREATE TABLE habit_checkins (
          id TEXT PRIMARY KEY,
          habit_id TEXT NOT NULL,
          date INTEGER NOT NULL,
          is_completed INTEGER NOT NULL DEFAULT 1,
          quantity REAL,
          photo_path TEXT,
          note TEXT,
          created_at INTEGER NOT NULL,
          UNIQUE(habit_id, date)
        )
      ''');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_habits_archived ON habits(is_archived)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_checkins_habit ON habit_checkins(habit_id)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_checkins_date ON habit_checkins(date)',
      );
    }
    if (oldVersion < 15) {
      try {
        await db.execute('ALTER TABLE journals ADD COLUMN mood TEXT');
      } catch (_) {}
      try {
        await db.execute(
          "ALTER TABLE journals ADD COLUMN attachments TEXT NOT NULL DEFAULT '[]'",
        );
      } catch (_) {}
    }
    if (oldVersion < 16) {
      // 将日记附件的旧绝对路径迁移为相对路径（journal_media/xxx），
      // 避免 iOS 容器 UUID 变化后图片/录音失效。
      try {
        await _migrateJournalAttachmentsToRelative(db);
      } catch (e) {
        debugPrint('[DB] migrate journal attachments to relative failed: $e');
      }
    }
    if (oldVersion < 17) {
      try {
        await db.execute(
          'ALTER TABLE journals ADD COLUMN is_favorite INTEGER NOT NULL DEFAULT 0',
        );
      } catch (_) {}
    }
    if (oldVersion < 18) {
      try {
        await db.execute('ALTER TABLE users ADD COLUMN apple_id TEXT');
      } catch (_) {}
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_users_apple ON users(apple_id)',
      );
    }
    if (oldVersion < 19) {
      try {
        await db.execute(
          "ALTER TABLE tasks ADD COLUMN user_id TEXT NOT NULL DEFAULT ''",
        );
      } catch (_) {}
      await db.execute('''
        UPDATE tasks
        SET user_id = CASE
          WHEN created_by IS NULL OR created_by = '' OR created_by = 'me'
            THEN 'anonymous'
          ELSE created_by
        END
        WHERE user_id = ''
      ''');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_tasks_user ON tasks(user_id)',
      );
    }
  }

  /// 把 journals.attachments 中仍是绝对路径的附件 path 改成相对路径。
  /// 相对路径（已迁移过或新存）保持不变。
  Future<void> _migrateJournalAttachmentsToRelative(Database db) async {
    final rows = await db.query('journals', columns: ['id', 'attachments']);
    for (final row in rows) {
      final raw = row['attachments'] as String?;
      if (raw == null || raw.isEmpty || raw == '[]') continue;
      List<dynamic>? decoded;
      try {
        decoded = jsonDecode(raw) as List<dynamic>?;
      } catch (_) {
        continue;
      }
      if (decoded == null) continue;

      var changed = false;
      for (final item in decoded) {
        if (item is! Map) continue;
        final path = item['path'];
        if (path is String && path.isNotEmpty && isAbsolute(path)) {
          final base = basename(path);
          item['path'] = join('journal_media', base);
          changed = true;
        }
      }
      if (changed) {
        await db.update(
          'journals',
          {'attachments': jsonEncode(decoded)},
          where: 'id = ?',
          whereArgs: [row['id']],
        );
      }
    }
  }

  // ─── Tasks ───────────────────────────────────────────────

  Future<String> _activeLocalUserId() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getString('session_user_id');
    return (userId == null || userId.isEmpty) ? 'anonymous' : userId;
  }

  (String, List<Object?>) _localUserWhere(
    String userId, {
    bool includeCreatedByMe = false,
  }) {
    if (userId == 'anonymous') {
      final legacyClause = includeCreatedByMe
          ? " OR user_id = 'me' OR created_by = 'me'"
          : '';
      return ("(user_id = ? OR user_id = ''$legacyClause)", [userId]);
    }
    return ('user_id = ?', [userId]);
  }

  Future<List<TaskModel>> getTasks({String? userId}) async {
    final database = await db;
    final effectiveUserId = userId ?? await _activeLocalUserId();
    final filter = _localUserWhere(effectiveUserId, includeCreatedByMe: true);
    final rows = await database.query(
      'tasks',
      where: filter.$1,
      whereArgs: filter.$2,
      orderBy: 'created_at DESC',
    );
    return rows.map(_rowToTask).toList();
  }

  /// Returns pending tasks that have a future due date.
  /// Used by the reminder poller to avoid loading all tasks every 30s.
  Future<List<TaskModel>> getPendingTasksWithReminders({String? userId}) async {
    final database = await db;
    final now = DateTime.now().millisecondsSinceEpoch;
    final effectiveUserId = userId ?? await _activeLocalUserId();
    final filter = _localUserWhere(effectiveUserId, includeCreatedByMe: true);
    final rows = await database.query(
      'tasks',
      where:
          "${filter.$1} AND status != 'done' AND due_date IS NOT NULL AND due_date > ?",
      whereArgs: [...filter.$2, now],
    );
    return rows.map(_rowToTask).toList();
  }

  Future<void> refreshLockScreenLiveActivity() async {
    try {
      final tasks = await getTasks();
      await LockScreenLiveActivityService.instance.syncTasks(tasks);
    } catch (error) {
      debugPrint('[DatabaseService] refresh live activity failed: $error');
    }
  }

  Future<void> insertTask(TaskModel task) async {
    final database = await db;
    var finalTask = task.userId.isEmpty
        ? task.copyWith(userId: await _activeLocalUserId())
        : task;
    if (task.dueDate == null) {
      final now = DateTime.now();
      finalTask = TaskModel(
        id: task.id,
        title: task.title,
        dueDate: DateTime(now.year, now.month, now.day),
        priority: task.priority,
        status: task.status,
        userId: finalTask.userId,
        createdBy: task.createdBy,
        assignedTo: task.assignedTo,
        groupId: task.groupId,
        groupName: task.groupName,
        groupColor: task.groupColor,
        groupInitial: task.groupInitial,
        showOnLockScreen: task.showOnLockScreen,
        createdAt: task.createdAt,
        messages: task.messages,
      );
    }
    await database.insert(
      'tasks',
      _taskToRow(finalTask),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    // Update group task_count
    if (finalTask.groupId != null) {
      await database.rawUpdate(
        'UPDATE groups SET task_count = task_count + 1 WHERE id = ?',
        [finalTask.groupId],
      );
    }
    unawaited(refreshLockScreenLiveActivity());
  }

  /// Insert a task received from the server.
  /// If the task already exists locally, preserve the local [status] field so
  /// that a completed-locally task is never reset back to pending by a server sync.
  Future<void> insertTaskFromServer(TaskModel task, {String? userId}) async {
    final database = await db;
    final effectiveUserId = userId ?? task.userId;
    var finalTask = effectiveUserId.isEmpty
        ? task.copyWith(userId: await _activeLocalUserId())
        : task.copyWith(userId: effectiveUserId);
    if (task.dueDate == null) {
      final now = DateTime.now();
      finalTask = TaskModel(
        id: task.id,
        title: task.title,
        dueDate: DateTime(now.year, now.month, now.day),
        priority: task.priority,
        status: task.status,
        userId: finalTask.userId,
        createdBy: task.createdBy,
        assignedTo: task.assignedTo,
        groupId: task.groupId,
        groupName: task.groupName,
        groupColor: task.groupColor,
        groupInitial: task.groupInitial,
        showOnLockScreen: task.showOnLockScreen,
        createdAt: task.createdAt,
        messages: task.messages,
      );
    }
    final existing = await database.query(
      'tasks',
      where: 'id = ?',
      whereArgs: [finalTask.id],
    );
    if (existing.isNotEmpty) {
      final localTask = _rowToTask(existing.first);
      // LWW-Element-Set CRDT 合并冲突保护：如果本地的更新时间晚于或等于服务器推送的，则抛弃服务器的旧覆盖
      if (!finalTask.updatedAt.isAfter(localTask.updatedAt)) {
        return;
      }
      // 否则，应用来自服务器的最新变更
      final row = _taskToRow(finalTask);
      await database.update(
        'tasks',
        row,
        where: 'id = ?',
        whereArgs: [finalTask.id],
      );
    } else {
      await database.insert(
        'tasks',
        _taskToRow(finalTask),
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      if (finalTask.groupId != null) {
        await database.rawUpdate(
          'UPDATE groups SET task_count = task_count + 1 WHERE id = ?',
          [finalTask.groupId],
        );
      }
    }
    unawaited(refreshLockScreenLiveActivity());
  }

  Future<void> updateTaskStatus(String id, TaskStatus status) async {
    final database = await db;
    final oldRows = await database.query(
      'tasks',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (oldRows.isEmpty) return;
    final old = oldRows.first;
    final wasDown = old['status'] == 'done';
    final nowDone = status == TaskStatus.done;
    final title = old['title'] as String? ?? 'Untitled';

    await database.update(
      'tasks',
      {
        'status': status.name,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [id],
    );

    // Keep group completed_count in sync
    final groupId = old['group_id'] as String?;
    if (groupId != null) {
      if (!wasDown && nowDone) {
        await database.rawUpdate(
          'UPDATE groups SET completed_count = completed_count + 1 WHERE id = ?',
          [groupId],
        );
      } else if (wasDown && !nowDone) {
        await database.rawUpdate(
          'UPDATE groups SET completed_count = MAX(0, completed_count - 1) WHERE id = ?',
          [groupId],
        );
      }
    }

    // Log activity
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!wasDown && nowDone) {
      final l10n = appL10n();
      await database.insert('activities', {
        'id': 'act_status_$now',
        'type': 'complete',
        'actor_name': l10n.you,
        'actor_color': AppColors.accent.value,
        'message': l10n.activityCompleted(l10n.you, title),
        'group_name': old['group_name'] as String?,
        'is_system': 1,
        'is_read': 0,
        'created_at': now,
      });
    } else if (wasDown && !nowDone) {
      final l10n = appL10n();
      await database.insert('activities', {
        'id': 'act_reopen_$now',
        'type': 'reopen',
        'actor_name': l10n.you,
        'actor_color': AppColors.accent.value,
        'message': l10n.activityReopened(l10n.you, title),
        'group_name': old['group_name'] as String?,
        'is_system': 1,
        'is_read': 0,
        'created_at': now,
      });
    }
    unawaited(refreshLockScreenLiveActivity());
  }

  Future<void> deleteTask(String id) async {
    final database = await db;
    await database.delete('tasks', where: 'id = ?', whereArgs: [id]);
    unawaited(refreshLockScreenLiveActivity());
  }

  // ─── Groups ──────────────────────────────────────────────

  /// Returns groups owned by [userId] or where [userId] is in member_ids.
  /// Passing null returns all groups (legacy / unauthenticated fallback).
  Future<List<Map<String, dynamic>>> getGroupRows({String? userId}) async {
    final database = await db;
    if (userId == null || userId == 'anonymous') {
      return database.query('groups', orderBy: 'created_at ASC');
    }
    return database.rawQuery(
      "SELECT * FROM groups WHERE creator_id = ? OR member_ids LIKE ? ORDER BY created_at ASC",
      [userId, '%"$userId"%'],
    );
  }

  Future<void> insertGroup(Map<String, dynamic> row) async {
    final database = await db;
    if ((row['join_code'] as String?)?.isEmpty ?? true) {
      row['join_code'] = genJoinCode();
    }
    await database.insert(
      'groups',
      row,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Insert a group obtained from the server after a successful join-by-code.
  Future<void> insertJoinedGroup(
    Map<String, dynamic> serverGroup, {
    required String currentUserId,
  }) async {
    final memberIds = List<String>.from(
      ((serverGroup['memberIds'] as List?)?.map((e) => e.toString()) ??
          [currentUserId]),
    );
    if (!memberIds.contains(currentUserId)) memberIds.add(currentUserId);
    final row = {
      'id': serverGroup['id'] as String,
      'name': serverGroup['name'] as String,
      'color': serverGroup['color'] as int? ?? 0xFF5E5CE6,
      'initial':
          serverGroup['initial'] as String? ??
          (serverGroup['name'] as String)[0].toUpperCase(),
      'task_count': 0,
      'completed_count': 0,
      'created_at': DateTime.now().millisecondsSinceEpoch,
      'join_code': (serverGroup['joinCode'] as String? ?? '').toUpperCase(),
      'password_hash': serverGroup['passwordHash'] as String? ?? '',
      'max_members': serverGroup['maxMembers'] as int? ?? 10,
      'member_ids': jsonEncode(memberIds),
      'is_owner': (serverGroup['ownerId'] as String?) == currentUserId ? 1 : 0,
      'members_can_create': serverGroup['membersCanCreate'] == true ? 1 : 0,
      'creator_id': serverGroup['ownerId'] as String? ?? '',
    };
    await insertGroup(row);
  }

  String genJoinCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = DateTime.now().millisecondsSinceEpoch % 100000;
    return '${r.toString().padLeft(5, '0')}-${List.generate(3, (_) => chars[DateTime.now().microsecond % chars.length]).join()}';
  }

  /// Try joining a group by code + password locally. Returns error message or null on success.
  /// [currentUserId] must be the caller's actual logged-in user ID.
  Future<String?> joinGroup(
    String joinCode,
    String password, {
    required String currentUserId,
  }) async {
    final database = await db;
    final rows = await database.query(
      'groups',
      where: 'join_code = ?',
      whereArgs: [joinCode.trim().toUpperCase()],
    );
    if (rows.isEmpty) return appL10n().groupNotFound;

    final group = rows.first;
    final pwHash = group['password_hash'] as String;

    if (pwHash.isNotEmpty) {
      if (password.trim().isEmpty) return appL10n().groupRequiresPassword;
      if (hashPassword(password.trim()) != pwHash) {
        return appL10n().incorrectPassword;
      }
    }

    final memberIds = List<String>.from(
      (jsonDecode(group['member_ids'] as String) as List).map(
        (e) => e.toString(),
      ),
    );
    final maxMembers = group['max_members'] as int;
    if (memberIds.length >= maxMembers) {
      return appL10n().groupFull(maxMembers);
    }

    if (memberIds.contains(currentUserId)) return null; // already a member

    memberIds.add(currentUserId);
    await database.update(
      'groups',
      {'member_ids': jsonEncode(memberIds)},
      where: 'id = ?',
      whereArgs: [group['id']],
    );

    // Create join activity
    final now = DateTime.now().millisecondsSinceEpoch;
    final l10n = appL10n();
    await database.insert('activities', {
      'id': 'act_join_$now',
      'type': 'join',
      'actor_name': l10n.you,
      'actor_color': AppColors.accent.value,
      'message': l10n.activityJoinedGroup(l10n.you, group['name'] as String),
      'group_name': group['name'] as String?,
      'is_system': 1,
      'is_read': 0,
      'created_at': now,
    });

    return null; // success
  }

  Future<void> updateGroupPermission(String groupId, bool allow) async {
    final database = await db;
    await database.update(
      'groups',
      {'members_can_create': allow ? 1 : 0},
      where: 'id = ?',
      whereArgs: [groupId],
    );
  }

  Future<void> leaveGroup(String groupId) async {
    final database = await db;
    final rows = await database.query(
      'groups',
      where: 'id = ?',
      whereArgs: [groupId],
    );
    if (rows.isEmpty) return;

    final group = rows.first;
    // Remove the row entirely so it disappears from the user's list.
    await database.delete('groups', where: 'id = ?', whereArgs: [groupId]);

    final now = DateTime.now().millisecondsSinceEpoch;
    final l10nLeave = appL10n();
    await database.insert('activities', {
      'id': 'act_leave_$now',
      'type': 'leave',
      'actor_name': l10nLeave.you,
      'actor_color': AppColors.accent.value,
      'message': l10nLeave.activityLeftGroup(
        l10nLeave.you,
        group['name'] as String,
      ),
      'group_name': group['name'] as String?,
      'is_system': 1,
      'is_read': 0,
      'created_at': now,
    });
  }

  /// Remove all groups from the local cache (called on logout).
  Future<void> clearAllGroups() async {
    final database = await db;
    await database.delete('groups');
  }

  String hashPassword(String password) {
    var hash = 5381;
    for (var i = 0; i < password.length; i++) {
      hash = ((hash << 5) + hash) ^ password.codeUnitAt(i);
    }
    return hash.toRadixString(16);
  }

  bool verifyPassword(String password, String storedHash) {
    return hashPassword(password) == storedHash;
  }

  // ─── Users ────────────────────────────────────────────────

  Future<UserModel> createUser(
    String email,
    String password,
    String username, {
    String? googleId,
    String? appleId,
  }) async {
    final database = await db;
    final id = googleId != null
        ? 'g_${googleId.substring(0, googleId.length.clamp(0, 16))}'
        : appleId != null
        ? 'a_${appleId.substring(0, appleId.length.clamp(0, 16))}'
        : 'u_${DateTime.now().millisecondsSinceEpoch}';
    final now = DateTime.now().millisecondsSinceEpoch;
    final avatarColors = [
      AppColors.accent.value,
      AppColors.accentRed.value,
      AppColors.accentOrange.value,
      AppColors.accentGreen.value,
      AppColors.accentBlue.value,
      AppColors.accentPurple.value,
    ];
    final color = avatarColors[id.hashCode.abs() % avatarColors.length];
    await database.insert('users', {
      'id': id,
      'email': email.trim().toLowerCase(),
      'password_hash': hashPassword(password),
      'username': username.trim(),
      'avatar_color': color,
      'google_id': googleId,
      'apple_id': appleId,
      'created_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await database.insert('user_profile', {
      'key': 'name_$id',
      'value': username.trim(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await database.insert('user_profile', {
      'key': 'email_$id',
      'value': email.trim(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return (await getUser(id))!;
  }

  /// Upsert a user row received from the server (avoids duplicate-key errors on cross-device login).
  Future<UserModel> upsertUser({
    required String id,
    required String email,
    required String passwordHash,
    required String username,
    required int avatarColor,
    String? googleId,
    String? appleId,
  }) async {
    final database = await db;
    final now = DateTime.now().millisecondsSinceEpoch;
    await database.insert('users', {
      'id': id,
      'email': email.trim().toLowerCase(),
      'password_hash': passwordHash,
      'username': username.trim(),
      'avatar_color': avatarColor,
      'google_id': googleId,
      'apple_id': appleId,
      'created_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await database.insert('user_profile', {
      'key': 'name_$id',
      'value': username.trim(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await database.insert('user_profile', {
      'key': 'email_$id',
      'value': email.trim(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    return (await getUser(id))!;
  }

  Future<UserModel?> getUser(String id) async {
    final database = await db;
    final rows = await database.query(
      'users',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (rows.isEmpty) return null;
    return _rowToUser(rows.first);
  }

  Future<UserModel?> getUserByEmail(String email) async {
    final database = await db;
    final rows = await database.query(
      'users',
      where: 'email = ?',
      whereArgs: [email.trim().toLowerCase()],
    );
    if (rows.isEmpty) return null;
    return _rowToUser(rows.first);
  }

  Future<String> getUserPasswordHash(String id) async {
    final database = await db;
    final rows = await database.query(
      'users',
      columns: ['password_hash'],
      where: 'id = ?',
      whereArgs: [id],
    );
    return (rows.first['password_hash'] as String?) ?? '';
  }

  Future<void> updateUser(
    String id, {
    String? username,
    int? avatarColor,
  }) async {
    final database = await db;
    final updates = <String, dynamic>{};
    if (username != null) updates['username'] = username;
    if (avatarColor != null) updates['avatar_color'] = avatarColor;
    if (updates.isNotEmpty) {
      await database.update('users', updates, where: 'id = ?', whereArgs: [id]);
    }
    if (username != null) {
      await database.insert('user_profile', {
        'key': 'name_$id',
        'value': username,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  UserModel _rowToUser(Map<String, dynamic> r) => UserModel(
    id: r['id'] as String,
    email: r['email'] as String,
    username: r['username'] as String,
    avatarColor: Color(r['avatar_color'] as int),
    googleId: r['google_id'] as String?,
    appleId: r['apple_id'] as String?,
  );

  // ─── Activities ──────────────────────────────────────────

  Future<List<Map<String, dynamic>>> getActivities() async {
    final database = await db;
    return database.query('activities', orderBy: 'created_at DESC');
  }

  Future<int> getUnreadActivityCount() async {
    final database = await db;
    final result = await database.rawQuery(
      "SELECT COUNT(*) as cnt FROM activities WHERE is_read = 0",
    );
    return (result.first['cnt'] as int?) ?? 0;
  }

  Future<void> insertActivity(Map<String, dynamic> row) async {
    final database = await db;
    await database.insert(
      'activities',
      row,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> markAllActivitiesRead() async {
    final database = await db;
    await database.update('activities', {'is_read': 1});
  }

  Future<void> markActivityRead(String id) async {
    final database = await db;
    await database.update(
      'activities',
      {'is_read': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ─── User Profile ─────────────────────────────────────────

  Future<Map<String, String>> getUserProfile() async {
    final database = await db;
    final rows = await database.query('user_profile');
    return {for (final r in rows) r['key'] as String: r['value'] as String};
  }

  Future<void> setProfileValue(String key, String value) async {
    final database = await db;
    await database.insert('user_profile', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<Map<String, int>> getProfileStats() async {
    final database = await db;
    final completedResult = await database.rawQuery(
      'SELECT COUNT(*) as cnt FROM tasks WHERE status = ?',
      ['done'],
    );
    final groupsResult = await database.rawQuery(
      'SELECT COUNT(*) as cnt FROM groups',
    );
    final completed = (completedResult.first['cnt'] as int?) ?? 0;
    final groups = (groupsResult.first['cnt'] as int?) ?? 0;
    return {'completed': completed, 'groups': groups};
  }

  // ─── Messages ────────────────────────────────────────────

  Future<List<MessageModel>> getTaskMessages(String taskId) async {
    final rows = await getTaskMessageRows(taskId);
    return rows.map(_rowToMessage).toList();
  }

  Future<List<Map<String, dynamic>>> getTaskMessageRows(String taskId) async {
    final database = await db;
    return database.query(
      'messages',
      where: 'task_id = ?',
      whereArgs: [taskId],
      orderBy: 'created_at ASC',
    );
  }

  Future<List<MessageModel>> getGroupMessages(String groupId) async {
    final database = await db;
    final rows = await database.query(
      'messages',
      where: 'group_id = ?',
      whereArgs: [groupId],
      orderBy: 'created_at ASC',
    );
    return rows.map(_rowToMessage).toList();
  }

  Future<void> insertMessage(
    MessageModel msg, {
    String? taskId,
    String? groupId,
  }) async {
    final database = await db;
    await database.insert('messages', {
      'id': msg.id,
      'task_id': taskId,
      'group_id': groupId,
      'text': msg.text,
      'sender_id': msg.senderId,
      'sender_name': msg.senderName,
      'sender_color': msg.senderColor.value,
      'is_me': msg.isMe ? 1 : 0,
      'encrypted': 1,
      'created_at': msg.createdAt.millisecondsSinceEpoch,
    });
  }

  // ─── Converters ──────────────────────────────────────────

  TaskModel _rowToTask(Map<String, dynamic> r) {
    return TaskModel(
      id: r['id'] as String,
      title: r['title'] as String,
      dueDate: r['due_date'] != null
          ? DateTime.fromMillisecondsSinceEpoch(r['due_date'] as int)
          : null,
      priority: TaskPriority.values.firstWhere(
        (p) => p.name == (r['priority'] as String),
        orElse: () => TaskPriority.medium,
      ),
      status: TaskStatus.values.firstWhere(
        (s) => s.name == (r['status'] as String),
        orElse: () => TaskStatus.pending,
      ),
      userId: r['user_id'] as String? ?? '',
      createdBy: r['created_by'] as String? ?? 'me',
      assignedTo: r['assigned_to'] as String?,
      groupId: r['group_id'] as String?,
      groupName: r['group_name'] as String?,
      groupColor: r['group_color'] != null
          ? Color(r['group_color'] as int)
          : AppColors.accent,
      groupInitial: r['group_initial'] as String? ?? 'P',
      showOnLockScreen: (r['show_on_lock_screen'] as int? ?? 1) == 1,
      createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
      updatedAt: r['updated_at'] != null
          ? DateTime.fromMillisecondsSinceEpoch(r['updated_at'] as int)
          : DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
    );
  }

  Map<String, dynamic> _taskToRow(TaskModel t) => {
    'id': t.id,
    'title': t.title,
    'due_date': t.dueDate?.millisecondsSinceEpoch,
    'priority': t.priority.name,
    'status': t.status.name,
    'user_id': t.userId.isNotEmpty ? t.userId : t.createdBy,
    'created_by': t.createdBy,
    'assigned_to': t.assignedTo,
    'group_id': t.groupId,
    'group_name': t.groupName,
    'group_color': t.groupColor.value,
    'group_initial': t.groupInitial,
    'show_on_lock_screen': t.showOnLockScreen ? 1 : 0,
    'created_at': t.createdAt.millisecondsSinceEpoch,
    'updated_at': t.updatedAt.millisecondsSinceEpoch,
  };

  MessageModel _rowToMessage(Map<String, dynamic> r) => MessageModel(
    id: r['id'] as String,
    text: r['text'] as String,
    senderId: r['sender_id'] as String,
    senderName: r['sender_name'] as String,
    senderColor: Color(r['sender_color'] as int),
    isMe: (r['is_me'] as int) == 1,
    createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
  );

  // ─── Expenses ──────────────────────────────────────────────

  Future<List<ExpenseModel>> getExpenses({String? userId}) async {
    final database = await db;
    final effectiveUserId = userId ?? await _activeLocalUserId();
    final filter = _localUserWhere(effectiveUserId);
    final rows = await database.query(
      'expenses',
      where: filter.$1,
      whereArgs: filter.$2,
      orderBy: 'expense_date DESC',
    );
    return rows.map(_rowToExpense).toList();
  }

  Future<List<ExpenseModel>> getUnsyncedExpenses({String? userId}) async {
    final database = await db;
    final effectiveUserId = userId ?? await _activeLocalUserId();
    final filter = _localUserWhere(effectiveUserId);
    final rows = await database.query(
      'expenses',
      where: '${filter.$1} AND synced = 0',
      whereArgs: filter.$2,
      orderBy: 'expense_date DESC',
    );
    return rows.map(_rowToExpense).toList();
  }

  Future<void> insertExpense(ExpenseModel expense) async {
    debugPrint(
      '[DB] insertExpense called: id=${expense.id}, amount=${expense.amount}',
    );
    final database = await db;
    final row = _expenseToRow(expense);
    if ((row['user_id'] as String).isEmpty) {
      row['user_id'] = await _activeLocalUserId();
    }
    await database.insert(
      'expenses',
      row,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    debugPrint('[DB] insertExpense done: id=${expense.id}');
  }

  Future<void> updateExpense(ExpenseModel expense) async {
    final database = await db;
    final row = _expenseToRow(expense);
    if ((row['user_id'] as String).isEmpty) {
      row['user_id'] = await _activeLocalUserId();
    }
    await database.update(
      'expenses',
      row,
      where: 'id = ?',
      whereArgs: [expense.id],
    );
  }

  Future<void> deleteExpense(String id) async {
    final database = await db;
    await database.delete('expenses', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> markExpenseSynced(String id) async {
    final database = await db;
    await database.update(
      'expenses',
      {'synced': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  ExpenseModel _rowToExpense(Map<String, dynamic> r) {
    final tagsRaw = r['tags'] as String? ?? '[]';
    List<String> tags;
    try {
      tags = List<String>.from(
        (jsonDecode(tagsRaw) as List).map((e) => e.toString()),
      );
    } catch (_) {
      tags = [];
    }

    return ExpenseModel(
      id: r['id'] as String,
      userId: r['user_id'] as String? ?? '',
      amount: (r['amount'] as num).toDouble(),
      currency: r['currency'] as String? ?? 'CNY',
      category: r['category'] as String? ?? 'other',
      description: r['description'] as String? ?? '',
      expenseDate: DateTime.fromMillisecondsSinceEpoch(
        r['expense_date'] as int,
      ),
      isAsset: (r['is_asset'] as int? ?? 0) == 1,
      assetName: r['asset_name'] as String?,
      assetValue: r['asset_value'] as double?,
      notes: r['notes'] as String? ?? '',
      tags: tags,
      createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
      updatedAt: r['updated_at'] != null
          ? DateTime.fromMillisecondsSinceEpoch(r['updated_at'] as int)
          : null,
    );
  }

  Map<String, dynamic> _expenseToRow(ExpenseModel e) => {
    'id': e.id,
    'user_id': e.userId,
    'amount': e.amount,
    'currency': e.currency,
    'category': e.category,
    'description': e.description,
    'expense_date': e.expenseDate.millisecondsSinceEpoch,
    'is_asset': e.isAsset ? 1 : 0,
    'asset_name': e.assetName,
    'asset_value': e.assetValue,
    'notes': e.notes,
    'tags': jsonEncode(e.tags),
    'created_at': e.createdAt.millisecondsSinceEpoch,
    'updated_at': e.updatedAt?.millisecondsSinceEpoch,
    'synced': 0,
  };

  // ─── Journals ────────────────────────────────────────────────

  Future<List<JournalModel>> getJournals({String? userId}) async {
    final database = await db;
    final effectiveUserId = userId ?? await _activeLocalUserId();
    final filter = _localUserWhere(effectiveUserId);
    final rows = await database.query(
      'journals',
      where: filter.$1,
      whereArgs: filter.$2,
      orderBy: 'journal_date DESC, created_at DESC',
    );
    return rows.map(_rowToJournal).toList();
  }

  Future<List<JournalModel>> getJournalsByDate(
    DateTime date, {
    String? userId,
  }) async {
    final database = await db;
    final startOfDay = DateTime(date.year, date.month, date.day);
    final endOfDay = startOfDay.add(const Duration(days: 1));
    final effectiveUserId = userId ?? await _activeLocalUserId();
    final filter = _localUserWhere(effectiveUserId);
    final rows = await database.query(
      'journals',
      where: '${filter.$1} AND journal_date >= ? AND journal_date < ?',
      whereArgs: [
        ...filter.$2,
        startOfDay.millisecondsSinceEpoch,
        endOfDay.millisecondsSinceEpoch,
      ],
      orderBy: 'created_at DESC',
    );
    return rows.map(_rowToJournal).toList();
  }

  Future<void> insertJournal(JournalModel journal) async {
    debugPrint('[DB] insertJournal: id=${journal.id}');
    final database = await db;
    final row = _journalToRow(journal);
    if ((row['user_id'] as String).isEmpty) {
      row['user_id'] = await _activeLocalUserId();
    }
    await database.insert(
      'journals',
      row,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> updateJournal(JournalModel journal) async {
    final database = await db;
    final row = _journalToRow(journal);
    if ((row['user_id'] as String).isEmpty) {
      row['user_id'] = await _activeLocalUserId();
    }
    await database.update(
      'journals',
      row,
      where: 'id = ?',
      whereArgs: [journal.id],
    );
  }

  Future<void> deleteJournal(String id) async {
    final database = await db;
    await database.delete('journals', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> markJournalSynced(String id) async {
    final database = await db;
    await database.update(
      'journals',
      {'synced': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  JournalModel _rowToJournal(Map<String, dynamic> r) {
    return JournalModel(
      id: r['id'] as String,
      userId: r['user_id'] as String? ?? '',
      content: r['content'] as String? ?? '',
      mood: r['mood'] as String?,
      attachments: JournalAttachment.listFromJson(r['attachments'] as String?),
      isFavorite: (r['is_favorite'] as int? ?? 0) != 0,
      journalDate: DateTime.fromMillisecondsSinceEpoch(
        r['journal_date'] as int,
      ),
      createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
      updatedAt: r['updated_at'] != null
          ? DateTime.fromMillisecondsSinceEpoch(r['updated_at'] as int)
          : null,
    );
  }

  Map<String, dynamic> _journalToRow(JournalModel j) => {
    'id': j.id,
    'user_id': j.userId,
    'content': j.content,
    'mood': j.mood,
    'attachments': JournalAttachment.listToJson(j.attachments),
    'journal_date': j.journalDate.millisecondsSinceEpoch,
    'is_favorite': j.isFavorite ? 1 : 0,
    'created_at': j.createdAt.millisecondsSinceEpoch,
    'updated_at': j.updatedAt?.millisecondsSinceEpoch,
    'synced': 0,
  };

  // ─── Habits ──────────────────────────────────────────────────

  Future<List<HabitModel>> getHabits({bool includeArchived = false}) async {
    final database = await db;
    final rows = await database.query(
      'habits',
      where: includeArchived ? null : 'is_archived = 0',
      orderBy: 'sort_order ASC, created_at ASC',
    );
    return rows.map((r) => HabitModel.fromMap(r)).toList();
  }

  Future<void> insertHabit(HabitModel habit) async {
    final database = await db;
    await database.insert(
      'habits',
      habit.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> updateHabit(HabitModel habit) async {
    final database = await db;
    await database.update(
      'habits',
      habit.toMap(),
      where: 'id = ?',
      whereArgs: [habit.id],
    );
  }

  Future<void> deleteHabit(String id) async {
    final database = await db;
    await database.delete('habits', where: 'id = ?', whereArgs: [id]);
    await database.delete(
      'habit_checkins',
      where: 'habit_id = ?',
      whereArgs: [id],
    );
  }

  Future<void> archiveHabit(String id) async {
    final database = await db;
    await database.update(
      'habits',
      {'is_archived': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ─── Habit Check-ins ─────────────────────────────────────────

  Future<HabitCheckIn?> getCheckIn(String habitId, DateTime date) async {
    final database = await db;
    final d = DateTime(date.year, date.month, date.day);
    final rows = await database.query(
      'habit_checkins',
      where: 'habit_id = ? AND date = ?',
      whereArgs: [habitId, d.millisecondsSinceEpoch],
    );
    if (rows.isEmpty) return null;
    return HabitCheckIn.fromMap(rows.first);
  }

  Future<List<HabitCheckIn>> getCheckInsForDate(DateTime date) async {
    final database = await db;
    final d = DateTime(date.year, date.month, date.day);
    final rows = await database.query(
      'habit_checkins',
      where: 'date = ? AND is_completed = 1',
      whereArgs: [d.millisecondsSinceEpoch],
    );
    return rows.map((r) => HabitCheckIn.fromMap(r)).toList();
  }

  Future<List<HabitCheckIn>> getCheckInsInDateRange(
    DateTime start,
    DateTime end,
  ) async {
    final database = await db;
    final s = DateTime(
      start.year,
      start.month,
      start.day,
    ).millisecondsSinceEpoch;
    final e = DateTime(end.year, end.month, end.day).millisecondsSinceEpoch;
    final rows = await database.query(
      'habit_checkins',
      where: 'date >= ? AND date <= ? AND is_completed = 1',
      whereArgs: [s, e],
    );
    return rows.map((r) => HabitCheckIn.fromMap(r)).toList();
  }

  Future<List<HabitCheckIn>> getCheckInsForHabit(
    String habitId, {
    DateTime? from,
    DateTime? to,
  }) async {
    final database = await db;
    String? where;
    List<dynamic>? whereArgs;
    if (from != null && to != null) {
      final fromMs = DateTime(
        from.year,
        from.month,
        from.day,
      ).millisecondsSinceEpoch;
      final toMs = DateTime(to.year, to.month, to.day).millisecondsSinceEpoch;
      where = 'habit_id = ? AND date >= ? AND date <= ?';
      whereArgs = [habitId, fromMs, toMs];
    } else {
      where = 'habit_id = ?';
      whereArgs = [habitId];
    }
    final rows = await database.query(
      'habit_checkins',
      where: where,
      whereArgs: whereArgs,
      orderBy: 'date DESC',
    );
    return rows.map((r) => HabitCheckIn.fromMap(r)).toList();
  }

  Future<Map<String, HabitCheckIn>> getCheckInsMapForDate(DateTime date) async {
    final checkins = await getCheckInsForDate(date);
    return {for (final c in checkins) c.habitId: c};
  }

  Future<void> upsertCheckIn(HabitCheckIn checkIn) async {
    final database = await db;
    await database.insert(
      'habit_checkins',
      checkIn.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteCheckIn(String habitId, DateTime date) async {
    final database = await db;
    final d = DateTime(date.year, date.month, date.day);
    await database.delete(
      'habit_checkins',
      where: 'habit_id = ? AND date = ?',
      whereArgs: [habitId, d.millisecondsSinceEpoch],
    );
  }

  /// Returns streak count (consecutive completed days up to and including [date]).
  Future<int> getHabitStreak(String habitId, DateTime date) async {
    final database = await db;
    final rows = await database.query(
      'habit_checkins',
      where: 'habit_id = ? AND is_completed = 1',
      whereArgs: [habitId],
      orderBy: 'date DESC',
    );
    if (rows.isEmpty) return 0;
    final dates = rows
        .map((r) => DateTime.fromMillisecondsSinceEpoch(r['date'] as int))
        .map((d) => DateTime(d.year, d.month, d.day))
        .toList();
    final today = DateTime(date.year, date.month, date.day);
    final yesterday = today.subtract(const Duration(days: 1));

    final dateSet = dates.toSet();
    if (!dateSet.contains(today) && !dateSet.contains(yesterday)) {
      return 0;
    }

    int streak = 0;
    DateTime check = dateSet.contains(today) ? today : yesterday;

    while (dateSet.contains(check)) {
      streak++;
      check = check.subtract(const Duration(days: 1));
    }
    return streak;
  }

  /// Returns a map of date-string -> completed for heatmap visualization.
  Future<Map<String, bool>> getHabitHeatmap(
    String habitId, {
    int daysBack = 365,
  }) async {
    final database = await db;
    final from = DateTime.now().subtract(Duration(days: daysBack));
    final fromMs = DateTime(
      from.year,
      from.month,
      from.day,
    ).millisecondsSinceEpoch;
    final rows = await database.query(
      'habit_checkins',
      where: 'habit_id = ? AND date >= ?',
      whereArgs: [habitId, fromMs],
    );
    final map = <String, bool>{};
    for (final r in rows) {
      final d = DateTime.fromMillisecondsSinceEpoch(r['date'] as int);
      final key =
          '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      map[key] = (r['is_completed'] as int? ?? 1) == 1;
    }
    return map;
  }
}
