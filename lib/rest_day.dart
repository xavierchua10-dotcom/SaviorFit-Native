import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'content.dart';
import 'models.dart';
import 'repo.dart';
import 'theme.dart';
import 'widgets.dart';

const _bucketOfMuscle = {
  'Chest': 'Chest', 'Shoulders': 'Shoulders', 'Traps': 'Shoulders', 'Biceps': 'Arms', 'Triceps': 'Arms', 'Forearms': 'Arms',
  'Back': 'Back', 'Quads': 'Legs', 'Hamstrings': 'Legs', 'Glutes': 'Legs', 'Calves': 'Legs', 'Abs': 'Core',
};

class Recovery {
  Recovery(this.name, this.pct, this.days, this.hrs);
  final String name;
  final double pct;
  final int days;
  final int hrs;
}

/// How long since each muscle group was trained and when it is ready again (48h, 72h after a big session, 24h core).
List<Recovery> recoveryRows(UserData data) {
  final now = DateTime.now();
  final last = <String, (DateTime, int)>{};
  for (final s in data.done) {
    final t = s.when;
    if (t == null || t.isAfter(now)) continue;
    final per = <String, int>{};
    for (final e in s.exercises) {
      if (e.sets.isEmpty) continue;
      final b = _bucketOfMuscle[e.muscle];
      if (b != null) per[b] = (per[b] ?? 0) + e.sets.length;
    }
    per.forEach((b, n) {
      final l = last[b];
      if (l == null || t.isAfter(l.$1)) last[b] = (t, n);
    });
  }
  final out = <Recovery>[];
  for (final b in ['Chest', 'Shoulders', 'Arms', 'Back', 'Legs', 'Core']) {
    final l = last[b];
    if (l == null || now.difference(l.$1).inDays > 21) continue;
    final win = Duration(hours: b == 'Core' ? 24 : (l.$2 >= 8 && b != 'Arms' && b != 'Shoulders' ? 72 : 48));
    final left = win - now.difference(l.$1);
    out.add(Recovery(b, (now.difference(l.$1).inMilliseconds / win.inMilliseconds).clamp(.08, 1.0).toDouble(), left.inSeconds > 0 ? (left.inHours / 24).ceil() : 0, left.inSeconds > 0 ? (left.inMinutes / 60).ceil() : 0));
  }
  return out;
}

class StretchDef {
  const StretchDef(this.id, this.name, this.buckets, this.sides, this.cue);
  final String id;
  final String name;
  final List<String> buckets;
  final bool sides;
  final String cue;
}

const stretches = [
  StretchDef('chest-clasp', 'Chest opener', ['Chest', 'Shoulders'], false, 'Clasp your hands behind your back and straighten your arms. Lift them slightly and open your chest. Keep your neck relaxed.'),
  StretchDef('shoulder-cross', 'Cross-body shoulder', ['Shoulders'], true, 'Bring one arm straight across your chest. Use the other arm to hold it close. Keep your shoulders down.'),
  StretchDef('triceps', 'Triceps stretch', ['Arms'], true, 'Lift one arm overhead and bend the elbow, hand down your back. Gently press the elbow with your other hand.'),
  StretchDef('child', 'Child’s pose', ['Back'], false, 'Kneel, sit back toward your heels and reach your arms forward along the floor. Let your back round and relax.'),
  StretchDef('seated-twist', 'Seated twist', ['Back', 'Core'], true, 'Sit tall with one leg bent over the other. Twist toward the bent knee and keep a hand on the floor behind you.'),
  StretchDef('downward-dog', 'Downward dog', ['Back', 'Shoulders', 'Legs'], false, 'Hands and feet on the floor, hips high. Press your chest toward your thighs and pedal your heels gently.'),
  StretchDef('quad', 'Standing quad stretch', ['Legs'], true, 'Stand tall, hold a wall for balance and pull one heel up behind you toward your glute. Keep your knees close together and your hips forward.'),
  StretchDef('hamstring', 'Hamstring stretch', ['Legs'], true, 'Put one heel on a low step with the leg straight. Hinge forward from the hips with a flat back until you feel the back of the thigh.'),
  StretchDef('hipflex', 'Hip flexor lunge', ['Legs'], true, 'Kneel on one knee, the other foot forward. Tuck your hips under and shift forward until the front of the back hip stretches.'),
  StretchDef('butterfly', 'Butterfly stretch', ['Legs'], false, 'Sit tall with the soles of your feet together and knees out. Hold your feet and lean forward from the hips.'),
];

