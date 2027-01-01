import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'coach.dart';
import 'ex_lib.dart';
import 'ex_pic.dart';
import 'hold_timer.dart';
import 'gyms.dart';
import 'models.dart';
import 'repo.dart';
import 'rest_timer.dart';
import 'theme.dart';
import 'widgets.dart';

Widget _chipSel(String t, bool on, VoidCallback f) => PressFx(child: GestureDetector(
      onTap: f,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(color: on ? gold : panel2, borderRadius: BorderRadius.circular(99), border: Border.all(color: on ? gold : line)),
        child: Text(t, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: on ? ink : dim)),
      ),
    ));

Widget _lbl(String t) => Padding(padding: EdgeInsets.only(top: 16, bottom: 8), child: Text(t, style: TextStyle(fontFamily: 'JBMono', fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1.3, color: faint)));

Widget coachSay(String text) => Container(
      padding: EdgeInsets.all(14),
      decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(16), border: Border.all(color: gold.withOpacity(.3))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(width: 30, height: 30, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: gold), child: Text('✦', style: TextStyle(fontSize: 15, color: ink))),
        SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('COACH', style: TextStyle(fontFamily: 'JBMono', fontSize: 9.5, fontWeight: FontWeight.w700, letterSpacing: 1.4, color: gold)),
          SizedBox(height: 3),
          Text(text, style: TextStyle(fontSize: 14.5, height: 1.4, color: txt)),
        ])),
      ]),
    );

// ------------------------------------------------------------------ plan screen

class CoachPlanScreen extends StatefulWidget {
  CoachPlanScreen({super.key, required this.data, required this.uid, required this.onData, required this.timer});
  final UserData data;
  final String uid;
  final void Function(UserData) onData;
  final RestTimer timer;
  @override
  State<CoachPlanScreen> createState() => _CoachPlanState();
}

class _CoachPlanState extends State<CoachPlanScreen> {
  late final CoachOpts o = CoachOpts(focus: coachDefaultFocus(widget.data));
  late CoachPlan plan = coachBuild(widget.data, o);
  bool busy = false;

  void _re() => setState(() => plan = coachBuild(widget.data, o));

