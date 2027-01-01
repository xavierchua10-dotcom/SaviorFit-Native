import 'package:flutter/material.dart';
import 'ai.dart';
import 'export.dart';
import 'celebrate.dart';
import 'ex_lib.dart';
import 'models.dart';
import 'pro.dart';
import 'theme.dart';
import 'widgets.dart';

/// "Session done": this workout against the last time you did each exercise. Same rules as the web app.
class _M {
  double vol = 0, top = 0, e1 = 0;
  int reps = 0, bestReps = 0;
}

_M _metrics(List<SetEntry> sets) {
  final m = _M();
  for (final s in sets) {
    m.vol += s.kg * s.reps;
    if (s.kg > m.top) m.top = s.kg;
    final r = s.reps < 1 ? 1 : s.reps;
    final e = r == 1 ? s.kg : s.kg * (1 + r / 30);
    if (e > m.e1) m.e1 = e;
    m.reps += s.reps;
    if (s.reps > m.bestReps) m.bestReps = s.reps;
  }
  return m;
}

double _pct(double cur, double prev) => prev > 0 ? (cur - prev) / prev * 100 : 0;

class SumItem {
  SumItem(this.name);
  final String name;
  late _M cur;
  _M? prev;
  bool first = false, hasPR = false;
  bool hold = false;
  String mode = 'load'; // load | reps | hold
  double dVol = 0, dE1 = 0, dReps = 0, dTop = 0;
  String key = 'first', label = 'First time';
  String? sub;
}

class SessionSum {
  SessionSum(this.session, this.items);
  final WorkoutSession session;
  final List<SumItem> items;
  int tally(String k) => items.where((x) => x.key == k).length;
  bool get anyBaseline => items.any((x) => !x.first);
}

SessionSum buildSessionSum(UserData data, WorkoutSession s) {
  final items = <SumItem>[];
  for (final ex in s.exercises) {
    if (ex.cardio || ex.sets.isEmpty) continue;
    final it = SumItem(ex.name);
    it.cur = _metrics(ex.sets);
    it.hold = Eff.isHold(ex.name); // the number is seconds
    it.hasPR = ex.sets.any((x) => x.isPR);
    // The most recent OTHER finished session that has this exercise with sets.
    List<SetEntry>? prevSets;
    for (final o in data.done) {
      if (o.id == s.id) continue;
      for (final e in o.exercises) {
        if (e.name.trim().toLowerCase() == ex.name.trim().toLowerCase() && e.sets.isNotEmpty) {
          prevSets = e.sets;
          break;
        }
      }
      if (prevSets != null) break;
    }
    if (prevSets == null) {
      it.first = true;
    } else {
      final p = _metrics(prevSets);
      it.prev = p;
      it.mode = it.hold ? 'hold' : (it.cur.top <= 0 || p.top <= 0) ? 'reps' : 'load';
      it.dVol = _pct(it.cur.vol, p.vol);
      it.dE1 = _pct(it.cur.e1, p.e1);
      it.dReps = _pct(it.cur.reps.toDouble(), p.reps.toDouble());
      it.dTop = it.cur.top - p.top;
      if (it.mode == 'load') {
        final strong = it.dE1 >= 1, more = it.dVol >= 1, heavier = it.cur.top > p.top * 1.005;
        if (strong) {
          it.key = 'up';
          it.label = 'Stronger';
          it.sub = more ? 'and more total work too' : 'even though total volume was lower';
          if (!more && it.dVol <= -1) it.sub = 'your best set got stronger, total volume was lower';
        } else if (more) {
          it.key = 'up';
          it.label = 'More work';
          if (it.dE1 <= -1) it.sub = 'more total volume, but your best set was a little lower';
        } else if (heavier) {
          it.key = 'up';
          it.label = 'Heavier';
          it.sub = 'a heavier top set, with fewer reps overall';
        } else if (it.dE1 <= -1 || it.dVol <= -1) {
          it.key = 'down';
          it.label = 'Down from last time';
        } else {
          it.key = 'same';
          it.label = 'About the same';
        }
      } else {
        final better = it.dReps >= 1 || it.cur.bestReps > p.bestReps;
        final worse = it.dReps <= -1 || it.cur.bestReps < p.bestReps;
        if (better) {
          it.key = 'up';
          it.label = it.hold ? 'Longer holds' : 'More reps';
        } else if (worse) {
          it.key = 'down';
          it.label = 'Down from last time';
        } else {
          it.key = 'same';
          it.label = 'About the same';
        }
      }
    }
    items.add(it);
  }
  return SessionSum(s, items);
}