class StretchStep {
  StretchStep(this.st, this.side);
  final StretchDef st;
  final String side;
}

({List<StretchStep> steps, List<String> tight, bool general}) buildStretchRoutine(UserData data) {
  final rows = recoveryRows(data);
  final tight = rows.where((r) => r.days > 0).toList()..sort((a, b) => b.days.compareTo(a.days));
  final picks = <StretchDef>[];
  final used = <String>{};
  var count = 0;
  void add(StretchDef? st) {
    if (st == null || used.contains(st.id)) return;
    used.add(st.id);
    picks.add(st);
    count += st.sides ? 2 : 1;
  }

  for (final r in tight) {
    if (count >= 6) break;
    for (final st in stretches) {
      if (st.buckets.contains(r.name) && !used.contains(st.id)) {
        add(st);
        break;
      }
    }
  }
  final general = tight.isEmpty;
  for (final id in ['chest-clasp', 'child', 'quad', 'shoulder-cross']) {
    if (count >= 6) break;
    add(stretches.firstWhere((s) => s.id == id));
  }
  final steps = <StretchStep>[];
  for (final st in picks) {
    if (st.sides) {
      steps.add(StretchStep(st, 'LEFT SIDE'));
      steps.add(StretchStep(st, 'RIGHT SIDE'));
    } else {
      steps.add(StretchStep(st, ''));
    }
  }
  return (steps: steps, tight: [for (final r in tight) r.name], general: general);
}

Widget _stretchPic(String id, {double? w, double? h}) => Image.asset('assets/stretch/$id.webp', width: w, height: h, fit: BoxFit.contain, errorBuilder: (_, __, ___) => SizedBox.shrink());

const _restList = ['Drink 2 L of water', 'Walk for 10 minutes', 'Do the stretch routine', 'Wind down before 11 pm'];

class RestDayScreen extends StatefulWidget {
  RestDayScreen({super.key, required this.data, required this.uid, required this.onData, this.startOnGames = false});
  final UserData data;
  final String uid;
  final void Function(UserData) onData;
  final bool startOnGames;
  @override
  State<RestDayScreen> createState() => _RestDayState();
}

class _RestDayState extends State<RestDayScreen> {
  late String tab = widget.startOnGames ? 'games' : 'recover';
  late UserData data = widget.data;
  Set<int> checked = {};

