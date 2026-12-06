import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        return web;
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyBgUBOcZCCzQBoyqsKaSZAedaJr9865b3M',
    appId: '1:848915406614:web:497c62f026e3fc3af4fa37',
    messagingSenderId: '848915406614',
    projectId: 'jobcardapp-95884-fd7f5',
    authDomain: 'jobcardapp-95884-fd7f5.firebaseapp.com',
    storageBucket: 'jobcardapp-95884-fd7f5.firebasestorage.app',
    measurementId: 'G-18MVG97EC1',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBgUBOcZCCzQBoyqsKaSZAedaJr9865b3M',
    appId: '1:848915406614:web:497c62f026e3fc3af4fa37',
    messagingSenderId: '848915406614',
    projectId: 'jobcardapp-95884-fd7f5',
    storageBucket: 'jobcardapp-95884-fd7f5.firebasestorage.app',
  );
}
