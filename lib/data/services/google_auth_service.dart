import 'dart:developer' as developer;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../../firebase_options.dart';

/// Google Sign-In service wrapping Firebase Auth.
/// Call [signIn] to trigger the OAuth flow, then exchange the
/// Firebase ID token with the backend via [SessionService.loginWithGoogleToken].
class GoogleAuthService {
  GoogleAuthService._();
  static final GoogleAuthService instance = GoogleAuthService._();

  final GoogleSignIn _gso = GoogleSignIn(
    scopes: ['email', 'profile'],
    clientId: _iosClientId,
  );

  static final String? _iosClientId = DefaultFirebaseOptions.ios.iosClientId;

  GoogleSignInAccount? _currentAccount;
  GoogleSignInAccount? get currentAccount => _currentAccount;

  /// Returns true if a Google account is already signed in.
  bool get isSignedIn => _currentAccount != null;

  /// Silently re-signs in using a cached account (if any).
  /// Returns the Firebase ID token on success, null on failure.
  Future<String?> silentSignIn() async {
    try {
      _currentAccount = await _gso.signInSilently();
      if (_currentAccount == null) return null;
      return _getIdToken();
    } catch (e, stackTrace) {
      developer.log(
        'Google silent sign-in failed',
        error: e,
        stackTrace: stackTrace,
      );
      _currentAccount = null;
      return null;
    }
  }

  /// Triggers the interactive Google sign-in flow.
  /// Returns user info on success, null when the user cancels.
  Future<GoogleSignInResult?> signIn() async {
    try {
      if (_iosClientId == null || _iosClientId!.isEmpty) {
        throw StateError('Google sign-in is missing the iOS client ID');
      }

      // Clear any stale native/Firebase state before presenting the iOS OAuth UI.
      await FirebaseAuth.instance.signOut();
      await _gso.signOut();
      _currentAccount = null;

      _currentAccount = await _gso.signIn();
      if (_currentAccount == null) return null;
      developer.log(
        'Google account selected: ${_currentAccount!.email}',
        name: 'GoogleAuthService',
      );
      final idToken = await _getIdToken();
      if (idToken == null) {
        await signOut();
        throw Exception('Google sign-in did not return a Firebase ID token');
      }
      final user = FirebaseAuth.instance.currentUser;
      return GoogleSignInResult(
        idToken: idToken,
        googleId: user?.uid ?? _currentAccount!.id,
        email: _currentAccount!.email,
        name:
            _currentAccount!.displayName ??
            _currentAccount!.email.split('@').first,
        photoUrl: _currentAccount!.photoUrl,
      );
    } catch (e, stackTrace) {
      developer.log('Google sign-in failed', error: e, stackTrace: stackTrace);
      _currentAccount = null;
      try {
        await FirebaseAuth.instance.signOut();
      } catch (_) {}
      throw Exception(_friendlyErrorMessage(e));
    }
  }

  Future<String?> _getIdToken() async {
    final auth = FirebaseAuth.instance;
    final googleAuth = await _currentAccount?.authentication;
    if (googleAuth == null) return null;
    final googleIdToken = googleAuth.idToken;
    if (googleIdToken == null || googleIdToken.isEmpty) return null;

    final credential = GoogleAuthProvider.credential(
      idToken: googleIdToken,
      accessToken: googleAuth.accessToken,
    );

    final userCredential = await auth.signInWithCredential(credential);
    developer.log(
      'Firebase Google credential accepted: ${userCredential.user?.uid}',
      name: 'GoogleAuthService',
    );
    return userCredential.user?.getIdToken();
  }

  /// Signs out from both Google and Firebase.
  Future<void> signOut() async {
    try {
      await _gso.signOut();
      await FirebaseAuth.instance.signOut();
      _currentAccount = null;
    } catch (e, stackTrace) {
      developer.log('Google sign-out failed', error: e, stackTrace: stackTrace);
      _currentAccount = null;
    }
  }

