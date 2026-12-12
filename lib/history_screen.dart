import 'package:flutter/material.dart';

import 'models.dart';
import 'theme.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key, required this.data});
  final UserData data;

  @override
  Widget build(BuildContext context) {
    final list = data.done;
    final children = <Widget>[
      const Text('HISTORY', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: 1)),
      Text('${list.length} workouts', style: const TextStyle(color: dim, fontSize: 12)),
      const SizedBox(height: 14),
    ];
    String? lastMonth;
    for (final s in list) {
      final m = s.when == null ? '' : monthLabel(s.when!);
      if (m != lastMonth) {
        lastMonth = m;
        children.add(Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 8, left: 2),
          child: Text(m.toUpperCase(), style: const TextStyle(color: dim, fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w700)),
        ));
      }
      children.add(_SessionTile(data: data, s: s));
    }
    if (list.isEmpty) {
      children.add(const Padding(padding: EdgeInsets.symmetric(vertical: 30), child: Center(child: Text('No finished workouts yet.', style: TextStyle(color: dim)))));
    }
    return ListView(padding: const EdgeInsets.fromLTRB(14, 16, 14, 130), children: children);
  }
}

class _SessionTile extends StatelessWidget {
  const _SessionTile({required this.data, required this.s});
  final UserData data;
  final WorkoutSession s;
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SessionDetail(data: data, s: s))),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.title.toUpperCase(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: .3)),
                const SizedBox(height: 3),
                Text('${fmtDate(s.when)} · ${s.exerciseCount} ex · ${s.setCount} sets', style: const TextStyle(color: dim, fontSize: 12)),
              ]),
            ),
            Text('${data.vol(s.volumeKg)} ${data.unit.toUpperCase()}', style: const TextStyle(color: gold, fontWeight: FontWeight.w700, fontSize: 12)),
            const Icon(Icons.chevron_right, color: dim),
          ]),
        ),
      ),
    );
  }
}

class SessionDetail extends StatelessWidget {
  const SessionDetail({super.key, required this.data, required this.s});
  final UserData data;
  final WorkoutSession s;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(backgroundColor: bg, elevation: 0, title: Text(s.title.toUpperCase(), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: .5))),
      body: ListView(padding: const EdgeInsets.fromLTRB(14, 4, 14, 40), children: [
        Text('${fmtDate(s.when)} · ${s.setCount} sets · ${data.vol(s.volumeKg)} ${data.unit.toUpperCase()}', style: const TextStyle(color: dim, fontSize: 12)),
        const SizedBox(height: 12),
        for (final e in s.exercises)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(e.name.toUpperCase(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              if (e.muscle.isNotEmpty) Text(e.muscle.toUpperCase(), style: const TextStyle(fontSize: 10, color: dim, letterSpacing: 1)),
              const SizedBox(height: 6),
              if (e.cardio) Text('${e.cardioCount} cardio entries', style: const TextStyle(color: dim)),
              for (int i = 0; i < e.sets.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    CircleAvatar(radius: 11, backgroundColor: panel2, child: Text('${i + 1}', style: const TextStyle(fontSize: 10, color: dim, fontWeight: FontWeight.w700))),
                    const SizedBox(width: 12),
                    Text('${data.w(e.sets[i].kg)} ${data.unit.toUpperCase()}  ×  ${e.sets[i].reps} reps', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  ]),
                ),
            ]),
          ),
      ]),
    );
  }
}
