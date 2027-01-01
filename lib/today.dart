import 'package:flutter/material.dart';
import 'widgets.dart';

import 'challenge.dart';
import 'models.dart';
import 'repo.dart';
import 'theme.dart';

const todaySetsGoal = 10;

String _k(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
bool _sameDay(DateTime? a, DateTime b) => a != null && a.year == b.year && a.month == b.month && a.day == b.day;

Map _todayDays(UserData d) {
  final t = d.rawSettings['today'];
  if (t is Map && t['days'] is Map) return t['days'] as Map;
  return {};
}

class TodayStatus {
  TodayStatus(this.workout, this.sets, this.water);
  final bool workout;
  final int sets;
  final bool water;
  int get n => (workout ? 1 : 0) + (sets >= todaySetsGoal ? 1 : 0) + (water ? 1 : 0);
}

TodayStatus todayStatus(UserData d) {
  final now = DateTime.now();
  bool workout = false;
  int sets = 0;
  for (final s in d.sessions) {
    if (!s.active && _sameDay(s.when, now)) workout = true;
    if (_sameDay(s.when, now)) {
      for (final e in s.exercises) {
        if (!e.cardio) sets += e.sets.length;
      }
    }
  }
  final e = _todayDays(d)[_k(now)];
  return TodayStatus(workout, sets, e is Map && e['water'] == true);
}

int _perfectCount(UserData d) => _todayDays(d).values.where((e) => e is Map && e['perfect'] == true).length;

int _chStreak(UserData d) {
  final days = d.challenge['days'] is Map ? d.challenge['days'] as Map : {};
  bool ok(DateTime x) => days[_k(x)] is Map && (days[_k(x)] as Map)['done'] == true;
  var x = DateTime.now();
  if (!ok(x)) x = x.subtract(Duration(days: 1));
  var n = 0;
  while (ok(x) && n < 4000) {
    n++;
    x = x.subtract(Duration(days: 1));
  }
  return n;
}

/// Next routine in the user's own rotation (the one after the last routine they finished).
({Routine r, String state})? todayPlan(UserData d) {
  final rs = d.routines.reversed.toList();
  if (rs.isEmpty) return null;
  final byName = {for (int i = 0; i < rs.length; i++) rs[i].name: i};
  int last = -1;
  DateTime? lastT;
  bool lastToday = false;
  Routine? activeToday;
  final now = DateTime.now();
  for (final s in d.sessions) {
    final i = byName[s.name];
    if (i == null) continue;
    if (s.active && _sameDay(s.when, now)) activeToday = rs[i];
    if (!s.active && s.when != null && (lastT == null || s.when!.isAfter(lastT))) {
      lastT = s.when;
      last = i;
      lastToday = _sameDay(s.when, now);
    }
  }
  if (activeToday != null) return (r: activeToday, state: 'active');
  if (last >= 0 && lastToday) return (r: rs[last], state: 'done');
  return (r: rs[last < 0 ? 0 : (last + 1) % rs.length], state: 'todo');
}

Future<void> showToday(
  BuildContext context, {
  required UserData data,
  required String uid,
  required void Function(UserData) onData,
  required Future<void> Function(Routine) onStartRoutine,
  required VoidCallback onGoLog,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: panel,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (ctx) => _TodaySheet(data: data, uid: uid, onData: onData, onStartRoutine: onStartRoutine, onGoLog: onGoLog),
  );
}

class _TodaySheet extends StatefulWidget {
  _TodaySheet({required this.data, required this.uid, required this.onData, required this.onStartRoutine, required this.onGoLog});
  final UserData data;
  final String uid;
  final void Function(UserData) onData;
  final Future<void> Function(Routine) onStartRoutine;
  final VoidCallback onGoLog;
  @override
  State<_TodaySheet> createState() => _TodaySheetState();
}

class _TodaySheetState extends State<_TodaySheet> {
  late UserData d = widget.data;
  bool syncing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  /// All 3 done = a "perfect day", remembered once.
  Future<void> _sync() async {
    final st = todayStatus(d);
    final key = _k(DateTime.now());
    final e = _todayDays(d)[key];
    if (st.n == 3 && !(e is Map && e['perfect'] == true)) {
      await _write(water: st.water, perfect: true);
    }
  }

  Future<void> _write({required bool water, required bool perfect}) async {
    final days = Map<String, dynamic>.from({for (final e in _todayDays(d).entries) '${e.key}': e.value});
    days[_k(DateTime.now())] = {'water': water, 'perfect': perfect};
    if (days.length > 400) {
      final keys = days.keys.toList()..sort();
      for (final k in keys.take(days.length - 400)) {
        days.remove(k);
      }
    }
    final nd = d.copyWith(settingsPatch: {'today': {'days': days}});
    setState(() => d = nd);
    widget.onData(nd);
    try {
      await Repo(widget.uid).setSetting('today', {'days': days});
    } catch (_) {}
  }

  Future<void> _water() async {
    final st = todayStatus(d);
    final e = _todayDays(d)[_k(DateTime.now())];
    await _write(water: !st.water, perfect: e is Map && e['perfect'] == true);
  }

  Widget _row(bool done, String title, String sub, {Widget? bar, VoidCallback? onTap}) => PressFx(child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          constraints: BoxConstraints(minHeight: 50),
          child: Row(children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), color: done ? ok : panel2),
              child: Icon(Icons.check_rounded, size: 20, color: done ? Color(0xFF0D1A11) : dim),
            ),
            SizedBox(width: 12),
            Expanded(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TextStyle(fontWeight: FontWeight.w500, fontSize: 16, color: txt)),
                if (bar != null) Padding(padding: EdgeInsets.only(top: 7, right: 8), child: bar),
              ]),
            ),
            SizedBox(width: 10),
            Text(done ? 'Done' : sub, style: TextStyle(fontSize: 15, color: dim)),
          ]),
        ),
      ));

  @override
  Widget build(BuildContext context) {
    final st = todayStatus(d);
    final streak = _chStreak(d);
    final plan = todayPlan(d);
    final pct = (st.sets / todaySetsGoal).clamp(0.0, 1.0);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .86,
      minChildSize: .5,
      maxChildSize: .95,
      builder: (ctx, sc) => ListView(controller: sc, padding: EdgeInsets.fromLTRB(20, 24, 20, 30), children: [
        Row(children: [
          Expanded(child: Text('Daily challenge', style: disp(25))),
          if (streak > 0) ...[
            Icon(Icons.local_fire_department, size: 20, color: gold),
            SizedBox(width: 4),
            Text('$streak-day streak', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: goldTxt)),
          ],
        ]),
        SizedBox(height: 14),
        ChallengeCard(data: d, uid: widget.uid, onData: (nd) {
          setState(() => d = nd);
          widget.onData(nd);
        }),
        SizedBox(height: 24),
        Text('Also today', style: disp(19)),
        SizedBox(height: 4),
        _row(st.workout, 'Finish a workout', 'Not yet'),
        _row(
          st.sets >= todaySetsGoal,
          'Log $todaySetsGoal sets',
          '${st.sets > todaySetsGoal ? todaySetsGoal : st.sets} of $todaySetsGoal',
          bar: st.sets >= todaySetsGoal ? null : ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(value: pct.toDouble(), minHeight: 6, color: gold, backgroundColor: panel2)),
        ),
        _row(st.water, 'Drink 2 L of water', 'Tap to tick', onTap: _water),
        SizedBox(height: 14),
        Container(
          padding: EdgeInsets.fromLTRB(16, 14, 14, 14),
          decoration: raisedDeco(22),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(plan == null ? 'Today’s plan' : (plan.state == 'active' ? 'In progress' : 'Today’s plan'), style: TextStyle(fontFamily: 'Figtree', fontSize: 12, color: goldTxt, fontWeight: FontWeight.w700)),
                SizedBox(height: 3),
                Text(plan == null ? 'No plan yet' : (plan.r.name.isEmpty ? 'Routine' : plan.r.name), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                SizedBox(height: 2),
                Text(plan == null ? 'Pick a template or split in Log' : '${plan.r.exercises.length} exercise${plan.r.exercises.length == 1 ? '' : 's'}', style: TextStyle(color: dim, fontSize: 13)),
              ]),
            ),
            if (plan == null)
              _go('Browse', () {
                Navigator.pop(context);
                widget.onGoLog();
              })
            else if (plan.state == 'todo')
              _go('Start', () async {
                Navigator.pop(context);
                await widget.onStartRoutine(plan.r);
              })
            else if (plan.state == 'active')
              _go('Open', () {
                Navigator.pop(context);
                widget.onGoLog();
              })
            else
              Text('Done', style: TextStyle(color: okTxt, fontWeight: FontWeight.w800, fontSize: 13)),
          ]),
        ),
        SizedBox(height: 14),
        Text('Perfect days, with all 3 done: ${_perfectCount(d) < (st.n == 3 ? 1 : 0) ? 1 : _perfectCount(d)}', style: TextStyle(fontSize: 14.5, color: dim)),
      ]),
    );
  }

  Widget _go(String t, VoidCallback f) => PressFx(child: GestureDetector(
        onTap: f,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 20, vertical: 11),
          decoration: goldDeco(22),
          child: Text(t, style: TextStyle(fontFamily: 'Figtree', fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF1C1500))),
        ),
      ));
}