  String _friendlyErrorMessage(Object error) {
    if (error is FirebaseAuthException) {
      switch (error.code) {
        case 'operation-not-allowed':
          return 'Firebase 还没有开启 Google 登录，请在 Firebase Authentication 里启用 Google。';
        case 'internal-error':
          final message = error.message ?? '';
          final lower = message.toLowerCase();
          if (lower.contains('configuration_not_found') ||
              lower.contains('configuration not found')) {
            return 'Firebase Authentication 还没启用，请在 Firebase 控制台进入 Authentication，点击开始使用，并启用 Google 登录。';
          }
          if (lower.contains('api key') ||
              lower.contains('app not authorized')) {
            return 'Firebase 登录配置不匹配，请确认当前 iOS App 的 Bundle ID、GoogleService-Info.plist 和 Firebase Authentication 属于同一个项目。';
          }
          return 'Firebase 登录失败：internal-error'
              '${message.isEmpty ? '' : '，$message'}';
        case 'invalid-credential':
        case 'invalid-id-token':
          return 'Google 登录凭证无效，请确认 iOS Client ID 和 Web Client ID 属于同一个 Firebase 项目。';
        case 'network-request-failed':
          return 'Google 登录失败，请检查网络后重试。';
        case 'account-exists-with-different-credential':
          return '这个邮箱已经用其他登录方式注册，请先用原方式登录后再绑定 Google。';
      }
      final message = error.message;
      return 'Firebase 登录失败：${error.code}'
          '${message == null || message.isEmpty ? '' : '，$message'}';
    }

    if (error is PlatformException) {
      final text = '${error.code} ${error.message} ${error.details}';
      final lower = text.toLowerCase();
      if (lower.contains('access_denied') ||
          lower.contains('403') ||
          lower.contains('not been verified') ||
          lower.contains('not completed the google verification') ||
          lower.contains('doesn\'t have access') ||
          lower.contains('test user')) {
        return '这个 Google 账号还不是 OAuth 测试用户，请先在 Google Cloud 的 OAuth 权限请求页面添加。';
      }
      if (lower.contains('invalid_client') ||
          lower.contains('client_id') ||
          lower.contains('bundle') ||
          lower.contains('url schemes') ||
          lower.contains('reversed_client_id') ||
          lower.contains('redirect_uri')) {
        return 'Google 登录的 iOS Client ID 与当前 Bundle ID 不匹配，请检查 OAuth 客户端配置。';
      }
      if (lower.contains('network') || lower.contains('timed out')) {
        return 'Google 登录失败，请检查网络后重试。';
      }
      if (lower.contains('cancel')) {
        return 'Google 登录已取消。';
      }
      return 'Google 授权失败：${error.code}'
          '${error.message == null ? '' : '，${error.message}'}';
    }

    final text = error.toString();
    if (text.contains('URL schemes') ||
        text.contains('REVERSED_CLIENT_ID') ||
        text.contains('clientID') ||
        text.contains('iOS client ID')) {
      return 'Google 登录的 iOS 配置不完整，请更新 Firebase iOS 配置后重试。';
    }
    if (text.contains('network_error') || text.contains('Network')) {
      return 'Google 登录失败，请检查网络后重试。';
    }
    return 'Google 登录失败，请稍后重试。';
  }

  /// Returns the display name of the currently signed-in Google account.
  String? get displayName => _currentAccount?.displayName;

  /// Returns the email of the currently signed-in Google account.
  String? get email => _currentAccount?.email;

  /// Returns the photo URL of the currently signed-in Google account.
  String? get photoUrl => _currentAccount?.photoUrl;
}

/// Result of a successful Google sign-in, containing the Firebase ID token
/// and parsed user fields needed by the backend.
class GoogleSignInResult {
  final String idToken;
  final String googleId;
  final String email;
  final String name;
  final String? photoUrl;

  GoogleSignInResult({
    required this.idToken,
    required this.googleId,
    required this.email,
    required this.name,
    this.photoUrl,
  });
}
