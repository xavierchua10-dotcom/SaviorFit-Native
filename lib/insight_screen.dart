import 'package:flutter/material.dart';

import 'ai.dart';
import 'models.dart';
import 'theme.dart';

class InsightScreen extends StatelessWidget {
  const InsightScreen({super.key, required this.data});
  final UserData data;

  Future<void> _review(BuildContext context) async {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: panel,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => FutureBuilder<Map<String, dynamic>>(
        future: callFn('weeklyReview', {}),
        builder: (ctx, snap) {
          Widget body;
          if (snap.connectionState != ConnectionState.done) {
            body = const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: gold)));
          } else if (snap.hasError) {
            body = Padding(padding: const EdgeInsets.all(24), child: Text(fnError(snap.error!), style: const TextStyle(color: dim)));
          } else {
            final r = snap.data!['review'];
            if (r is! Map || r['text'] == null) {
              body = const Padding(padding: EdgeInsets.all(24), child: Text('Nothing to review yet. Log a workout and check back.', style: TextStyle(color: dim)));
            } else {
              final st = r['stats'] is Map ? r['stats'] as Map : const {};
              Widget box(String v, String l) => Expanded(
                    child: Container(
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(12)),
                      child: Column(children: [Text(v, style: const TextStyle(fontFamily: 'JBMono', fontWeight: FontWeight.w700, fontSize: 16, color: gold)), Text(l, style: const TextStyle(color: dim, fontSize: 10, letterSpacing: .8))]),
                    ),
                  );
              final vol = st['volumeKg'] is num ? data.vol((st['volumeKg'] as num).toDouble()) : '0';
              body = Padding(
                padding: const EdgeInsets.all(18),
                child: SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${r['weekLabel'] ?? 'Weekly review'}'.toUpperCase(), style: const TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 12),
                    Row(children: [box('${st['sessions'] ?? 0}', 'SESSIONS'), box('${st['sets'] ?? 0}', 'SETS'), box(vol, 'VOLUME'), box('${st['prs'] ?? 0}', 'PRS')]),
                    const SizedBox(height: 14),
                    Text('${r['text']}', style: const TextStyle(height: 1.45)),
                  ]),
                ),
              );
            }
          }
          return SafeArea(child: ConstrainedBox(constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * .8), child: body));
        },
      ),
    );
  }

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
      const SizedBox(height: 10),
      OutlinedButton.icon(
        onPressed: () => _review(context),
        icon: const Icon(Icons.auto_awesome, size: 18),
        label: const Text('AI weekly review'),
        style: OutlinedButton.styleFrom(foregroundColor: gold, side: BorderSide(color: gold.withOpacity(.5)), minimumSize: const Size.fromHeight(46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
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