  Future<void> _start() async {
    final act = widget.data.active;
    if (act != null && act.exercises.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Finish or reset your current workout first.')));
      return;
    }
    if (plan.items.isEmpty) return;
    setState(() => busy = true);
    try {
      final m = await Repo(widget.uid).startCoachPlan('Coach: ${plan.label}', coachSessionMeta(plan), [
        for (final it in plan.items) {'name': it.name, 'muscle': it.muscle, 'coach': it.toCoach()}
      ], reuseId: act?.id);
      final d = widget.data.withSession(WorkoutSession.fromMap(m));
      widget.onData(d);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => CoachModeScreen(data: d, uid: widget.uid, onData: widget.onData, timer: widget.timer)));
    } on SaveException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not start. Check your internet.')));
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final days = coachDays(d);
    final dayKeys = [...days.map((x) => x.key)];
    if (!dayKeys.contains('full') && !dayKeys.contains('upper')) dayKeys.add('full');
    const dayLabel = {'push': 'Push', 'pull': 'Pull', 'legs': 'Legs', 'upper': 'Upper', 'lower': 'Lower', 'full': 'Full body'};
    final fullFocus = o.focus == 'general' || o.focus == 'endurance' || o.focus == 'calisthenics';
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(backgroundColor: bg, elevation: 0, leading: PressFx(child: IconButton(icon: Icon(Icons.close, color: txt), onPressed: () => Navigator.pop(context))), title: Text('Coach me', style: TextStyle(fontFamily: 'Oswald', fontWeight: FontWeight.w600, color: txt))),
      body: ListView(padding: EdgeInsets.fromLTRB(16, 0, 16, 120), children: [
        coachSay('Tell me how you feel and I build today’s workout from your own numbers.'),
        _lbl('TRAINING FOR'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final k in coachFocusMeta.keys) _chipSel('${coachFocusMeta[k]![2]} ${coachFocusMeta[k]![0]}', o.focus == k, () {
            o.focus = k;
            _re();
          })
        ]),
        if (!fullFocus) ...[
          _lbl('DAY'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _chipSel('🧠 Coach decides', o.day == 'auto', () {
              o.day = 'auto';
              _re();
            }),
            for (final k in dayKeys)
              _chipSel(dayLabel[k] ?? k, o.day == k, () {
                o.day = k;
                _re();
              }),
          ]),
        ],
        _lbl('ENERGY'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final e in const [['low', '🪫 Low'], ['normal', '🙂 Normal'], ['fired', '🔥 Fired up']])
            _chipSel(e[1], o.energy == e[0], () {
              o.energy = e[0];
              _re();
            }),
        ]),
        _lbl('TIME'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final t in [30, 45, 60])
            _chipSel('$t min', o.time == t, () {
              o.time = t;
              _re();
            }),
        ]),
        _lbl('ANYTHING ACHING?'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final a in ['none', 'Shoulder', 'Knee', 'Back'])
            _chipSel(a == 'none' ? 'All good' : a, o.ache == a, () {
              o.ache = a;
              _re();
            }),
        ]),
        SizedBox(height: 22),
        Container(
          padding: EdgeInsets.all(16),
          decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(20), border: Border.all(color: gold.withOpacity(.4))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(plan.title, style: TextStyle(fontFamily: 'Oswald', fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: .6, color: txt)),
            SizedBox(height: 2),
            Text('About ${plan.est} min · ${plan.items.length} moves · ${plan.totalSets} sets', style: TextStyle(fontFamily: 'JBMono', fontSize: 11.5, color: dim)),
            SizedBox(height: 10),
            Text(plan.hype, style: TextStyle(fontSize: 14, color: txt, height: 1.4)),
            for (final w in plan.why) Padding(padding: EdgeInsets.only(top: 6), child: Text('• $w', style: TextStyle(fontSize: 13, color: dim, height: 1.35))),
            for (final w in plan.notes) Padding(padding: EdgeInsets.only(top: 6), child: Text('• $w', style: TextStyle(fontSize: 13, color: gold, height: 1.35))),
            SizedBox(height: 12),
            for (int i = 0; i < plan.items.length; i++) _item(i),
            if (plan.items.isEmpty) Text('No exercises found for this setup. Try another day or focus.', style: TextStyle(color: dim)),
          ]),
        ),
        SizedBox(height: 10),
        Center(child: PressFx(child: TextButton(onPressed: () {
          o.optIdx++;
          _re();
        }, child: Text('Not feeling it? Try another plan', style: TextStyle(color: dim))))),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 6, 16, 12),
          child: PressFx(child: GestureDetector(
            onTap: busy ? null : _start,
            child: Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(vertical: 16),
              decoration: BoxDecoration(color: busy || plan.items.isEmpty ? panel3 : gold, borderRadius: BorderRadius.circular(18)),
              child: Text('START THIS PLAN', textAlign: TextAlign.center, style: TextStyle(fontFamily: 'Oswald', fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 1.5, color: ink)),
            ),
          )),
        ),
      ),
    );
  }

  Widget _item(int i) {
    final it = plan.items[i];
    final d = widget.data;
    final kg = (it.t['kg'] as num?)?.toDouble();
    final hold = it.t['hold'] == true;
    final tag = '${it.t['tag'] ?? ''}';
    final lastTxt = '${it.t['lastTxt'] ?? ''}';
    final lastKg = (it.t['lastKg'] as num?)?.toDouble() ?? 0;
    final isNew = it.t['isNew'] == true;
    String sub;
    if (isNew && kg == null) {
      sub = 'New \u00b7 find your weight';
    } else {
      final sp = <String>[];
      if (lastTxt.isNotEmpty) sp.add('Last $lastTxt');
      if (kg != null && kg > 0) {
        final up = lastKg > 0 && kg > lastKg, same = lastKg > 0 && kg == lastKg;
        sp.add(up ? 'try ${d.w(kg)} ${d.unit}' : (same ? 'match it' : '${d.w(kg)} ${d.unit}'));
      }
      if (tag.isNotEmpty && tag != 'New' && lastTxt.isEmpty) sp.add(tag);
      sub = sp.join(' \u00b7 ');
    }
    final reps = (it.t['reps'] as int?) ?? 8;
    return Container(
      margin: EdgeInsets.only(bottom: 8),
      padding: EdgeInsets.fromLTRB(10, 10, 4, 10),
      decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(18)),
      child: Row(children: [
        Container(width: 26, height: 26, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: gold.withOpacity(.2)), child: Text('${i + 1}', style: TextStyle(fontFamily: 'JBMono', fontSize: 12, fontWeight: FontWeight.w700, color: gold))),
        SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(it.name, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: txt)),
            if (sub.isNotEmpty) Padding(padding: EdgeInsets.only(top: 2), child: Text(sub, style: TextStyle(fontSize: 12, color: dim))),
          ]),
        ),
        Text('${it.sets} \u00d7 $reps${hold ? 's' : ''}', style: TextStyle(fontFamily: 'JBMono', fontSize: 13, fontWeight: FontWeight.w700, color: txt)),
        PressFx(child: IconButton(
          icon: Icon(Icons.more_horiz, color: dim, size: 22),
          onPressed: () => setState(() => coachSwap(widget.data, plan, i, o)),
        )),
      ]),
    );
  }
}

// ------------------------------------------------------------------ guided mode

class CoachModeScreen extends StatefulWidget {
  CoachModeScreen({super.key, required this.data, required this.uid, required this.onData, required this.timer});
  final UserData data;
  final String uid;
  final void Function(UserData) onData;
  final RestTimer timer;
  @override
  State<CoachModeScreen> createState() => _CoachModeState();
}

class _CoachModeState extends State<CoachModeScreen> {
  late UserData data = widget.data;
  String stage = 'intro';
  bool busy = false, pr = false;
  String? feel, note, lastExId, doneExId;
  bool manual = false, confirmRest = false;
  final wCtl = TextEditingController();
  final rCtl = TextEditingController();
  final manualCtl = TextEditingController();
  ({double kg, int reps})? prefill;

  Repo get repo => Repo(widget.uid);
  WorkoutSession? get s => data.active;

