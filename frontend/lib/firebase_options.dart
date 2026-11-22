import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Default [FirebaseOptions] for use with your Firebase apps.
/// Updated for project: hand-656a7
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.windows:
        return windows;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyCkHwZRoXdgRNqd6TY3IW1URPV8k_GTdBY',
    appId: '1:721692433516:web:c497caf1b26fe496764c49',
    messagingSenderId: '721692433516',
    projectId: 'hand-656a7',
    authDomain: 'hand-656a7.firebaseapp.com',
    storageBucket: 'hand-656a7.firebasestorage.app',
    measurementId: 'G-EWFXWX7J9G',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyCkHwZRoXdgRNqd6TY3IW1URPV8k_GTdBY',
    appId: '1:721692433516:android:c497caf1b26fe496764c49',
    messagingSenderId: '721692433516',
    projectId: 'hand-656a7',
    storageBucket: 'hand-656a7.firebasestorage.app',
  );

  static const FirebaseOptions windows = FirebaseOptions(
    apiKey: 'AIzaSyCkHwZRoXdgRNqd6TY3IW1URPV8k_GTdBY',
    appId: '1:721692433516:web:c497caf1b26fe496764c49',
    messagingSenderId: '721692433516',
    projectId: 'hand-656a7',
    authDomain: 'hand-656a7.firebaseapp.com',
    storageBucket: 'hand-656a7.firebasestorage.app',
    measurementId: 'G-EWFXWX7J9G',
  );
}
