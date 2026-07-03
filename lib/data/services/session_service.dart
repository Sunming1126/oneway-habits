import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/locale/app_localizations_lookup.dart';
import '../models/user_model.dart';
import 'apple_auth_service.dart';
import 'database_service.dart';
import 'cloud_service.dart';
import 'google_auth_service.dart';
import 'quota_service.dart';
import 'subscription_manager.dart';

class SessionService {
  SessionService._();
  static final SessionService instance = SessionService._();

  UserModel? _currentUser;

  UserModel? get currentUser => _currentUser;
  bool get isLoggedIn => _currentUser != null;
  String get currentUserId => _currentUser?.id ?? 'anonymous';

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getString('session_user_id');
    if (userId != null) {
      _currentUser = await DatabaseService.instance.getUser(userId);
      if (_currentUser == null) {
        // Stored user ID no longer exists in DB — remove stale entry.
        await prefs.remove('session_user_id');
      }
    }
  }

  Future<UserModel> register(
    String email,
    String password,
    String username, {
    String inviteCode = '888999',
    String? emailCode,
  }) async {
    final db = DatabaseService.instance;
    final passwordHash = db.hashPassword(password);
    final effectiveInviteCode = inviteCode.trim().isEmpty
        ? '888999'
        : inviteCode.trim();

    // Try server first so the account is available on all devices.
    final cloud = CloudService.instance;
    if (cloud.isConfigured) {
      // Pre-compute an ID so the server and local DB stay in sync.
      final tentativeId = 'u_${DateTime.now().millisecondsSinceEpoch}';
      final avatarColors = [
        0xFF5E5CE6,
        0xFFFF453A,
        0xFFFF9F0A,
        0xFF30D158,
        0xFF0A84FF,
        0xFFBF5AF2,
      ];
      final avatarColor =
          avatarColors[tentativeId.hashCode.abs() % avatarColors.length];
      final serverUser = await cloud.registerUser(
        userId: tentativeId,
        email: email,
        passwordHash: passwordHash,
        username: username,
        avatarColor: avatarColor,
        inviteCode: effectiveInviteCode,
        emailCode: emailCode,
      );
      if (serverUser != null) {
        final user = await _syncServerUser(serverUser);
        return _activateSession(user);
      }
      if (emailCode != null && emailCode.trim().isNotEmpty) {
        throw Exception(appL10n().emailVerificationUnavailable);
      }
      // Server returned 409 (email taken) – let the exception propagate.
    }

    // Offline fallback: register locally only.
    final existing = await db.getUserByEmail(email);
    if (existing != null) throw Exception(appL10n().emailAlreadyRegistered);
    final user = await db.createUser(email, password, username);
    return _activateSession(user);
  }

  Future<UserModel> login(String email, String password) async {
    final db = DatabaseService.instance;
    final passwordHash = db.hashPassword(password);
    Exception? cloudAuthError;

    // Try server first so cross-device login works.
    final cloud = CloudService.instance;
    if (cloud.isConfigured) {
      try {
        final serverUser = await cloud.loginUser(email, passwordHash);
        if (serverUser != null) {
          // Sync user data locally (handles first login on a new device).
          final user = await db.upsertUser(
            id: serverUser['id'] as String,
            email: serverUser['email'] as String,
            passwordHash: serverUser['passwordHash'] as String,
            username: serverUser['username'] as String,
            avatarColor: (serverUser['avatarColor'] as num).toInt(),
            googleId: serverUser['googleId'] as String?,
            appleId: serverUser['appleId'] as String?,
          );
          return _activateSession(user);
        }
      } catch (e) {
        cloudAuthError = e is Exception ? e : Exception(e.toString());
      }
    }

    final localUser = await _loginLocal(email, password);
    if (localUser != null) return localUser;
    if (cloudAuthError != null) throw cloudAuthError;
    throw Exception(appL10n().accountNotFound);
  }

  Future<UserModel?> _loginLocal(String email, String password) async {
    final db = DatabaseService.instance;
    final user = await db.getUserByEmail(email);
    if (user == null) return null;
    final storedHash = await db.getUserPasswordHash(user.id);
    final isGoogleOnlyAccount =
        user.googleId != null &&
        (storedHash.isEmpty || storedHash == db.hashPassword(''));
    final isAppleOnlyAccount =
        user.appleId != null &&
        (storedHash.isEmpty || storedHash == db.hashPassword(''));
    if (isGoogleOnlyAccount) {
      throw Exception(appL10n().googleOnlyAccount);
    }
    if (isAppleOnlyAccount) {
      throw Exception(appL10n().appleOnlyAccount);
    }
    if (!db.verifyPassword(password, storedHash)) {
      throw Exception(appL10n().incorrectLoginPassword);
    }
    return _activateSession(user);
  }

  Future<EmailCodeSendResult> sendEmailCode(
    String email, {
    required String purpose,
  }) async {
    final cloud = CloudService.instance;
    if (!cloud.isConfigured) {
      throw Exception(appL10n().emailVerificationUnavailable);
    }
    final result = await cloud.sendEmailCode(email: email, purpose: purpose);
    if (result == null) {
      throw Exception(appL10n().emailVerificationUnavailable);
    }
    return result;
  }

  Future<UserModel> loginWithEmailCode(String email, String code) async {
    final cloud = CloudService.instance;
    if (!cloud.isConfigured) {
      throw Exception(appL10n().emailVerificationUnavailable);
    }
    final serverUser = await cloud.loginWithEmailCode(email: email, code: code);
    if (serverUser == null) {
      throw Exception(appL10n().emailVerificationUnavailable);
    }
    final user = await _syncServerUser(serverUser);
    return _activateSession(user);
  }

  Future<UserModel> resetPassword(
    String email,
    String code,
    String newPassword,
  ) async {
    final cloud = CloudService.instance;
    if (!cloud.isConfigured) {
      throw Exception(appL10n().emailVerificationUnavailable);
    }
    final passwordHash = DatabaseService.instance.hashPassword(newPassword);
    final serverUser = await cloud.resetPassword(
      email: email,
      code: code,
      newPasswordHash: passwordHash,
    );
    if (serverUser == null) {
      throw Exception(appL10n().emailVerificationUnavailable);
    }
    final user = await _syncServerUser(serverUser);
    return _activateSession(user);
  }

  Future<UserModel> _syncServerUser(Map<String, dynamic> serverUser) {
    return DatabaseService.instance.upsertUser(
      id: serverUser['id'] as String,
      email: serverUser['email'] as String,
      passwordHash: (serverUser['passwordHash'] as String?) ?? '',
      username: serverUser['username'] as String,
      avatarColor: (serverUser['avatarColor'] as num?)?.toInt() ?? 0xFF5E5CE6,
      googleId: serverUser['googleId'] as String?,
      appleId: serverUser['appleId'] as String?,
    );
  }

  Future<void> logout() async {
    await GoogleAuthService.instance.signOut();
    await AppleAuthService.instance.signOut();
    _currentUser = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('session_user_id');
    await QuotaService.instance.resetForSignedOut();
    // Clear locally cached groups so the next user starts with a clean slate.
    await DatabaseService.instance.clearAllGroups();
  }

  /// Google 登录：触发 Google OAuth 流程，将 Google 用户信息同步到服务器和本地数据库。
  /// 返回登录后的 UserModel；失败抛出 Exception。
  Future<UserModel> loginWithGoogle() async {
    final googleResult = await GoogleAuthService.instance.signIn();
    if (googleResult == null) {
      throw Exception(appL10n().googleSignInCancelled);
    }

    final cloud = CloudService.instance;
    Map<String, dynamic>? serverUser;
    if (cloud.isConfigured) {
      serverUser = await cloud.loginWithGoogle(
        googleId: googleResult.googleId,
        email: googleResult.email,
        name: googleResult.name,
        photo: googleResult.photoUrl,
      );
    }

    if (serverUser != null) {
      final user = await DatabaseService.instance.upsertUser(
        id: serverUser['id'] as String,
        email: serverUser['email'] as String,
        passwordHash: (serverUser['passwordHash'] as String?) ?? '',
        username: serverUser['username'] as String,
        avatarColor: (serverUser['avatarColor'] as num?)?.toInt() ?? 0xFF5E5CE6,
        googleId: serverUser['googleId'] as String?,
        appleId: serverUser['appleId'] as String?,
      );
      return _activateSession(user);
    }

    // 云端不可用：本地也找不到（无网络 + 首次 Google 登录）
    // 创建一个本地账号先顶着，等网络恢复再同步
    final db = DatabaseService.instance;
    final existing = await db.getUserByEmail(googleResult.email);
    if (existing != null) {
      // 已存在本地账号，绑定 googleId
      final updated = await db.upsertUser(
        id: existing.id,
        email: existing.email,
        passwordHash: await db.getUserPasswordHash(existing.id),
        username: googleResult.name,
        avatarColor: existing.avatarColor.toARGB32(),
        googleId: googleResult.googleId,
        appleId: existing.appleId,
      );
      return _activateSession(updated);
    }
    final newUser = await db.createUser(
      googleResult.email,
      '', // 无密码
      googleResult.name,
      googleId: googleResult.googleId,
    );
    return _activateSession(newUser);
  }

  /// Apple 登录：触发 Apple OAuth 流程，将 Firebase Apple 用户同步到服务器和本地数据库。
  Future<UserModel> loginWithApple() async {
    final appleResult = await AppleAuthService.instance.signIn();
    if (appleResult == null) {
      throw Exception(appL10n().appleSignInCancelled);
    }

    final cloud = CloudService.instance;
    Map<String, dynamic>? serverUser;
    if (cloud.isConfigured) {
      serverUser = await cloud.loginWithApple(
        appleId: appleResult.appleId,
        email: appleResult.email,
        name: appleResult.name,
      );
    }

    if (serverUser != null) {
      final user = await DatabaseService.instance.upsertUser(
        id: serverUser['id'] as String,
        email: serverUser['email'] as String,
        passwordHash: (serverUser['passwordHash'] as String?) ?? '',
        username: serverUser['username'] as String,
        avatarColor: (serverUser['avatarColor'] as num?)?.toInt() ?? 0xFF5E5CE6,
        googleId: serverUser['googleId'] as String?,
        appleId: (serverUser['appleId'] as String?) ?? appleResult.appleId,
      );
      return _activateSession(user);
    }

    final db = DatabaseService.instance;
    final existing = await db.getUserByEmail(appleResult.email);
    if (existing != null) {
      final updated = await db.upsertUser(
        id: existing.id,
        email: existing.email,
        passwordHash: await db.getUserPasswordHash(existing.id),
        username: appleResult.name,
        avatarColor: existing.avatarColor.toARGB32(),
        googleId: existing.googleId,
        appleId: appleResult.appleId,
      );
      return _activateSession(updated);
    }

    final newUser = await db.createUser(
      appleResult.email,
      '',
      appleResult.name,
      appleId: appleResult.appleId,
    );
    return _activateSession(newUser);
  }

  /// 退出 Google 登录（同时退出 Google 账号和 Firebase）。
  Future<void> logoutGoogle() async {
    await logout();
  }

  Future<void> updateProfile({String? username, int? avatarColor}) async {
    if (_currentUser == null) return;
    final db = DatabaseService.instance;
    await db.updateUser(
      _currentUser!.id,
      username: username,
      avatarColor: avatarColor,
    );
    _currentUser = await db.getUser(_currentUser!.id);
  }

  Future<void> _saveSession(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('session_user_id', userId);
  }

  Future<UserModel> _activateSession(UserModel user) async {
    _currentUser = user;
    await _saveSession(user.id);
    await QuotaService.instance.refreshForCurrentUser();
    // Silently restore Apple purchases so a returning subscriber is
    // recognised automatically without a manual "restore" button.
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      unawaited(SubscriptionManager.instance.restorePurchases(silent: true));
    }
    return user;
  }

  String encryptMessage(String text, String groupId) {
    final key = _deriveKey(groupId);
    final codes = utf8.encode(text);
    final encrypted = List<int>.generate(
      codes.length,
      (i) => codes[i] ^ key[i % key.length],
    );
    return base64.encode(encrypted);
  }

  String decryptMessage(String base64text, String groupId) {
    try {
      final encrypted = base64.decode(base64text);
      final key = _deriveKey(groupId);
      final decrypted = List<int>.generate(
        encrypted.length,
        (i) => encrypted[i] ^ key[i % key.length],
      );
      return utf8.decode(decrypted);
    } catch (_) {
      // 旧版未加密消息或解码失败，返回原文
      return base64text;
    }
  }

  bool isEncrypted(String text) {
    try {
      base64.decode(text);
      return true;
    } catch (_) {
      return false;
    }
  }

  List<int> _deriveKey(String seed) {
    var hash = 5381;
    for (var i = 0; i < seed.length; i++) {
      hash = ((hash << 5) + hash) ^ seed.codeUnitAt(i);
    }
    // Generate 32-byte key from hash
    final key = <int>[];
    var h = hash;
    for (var i = 0; i < 32; i++) {
      key.add(((h >> ((i % 4) * 8)) & 0xFF) + i);
      h = h * 1103515245 + 12345;
    }
    return key;
  }
}
