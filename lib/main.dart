import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'content.dart';
import 'ex_lib.dart';
import 'ex_pic.dart';
import 'fit_scale.dart';
import 'local_notif.dart';
import 'reminder.dart';
import 'login_screen.dart';
import 'templates_screen.dart';
import 'season.dart';
import 'shell.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: const FirebaseOptions(
      apiKey: 'AIzaSyA5zTxIK6Yn81BZ03_rlUUgWjGBkbtL2Wo',
      appId: '1:978680753798:android:2bf6bf93008cf32a72ab07',
      messagingSenderId: '978680753798',
      projectId: 'iron-ledge',
      storageBucket: 'iron-ledge.firebasestorage.app',
      authDomain: 'iron-ledge.firebaseapp.com',
    ),
  );
  try {
    FirebaseFirestore.instance.settings = const Settings(persistenceEnabled: true, cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED);
  } catch (_) {}
  try {
    await LocalNotif.init();
  } catch (_) {}
  try {
    await ExPic.load();
    await ExLib.load();
    await Templates.load();
    await ThemeCtl.load();
    await SeasonCtl.load();
    await Content.load();
  } catch (_) {}
  runApp(const SaviorFitApp());
}

class SaviorFitApp extends StatelessWidget {
  const SaviorFitApp({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([ThemeCtl.mode, SeasonCtl.mode]),
        builder: (context, _) {
          final mode = ThemeCtl.mode.value;
          Pal.light = ThemeCtl.resolve(mode, WidgetsBinding.instance.platformDispatcher.platformBrightness);
          Pal.xmas = false;
          final b = Pal.light ? Brightness.light : Brightness.dark;
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            title: 'SaviorFit',
            builder: (context, child) => FitScale(child: child ?? const SizedBox.shrink()),
            theme: ThemeData(
              brightness: b,
              fontFamily: 'Inter',
              scaffoldBackgroundColor: bg,
              canvasColor: panel,
              cardColor: panel,
              dialogTheme: DialogThemeData(backgroundColor: panel),
              iconTheme: IconThemeData(color: txt),
              // small messages float above the tab bar instead of covering it
              snackBarTheme: SnackBarThemeData(
                behavior: SnackBarBehavior.floating,
                backgroundColor: Pal.light ? const Color(0xFF2A2F38) : const Color(0xFFE9E6DF),
                contentTextStyle: TextStyle(fontFamily: 'Inter', fontSize: 15, fontWeight: FontWeight.w500, color: Pal.light ? const Color(0xFFF5F1E7) : const Color(0xFF1C1E23)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                insetPadding: const EdgeInsets.fromLTRB(20, 0, 20, 92),
              ),
              colorScheme: Pal.light ? const ColorScheme.light(primary: gold) : const ColorScheme.dark(primary: gold),
            ),
            home: StreamBuilder<User?>(
              stream: FirebaseAuth.instance.authStateChanges(),
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Scaffold(body: Center(child: CircularProgressIndicator(color: gold)));
                }
                final user = snap.data;
                if (user == null) {
                  Reminder.cancel();
                  return LoginScreen();
                }
                // a different account gets a fresh screen, never the previous account's data
                return HomeShell(key: ValueKey(user.uid), user: user);
              },
            ),
          );
        },
      );
}
