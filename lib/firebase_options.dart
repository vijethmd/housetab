import 'package:firebase_core/firebase_core.dart';

/// Your Firebase project's settings, written by `node tool/setup_firebase.mjs`.
/// These identify the project and are safe to publish. What keeps the data
/// private is firestore.rules.
class CloudDatabase {
  static FirebaseOptions? get android => const FirebaseOptions(
    apiKey: 'AIzaSyDXG2ucI34YMEO2zafc1LpwR5VopSgouU0',
    appId: '1:561360462624:android:23669439c4455d1d752d45',
    messagingSenderId: '561360462624',
    projectId: 'housetab-83b926',
  );

  static FirebaseOptions? get ios => const FirebaseOptions(
    apiKey: 'AIzaSyDFbVhYktys4_otnQvcXZbl6X79RI3HWxc',
    appId: '1:561360462624:ios:f556178c76ea7b7a752d45',
    messagingSenderId: '561360462624',
    projectId: 'housetab-83b926',
    iosBundleId: 'com.housetab.app',
  );

  static FirebaseOptions? get web => const FirebaseOptions(
    apiKey: 'AIzaSyAiGK3gQyN0VQR1nJ_A2lqcVP7cRAgB5mA',
    appId: '1:561360462624:web:2444ec430b6a5323752d45',
    messagingSenderId: '561360462624',
    projectId: 'housetab-83b926',
    authDomain: 'housetab-83b926.firebaseapp.com',
  );

  /// Where the website is. Invites link to it.
  static String? get website => 'https://housetab.web.app';
}
