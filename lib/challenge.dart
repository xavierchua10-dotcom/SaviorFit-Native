import 'package:flutter/material.dart';
import 'widgets.dart';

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

/// Today's challenge in short, for Home and the workout tools.
class ChallengeToday {
  ChallengeToday(this.n, this.target, this.reps, this.done);
  final int n, target;
  final bool reps, done;
  String get short => done ? 'Done' : (reps ? '$n of $target' : '${target ~/ 60} min');
}

ChallengeToday challengeToday(UserData d) {
  final ch = _today(), days = d.challenge['days'];
  final e = days is Map && days[_key(DateTime.now())] is Map ? days[_key(DateTime.now())] as Map : const {};
  return ChallengeToday(e['n'] is num ? (e['n'] as num).toInt() : 0, ch.target, ch.reps, e['done'] == true);
}

/// Daily challenge. Same data as the web app (settings.challenge), so streaks match.
class ChallengeCard extends StatefulWidget {
  ChallengeCard({super.key, required this.data, required this.uid, required this.onData});
  final UserData data;
  final String uid;
  final void Function(UserData) onData;
  @override
  State<ChallengeCard> createState() => _ChallengeCardState();
}

class _ChallengeCardState extends State<ChallengeCard> {
  bool busy = false;

  Map get _days => (widget.data.challenge['days'] is Map) ? widget.data.challenge['days'] as Map : {};
  Map _entry(DateTime d) => (_days[_key(d)] is Map) ? _days[_key(d)] as Map : {};

  int get _streak {
    var d = DateTime.now();
    if (_entry(d)['done'] != true) d = d.subtract(Duration(days: 1));
    var n = 0;
    while (_entry(d)['done'] == true && n < 4000) {
      n++;
      d = d.subtract(Duration(days: 1));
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
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save. Check your internet.')));
    }
    if (mounted) setState(() => busy = false);
  }

  int _streakOf(UserData d) {
    final days = (d.challenge['days'] is Map) ? d.challenge['days'] as Map : {};
    bool ok(DateTime x) => days[_key(x)] is Map && (days[_key(x)] as Map)['done'] == true;
    var x = DateTime.now();
    if (!ok(x)) x = x.subtract(Duration(days: 1));
    var n = 0;
    while (ok(x) && n < 4000) {
      n++;
      x = x.subtract(Duration(days: 1));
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

    final what = ch.name.replaceFirst(RegExp(r'^\d+ (min )?'), '');
    Widget btn(String t, VoidCallback? f) => Expanded(
          child: PressFx(child: GestureDetector(
            onTap: f,
            child: Container(
              height: 46,
              alignment: Alignment.center,
              decoration: raisedDeco(15),
              child: Text(t, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: f == null ? dim.withValues(alpha: .5) : txt)),
            ),
          )),
        );
    final num big = done ? ch.target : n;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text.rich(TextSpan(children: ch.reps
              ? [TextSpan(text: '$big', style: disp(60, color: done ? okTxt : txt)), TextSpan(text: ' of ${ch.target}', style: TextStyle(fontSize: 22, color: dim))]
              : [TextSpan(text: '${ch.target ~/ 60}', style: disp(60, color: done ? okTxt : txt)), TextSpan(text: ' min', style: TextStyle(fontSize: 22, color: dim))])),
        ),
      ),
      Text(done ? '$what done for today' : what, textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: txt)),
      if (done || !ch.reps)
        Padding(
          padding: EdgeInsets.only(top: 3),
          child: Text(done ? 'Best streak: $best day${best == 1 ? '' : 's'}' : 'Do it in rounds. Tap when you have hit the time.', textAlign: TextAlign.center, style: TextStyle(fontSize: 14.5, color: dim)),
        ),
      SizedBox(height: 14),
      if (ch.reps || done) ...[
        ClipRRect(borderRadius: BorderRadius.circular(5), child: LinearProgressIndicator(value: done ? 1 : (n / ch.target).clamp(0, 1).toDouble(), minHeight: 10, backgroundColor: panel2, color: done ? ok : gold)),
        SizedBox(height: 14),
      ],
      if (done)
        TileBtn('Undo', soft: true, height: 48, onTap: busy ? null : () => _write({'n': (e['prev'] is num && (e['prev'] as num) > 0) ? e['prev'] : 0, 'done': false}))
      else ...[
        if (ch.reps) ...[
          Row(children: [
            btn('\u2212 10', (busy || n <= 0) ? null : () => _write({'n': (n - 10).clamp(0, ch.target), 'done': false})),
            SizedBox(width: 8),
            btn('+ 10', busy ? null : () => _add(ch, n, 10)),
            SizedBox(width: 8),
            btn('+ 20', busy ? null : () => _add(ch, n, 20)),
          ]),
          SizedBox(height: 8),
        ],
        TileBtn('Mark done', height: 50, onTap: busy ? null : () => _write({'n': ch.reps ? ch.target : 1, 'done': true, 'prev': n}, finished: true)),
      ],
    ]);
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