  String get _key {
    final d = DateTime.now();
    return 'il_restlist_${d.year}-${d.month}-${d.day}';
  }

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      final l = p.getStringList(_key) ?? const [];
      if (mounted) setState(() => checked = {for (final x in l) int.tryParse(x) ?? -1});
    });
  }

  Future<void> _toggle(int i) async {
    setState(() => checked.contains(i) ? checked.remove(i) : checked.add(i));
    final p = await SharedPreferences.getInstance();
    await p.setStringList(_key, [for (final x in checked) '$x']);
  }

  Map<String, dynamic> _stat(String id) {
    final g = data.rawSettings['gameStats'];
    if (g is Map && g[id] is Map) return Map<String, dynamic>.from(g[id] as Map);
    return {};
  }

  Future<void> _round(Map<String, dynamic> d) async {
    final id = '${d['sfGame']}';
    final games = Content.list('REST_GAMES');
    if (!games.any((g) => g['id'] == id)) return;
    final all = <String, dynamic>{};
    final cur = data.rawSettings['gameStats'];
    if (cur is Map) cur.forEach((k, v) => all['$k'] = v is Map ? Map<String, dynamic>.from(v) : v);
    final st = Map<String, dynamic>.from((all[id] is Map ? all[id] as Map : const {}));
    st['plays'] = ((st['plays'] is num ? (st['plays'] as num).toInt() : 0)) + 1;
    if (id == 'ttt') {
      if (d['cpu'] == true && d['result'] == 'X') st['wins'] = ((st['wins'] is num ? (st['wins'] as num).toInt() : 0)) + 1;
    } else {
      final sc = d['score'] is num ? (d['score'] as num).toInt() : 0;
      if (sc > (st['best'] is num ? (st['best'] as num).toInt() : 0)) st['best'] = sc;
    }
    all[id] = st;
    try {
      await Repo(widget.uid).setSetting('gameStats', all);
      data = data.copyWith(settingsPatch: {'gameStats': all});
      widget.onData(data);
      if (mounted) setState(() {});
    } catch (_) {}
  }

  Widget _card(Widget child, {EdgeInsets? pad}) => Container(
        margin: EdgeInsets.only(bottom: 12),
        padding: pad ?? EdgeInsets.all(14),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(22)),
        child: child,
      );

  Widget _head(String a, String b) => Padding(
        padding: EdgeInsets.only(bottom: 10),
        child: Row(children: [
          Text(a.toUpperCase(), style: TextStyle(fontFamily: 'Oswald', fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: 1.3, color: dim)),
          Spacer(),
          Text(b, style: TextStyle(fontFamily: 'JBMono', fontSize: 11, color: faint)),
        ]),
      );

  Widget _week() {
    final done = data.done;
    final now = DateTime.now();
    final dow = now.weekday - 1;
    final mon = DateTime(now.year, now.month, now.day).subtract(Duration(days: dow));
    DateTime? first;
    final trained = <DateTime>{};
    for (final s in done) {
      if (s.when == null) continue;
      final d = DateTime(s.when!.year, s.when!.month, s.when!.day);
      trained.add(d);
      if (first == null || d.isBefore(first)) first = d;
    }
    var workouts = 0, rests = 0;
    final dots = <Widget>[];
    const labels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    for (int i = 0; i < 7; i++) {
      final d = mon.add(Duration(days: i));
      Color? c;
      final isToday = i == dow;
      if (trained.contains(d)) {
        c = gold;
        workouts++;
      } else if (i <= dow && first != null && !d.isBefore(first)) {
        c = Color(0xFF4FC3B0);
        if (!isToday) rests++;
      }
      dots.add(Expanded(
        child: Column(children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(shape: BoxShape.circle, color: c, border: c == null ? Border.all(color: line) : (isToday ? Border.all(color: txt, width: 2) : null)),
          ),
          SizedBox(height: 4),
          Text(labels[i], style: TextStyle(fontSize: 11, color: dim)),
        ]),
      ));
    }
    final today = trained.contains(DateTime(now.year, now.month, now.day));
    return _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _head('This week', today ? 'Trained today' : 'Rest day today'),
      Row(children: dots),
      SizedBox(height: 8),
      Text(first == null ? 'Log a workout and your week fills in.' : '$workouts workout${workouts == 1 ? '' : 's'} · $rests rest day${rests == 1 ? '' : 's'} so far', style: TextStyle(fontSize: 12, color: dim)),
    ]));
  }

  Widget _recovery() {
    final rows = recoveryRows(data);
    final any = data.done.isNotEmpty;
    if (rows.isEmpty) {
      return _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _head('Recovery', any ? 'All rested' : 'No data yet'),
        Text(any ? 'Nothing trained in the last 3 weeks, so every muscle is fully recovered.' : 'Log your first workout and your muscle recovery shows up here.', style: TextStyle(fontSize: 13, color: dim, height: 1.4)),
      ]));
    }
    final ready = rows.where((r) => r.days == 0).length;
    return _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _head('Recovery', '$ready of ${rows.length} ready'),
      for (final r in rows)
        Padding(
          padding: EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            SizedBox(width: 78, child: Text(r.name, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: txt))),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Stack(children: [
                  Container(height: 8, color: panel3),
                  FractionallySizedBox(widthFactor: r.pct, child: Container(height: 8, color: r.days == 0 ? Color(0xFF4ADE80) : gold)),
                ]),
              ),
            ),
            SizedBox(
              width: 70,
              child: Text(
                r.days == 0 ? 'READY' : (r.hrs < 24 ? '${r.hrs} ${r.hrs == 1 ? 'HR' : 'HRS'}' : '${r.days} ${r.days == 1 ? 'DAY' : 'DAYS'}'),
                textAlign: TextAlign.right,
                style: TextStyle(fontFamily: 'JBMono', fontSize: 11, fontWeight: FontWeight.w700, color: r.days == 0 ? Color(0xFF4ADE80) : gold),
              ),
            ),
          ]),
        ),
    ]));
  }

  Widget _stretchCard() {
    final r = buildStretchRoutine(data);
    final n = r.steps.length;
    final mins = math.max(1, (n * 30 / 60).round());
    return _card(Row(children: [
      Container(width: 64, height: 64, padding: EdgeInsets.all(4), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)), child: _stretchPic(r.steps.first.st.id)),
      SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Stretch', style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w600, color: txt)),
          Text('$n stretches · $mins min\n${r.general ? 'Full body' : r.tight.take(3).join(', ')}', style: TextStyle(fontSize: 12, color: dim, height: 1.35)),
        ]),
      ),
      PressFx(child: GestureDetector(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StretchRunner(steps: r.steps))),
        child: Container(padding: EdgeInsets.symmetric(horizontal: 20, vertical: 10), decoration: BoxDecoration(color: Color(0xFF5EEAD4), borderRadius: BorderRadius.circular(14)), child: Text('Start', style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF06231F)))),
      )),
    ]));
  }

  Widget _list() => _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _head('Today’s rest list', '${checked.where((i) => i >= 0 && i < _restList.length).length} / ${_restList.length}'),
        for (int i = 0; i < _restList.length; i++)
          PressFx(child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _toggle(i),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(7), color: checked.contains(i) ? Color(0xFF5EEAD4) : Colors.transparent, border: Border.all(color: checked.contains(i) ? Color(0xFF5EEAD4) : line, width: 1.5)),
                  child: checked.contains(i) ? Icon(Icons.check, size: 15, color: Color(0xFF06231F)) : null,
                ),
                SizedBox(width: 12),
                Expanded(child: Text(_restList[i], style: TextStyle(fontSize: 14, color: checked.contains(i) ? dim : txt, decoration: checked.contains(i) ? TextDecoration.lineThrough : null))),
              ]),
            ),
          )),
      ]));

  Widget _tipCard() {
    final tips = Content.list('REST_TIPS');
    if (tips.isEmpty) return SizedBox.shrink();
    final d = DateTime.now();
    final i = (DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000) % tips.length;
    final t = tips[i];
    return PressFx(child: GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => TipScreen(start: i))),
      child: _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('REST DAY TIP', style: TextStyle(fontFamily: 'JBMono', fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1.2, color: gold)),
          Spacer(),
          Text('${i + 1} OF ${tips.length}', style: TextStyle(fontFamily: 'JBMono', fontSize: 10, color: faint)),
        ]),
        SizedBox(height: 8),
        Text('${t['title']}', style: TextStyle(fontFamily: 'Oswald', fontSize: 20, fontWeight: FontWeight.w600, color: txt)),
        SizedBox(height: 4),
        Text('${t['teaser']}', style: TextStyle(fontSize: 13, color: dim, height: 1.4)),
        SizedBox(height: 10),
        Row(children: [Text('READ MORE · 1 MIN', style: TextStyle(fontFamily: 'JBMono', fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1, color: dim)), Spacer(), Text('›', style: TextStyle(fontSize: 18, color: dim))]),
      ])),
    ));
  }

  Color _hex(String h) => Color(int.parse('FF${h.replaceAll('#', '')}', radix: 16));

  Widget _games() => Column(children: [
        for (final g in Content.list('REST_GAMES'))
          PressFx(child: GestureDetector(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => GameScreen(game: g, onRound: _round))),
            child: Container(
              margin: EdgeInsets.only(bottom: 10),
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(22)),
              child: Row(children: [
                Container(width: 56, height: 56, alignment: Alignment.center, decoration: BoxDecoration(color: _hex('${g['bg']}'), borderRadius: BorderRadius.circular(14)), child: SvgPicture.string('${g['icon']}', width: 34, height: 34)),
                SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${g['name']}', style: TextStyle(fontFamily: 'Oswald', fontSize: 17, fontWeight: FontWeight.w600, color: txt)),
                    Text('${g['desc']}', style: TextStyle(fontSize: 12, color: dim)),
                  ]),
                ),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('${(() {
                    final st = _stat('${g['id']}');
                    final v = g['stat'] == 'wins' ? st['wins'] : st['best'];
                    return v is num ? v.toInt() : 0;
                  })()}', style: TextStyle(fontFamily: 'Oswald', fontSize: 20, fontWeight: FontWeight.w700, color: gold)),
                  Text('${g['label']}', style: TextStyle(fontFamily: 'JBMono', fontSize: 9, color: faint, letterSpacing: 1)),
                ]),
              ]),
            ),
          )),
      ]);

  Widget _tabBtn(String id, String label) => Expanded(
        child: PressFx(child: GestureDetector(
          onTap: () => setState(() => tab = id),
          child: Container(
            padding: EdgeInsets.symmetric(vertical: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: tab == id ? gold : Colors.transparent, borderRadius: BorderRadius.circular(12)),
            child: Text(label, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: tab == id ? ink : dim)),
          ),
        )),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(backgroundColor: bg, elevation: 0, leading: PressFx(child: IconButton(icon: Icon(Icons.close, color: txt), onPressed: () => Navigator.pop(context))), title: Text('Rest Day Mode', style: TextStyle(fontFamily: 'Oswald', fontWeight: FontWeight.w600, color: txt))),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 4, 16, 30),
        children: [
          Container(
            margin: EdgeInsets.only(bottom: 14),
            padding: EdgeInsets.all(4),
            decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(14)),
            child: Row(children: [_tabBtn('recover', 'Recover'), _tabBtn('games', 'Games')]),
          ),
          if (tab == 'games') _games() else ...[_week(), _recovery(), _stretchCard(), _list(), _tipCard()],
        ],
      ),
    );
  }
}