  @override
  void initState() {
    super.initState();
    final ss = s;
    if (ss != null) stage = _autoStage(ss);
    widget.timer.addListener(_timerChanged);
    HoldStore.rev.addListener(_holdChanged);
    HoldStore.load();
  }

  void _holdChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.timer.removeListener(_timerChanged);
    HoldStore.rev.removeListener(_holdChanged);
    wCtl.dispose();
    rCtl.dispose();
    manualCtl.dispose();
    super.dispose();
  }

  void _timerChanged() {
    if (stage == 'rest' && !widget.timer.running && mounted) _go('set');
    if (mounted) setState(() {});
  }

  String _autoStage(WorkoutSession ss) {
    final cur = coachCurrent(ss);
    if (cur == null) return 'finale';
    final any = ss.exercises.any((e) => e.coach != null && (e.sets.isNotEmpty || e.coach!['skipped'] == true));
    if (!any) return 'intro';
    return cur.sets.isNotEmpty ? 'set' : 'move';
  }

  double _toKg(double v) => v / data.factor;
  String _fmtW(double kg) => data.w(kg);

  void _go(String st) {
    setState(() {
      confirmRest = false;
      if (st != stage) feel = null;
      stage = st;
      if (st != 'set') prefill = null;
      if (st == 'set') {
        _typeHold = prefill != null;
        _fillFields();
      }
    });
  }

  bool _typeHold = false; // a hold: the seconds box is open (after STOP, or to type it)
  double _filledKg = 0; // the exact weight the box was filled with

  void _fillFields() {
    final ex = coachCurrent(s!);
    if (ex == null) return;
    final c = ex.coach!;
    final kg = prefill?.kg ?? (c['kg'] as num?)?.toDouble() ?? 0;
    final reps = prefill?.reps ?? ((c['reps'] as num?)?.toInt() ?? 8);
    _filledKg = kg;
    wCtl.text = kg > 0 ? _fmtW(kg) : '';
    rCtl.text = '$reps';
  }

  int _pend = 0;

  Future<bool> _run(Future<Map<String, dynamic>> Function() op) async {
    if (busy) return false;
    // Show the change at once; the real save runs behind it (no waiting after you log a set).
    final tape = <String>[];
    final pre = await Repo.preview(op, tape);
    if (pre != null && mounted) {
      data = data.withSession(WorkoutSession.fromMap(pre));
      widget.onData(data);
      _pend++;
      Repo.replay(tape, op).then((m) {
        _pend--;
        if (_pend == 0 && mounted) {
          data = data.withSession(WorkoutSession.fromMap(m));
          widget.onData(data);
          setState(() {});
        }
      }).catchError((Object e) {
        _pend--;
        _snack(e is SaveException ? e.message : 'Could not save. Check your internet and try again.');
      });
      return true;
    }
    setState(() => busy = true);
    var ok = false;
    try {
      final m = await op();
      data = data.withSession(WorkoutSession.fromMap(m));
      widget.onData(data);
      ok = true;
    } on SaveException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('Could not save. Check your internet and try again.');
    }
    if (mounted) setState(() => busy = false);
    return ok;
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  void _ensureRest(Exercise ex) {
    if (!widget.timer.running) {
      final r = (ex.coach?['rest'] as num?)?.toInt() ?? 0;
      widget.timer.start(r > 0 ? r : data.restSeconds);
    }
  }

  Future<void> _logSet(Exercise ex) async {
    final c = ex.coach!;
    final hold = c['hold'] == true;
    var reps = int.tryParse(rCtl.text.trim()) ?? ((c['reps'] as num?)?.toInt() ?? 8);
    if (reps < 1) reps = (c['reps'] as num?)?.toInt() ?? 8;
    if (reps > (hold ? 3600 : 999)) reps = hold ? 3600 : 999;
    var kg = (c['kg'] as num?)?.toDouble() ?? 0;
    final tw = double.tryParse(wCtl.text.trim().replaceAll(',', '.'));
    if (!hold && tw != null && tw > 0 && tw < 2000) kg = _filledKg > 0 && wCtl.text.trim() == _fmtW(_filledKg) ? _filledKg : roundNice(_toKg(tw));
    if (hold) kg = 0;
    final prKind = (c['isNew'] == true) ? null : data.prKind(ex.name, kg, reps);
    final ok = await _run(() => repo.addSet(s!.id, ex.id, newId(), kg, reps, prType: prKind));
    if (!ok) return;
    if (kg > 0 && !hold) await _run(() => repo.coachPatch(s!.id, ex.id, {'kg': roundNice(kg)}));
    if (data.haptic && prKind != null) HapticFeedback.mediumImpact();
    final ex2 = s!.exercises.firstWhere((e) => e.id == ex.id);
    pr = prKind != null && c['isNew'] != true;
    lastExId = ex.id;
    final n = (ex2.coach?['sets'] as num?)?.toInt() ?? 3;
    note = null;
    if (ex2.sets.length >= n) {
      if (coachCurrent(s!) != null) {
        _ensureRest(ex2);
        doneExId = ex.id;
        _go('moveDone');
      } else {
        _go('finale');
      }
    } else {
      _ensureRest(ex2);
      _go(((ex2.coach?['kg'] as num?) ?? 0) > 0 && !hold ? 'feel' : 'rest');
    }
  }

  double _step(double kg) => data.unit == 'lb' ? 5 / 2.2046226 : ((kg < 20 && coachLevel(data) != 'advanced') ? 1 : 2.5);

  Future<void> _feelNext(Exercise ex) async {
    final c = ex.coach!;
    final kg = (c['kg'] as num?)?.toDouble() ?? 0;
    final st = _step(kg);
    double nk = kg;
    if (feel == 'easy') {
      nk = coachRoundKg(data, kg + st);
      note = 'Going up a little next set.';
    } else if (feel == 'hard') {
      nk = math.max(st, coachRoundKg(data, kg - st));
      note = 'Coming down a little next set.';
    } else {
      note = 'Same weight next set.';
    }
    if (nk != kg) await _run(() => repo.coachPatch(s!.id, ex.id, {'kg': roundNice(nk)}));
    _go('rest');
  }

  Future<void> _finish() async {
    final ss = s!;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: Text('Finish workout?'),
        content: Text('${ss.setCount} sets across ${ss.exerciseCount} exercises. Exercises with no sets are left out.'),
        actions: [PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Not yet'))), PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Finish')))],
      ),
    );
    if (yes != true) return;
    widget.timer.stop();
    final ok = await _run(() => repo.finishSession(ss.id));
    if (ok) unawaited(GymPlaces.record(ss.id));
    if (ok && mounted) Navigator.pop(context);
  }

  // ---------- pieces

  Widget _tiles(WorkoutSession ss) {
    final exs = coachExercises(ss);
    var curSeen = false;
    return SizedBox(
      height: 44,
      child: ListView(scrollDirection: Axis.horizontal, children: [
        for (int i = 0; i < exs.length; i++)
          Builder(builder: (_) {
            final e = exs[i];
            final n = (e.coach!['sets'] as num?)?.toInt() ?? 3;
            final done = e.coach!['skipped'] == true || e.sets.length >= n;
            var cur = false;
            if (!done && !curSeen) {
              cur = true;
              curSeen = true;
            }
            return Container(
              width: 40,
              height: 40,
              margin: EdgeInsets.only(right: 6),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(12), border: Border.all(color: cur ? gold : (done ? ok : line), width: cur ? 2 : 1.2)),
              child: done ? Icon(Icons.check, size: 18, color: ok) : Text('${i + 1}', style: TextStyle(fontFamily: 'JBMono', fontWeight: FontWeight.w700, color: cur ? gold : dim)),
            );
          }),
      ]),
    );
  }

  Widget _primary(String t, VoidCallback? f) => PressFx(child: GestureDetector(
        onTap: busy ? null : f,
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.symmetric(vertical: 17),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: busy || f == null ? panel3 : gold, borderRadius: BorderRadius.circular(18)),
          child: Text(t, style: TextStyle(fontFamily: 'Oswald', fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 2, color: ink)),
        ),
      ));

  Widget _ghost(String t, VoidCallback f) => PressFx(child: GestureDetector(
        onTap: busy ? null : f,
        child: Container(width: double.infinity, padding: EdgeInsets.symmetric(vertical: 14), alignment: Alignment.center, child: Text(t, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: dim))),
      ));

  Widget _field(TextEditingController c, String label, {bool decimal = false}) => Expanded(
        child: Container(
          padding: EdgeInsets.fromLTRB(14, 8, 14, 6),
          decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(20)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label.toUpperCase(), style: TextStyle(fontFamily: 'JBMono', fontSize: 10, color: faint, letterSpacing: 1)),
            TextField(
              controller: c,
              keyboardType: TextInputType.numberWithOptions(decimal: decimal),
              style: TextStyle(fontFamily: 'Oswald', fontSize: 30, fontWeight: FontWeight.w700, color: txt),
              decoration: InputDecoration(border: InputBorder.none, isDense: true, contentPadding: EdgeInsets.symmetric(vertical: 4)),
            ),
          ]),
        ),
      );

  String _hint(Exercise ex) {
    final c = ex.coach!;
    final n = ex.sets.length;
    final hold = c['hold'] == true;
    if (n > 0) {
      final p = ex.sets.last;
      final tgtReps = (c['reps'] as num?)?.toInt() ?? 8;
      String tail;
      if (p.reps >= tgtReps) {
        tail = 'Right on target — repeat it.';
      } else {
        final d = tgtReps - p.reps;
        tail = '$d${hold ? 's' : ' rep${d == 1 ? '' : 's'}'} short — keep the weight, rest a little longer.';
      }
      return 'Set $n: ${coachSetTxt(data, p.kg, p.reps, hold)}. $tail';
    }
    final tip = coachTip(ex.name);
    if (c['auto'] == true) return 'Added by you. Aim for ${c['reps']} clean reps.${tip.isEmpty ? '' : ' $tip'}';
    if (c['isNew'] == true) return 'New one for you — start light and find a weight you can hit for ${c['reps']} clean reps.${tip.isEmpty ? '' : ' $tip'}';
    final base = '${c['here'] == true ? 'Last time here' : 'Last time'}: ${c['lastTxt']}. ';
    final kg = (c['kg'] as num?)?.toDouble();
    final reps = (c['reps'] as num?)?.toInt() ?? 8;
    if (c['light'] == true) return '${base}Easy day — about 10% lighter, keep it crisp.';
    switch ('${c['tag']}') {
      case 'Heavy':
        return '${base}Today is heavy: ${(kg ?? 0) > 0 ? coachSetTxt(data, kg, reps, false) : '$reps reps'}, and rest 2–3 minutes between sets.';
      case 'Light + reps':
        return '${base}Today is lighter: ${(kg ?? 0) > 0 ? coachSetTxt(data, kg, reps, false) : '$reps reps'} with short rests.';
      case 'Add weight':
        return '${base}You topped your rep range — time for more weight.';
      case '+5s':
        return '${base}Hold it 5 seconds longer.';
    }
    return '${base}Beat it by one rep.${tip.isEmpty ? '' : ' $tip'}';
  }

  Widget _body(WorkoutSession ss) {
    final ex = coachCurrent(ss);
    final c = ex?.coach;
    switch (stage) {
      case 'intro':
        final meta = ss.coach ?? const {};
        final why = [for (final w in (meta['why'] as List? ?? const [])) '$w'];
        return _scroll([
          coachSay('${meta['hype'] ?? 'Let’s work.'}'),
          SizedBox(height: 18),
          Text('${meta['title'] ?? ss.title}'.toUpperCase(), style: TextStyle(fontFamily: 'Oswald', fontSize: 28, fontWeight: FontWeight.w700, color: txt)),
          SizedBox(height: 4),
          Text('About ${meta['est'] ?? 30} min · ${meta['plannedEx'] ?? coachExercises(ss).length} moves · ${meta['plannedSets'] ?? ''} sets', style: TextStyle(fontFamily: 'JBMono', fontSize: 12, color: dim)),
          SizedBox(height: 14),
          for (final w in why) Padding(padding: EdgeInsets.only(bottom: 6), child: Text('• $w', style: TextStyle(fontSize: 14, color: dim, height: 1.4))),
        ], _primary('LET’S GO', () => _go(ex == null ? 'finale' : (ex.sets.isNotEmpty ? 'set' : 'move'))));
      case 'move':
        if (ex == null) return SizedBox.shrink();
        final n = (c!['sets'] as num?)?.toInt() ?? 3;
        return _scroll([
          Row(children: [
            if (ExPic.has(ex.name)) ...[ExPic(name: ex.name, size: 84), SizedBox(width: 14)],
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(ex.name.toUpperCase(), style: TextStyle(fontFamily: 'Oswald', fontSize: 24, fontWeight: FontWeight.w700, color: txt)),
              SizedBox(height: 4),
              Text('${ex.muscle.toUpperCase()} · $n SETS', style: TextStyle(fontFamily: 'JBMono', fontSize: 11, color: dim)),
            ])),
          ]),
          SizedBox(height: 16),
          coachSay(_hint(ex)),
          SizedBox(height: 16),
          for (final e in coachHow(ex.name).asMap().entries)
            Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(width: 24, height: 24, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: panel3), child: Text('${e.key + 1}', style: TextStyle(fontFamily: 'JBMono', fontSize: 11, fontWeight: FontWeight.w700, color: gold))),
                SizedBox(width: 12),
                Expanded(child: Text(e.value, style: TextStyle(fontSize: 14.5, height: 1.4, color: txt))),
              ]),
            ),
        ], Column(children: [
          _primary('START', () {
            final needsWeight = c['kg'] == null;
            if (needsWeight && _bwLike(ex.name)) {
              _run(() => repo.coachPatch(ss.id, ex.id, {'kg': 0.0})).then((_) => _go('set'));
            } else if (needsWeight) {
              manual = false;
              _go('weight');
            } else {
              _go('set');
            }
          }),
          _ghost('Skip this exercise', () async {
            await _run(() => repo.coachPatch(ss.id, ex.id, {'skipped': true}));
            widget.timer.stop();
            _go(coachCurrent(s!) != null ? 'move' : 'finale');
          }),
        ]));
      case 'weight':
        if (ex == null) return SizedBox.shrink();
        final st = _starts(ex.name);
        return _scroll([
          coachSay('First time on ${ex.name}. Pick an easy starting weight — you can change it after every set.'),
          SizedBox(height: 18),
          if (!manual) ...[
            _bigChoice('Just light', '${_fmtW(st.$1)} ${data.unit}', () async {
              await _run(() => repo.coachPatch(ss.id, ex.id, {'kg': roundNice(st.$1)}));
              _go('set');
            }),
            SizedBox(height: 10),
            _bigChoice('A little more', '${_fmtW(st.$2)} ${data.unit}', () async {
              await _run(() => repo.coachPatch(ss.id, ex.id, {'kg': roundNice(st.$2)}));
              _go('set');
            }),
            SizedBox(height: 10),
            _bigChoice('Type my own', '', () => setState(() => manual = true)),
          ] else ...[
            Row(children: [_field(manualCtl, data.unit, decimal: true)]),
          ],
        ], manual
            ? Column(children: [
                _primary('SAVE', () async {
                  final v = double.tryParse(manualCtl.text.trim().replaceAll(',', '.'));
                  final kg = (v != null && v > 0 && v < 2000) ? _toKg(v) : st.$1;
                  await _run(() => repo.coachPatch(ss.id, ex.id, {'kg': roundNice(kg)}));
                  _go('set');
                }),
                _ghost('Back', () => setState(() => manual = false)),
              ])
            : null);
      case 'set':
        if (ex == null) return SizedBox.shrink();
        final n = (c!['sets'] as num?)?.toInt() ?? 3;
        final hold = c['hold'] == true;
        final bw = (c['kg'] as num?)?.toDouble() == 0 && c['bw'] == true;
        final running = hold && HoldStore.exId == ex.id;
        return _scroll([
          Text('SET ${ex.sets.length + 1} OF $n', style: TextStyle(fontFamily: 'JBMono', fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1.5, color: gold)),
          SizedBox(height: 6),
          Text(ex.name.toUpperCase(), style: TextStyle(fontFamily: 'Oswald', fontSize: 24, fontWeight: FontWeight.w700, color: txt)),
          SizedBox(height: 14),
          coachSay(_hint(ex)),
          SizedBox(height: 16),
          if (running)
            HoldClock(
              target: (c['reps'] as num?)?.toInt(),
              before: 'Goal',
              after: 'Goal done',
              onStop: (sec) => setState(() {
                rCtl.text = '$sec';
                _typeHold = true;
              }),
            )
          else if (!hold || _typeHold)
            Row(children: [
              if (!hold && !bw) ...[_field(wCtl, data.unit, decimal: true), SizedBox(width: 12)],
              if (hold) ...[HoldStep(ctl: rCtl, by: -1, onChanged: () => setState(() {})), SizedBox(width: 10)],
              _field(rCtl, hold ? 'seconds' : 'reps'),
              if (hold) ...[SizedBox(width: 10), HoldStep(ctl: rCtl, by: 1, onChanged: () => setState(() {}))],
            ]),
          if (pr) Padding(padding: EdgeInsets.only(top: 12), child: Text('🏆 New personal best!', style: TextStyle(color: gold, fontWeight: FontWeight.w700))),
        ], Column(children: [
          if (hold && !_typeHold && !running) ...[
            _primary('START HOLD', () => HoldStore.start(ex.id)),
            _ghost('Type the time instead', () => setState(() => _typeHold = true)),
          ] else if (!running)
            _primary('DONE SET', () => _logSet(ex)),
          if (!running) Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            PressFx(child: TextButton(onPressed: busy ? null : () => _go('move'), child: Text('How to', style: TextStyle(color: dim)))),
            if (ex.sets.isNotEmpty) PressFx(child: TextButton(onPressed: busy ? null : () => _fix(ex), child: Text('Undo last set', style: TextStyle(color: dim)))),
            PressFx(child: TextButton(onPressed: busy ? null : () async {
              await _run(() => repo.coachPatch(ss.id, ex.id, {'skipped': true}));
              widget.timer.stop();
              _go(coachCurrent(s!) != null ? 'move' : 'finale');
            }, child: Text('Skip', style: TextStyle(color: dim)))),
          ]),
        ]));
      case 'feel':
        final fx = lastExId == null ? ex : ss.exercises.firstWhere((e) => e.id == lastExId, orElse: () => ex!);
        return _scroll([
          Text('How did that feel?', style: TextStyle(fontFamily: 'Oswald', fontSize: 26, fontWeight: FontWeight.w700, color: txt)),
          SizedBox(height: 14),
          for (final f in const [['easy', '😌 Easy', 'I could do more'], ['ok', '👌 Just right', 'Hard but clean'], ['hard', '😤 Hard', 'Close to my limit']])
            Padding(padding: EdgeInsets.only(bottom: 10), child: _bigChoice(f[1], f[2], () => setState(() => feel = f[0]), selected: feel == f[0])),
        ], _primary('NEXT', feel == null || fx == null ? null : () => _feelNext(fx)));
      case 'rest':
        return _rest(ss, ex);
      case 'moveDone':
        final dx = ss.exercises.firstWhere((e) => e.id == doneExId, orElse: () => ss.exercises.last);
        return _scroll([
          Center(child: Icon(Icons.check_circle, size: 64, color: ok)),
          SizedBox(height: 12),
          Center(child: Text('${dx.name} done', textAlign: TextAlign.center, style: TextStyle(fontFamily: 'Oswald', fontSize: 26, fontWeight: FontWeight.w700, color: txt))),
          SizedBox(height: 6),
          Center(child: Text(Eff.isHold(dx.name) && dx.sets.isNotEmpty ? '${dx.sets.length} sets · longest ${holdTxt(dx.sets.map((x) => x.reps).reduce(math.max))}' : '${dx.sets.length} sets · ${data.vol(dx.sets.fold(0.0, (a, x) => a + x.kg * x.reps))} ${data.unit} volume', style: TextStyle(fontFamily: 'JBMono', fontSize: 12, color: dim))),
          if (widget.timer.running) Padding(padding: EdgeInsets.only(top: 14), child: Center(child: Text('Rest ${fmtMMSS(widget.timer.remaining)} while you set up', style: TextStyle(color: dim)))),
          if (ex != null) Padding(padding: EdgeInsets.only(top: 18), child: coachSay('Next up: ${ex.name}.')),
        ], Column(children: [
          _primary('NEXT EXERCISE', () {
            widget.timer.stop();
            _go('move');
          }),
          _ghost('One more set of ${dx.name}', () => _moreSet(dx)),
        ]));
      case 'finale':
        final vol = ss.volumeKg;
        final prs = ss.exercises.fold<int>(0, (a, e) => a + e.sets.where((x) => x.isPR).length);
        return _scroll([
          Center(child: Text('🏁', style: TextStyle(fontSize: 54))),
          Center(child: Text('Plan complete', style: TextStyle(fontFamily: 'Oswald', fontSize: 28, fontWeight: FontWeight.w700, color: txt))),
          SizedBox(height: 16),
          Row(children: [
            _stat('${ss.setCount}', 'SETS'),
            _stat('${ss.exerciseCount}', 'EXERCISES'),
            _stat(data.vol(vol), '${data.unit.toUpperCase()} VOL'),
            if (prs > 0) _stat('$prs', 'PRs'),
          ]),
          SizedBox(height: 16),
          coachSay('Nice work. Finish to save it to your History, or add one more move if you still have energy.'),
        ], Column(children: [
          _primary('FINISH WORKOUT', _finish),
          _ghost('Add another exercise', () async {
            final pick = await pickExercise(context);
            if (pick == null) return;
            if (pick.cardio) {
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Add cardio from the Log screen.')));
              return;
            }
            final t = coachTarget(data, pick.name, 'normal');
            final co = {'sets': 3, 'reps': t['reps'], 'kg': t['kg'], 'hold': t['hold'] == true, 'bw': t['bw'] == true, 'isNew': t['isNew'] == true, 'tag': t['tag'] ?? '', 'here': t['here'] == true, 'light': false, 'lastTxt': t['lastTxt'] ?? '', 'lastReps': t['lastReps'] ?? 0};
            final ok2 = await _run(() => repo.addCoachExercise(ss.id, pick.name, pick.muscle, co));
            if (ok2) _go('move');
          }),
        ]));
    }
    return SizedBox.shrink();
  }

  bool _bwLike(String n) => RegExp(r'push-?ups?|pull-?ups?|chin-?ups?|\bdips?\b|plank|sit-?ups?|crunch|burpee|bodyweight|leg raise|mountain climber', caseSensitive: false).hasMatch(n);

  (double, double) _starts(String name) {
    final lb = data.unit == 'lb';
    final bar = RegExp(r'barbell|bench|squat|deadlift|smith', caseSensitive: false).hasMatch(name) && !RegExp(r'dumbbell|machine|cable', caseSensitive: false).hasMatch(name);
    final small = RegExp(r'curl|tricep|skull|lateral|front raise|rear|fly|face pull|shrug|kickback|pushdown', caseSensitive: false).hasMatch(name);
    final db = RegExp('dumbbell', caseSensitive: false).hasMatch(name);
    List<double> v;
    if (small) {
      v = lb ? [10, 15] : [5, 8];
    } else if (bar) {
      v = lb ? [45, 65] : [20, 30];
    } else if (db) {
      v = lb ? [15, 25] : [8, 12];
    } else {
      v = lb ? [30, 50] : [15, 25];
    }
    double k(double x) => lb ? x / 2.2046226 : x;
    var light = k(v[0]), more = k(v[1]);
    final bw = data.rawSettings['bodyweightKg'];
    if (bw is num && bw > 0) {
      final lower = RegExp(r'squat|deadlift|hip thrust|leg press|lunge|romanian|calf', caseSensitive: false).hasMatch(name);
      final f = small ? [0.06, 0.1] : (db ? [0.12, 0.18] : (bar ? (lower ? [0.35, 0.5] : [0.25, 0.4]) : [0.2, 0.3]));
      final mult = {'beginner': 1.0, 'intermediate': 1.5, 'advanced': 2.0}[coachLevel(data)] ?? 1.0;
      final floorKg = bar && !small ? 20.0 : 2.0;
      double rnd(double x) => x < 10 ? (x * 2).round() / 2 : (x / 2.5).round() * 2.5;
      light = math.max(floorKg, rnd(bw * f[0] * mult));
      more = math.max(light + (light < 10 ? 1 : 2.5), rnd(bw * f[1] * mult));
    }
    return (coachRoundKg(data, light), coachRoundKg(data, more));
  }

  Future<void> _fix(Exercise ex) async {
    if (ex.sets.isEmpty) return;
    final last = ex.sets.last;
    final ok2 = await _run(() => repo.deleteSet(s!.id, ex.id, last.id));
    if (ok2) {
      widget.timer.stop();
      pr = false;
      prefill = (kg: last.kg, reps: last.reps);
      _go('set');
    }
  }

  Future<void> _moreSet(Exercise ex) async {
    final n = (ex.coach?['sets'] as num?)?.toInt() ?? 3;
    if (n >= 10) return;
    final ok2 = await _run(() => repo.coachPatch(s!.id, ex.id, {'sets': math.max(n, ex.sets.length) + 1}));
    if (ok2) {
      lastExId = ex.id;
      note = null;
      _ensureRest(ex);
      _go('rest');
    }
  }

  Widget _stat(String v, String l) => Expanded(
        child: Container(
          margin: EdgeInsets.symmetric(horizontal: 4),
          padding: EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(14)),
          child: Column(children: [
            Text(v, style: TextStyle(fontFamily: 'Oswald', fontSize: 22, fontWeight: FontWeight.w700, color: gold)),
            SizedBox(height: 2),
            Text(l, style: TextStyle(fontFamily: 'JBMono', fontSize: 9, color: dim, letterSpacing: .8)),
          ]),
        ),
      );

  Widget _bigChoice(String t, String sub, VoidCallback f, {bool selected = false}) => PressFx(child: GestureDetector(
        onTap: busy ? null : f,
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(color: selected ? gold.withOpacity(.16) : panel2, borderRadius: BorderRadius.circular(16), border: Border.all(color: selected ? gold : line, width: selected ? 2 : 1)),
          child: Row(children: [
            Expanded(child: Text(t, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: txt))),
            if (sub.isNotEmpty) Text(sub, style: TextStyle(fontFamily: 'JBMono', fontSize: 12, color: dim)),
          ]),
        ),
      ));

  Widget _scroll(List<Widget> kids, Widget? foot) => Column(children: [
        Expanded(child: ListView(padding: EdgeInsets.fromLTRB(18, 8, 18, 18), children: kids)),
        if (foot != null) SafeArea(top: false, child: Padding(padding: EdgeInsets.fromLTRB(18, 0, 18, 10), child: foot)),
      ]);

  Widget _rest(WorkoutSession ss, Exercise? next) {
    final t = widget.timer;
    final rem = t.remaining;
    final total = math.max(1, t.total);
    final lx = ss.exercises.firstWhere((e) => e.id == lastExId, orElse: () => ss.exercises.last);
    final nSets = (lx.coach?['sets'] as num?)?.toInt() ?? 3;
    return _scroll([
      SizedBox(height: 10),
      Center(child: Text('REST', style: TextStyle(fontFamily: 'JBMono', fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 2, color: gold))),
      SizedBox(height: 14),
      Center(
        child: SizedBox(
          width: 210,
          height: 210,
          child: CustomPaint(
            painter: _RestRing((rem / total).clamp(0, 1).toDouble()),
            child: Center(child: Text(fmtMMSS(rem), style: TextStyle(fontFamily: 'JBMono', fontSize: 46, fontWeight: FontWeight.w700, color: txt))),
          ),
        ),
      ),
      SizedBox(height: 18),
      Center(child: Text('Next: set ${lx.sets.length + 1} of $nSets · ${lx.name}', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: dim))),
      if (note != null) Padding(padding: EdgeInsets.only(top: 10), child: Center(child: Text(note!, style: TextStyle(fontSize: 14, color: gold, fontWeight: FontWeight.w600)))),
      SizedBox(height: 14),
      coachSay(['Sip some water and shake out your arms.', 'Breathe slowly, in through your nose and out through your mouth.', 'Walk around a little to stay loose.'][lx.sets.length % 3]),
    ], Column(children: [
      Row(children: [
        Expanded(child: PressFx(child: OutlinedButton(onPressed: () => t.add(-15), style: OutlinedButton.styleFrom(minimumSize: Size.fromHeight(48), side: BorderSide(color: line), foregroundColor: txt), child: Text('− 15s')))),
        SizedBox(width: 10),
        Expanded(child: PressFx(child: OutlinedButton(onPressed: () => t.add(15), style: OutlinedButton.styleFrom(minimumSize: Size.fromHeight(48), side: BorderSide(color: line), foregroundColor: txt), child: Text('+ 15s')))),
      ]),
      SizedBox(height: 10),
      _primary(confirmRest ? 'SKIP THE REST' : 'READY', () {
        if (rem > 5 && !confirmRest) {
          setState(() => confirmRest = true);
          return;
        }
        t.stop();
        _go('set');
      }),
      if (confirmRest) _ghost('Keep resting (${fmtMMSS(rem)} left)', () => setState(() => confirmRest = false)),
    ]));
  }

  @override
  Widget build(BuildContext context) {
    final ss = s;
    if (ss == null) {
      return Scaffold(backgroundColor: bg, body: Center(child: Text('Workout finished.', style: TextStyle(color: dim))));
    }
    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: EdgeInsets.fromLTRB(8, 6, 14, 6),
            child: Row(children: [
              PressFx(child: IconButton(icon: Icon(Icons.close, color: txt), onPressed: () => Navigator.pop(context))),
              Expanded(child: _tiles(ss)),
            ]),
          ),
          Expanded(child: _body(ss)),
        ]),
      ),
    );
  }
}

class _RestRing extends CustomPainter {
  _RestRing(this.f);
  final double f;
  @override
  void paint(Canvas c, Size s) {
    final r = Rect.fromCircle(center: s.center(Offset.zero), radius: s.width / 2 - 8);
    c.drawArc(r, 0, math.pi * 2, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 10..color = panel3);
    c.drawArc(r, -math.pi / 2, math.pi * 2 * f, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 10..strokeCap = StrokeCap.round..color = gold);
  }

  @override
  bool shouldRepaint(covariant _RestRing o) => o.f != f;
}
