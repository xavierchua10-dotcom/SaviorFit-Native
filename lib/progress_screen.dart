import 'package:flutter/material.dart';

import 'models.dart';
import 'theme.dart';

class _Best {
  _Best(this.name, this.kg, this.reps, this.e1rm);
  final String name;
  final double kg;
  final int reps;
  final double e1rm;
}

double _e1rm(double kg, int reps) {
  final r = reps < 1 ? 1 : reps;
  return r == 1 ? kg : kg * (1 + r / 30); // same formula as the web app
}

class ProgressScreen extends StatelessWidget {
  const ProgressScreen({super.key, required this.data});
  final UserData data;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final done = data.done;
    final week = done.where((s) => s.when != null && now.difference(s.when!).inDays < 7).toList();
    final month = done.where((s) => s.when != null && now.difference(s.when!).inDays < 30).toList();
    final monthVol = month.fold<double>(0, (a, s) => a + s.volumeKg);

    final best = <String, _Best>{};
    for (final s in done) {
      for (final e in s.exercises) {
        if (e.cardio) continue;
        for (final st in e.sets) {
          if (st.reps <= 0 || st.kg <= 0) continue;
          final v = _e1rm(st.kg, st.reps);
          final cur = best[e.name];
          if (cur == null || v > cur.e1rm) best[e.name] = _Best(e.name, st.kg, st.reps, v);
        }
      }
    }
    final top = best.values.toList()..sort((a, b) => b.e1rm.compareTo(a.e1rm));

    Widget stat(String label, String value) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
            child: Column(children: [
              Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: gold)),
              const SizedBox(height: 3),
              Text(label, style: const TextStyle(fontSize: 10, color: dim, letterSpacing: 1)),
            ]),
          ),
        );

    return ListView(padding: const EdgeInsets.fromLTRB(14, 16, 14, 130), children: [
      const Text('PROGRESS', style: TextStyle(fontFamily: 'Oswald', fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: 1)),
      const SizedBox(height: 14),
      Row(children: [
        stat('THIS WEEK', '${week.length}'),
        const SizedBox(width: 8),
        stat('30 DAYS', '${month.length}'),
        const SizedBox(width: 8),
        stat('VOLUME ${data.unit.toUpperCase()}', data.vol(monthVol)),
      ]),
      const SizedBox(height: 20),
      const Text('BEST LIFTS (EST. 1RM)', style: TextStyle(color: dim, fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      if (top.isEmpty) const Padding(padding: EdgeInsets.all(20), child: Center(child: Text('No lifts logged yet.', style: TextStyle(color: dim)))),
      for (final b in top.take(15))
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(b.name.toUpperCase(), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text('Best set ${data.w(b.kg)} ${data.unit} × ${b.reps}', style: const TextStyle(color: dim, fontSize: 12)),
              ]),
            ),
            Text('${data.w(b.e1rm)} ${data.unit.toUpperCase()}', style: const TextStyle(color: gold, fontWeight: FontWeight.w800)),
          ]),
        ),
    ]);
  }
}