class TipScreen extends StatefulWidget {
  TipScreen({super.key, required this.start});
  final int start;
  @override
  State<TipScreen> createState() => _TipState();
}

class _TipState extends State<TipScreen> {
  late int i = widget.start;
  @override
  Widget build(BuildContext context) {
    final tips = Content.list('REST_TIPS');
    final t = tips[i % tips.length];
    final body = [for (final p in (t['body'] as List)) '$p'];
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(backgroundColor: bg, elevation: 0, leading: PressFx(child: IconButton(icon: Icon(Icons.arrow_back, color: txt), onPressed: () => Navigator.pop(context))), title: Text('Rest Day Tip', style: TextStyle(fontFamily: 'Oswald', fontWeight: FontWeight.w600, color: txt))),
      body: ListView(padding: EdgeInsets.fromLTRB(20, 8, 20, 20), children: [
        Text('${t['tag']} · 1 MIN READ', style: TextStyle(fontFamily: 'JBMono', fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.2, color: Color(0xFF5EEAD4))),
        SizedBox(height: 8),
        Text('${t['title']}', style: TextStyle(fontFamily: 'Oswald', fontSize: 30, fontWeight: FontWeight.w700, height: 1.1, color: txt)),
        SizedBox(height: 14),
        for (final p in body) Padding(padding: EdgeInsets.only(bottom: 12), child: _rich(p)),
        Text('General guidance, not medical advice.', style: TextStyle(fontSize: 12, color: faint)),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(children: [
            Expanded(child: PressFx(child: OutlinedButton(onPressed: () => Navigator.pop(context), style: OutlinedButton.styleFrom(minimumSize: Size.fromHeight(48), side: BorderSide(color: line), foregroundColor: txt), child: Text('Close')))),
            SizedBox(width: 10),
            Expanded(child: PressFx(child: FilledButton(onPressed: () => setState(() => i = (i + 1) % tips.length), style: FilledButton.styleFrom(minimumSize: Size.fromHeight(48), backgroundColor: gold, foregroundColor: ink), child: Text('Next tip', style: TextStyle(fontWeight: FontWeight.w800))))),
          ]),
        ),
      ),
    );
  }

  Widget _rich(String s) {
    final spans = <TextSpan>[];
    final parts = s.split('**');
    for (int k = 0; k < parts.length; k++) {
      spans.add(TextSpan(text: parts[k], style: k.isOdd ? TextStyle(fontWeight: FontWeight.w700, color: txt) : null));
    }
    return Text.rich(TextSpan(children: spans, style: TextStyle(fontSize: 15.5, height: 1.5, color: dim)));
  }
}

