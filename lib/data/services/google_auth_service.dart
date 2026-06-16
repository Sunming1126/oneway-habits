import 'dart:developer' as developer;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Google Sign-In service wrapping Firebase Auth.
/// Call [signIn] to trigger the OAuth flow, then exchange the
/// Firebase ID token with the backend via [SessionService.loginWithGoogleToken].
class GoogleAuthService {
  GoogleAuthService._();
  static final GoogleAuthService instance = GoogleAuthService._();

  /// OAuth 2.0 Web Client ID from google-services.json (client_type: 3).
  /// This is required to obtain a Firebase ID token.
  static const String _webClientId =
      '262388467758-0gjninr472iqgc9kbnu71nh0k9orbcfd.apps.googleusercontent.com';

  final GoogleSignIn _gso = GoogleSignIn(
    scopes: ['email', 'profile'],
    serverClientId: _webClientId,
  );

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
    } catch (e) {
      developer.log('Google silent sign-in failed: $e');
      return null;
    }
  }

  /// Triggers the interactive Google sign-in flow.
  /// Returns a map with idToken and user info on success; null on failure.
  Future<GoogleSignInResult?> signIn() async {
    try {
      _currentAccount = await _gso.signIn();
      if (_currentAccount == null) return null;
      final idToken = await _getIdToken();
      if (idToken == null) return null;
      final user = FirebaseAuth.instance.currentUser;
      return GoogleSignInResult(
        idToken: idToken,
        googleId: user?.uid ?? _currentAccount!.id,
        email: _currentAccount!.email,
        name: _currentAccount!.displayName ?? _currentAccount!.email.split('@').first,
        photoUrl: _currentAccount!.photoUrl,
      );
    } catch (e) {
      developer.log('Google sign-in failed: $e');
      return null;
    }
  }

  Future<String?> _getIdToken() async {
    final auth = FirebaseAuth.instance;
    final googleAuth = await _currentAccount?.authentication;
    if (googleAuth == null) return null;

    final credential = GoogleAuthProvider.credential(
      idToken: googleAuth.idToken,
      accessToken: googleAuth.accessToken,
    );

    final userCredential = await auth.signInWithCredential(credential);
    return userCredential.user?.getIdToken();
  }

  /// Signs out from both Google and Firebase.
  Future<void> signOut() async {
    try {
      await _gso.signOut();
      await FirebaseAuth.instance.signOut();
      _currentAccount = null;
    } catch (e) {
      developer.log('Google sign-out failed: $e');
    }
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
