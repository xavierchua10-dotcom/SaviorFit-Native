import 'package:flutter/material.dart';

import 'models.dart';
import 'repo.dart';
import 'theme.dart';

class _Ch {
  const _Ch(this.id, this.name, this.reps, this.target);
  final String id;
  final String name;
  final bool reps; // false = timed
  final int target;
}

const _list = [
  _Ch('pushups', '100 Push-ups', true, 100),
  _Ch('squats', '100 Squats', true, 100),
  _Ch('plank', '3 min Plank', false, 180),
  _Ch('situps', '50 Sit-ups', true, 50),
  _Ch('lunges', '60 Lunges', true, 60),
  _Ch('jacks', '100 Jumping Jacks', true, 100),
  _Ch('wallsit', '2 min Wall Sit', false, 120),
  _Ch('bridges', '50 Glute Bridges', true, 50),
];

String _key(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

_Ch _today() {
  final d = DateTime.now();
  final idx = DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000;
  return _list[((idx % _list.length) + _list.length) % _list.length];
}

/// Daily challenge. Same data as the web app (settings.challenge), so streaks match.
class ChallengeCard extends StatefulWidget {
  const ChallengeCard({super.key, required this.data, required this.uid, required this.onData});
  final UserData data;
  final String uid;
  final void Function(UserData) onData;
  @override
  State<ChallengeCard> createState() => _ChallengeCardState();
}

class _ChallengeCardState extends State<ChallengeCard> {
  bool busy = false;

  Map get _days => (widget.data.challenge['days'] is Map) ? widget.data.challenge['days'] as Map : const {};
  Map _entry(DateTime d) => (_days[_key(d)] is Map) ? _days[_key(d)] as Map : const {};

  int get _streak {
    var d = DateTime.now();
    if (_entry(d)['done'] != true) d = d.subtract(const Duration(days: 1));
    var n = 0;
    while (_entry(d)['done'] == true && n < 4000) {
      n++;
      d = d.subtract(const Duration(days: 1));
    }
    return n;
  }

  Future<void> _write(Map<String, dynamic> entry, {bool finished = false}) async {
    if (busy) return;
    setState(() => busy = true);
    final key = _key(DateTime.now());
    try {
      final kv = <String, dynamic>{'challenge.days.$key': entry};
      // Work out the new local copy first so the streak can be checked.
      final ch = Map<String, dynamic>.from(widget.data.challenge);
      final days = Map<String, dynamic>.from(_days.map((k, v) => MapEntry('$k', v)));
      days[key] = entry;
      ch['days'] = days;
      if (finished) {
        final tmp = widget.data.copyWith(challenge: ch);
        final s = _streakOf(tmp);
        final best = (ch['best'] is num) ? (ch['best'] as num).toInt() : 0;
        if (s > best) {
          kv['challenge.best'] = s;
          ch['best'] = s;
        }
      }
      await Repo(widget.uid).setSettings(kv);
      widget.onData(widget.data.copyWith(challenge: ch));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not save. Check your internet.')));
    }
    if (mounted) setState(() => busy = false);
  }

  int _streakOf(UserData d) {
    final days = (d.challenge['days'] is Map) ? d.challenge['days'] as Map : const {};
    bool ok(DateTime x) => days[_key(x)] is Map && (days[_key(x)] as Map)['done'] == true;
    var x = DateTime.now();
    if (!ok(x)) x = x.subtract(const Duration(days: 1));
    var n = 0;
    while (ok(x) && n < 4000) {
      n++;
      x = x.subtract(const Duration(days: 1));
    }
    return n;
  }

  @override
  Widget build(BuildContext context) {
    final ch = _today();
    final e = _entry(DateTime.now());
    final n = e['n'] is num ? (e['n'] as num).toInt() : 0;
    final done = e['done'] == true;
    final streak = _streak;
    final best = [(widget.data.challenge['best'] is num) ? (widget.data.challenge['best'] as num).toInt() : 0, streak].reduce((a, b) => a > b ? a : b);

    Widget btn(String t, VoidCallback? f, {bool go = false}) => Expanded(
          child: Padding(
            padding: const EdgeInsets.only(right: 6),
            child: go
                ? FilledButton(onPressed: f, style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Colors.black), child: Text(t, style: const TextStyle(fontWeight: FontWeight.w800)))
                : OutlinedButton(onPressed: f, style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: line)), child: Text(t)),
          ),
        );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(18), border: Border.all(color: done ? ok.withOpacity(.6) : line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('DAILY CHALLENGE', style: TextStyle(color: dim, fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w700)),
          const Spacer(),
          const Icon(Icons.local_fire_department, color: gold, size: 16),
          const SizedBox(width: 3),
          Text(streak > 0 ? '$streak-day streak' : 'Start a streak', style: const TextStyle(color: gold, fontSize: 12, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          if (done) ...[const Icon(Icons.check_circle, color: ok), const SizedBox(width: 8)],
          Expanded(child: Text(ch.name.toUpperCase(), style: const TextStyle(fontFamily: 'Oswald', fontSize: 20, fontWeight: FontWeight.w700))),
        ]),
        const SizedBox(height: 4),
        Text(done ? 'Done for today. Best streak $best.' : (ch.reps ? 'Chip away at it any time today.' : 'Do it in rounds. Tap when you have hit the time.'), style: const TextStyle(color: dim, fontSize: 12)),
        const SizedBox(height: 12),
        if (done)
          TextButton(
            onPressed: busy ? null : () => _write({'n': (e['prev'] is num && (e['prev'] as num) > 0) ? e['prev'] : 0, 'done': false}),
            child: const Text('Undo', style: TextStyle(color: dim)),
          )
        else ...[
          if (ch.reps) ...[
            ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(value: (n / ch.target).clamp(0, 1).toDouble(), minHeight: 10, backgroundColor: panel2, color: gold)),
            const SizedBox(height: 6),
            Text('$n / ${ch.target}', style: const TextStyle(fontFamily: 'JBMono', fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
          ],
          Row(children: [
            if (ch.reps) ...[
              btn('−10', (busy || n <= 0) ? null : () => _write({'n': (n - 10).clamp(0, ch.target), 'done': false})),
              btn('+10', busy ? null : () => _add(ch, n, 10)),
              btn('+20', busy ? null : () => _add(ch, n, 20)),
            ],
            btn('Mark done', busy ? null : () => _write({'n': ch.reps ? ch.target : 1, 'done': true, 'prev': n}, finished: true), go: true),
          ]),
        ],
      ]),
    );
  }

  void _add(_Ch ch, int n, int by) {
    final v = (n + by).clamp(0, ch.target);
    if (v >= ch.target) {
      _write({'n': ch.target, 'done': true, 'prev': (ch.target - 10) < 0 ? 0 : ch.target - 10}, finished: true);
    } else {
      _write({'n': v, 'done': false});
    }
  }
}
