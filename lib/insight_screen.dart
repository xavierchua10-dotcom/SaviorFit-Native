import 'package:flutter/material.dart';

import 'models.dart';
import 'theme.dart';

class InsightScreen extends StatelessWidget {
  const InsightScreen({super.key, required this.data});
  final UserData data;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final counts = <String, int>{};
    final recent = data.sessions.where((s) => s.active || (s.when != null && now.difference(s.when!).inDays < 7));
    for (final s in recent) {
      for (final e in s.exercises) {
        if (e.cardio || e.sets.isEmpty) continue;
        final m = e.muscle.isEmpty ? 'Other' : e.muscle;
        counts[m] = (counts[m] ?? 0) + e.sets.length;
      }
    }
    final rows = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final maxV = rows.isEmpty ? 1 : rows.first.value;
    return ListView(padding: const EdgeInsets.fromLTRB(14, 16, 14, 130), children: [
      const Text('INSIGHT', style: TextStyle(fontFamily: 'Oswald', fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: 1)),
      const Text('Sets per muscle, last 7 days', style: TextStyle(color: dim, fontSize: 12)),
      const SizedBox(height: 14),
      Container(
        height: 150,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
        child: const Text('3D muscle model comes later', style: TextStyle(color: dim)),
      ),
      const SizedBox(height: 16),
      if (rows.isEmpty) const Padding(padding: EdgeInsets.all(20), child: Center(child: Text('No sets in the last 7 days.', style: TextStyle(color: dim)))),
      for (final r in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(children: [
            SizedBox(width: 92, child: Text(r.key.toUpperCase(), style: const TextStyle(fontSize: 11, color: dim, letterSpacing: .6, fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis)),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(value: r.value / maxV, minHeight: 12, backgroundColor: panel2, color: gold),
              ),
            ),
            SizedBox(width: 34, child: Text('${r.value}', textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w800))),
          ]),
        ),
    ]);
  }
}