class StretchRunner extends StatefulWidget {
  StretchRunner({super.key, required this.steps});
  final List<StretchStep> steps;
  @override
  State<StretchRunner> createState() => _StretchRunnerState();
}

class _StretchRunnerState extends State<StretchRunner> {
  static const total = 30;
  int i = 0;
  double remain = total.toDouble();
  bool paused = false, done = false;
  Timer? timer;
  DateTime last = DateTime.now();

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(Duration(milliseconds: 250), (_) => _tick());
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  void _tick() {
    final now = DateTime.now();
    final dt = math.min(500, now.difference(last).inMilliseconds) / 1000;
    last = now;
    if (paused || done) return;
    setState(() => remain -= dt);
    if (remain <= 0) _next();
  }

  void _next() {
    if (i >= widget.steps.length - 1) {
      timer?.cancel();
      HapticFeedback.mediumImpact();
      setState(() => done = true);
      return;
    }
    HapticFeedback.lightImpact();
    setState(() {
      i++;
      remain = total.toDouble();
      last = DateTime.now();
    });
  }

  @override
  Widget build(BuildContext context) {
    final teal = Color(0xFF5EEAD4);
    if (done) {
      final seen = <String>[];
      for (final s in widget.steps) {
        for (final b in s.st.buckets) {
          if (!seen.contains(b)) seen.add(b);
        }
      }
      return Scaffold(
        backgroundColor: bg,
        appBar: AppBar(backgroundColor: bg, elevation: 0, leading: PressFx(child: IconButton(icon: Icon(Icons.close, color: txt), onPressed: () => Navigator.pop(context))), title: Text('Stretch', style: TextStyle(fontFamily: 'Oswald', color: txt))),
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.check_circle_outline, size: 64, color: teal),
            SizedBox(height: 12),
            Text('Stretch done', style: TextStyle(fontFamily: 'Oswald', fontSize: 28, fontWeight: FontWeight.w700, color: txt)),
            SizedBox(height: 6),
            Text('Nice work. Your muscles will thank you.', style: TextStyle(color: dim)),
            SizedBox(height: 16),
            Text('${widget.steps.length} stretches · ${math.max(1, (widget.steps.length * total / 60).round())} minutes', style: TextStyle(fontFamily: 'JBMono', color: txt)),
            SizedBox(height: 12),
            Wrap(spacing: 6, children: [for (final m in seen) Chip(label: Text(m.toUpperCase(), style: TextStyle(fontSize: 11)), backgroundColor: panel2)]),
          ]),
        ),
        bottomNavigationBar: SafeArea(child: Padding(padding: EdgeInsets.all(16), child: PressFx(child: FilledButton(onPressed: () => Navigator.pop(context), style: FilledButton.styleFrom(minimumSize: Size.fromHeight(52), backgroundColor: teal, foregroundColor: Color(0xFF06231F)), child: Text('Back to Rest Day', style: TextStyle(fontWeight: FontWeight.w800)))))),
      );
    }
    final step = widget.steps[i];
    final st = step.st;
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        leading: PressFx(child: IconButton(icon: Icon(Icons.close, color: txt), onPressed: () => Navigator.pop(context))),
        title: Text('Stretch', style: TextStyle(fontFamily: 'Oswald', color: txt)),
        actions: [Center(child: Padding(padding: EdgeInsets.only(right: 16), child: Text('${i + 1} OF ${widget.steps.length}', style: TextStyle(fontFamily: 'JBMono', fontSize: 11, color: dim))))],
      ),
      body: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 0),
        child: Column(children: [
          Row(children: [
            for (int k = 0; k < widget.steps.length; k++) Expanded(child: Container(height: 4, margin: EdgeInsets.symmetric(horizontal: 2), decoration: BoxDecoration(color: k < i ? teal : (k == i ? teal.withOpacity(.55) : panel3), borderRadius: BorderRadius.circular(2)))),
          ]),
          SizedBox(height: 16),
          Text(st.name, style: TextStyle(fontFamily: 'Oswald', fontSize: 26, fontWeight: FontWeight.w700, color: txt)),
          SizedBox(height: 6),
          Wrap(spacing: 6, children: [
            for (final b in st.buckets) Chip(label: Text(b.toUpperCase(), style: TextStyle(fontSize: 10.5)), backgroundColor: panel2, visualDensity: VisualDensity.compact),
            if (step.side.isNotEmpty) Chip(label: Text(step.side, style: TextStyle(fontSize: 10.5, color: Color(0xFF06231F))), backgroundColor: teal, visualDensity: VisualDensity.compact),
          ]),
          Expanded(
            child: Container(
              margin: EdgeInsets.symmetric(vertical: 10),
              padding: EdgeInsets.all(8),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
              child: Transform.scale(scaleX: step.side == 'RIGHT SIDE' ? -1 : 1, child: _stretchPic(st.id)),
            ),
          ),
          Text('${st.cue} Never push into pain.', style: TextStyle(fontSize: 14, color: dim, height: 1.4)),
          SizedBox(height: 12),
        ]),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 4, 16, 14),
          child: Row(children: [
            SizedBox(width: 92, height: 92, child: CustomPaint(painter: _RingPainter(1 - (remain / total).clamp(0, 1).toDouble(), teal, panel3), child: Center(child: Text('${remain.ceil().clamp(0, 99)}', style: TextStyle(fontFamily: 'JBMono', fontWeight: FontWeight.w700, fontSize: 26, color: txt))))),
            SizedBox(width: 14),
            Expanded(child: PressFx(child: OutlinedButton(onPressed: () => setState(() {
                  paused = !paused;
                  last = DateTime.now();
                }), style: OutlinedButton.styleFrom(minimumSize: Size.fromHeight(50), side: BorderSide(color: line), foregroundColor: txt), child: Text(paused ? 'Resume' : 'Pause')))),
            SizedBox(width: 10),
            Expanded(child: PressFx(child: FilledButton(onPressed: _next, style: FilledButton.styleFrom(minimumSize: Size.fromHeight(50), backgroundColor: teal, foregroundColor: Color(0xFF06231F)), child: Text(i == widget.steps.length - 1 ? 'Finish' : 'Skip', style: TextStyle(fontWeight: FontWeight.w800))))),
          ]),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.f, this.fg, this.bgc);
  final double f;
  final Color fg;
  final Color bgc;
  @override
  void paint(Canvas c, Size s) {
    final r = Rect.fromCircle(center: s.center(Offset.zero), radius: s.width / 2 - 6);
    c.drawArc(r, 0, math.pi * 2, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 8..color = bgc);
    c.drawArc(r, -math.pi / 2, math.pi * 2 * f, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 8..strokeCap = StrokeCap.round..color = fg);
  }

  @override
  bool shouldRepaint(covariant _RingPainter o) => o.f != f;
}

