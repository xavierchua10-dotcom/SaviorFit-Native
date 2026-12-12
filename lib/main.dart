import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'ex_lib.dart';
import 'ex_pic.dart';
import 'login_screen.dart';
import 'templates_screen.dart';
import 'shell.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: const FirebaseOptions(
      apiKey: 'AIzaSyA5zTxIK6Yn81BZ03_rlUUgWjGBkbtL2Wo',
      appId: '1:978680753798:web:13fdbdb6b4bd3dbc72ab07',
      messagingSenderId: '978680753798',
      projectId: 'iron-ledge',
      storageBucket: 'iron-ledge.firebasestorage.app',
      authDomain: 'iron-ledge.firebaseapp.com',
    ),
  );
  try {
    await ExPic.load();
    await ExLib.load();
    await Templates.load();
  } catch (_) {}
  runApp(const SaviorFitApp());
}

class SaviorFitApp extends StatelessWidget {
  const SaviorFitApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'SaviorFit',
        theme: ThemeData(
          brightness: Brightness.dark,
          fontFamily: 'Inter',
          scaffoldBackgroundColor: bg,
          colorScheme: const ColorScheme.dark(primary: gold),
        ),
        home: StreamBuilder<User?>(
          stream: FirebaseAuth.instance.authStateChanges(),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const Scaffold(body: Center(child: CircularProgressIndicator(color: gold)));
            }
            final user = snap.data;
            return user == null ? const LoginScreen() : HomeShell(user: user);
          },
        ),
      );
}
