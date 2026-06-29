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
    apiKey: 'AIzaSyDx--XNz5rmwlsmREnT4M9wyiiuOMxEZII',
    appId: '1:767105169260:ios:6c6dd8a400511e52b1e549',
    messagingSenderId: '767105169260',
    projectId: 'onesay-f76e0',
    storageBucket: 'onesay-f76e0.firebasestorage.app',
    iosClientId:
        '767105169260-0dbsmeha6gpjkphfn6mk6fqftj1akt6c.apps.googleusercontent.com',
    iosBundleId: 'com.caoyuming.onesayapp',
  );
}
