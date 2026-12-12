import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'history_screen.dart';
import 'insight_screen.dart';
import 'log_screen.dart';
import 'models.dart';
import 'profile_screen.dart';
import 'progress_screen.dart';
import 'theme.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.user});
  final User user;
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late Future<UserData> future = loadUserData(widget.user.uid, widget.user.email ?? '');
  int tab = 0;

  void reload() => setState(() => future = loadUserData(widget.user.uid, widget.user.email ?? ''));

  static const _tabs = [
    ['LOG', Icons.fitness_center],
    ['HISTORY', Icons.view_list_rounded],
    ['INSIGHT', Icons.hexagon_outlined],
    ['PROGRESS', Icons.bar_chart_rounded],
    ['PROFILE', Icons.person_rounded],
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: FutureBuilder<UserData>(
        future: future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator(color: gold));
          }
          if (snap.hasError) {
            return SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text('Could not load your data.', style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Text('${snap.error}', style: const TextStyle(color: dim, fontSize: 12), textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: reload, child: const Text('Try again')),
                    TextButton(onPressed: () => FirebaseAuth.instance.signOut(), child: const Text('Sign out')),
                  ]),
                ),
              ),
            );
          }
          final data = snap.data!;
          return Stack(children: [
            SafeArea(
              bottom: false,
              child: IndexedStack(index: tab, children: [
                LogScreen(data: data, onReload: reload),
                HistoryScreen(data: data),
                InsightScreen(data: data),
                ProgressScreen(data: data),
                ProfileScreen(data: data, onReload: reload),
              ]),
            ),
            // fade so content does not collide with the floating tab bar
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: IgnorePointer(
                child: Container(
                  height: 120,
                  decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [bg, bg.withOpacity(0)], stops: const [.45, 1])),
                ),
              ),
            ),
            Positioned(
              left: 12,
              right: 12,
              bottom: 8 + MediaQuery.of(context).padding.bottom,
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: panel,
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: line),
                  boxShadow: const [BoxShadow(color: Color(0x59000000), blurRadius: 28, offset: Offset(0, 10))],
                ),
                child: Row(children: [
                  for (int i = 0; i < _tabs.length; i++)
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(24),
                        onTap: () => setState(() => tab = i),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            Icon(_tabs[i][1] as IconData, size: 20, color: tab == i ? gold : const Color(0xFFA1A7B0)),
                            const SizedBox(height: 3),
                            Text(_tabs[i][0] as String, style: TextStyle(fontFamily: 'Oswald', fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: .6, color: tab == i ? gold : const Color(0xFFA1A7B0))),
                          ]),
                        ),
                      ),
                    ),
                ]),
              ),
            ),
          ]);
        },
      ),
    );
  }
}