Future<void> showSessionSummary(BuildContext context, UserData data, WorkoutSession s) async {
  final sum = buildSessionSum(data, s);
  if (!sum.anyBaseline) return; // nothing to compare with yet (your very first session)
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: panel,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (ctx) => _SummarySheet(data: data, sum: sum),
  );
}

class _SummarySheet extends StatefulWidget {
  _SummarySheet({required this.data, required this.sum});
  final UserData data;
  final SessionSum sum;
  @override
  State<_SummarySheet> createState() => _SummarySheetState();
}

class _SummarySheetState extends State<_SummarySheet> {
  String? recap;
  bool loading = false;

  @override
  void initState() {
    super.initState();
    final d = widget.data;
    if (d.isPro && d.rawSettings['aiRecap'] != false) _loadRecap();
  }

  String _sgn(double n) {
    final v = (n * 10).round() / 10;
    return (v > 0 ? '+' : '') + (v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString());
  }

  Future<void> _loadRecap() async {
    final d = widget.data;
    final lines = <String>[];
    for (final it in widget.sum.items.take(10)) {
      final ex = widget.sum.session.exercises.firstWhere((e) => e.name == it.name);
      final sets = ex.sets.map((x) => (x.kg > 0 ? '${d.w(x.kg)}×' : '') + (it.hold ? '${x.reps}s' : '${x.reps}')).join(', ');
      final bits = ['${it.name}: $sets ${it.hold ? '(seconds held${it.cur.top > 0 ? ', weight in ${d.unit}' : ''})' : it.cur.top > 0 ? d.unit : 'reps'}'];
      if (it.first) {
        bits.add('first time (baseline, nothing to compare yet)');
      } else if (it.mode == 'load') {
        bits.add('volume ${_sgn(it.dVol)}% vs last time');
        bits.add('top set ${it.dTop.abs() < .01 ? 'same' : '${_sgn(it.dTop * d.factor)} ${d.unit}'}');
        bits.add('est. 1RM ${_sgn(it.dE1)}%');
      } else {
        bits.add('total ${it.hold ? 'seconds' : 'reps'} ${_sgn(it.dReps)}% vs last time');
      }
      bits.add('verdict: ${it.label}');
      if (it.hasPR) bits.add('new PR');
      lines.add(bits.join(' | '));
    }
    if (lines.isEmpty) return;
    setState(() => loading = true);
    try {
      final r = await callFn('sessionRecap', {'lines': lines, 'unit': d.unit, 'goal': d.goal, 'sessionName': widget.sum.session.title});
      final t = '${r['recap'] ?? ''}'.trim();
      if (mounted) setState(() {
        recap = t.isEmpty ? null : t;
        loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => loading = false);
    }
  }

  Color _col(String k) => k == 'up' ? ok : (k == 'down' ? Color(0xFFE5686B) : (k == 'first' ? gold : dim));

  Widget _metric(String label, String val, {String? delta, String dk = 'same'}) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Flexible(child: Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, letterSpacing: .8, color: faint))),
            if (label == 'VOLUME') InfoDot(data: widget.data, term: 'volume'),
            if (label == 'EST. 1RM') InfoDot(data: widget.data, term: '1rm'),
            if (label == 'TOP SET') InfoDot(data: widget.data, term: 'topset'),
          ]),
          SizedBox(height: 2),
          Text(val, style: TextStyle(fontFamily: 'JBMono', fontSize: 14, fontWeight: FontWeight.w700, color: txt)),
          if (delta != null) Text(delta, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _col(dk))),
        ]),
      );

  ({String t, String k}) _arrow(double d, double eps, {String suffix = ''}) {
    if (d.abs() < eps) return (t: 'same', k: 'same');
    return (t: '${d > 0 ? '▲' : '▼'} ${(d.abs() * 10).round() / 10}$suffix', k: d > 0 ? 'up' : 'down');
  }

  Widget _item(SumItem it) {
    final d = widget.data;
    final c = it.cur;
    String vol(double kg) => '${(kg * d.factor).round()} ${d.unit}';
    Widget metrics;
    String? foot;
    if (it.hold) {
      final p = it.prev;
      final tD = _arrow(it.dReps, .5, suffix: '%');
      final bD = _arrow((c.bestReps - (p?.bestReps ?? 0)).toDouble(), .5, suffix: ' sec');
      metrics = Row(children: [
        _metric('LONGEST', holdTxt(c.bestReps), delta: p == null ? null : bD.t, dk: bD.k),
        _metric('TOTAL TIME', holdTxt(c.reps), delta: p == null ? null : tD.t, dk: tD.k),
        Expanded(child: SizedBox()),
      ]);
      foot = p == null ? 'First time logging this — these numbers are your baseline for next time.' : 'Last time: longest ${holdTxt(p.bestReps)} · total ${holdTxt(p.reps)}';
    } else if (it.first) {
      metrics = Row(children: [
        _metric(c.top > 0 ? 'VOLUME' : 'TOTAL REPS', c.top > 0 ? vol(c.vol) : '${c.reps}'),
        _metric(c.top > 0 ? 'TOP SET' : 'BEST SET', c.top > 0 ? '${d.w(c.top)} ${d.unit}' : '${c.bestReps} reps'),
        _metric(c.top > 0 ? 'EST. 1RM' : '', c.top > 0 ? '${d.w(c.e1)} ${d.unit}' : ''),
      ]);
      foot = 'First time logging this — these numbers are your baseline for next time.';
    } else if (it.mode == 'load') {
      final vD = _arrow(it.dVol, .5, suffix: '%');
      final eD = _arrow(it.dE1, .5, suffix: '%');
      final tD = _arrow(it.dTop, .01);
      final topTxt = tD.k == 'same' ? 'same' : '${tD.t.split(' ').first} ${d.w(it.dTop.abs())} ${d.unit}';
      metrics = Row(children: [
        _metric('VOLUME', vol(c.vol), delta: vD.t, dk: vD.k),
        _metric('TOP SET', '${d.w(c.top)} ${d.unit}', delta: topTxt, dk: tD.k),
        _metric('EST. 1RM', '${d.w(c.e1)} ${d.unit}', delta: eD.t, dk: eD.k),
      ]);
      final p = it.prev!;
      foot = 'Last time: ${vol(p.vol)} · ${d.w(p.top)} ${d.unit} · ${d.w(p.e1)} ${d.unit}';
    } else {
      final p = it.prev!;
      final rD = _arrow(it.dReps, .5, suffix: '%');
      final bD = _arrow((c.bestReps - p.bestReps).toDouble(), .5);
      metrics = Row(children: [
        _metric('TOTAL REPS', '${c.reps}', delta: rD.t, dk: rD.k),
        _metric('BEST SET', '${c.bestReps} reps', delta: bD.t, dk: bD.k),
        Expanded(child: SizedBox()),
      ]);
      foot = 'Last time: ${p.reps} reps total · best ${p.bestReps} reps';
    }
    return Container(
      margin: EdgeInsets.only(bottom: 10),
      padding: EdgeInsets.all(14),
      decoration: cardDeco(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text.rich(TextSpan(children: [
              TextSpan(text: it.name, style: disp(17)),
              if (it.hasPR) TextSpan(text: '  PR', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: gold)),
            ])),
          ),
          Text(it.label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _col(it.key))),
        ]),
        SizedBox(height: 10),
        metrics,
        if (it.sub != null) Padding(padding: EdgeInsets.only(top: 8), child: Text('${it.sub![0].toUpperCase()}${it.sub!.substring(1)}.', style: TextStyle(fontSize: 12, color: dim))),
        if (foot != null) Padding(padding: EdgeInsets.only(top: 8), child: Text(foot, style: TextStyle(fontSize: 11.5, color: faint))),
      ]),
    );
  }

  /// The gold top: what you just finished, in big numbers.
  Widget _done(WorkoutSession s, double vol) {
    final prs = s.exercises.fold<int>(0, (a, e) => a + e.sets.where((x) => x.isPR).length);
    String n(double v) => v.round().toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
    Widget st(String v, String l) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(v, style: disp(27, color: inkOnGold))),
            Text(l, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: inkOnGold)),
          ]),
        );
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(22, 20, 18, 20),
      decoration: heroDeco(26),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Workout saved', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: inkOnGold)),
        SizedBox(height: 4),
        FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text('${s.title}\ndone', maxLines: 2, style: disp(58, color: inkOnGold, w: FontWeight.w700, h: 1.06))),
        SizedBox(height: 16),
        if (vol > 0) ...[
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text('${n(vol)} ${widget.data.unit}', style: disp(40, color: inkOnGold))),
          Text('lifted in total', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500, color: inkOnGold)),
          SizedBox(height: 14),
        ],
        Row(children: [
          st('${s.setCount}', s.setCount == 1 ? 'set' : 'sets'),
          if (s.duration != null) st(fmtDur(s.duration!), 'time') else st('${s.exercises.length}', s.exercises.length == 1 ? 'exercise' : 'exercises'),
          st('$prs', prs == 1 ? 'new record' : 'new records'),
        ]),
      ]),
    );
  }

  Widget _chip(String t, String k) => Container(
        margin: EdgeInsets.only(right: 8),
        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: _col(k).withOpacity(.14), borderRadius: BorderRadius.circular(99)),
        child: Text(t, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _col(k))),
      );

  @override
  Widget build(BuildContext context) {
    final sum = widget.sum, d = widget.data, s = sum.session;
    final vol = s.volumeKg * d.factor;
    final h = MediaQuery.of(context).size.height;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: h * .92),
        child: Padding(
          padding: EdgeInsets.fromLTRB(18, 10, 18, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: line, borderRadius: BorderRadius.circular(4)))),
            SizedBox(height: 12),
            Flexible(
              child: SingleChildScrollView(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _done(s, vol),
            SizedBox(height: 16),
            Row(children: [
              if (sum.tally('up') > 0) _chip('${sum.tally('up')} up', 'up'),
              if (sum.tally('same') > 0) _chip('${sum.tally('same')} same', 'same'),
              if (sum.tally('down') > 0) _chip('${sum.tally('down')} down', 'down'),
              if (sum.tally('first') > 0) _chip('${sum.tally('first')} new', 'first'),
            ]),
            SizedBox(height: 12),
                  if (loading || recap != null)
                    Container(
                      width: double.infinity,
                      margin: EdgeInsets.only(bottom: 10),
                      padding: EdgeInsets.all(14),
                      decoration: BoxDecoration(color: gold.withOpacity(.08), borderRadius: BorderRadius.circular(16), border: Border.all(color: gold.withOpacity(.35))),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('✦ AI RECAP  PRO', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1, color: gold)),
                        SizedBox(height: 6),
                        if (loading) SizedBox(height: 14, width: 14, child: CircularProgressIndicator(strokeWidth: 2, color: gold)) else Text(recap!, style: TextStyle(fontSize: 13.5, height: 1.4, color: txt)),
                      ]),
                    ),
                  for (final it in sum.items) _item(it),
                  Padding(
                    padding: EdgeInsets.only(top: 2, bottom: 8),
                    child: Text('Compared with the last time you did each exercise. Volume is weight × reps added up; est. 1RM comes from your single best set.', style: TextStyle(fontSize: 11.5, color: faint, height: 1.4)),
                  ),
                ]),
              ),
            ),
            SizedBox(height: 12),
            Row(children: [
              Expanded(child: PressFx(child: GestureDetector(onTap: () => shareWorkout(d, s), child: Container(height: 56, alignment: Alignment.center, decoration: raisedDeco(18), child: Text('Share', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: txt)))))),
              SizedBox(width: 12),
              Expanded(child: PressFx(child: GestureDetector(onTap: () => Navigator.pop(context), child: Container(height: 56, alignment: Alignment.center, decoration: goldDeco(18), child: Text('Done', style: disp(21, color: inkOnGold, w: FontWeight.w700)))))),
            ]),
          ]),
        ),
      ),
    );
  }
}