class GameScreen extends StatefulWidget {
  GameScreen({super.key, required this.game, required this.onRound});
  final Map<String, dynamic> game;
  final Future<void> Function(Map<String, dynamic>) onRound;
  @override
  State<GameScreen> createState() => _GameState();
}

class _GameState extends State<GameScreen> {
  late final WebViewController ctl;
  bool ready = false;

  @override
  void initState() {
    super.initState();
    final file = '${widget.game['src']}'.replaceFirst('games/', '');
    ctl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Color(0xFF0B0D10))
      ..addJavaScriptChannel('SFGame', onMessageReceived: (m) {
        try {
          final d = Map<String, dynamic>.from(jsonDecode(m.message) as Map);
          if (d['type'] == 'round') widget.onRound(d);
        } catch (_) {}
      })
      ..setNavigationDelegate(NavigationDelegate(onPageFinished: (_) {
        if (mounted) setState(() => ready = true);
      }))
      ..loadFlutterAsset('assets/web/$file');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Color(0xFF0B0D10),
      body: SafeArea(
        child: Stack(children: [
          Positioned.fill(child: WebViewWidget(controller: ctl)),
          if (!ready) Center(child: CircularProgressIndicator(color: gold)),
          Positioned(
            top: 6,
            left: 6,
            child: PressFx(child: GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Container(width: 40, height: 40, decoration: BoxDecoration(color: Color(0x99000000), shape: BoxShape.circle), child: Icon(Icons.close, color: Colors.white)),
            )),
          ),
        ]),
      ),
    );
  }
}
