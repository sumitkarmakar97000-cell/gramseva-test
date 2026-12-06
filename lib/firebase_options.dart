import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;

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
    apiKey: 'AIzaSyCrEYJvN_I7dnMXrHuWYhEYFkY4z1bcLB0',
    appId: '1:223162156713:android:8eaf77b8fa8318377f0bb8',
    messagingSenderId: '223162156713',
    projectId: 'jobcardapp-95884',
    storageBucket: 'jobcardapp-95884.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyCrEYJvN_I7dnMXrHuWYhEYFkY4z1bcLB0',
    appId: '1:223162156713:android:8eaf77b8fa8318377f0bb8',
    messagingSenderId: '223162156713',
    projectId: 'jobcardapp-95884',
    storageBucket: 'jobcardapp-95884.firebasestorage.app',
  );
}
