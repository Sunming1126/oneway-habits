import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

/// Apple Sign-In service wrapping the native Apple OAuth flow and Firebase Auth.
class AppleAuthService {
  AppleAuthService._();
  static final AppleAuthService instance = AppleAuthService._();

  Future<AppleSignInResult?> signIn() async {
    try {
      final available = await SignInWithApple.isAvailable();
      if (!available) {
        throw StateError('Sign in with Apple is not available on this device');
      }

      await FirebaseAuth.instance.signOut();

      final rawNonce = _generateNonce();
      final hashedNonce = _sha256(rawNonce);
      final appleCredential = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
        nonce: hashedNonce,
      );

      final identityToken = appleCredential.identityToken;
      if (identityToken == null || identityToken.isEmpty) {
        throw StateError('Apple sign-in did not return an identity token');
      }

      final oauthCredential = AppleAuthProvider.credentialWithIDToken(
        identityToken,
        rawNonce,
        AppleFullPersonName(
          givenName: appleCredential.givenName,
          familyName: appleCredential.familyName,
        ),
      );
      final userCredential = await FirebaseAuth.instance.signInWithCredential(
        oauthCredential,
      );
      final user = userCredential.user;
      final appleId = user?.uid ?? appleCredential.userIdentifier;
      if (appleId == null || appleId.isEmpty) {
        throw StateError('Apple sign-in did not return a stable user ID');
      }

      final email =
          user?.email ??
          appleCredential.email ??
          'apple_${appleId.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').take(16)}@privaterelay.appleid.com';
      final name = _displayName(appleCredential, user?.displayName, email);
      if ((user?.displayName == null || user!.displayName!.isEmpty) &&
          name.isNotEmpty) {
        try {
          await user?.updateDisplayName(name);
        } catch (_) {}
      }

      developer.log(
        'Firebase Apple credential accepted: ${user?.uid}',
        name: 'AppleAuthService',
      );
      return AppleSignInResult(
        appleId: appleId,
        email: email,
        name: name,
        idToken: await user?.getIdToken(),
      );
    } catch (e, stackTrace) {
      developer.log('Apple sign-in failed', error: e, stackTrace: stackTrace);
      try {
        await FirebaseAuth.instance.signOut();
      } catch (_) {}
      throw Exception(_friendlyErrorMessage(e));
    }
  }

  Future<void> signOut() async {
    try {
      await FirebaseAuth.instance.signOut();
    } catch (e, stackTrace) {
      developer.log('Apple sign-out failed', error: e, stackTrace: stackTrace);
    }
  }

  String _displayName(
    AuthorizationCredentialAppleID credential,
    String? firebaseName,
    String email,
  ) {
    final parts = [
      credential.givenName,
      credential.familyName,
    ].whereType<String>().map((s) => s.trim()).where((s) => s.isNotEmpty);
    final fullName = parts.join(' ');
    if (fullName.isNotEmpty) return fullName;
    if (firebaseName != null && firebaseName.trim().isNotEmpty) {
      return firebaseName.trim();
    }
    final prefix = email.split('@').first.trim();
    return prefix.isNotEmpty ? prefix : 'Apple User';
  }

  String _generateNonce([int length = 32]) {
    const charset =
        '0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._';
    final random = Random.secure();
    return List.generate(
      length,
      (_) => charset[random.nextInt(charset.length)],
    ).join();
  }

  String _sha256(String input) {
    final bytes = utf8.encode(input);
    final digest = sha256.convert(bytes);
    return digest.toString();
  }

  String _friendlyErrorMessage(Object error) {
    if (error is SignInWithAppleAuthorizationException) {
      final lower = error.toString().toLowerCase();
      if (lower.contains('canceled') || lower.contains('cancelled')) {
        return 'Apple 登录已取消。';
      }
      return 'Apple 授权失败：${error.code.name}';
    }

    if (error is FirebaseAuthException) {
      switch (error.code) {
        case 'operation-not-allowed':
          return 'Firebase 还没有开启 Apple 登录，请在 Firebase Authentication 里启用 Apple。';
        case 'missing-or-invalid-nonce':
          return 'Apple 登录 nonce 校验失败，请重新点击 Apple 登录再试一次。如果仍失败，说明 Apple 返回的 token 和 Firebase 收到的 nonce 不匹配。';
        case 'invalid-credential':
        case 'invalid-id-token':
          final message = error.message;
          return 'Apple 登录凭证无效：${error.code}'
              '${message == null || message.isEmpty ? '' : '，$message'}。请确认 Apple Developer、Firebase Apple 登录和 Bundle ID 都是 com.caoyuming.onesayapp。';
        case 'network-request-failed':
          return 'Apple 登录失败，请检查网络后重试。';
        case 'account-exists-with-different-credential':
          return '这个邮箱已经用其他登录方式注册，请先用原方式登录后再绑定 Apple。';
      }
      final message = error.message;
      return 'Firebase Apple 登录失败：${error.code}'
          '${message == null || message.isEmpty ? '' : '，$message'}';
    }

    if (error is PlatformException) {
      final lower = '${error.code} ${error.message} ${error.details}'
          .toLowerCase();
      if (lower.contains('cancel')) return 'Apple 登录已取消。';
      if (lower.contains('not available') || lower.contains('unsupported')) {
        return '当前设备暂不支持 Apple 登录，请确认设备已登录 iCloud 且系统支持“通过 Apple 登录”。';
      }
      return 'Apple 授权失败：${error.code}'
          '${error.message == null ? '' : '，${error.message}'}';
    }

    final text = error.toString().toLowerCase();
    if (text.contains('not available')) {
      return '当前设备暂不支持 Apple 登录，请确认设备已登录 iCloud 且系统支持“通过 Apple 登录”。';
    }
    return 'Apple 登录失败，请稍后重试。';
  }
}

class AppleSignInResult {
  final String appleId;
  final String email;
  final String name;
  final String? idToken;

  const AppleSignInResult({
    required this.appleId,
    required this.email,
    required this.name,
    this.idToken,
  });
}

extension on String {
  String take(int maxLength) {
    if (length <= maxLength) return this;
    return substring(0, maxLength);
  }
}
