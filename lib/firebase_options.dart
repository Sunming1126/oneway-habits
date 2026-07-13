// File generated from local Firebase config files.
// ignore_for_file: type=lint

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError(
        'DefaultFirebaseOptions have not been configured for web.',
      );
    }

    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
      case TargetPlatform.linux:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for this platform.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBxXGHA4TISvmcs-WHAlPJO1niZHdKf_Lo',
    appId: '1:262388467758:android:ac218a120d2e20712ef7bf',
    messagingSenderId: '262388467758',
    projectId: 'chatbill-2a4b0',
    storageBucket: 'chatbill-2a4b0.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyCyKyHtLKihUrgiNT1dAeHIc1YFtmS1xfM',
    appId: '1:437380061416:ios:0f167910ff06c2de9b515d',
    messagingSenderId: '437380061416',
    projectId: 'onesay-habits',
    storageBucket: 'onesay-habits.firebasestorage.app',
    // iOS Google Sign-In 必需：来自新 Firebase 项目 onesay-habits 的 iOS OAuth Client ID。
    iosClientId:
        '437380061416-ctnaskurfo9imuet5h4eush3ohiqbm0t.apps.googleusercontent.com',
    iosBundleId: 'com.caoyuming.onesayhabits',
  );
}
