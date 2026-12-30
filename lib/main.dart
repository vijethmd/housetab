import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'data/app_state.dart';
import 'data/money.dart';
import 'firebase_options.dart';
import 'ui/auth_screen.dart';
import 'ui/shell.dart';
import 'ui/theme.dart';
import 'ui/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await connectToDatabase();
  runApp(
    HouseTabApp(
      state: AppState(
        auth: FirebaseAuth.instance,
        db: FirebaseFirestore.instance,
        defaultCurrency: currencyForLocale(PlatformDispatcher.instance.locale.toString()),
      ),
    ),
  );
}

/// Connects to your Firebase project, or to the test database on this computer
/// when there isn't one yet or the app is run with `--dart-define=LOCAL=true`.
Future<void> connectToDatabase() async {
  const local = bool.fromEnvironment('LOCAL');
  final isAndroid = defaultTargetPlatform == TargetPlatform.android;
  final cloud = isAndroid ? CloudDatabase.android : CloudDatabase.ios;
  if (cloud != null && !local) {
    await Firebase.initializeApp(options: cloud);
    return;
  }
  await Firebase.initializeApp(
    options: FirebaseOptions(
      apiKey: 'local-only',
      appId: '1:1234567890:${isAndroid ? 'android' : 'ios'}:0000000000000000',
      messagingSenderId: '1234567890',
      projectId: 'demo-housetab',
    ),
  );
  // 10.0.2.2 is how the Android emulator reaches the computer it runs on.
  final host = isAndroid ? '10.0.2.2' : 'localhost';
  await FirebaseAuth.instance.useAuthEmulator(host, 9099);
  FirebaseFirestore.instance.useFirestoreEmulator(host, 8088);
}

class HouseTabApp extends StatelessWidget {
  const HouseTabApp({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) => AppScope(
    state: state,
    child: MaterialApp(
      title: 'HouseTab',
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: messengerKey,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      // Very large text would push figures off narrow screens.
      builder: (context, child) => MediaQuery.withClampedTextScaling(maxScaleFactor: 1.5, child: child!),
      home: const _Gate(),
    ),
  );
}

/// Sends people to sign in, or straight to their expenses.
class _Gate extends StatelessWidget {
  const _Gate();

  @override
  Widget build(BuildContext context) => switch (AppScope.of(context).status) {
    SessionStatus.loading => ColoredBox(color: context.colors.night),
    SessionStatus.signedOut => const AuthScreen(),
    // A new key per person, so nothing carries over when someone else signs in.
    SessionStatus.ready => Shell(key: ValueKey(AppScope.of(context).uid)),
  };
}
