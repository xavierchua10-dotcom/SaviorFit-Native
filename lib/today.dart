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

/// Trophy button with the 3-part ring and the n/3 tag, like the web app.
class TodayFab extends StatelessWidget {
  TodayFab({super.key, required this.data, required this.onTap});
  final UserData data;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final st = todayStatus(data);
    return PressFx(child: GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 46,
        height: 46,
        child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
          CustomPaint(size: Size(44, 44), painter: _RingPainter(st.n)),
          Icon(Icons.emoji_events_outlined, color: gold, size: 21),
          Positioned(
            right: -4,
            bottom: -3,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(color: st.n == 3 ? ok : panel3, borderRadius: BorderRadius.circular(99), border: Border.all(color: bg, width: 1.5)),
              child: Text(st.n == 3 ? '✓' : '${st.n}/3', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: st.n == 3 ? Color(0xFF06210F) : txt, height: 1)),
            ),
          ),
        ]),
      ),
    ));
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.n);
  final int n;
  @override
  void paint(Canvas c, Size s) {
    final r = Rect.fromCircle(center: s.center(Offset.zero), radius: 19);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = txt.withOpacity(.14);
    final fill = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = gold;
    const full = 3.14159265 * 2;
    const seg = full / 3 - .42;
    for (int i = 0; i < 3; i++) {
      final a = -3.14159265 / 2 + i * full / 3 + .21;
      c.drawArc(r, a, seg, false, i < n ? fill : base);
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => old.n != n;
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
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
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

  Widget _row(bool done, String title, String sub, {String? tag, Widget? bar, VoidCallback? onTap}) => PressFx(child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          margin: EdgeInsets.only(bottom: 8),
          padding: EdgeInsets.all(12),
          decoration: BoxDecoration(color: done ? ok.withOpacity(.10) : panel2, borderRadius: BorderRadius.circular(14), border: Border.all(color: done ? ok.withOpacity(.45) : line)),
          child: Row(children: [
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: done ? ok : Colors.transparent, border: Border.all(color: done ? ok : faint, width: 1.6)),
              child: done ? Icon(Icons.check, size: 15, color: Color(0xFF06210F)) : null,
            ),
            SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                SizedBox(height: 2),
                Text(sub, style: TextStyle(fontFamily: 'JBMono', fontSize: 10.5, letterSpacing: .6, color: dim)),
                if (bar != null) ...[SizedBox(height: 6), bar],
              ]),
            ),
            if (tag != null) Text(tag, style: TextStyle(fontFamily: 'JBMono', fontSize: 9.5, letterSpacing: 1, color: faint, fontWeight: FontWeight.w700)),
          ]),
        ),
      ));

  @override
  Widget build(BuildContext context) {
    final st = todayStatus(d);
    final now = DateTime.now();
    const wd = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];
    const mo = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
    final streak = _chStreak(d);
    final plan = todayPlan(d);
    final pct = (st.sets / todaySetsGoal).clamp(0.0, 1.0);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .86,
      minChildSize: .5,
      maxChildSize: .95,
      builder: (ctx, sc) => ListView(controller: sc, padding: EdgeInsets.fromLTRB(16, 14, 16, 30), children: [
        Row(children: [
          SizedBox(
            width: 58,
            height: 58,
            child: Stack(alignment: Alignment.center, children: [
              SizedBox(width: 58, height: 58, child: CircularProgressIndicator(value: st.n / 3, strokeWidth: 6, strokeCap: StrokeCap.round, color: gold, backgroundColor: txt.withOpacity(.12))),
              Text('${st.n}/3', style: TextStyle(fontFamily: 'Oswald', fontWeight: FontWeight.w700, fontSize: 15)),
            ]),
          ),
          SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('TODAY', style: TextStyle(fontFamily: 'Oswald', fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: 1)),
              SizedBox(height: 2),
              Text('${wd[now.weekday - 1]}, ${now.day} ${mo[now.month - 1]}${streak > 0 ? ' · $streak DAY STREAK' : ''}', style: TextStyle(fontFamily: 'JBMono', fontSize: 11, letterSpacing: .8, color: dim)),
            ]),
          ),
          PressFx(child: IconButton(onPressed: () => Navigator.pop(context), icon: Icon(Icons.close, color: dim))),
        ]),
        SizedBox(height: 14),
        Container(
          padding: EdgeInsets.all(14),
          decoration: BoxDecoration(color: plan?.state == 'done' ? ok.withOpacity(.10) : panel2, borderRadius: BorderRadius.circular(16), border: Border.all(color: gold.withOpacity(.35))),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(plan == null ? 'TODAY’S PLAN' : (plan.state == 'active' ? 'IN PROGRESS' : 'TODAY’S PLAN'), style: TextStyle(fontFamily: 'JBMono', fontSize: 10, letterSpacing: 1.2, color: gold, fontWeight: FontWeight.w700)),
                SizedBox(height: 3),
                Text(plan == null ? 'No plan yet' : (plan.r.name.isEmpty ? 'Routine' : plan.r.name), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                SizedBox(height: 2),
                Text(plan == null ? 'Pick a template or split in Log' : '${plan.r.exercises.length} exercise${plan.r.exercises.length == 1 ? '' : 's'}', style: TextStyle(color: dim, fontSize: 12)),
              ]),
            ),
            if (plan == null)
              _go('BROWSE', () {
                Navigator.pop(context);
                widget.onGoLog();
              })
            else if (plan.state == 'todo')
              _go('START', () async {
                Navigator.pop(context);
                await widget.onStartRoutine(plan.r);
              })
            else if (plan.state == 'active')
              _go('OPEN', () {
                Navigator.pop(context);
                widget.onGoLog();
              })
            else
              Text('DONE ✓', style: TextStyle(color: ok, fontWeight: FontWeight.w800, fontSize: 13)),
          ]),
        ),
        SizedBox(height: 16),
        Text('TASKS', style: TextStyle(fontFamily: 'JBMono', fontSize: 10.5, letterSpacing: 1.4, color: faint, fontWeight: FontWeight.w700)),
        SizedBox(height: 8),
        _row(st.workout, 'Finish a workout', st.workout ? 'DONE' : 'LOG ONE TODAY', tag: 'AUTO'),
        _row(
          st.sets >= todaySetsGoal,
          'Do $todaySetsGoal working sets',
          '${st.sets > todaySetsGoal ? todaySetsGoal : st.sets} / $todaySetsGoal',
          tag: 'AUTO',
          bar: ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: pct.toDouble(), minHeight: 5, color: st.sets >= todaySetsGoal ? ok : gold, backgroundColor: txt.withOpacity(.1))),
        ),
        _row(st.water, 'Drink 2 L of water', st.water ? 'DONE' : 'TAP TO TICK', tag: 'HABIT', onTap: _water),
        SizedBox(height: 10),
        Text('DAILY CHALLENGE', style: TextStyle(fontFamily: 'JBMono', fontSize: 10.5, letterSpacing: 1.4, color: faint, fontWeight: FontWeight.w700)),
        SizedBox(height: 8),
        ChallengeCard(data: d, uid: widget.uid, onData: (nd) {
          setState(() => d = nd);
          widget.onData(nd);
        }),
        SizedBox(height: 10),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text.rich(TextSpan(text: 'ALL 3 = ', children: [TextSpan(text: 'PERFECT DAY', style: TextStyle(color: gold, fontWeight: FontWeight.w800))]), style: TextStyle(fontFamily: 'JBMono', fontSize: 10.5, letterSpacing: .8, color: dim)),
          Text.rich(TextSpan(text: 'PERFECT DAYS ', children: [TextSpan(text: '${_perfectCount(d) < (st.n == 3 ? 1 : 0) ? 1 : _perfectCount(d)}', style: TextStyle(color: gold, fontWeight: FontWeight.w800))]), style: TextStyle(fontFamily: 'JBMono', fontSize: 10.5, letterSpacing: .8, color: dim)),
        ]),
      ]),
    );
  }

  Widget _go(String t, VoidCallback f) => PressFx(child: GestureDetector(
        onTap: f,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(12)),
          child: Text(t, style: TextStyle(fontFamily: 'Oswald', fontWeight: FontWeight.w700, fontSize: 13, letterSpacing: .8, color: Color(0xFF1C1500))),
        ),
      ));
}
