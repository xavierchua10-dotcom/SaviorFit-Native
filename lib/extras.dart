import 'package:flutter/material.dart';

import 'ex_lib.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> _sheet(BuildContext context, Widget child) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => child,
    );

Widget _grab() => Padding(padding: EdgeInsets.only(top: 10, bottom: 6), child: Container(width: 40, height: 4, decoration: BoxDecoration(color: line, borderRadius: BorderRadius.circular(4))));

// ---------------------------------------------------------------- plate calculator

Future<void> showPlateCalc(BuildContext context, {required String unit, double? startWeight}) => _sheet(context, _PlateCalc(unit: unit, start: startWeight));

class _PlateCalc extends StatefulWidget {
  _PlateCalc({required this.unit, this.start});
  final String unit;
  final double? start;
  @override
  State<_PlateCalc> createState() => _PlateCalcState();
}

class _PlateCalcState extends State<_PlateCalc> {
  late final bool lb = widget.unit == 'lb';
  late double bar = lb ? 45 : 20;
  late double step = lb ? 5 : 2.5;
  late double target;

  List<double> get plates => lb ? [45, 35, 25, 10, 5, 2.5] : [25, 20, 15, 10, 5, 2.5, 1.25];
  List<double> get bars => lb ? [45, 35] : [20, 15, 10];

  @override
  void initState() {
    super.initState();
    var t = widget.start ?? 0;
    if (t < bar) t = bar + (lb ? 90 : 40);
    target = (t / step).round() * step;
  }

  String _n(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  Color _col(double p) {
    final i = plates.indexOf(p);
    const c = [Color(0xFFD94B4B), Color(0xFF3B7DD8), Color(0xFFE3B93B), Color(0xFF3FA66B), Color(0xFFE9E6DF), Color(0xFF9AA0A8), Color(0xFF6C727B)];
    return c[i < 0 ? 0 : i % c.length];
  }

  @override
  Widget build(BuildContext context) {
    var rest = (target - bar) / 2;
    if (rest < 0) rest = 0;
    final per = <double>[];
    for (final p in plates) {
      while (rest + .0001 >= p) {
        per.add(p);
        rest -= p;
      }
    }
    final left = rest * 2;
    final u = widget.unit.toUpperCase();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(18, 0, 18, 18),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Center(child: _grab()),
          Text('PLATE CALCULATOR', style: TextStyle(fontFamily: 'Oswald', fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 1.6, color: txt)),
          SizedBox(height: 14),
          SizedBox(height: 110, width: double.infinity, child: CustomPaint(painter: _BarPainter(per, _col, bar: panel3, line: dim))),
          SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _round(Icons.remove, () => setState(() => target = (target - step).clamp(bar, 1000).toDouble())),
            SizedBox(width: 18),
            Column(children: [
              Text(_n(target), style: TextStyle(fontFamily: 'Oswald', fontSize: 40, fontWeight: FontWeight.w700, color: gold, height: 1)),
              Text(u, style: TextStyle(fontFamily: 'JBMono', fontSize: 11, color: dim)),
            ]),
            SizedBox(width: 18),
            _round(Icons.add, () => setState(() => target += step)),
          ]),
          SizedBox(height: 14),
          Text(per.isEmpty ? 'Just the bar' : 'Each side: ${per.map(_n).join(' + ')}', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: txt)),
          if (left > .01) Padding(padding: EdgeInsets.only(top: 4), child: Text('${_n(left)} $u can’t be loaded with these plates', style: TextStyle(fontSize: 12, color: dim))),
          SizedBox(height: 14),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('Bar', style: TextStyle(color: dim, fontSize: 13)),
            SizedBox(width: 10),
            for (final b in bars)
              Padding(
                padding: EdgeInsets.only(right: 8),
                child: GestureDetector(
                  onTap: () => setState(() {
                    bar = b;
                    if (target < bar) target = bar;
                  }),
                  child: Container(
                    padding: EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(color: bar == b ? gold : panel2, borderRadius: BorderRadius.circular(99), border: Border.all(color: bar == b ? gold : line)),
                    child: Text('${_n(b)} $u', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: bar == b ? ink : dim)),
                  ),
                ),
              ),
          ]),
        ]),
      ),
    );
  }

  Widget _round(IconData i, VoidCallback f) => GestureDetector(
        onTap: f,
        child: Container(width: 46, height: 46, decoration: BoxDecoration(color: panel2, shape: BoxShape.circle, border: Border.all(color: line)), child: Icon(i, color: txt)),
      );
}

class _BarPainter extends CustomPainter {
  _BarPainter(this.plates, this.col, {required this.bar, required this.line});
  final List<double> plates;
  final Color Function(double) col;
  final Color bar;
  final Color line;
  @override
  void paint(Canvas c, Size s) {
    final cy = s.height / 2;
    final shaft = Paint()..color = line.withOpacity(.55);
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, cy - 4, s.width, 8), Radius.circular(4)), shaft);
    // sleeve end on the right side
    var x = s.width * .30;
    c.drawRect(Rect.fromLTWH(x - 8, cy - 14, 6, 28), Paint()..color = line);
    for (final p in plates) {
      final h = (36 + p * 1.6).clamp(40, 100).toDouble();
      final w = (10 + p * .22).clamp(10, 18).toDouble();
      final r = RRect.fromRectAndRadius(Rect.fromLTWH(x, cy - h / 2, w, h), Radius.circular(3));
      c.drawRRect(r, Paint()..color = col(p));
      c.drawRRect(r, Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = Color(0x55000000));
      x += w + 3;
    }
  }

  @override
  bool shouldRepaint(covariant _BarPainter o) => true;
}

// ---------------------------------------------------------------- stretch

const stretchFor = {'Legs': 'hamstring', 'Back': 'child', 'Chest': 'chest-clasp', 'Shoulders': 'shoulder-cross', 'Arms': 'triceps', 'Core': 'seated-twist'};
const _stretchName = {
  'hamstring': 'Hamstring stretch',
  'child': 'Child’s pose',
  'chest-clasp': 'Chest opener',
  'shoulder-cross': 'Cross-body shoulder stretch',
  'triceps': 'Triceps stretch',
  'seated-twist': 'Seated twist',
};

Future<void> showStretch(BuildContext context, String key) => _sheet(
      context,
      SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(18, 0, 18, 22),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Center(child: _grab()),
            SizedBox(height: 6),
            ClipRRect(borderRadius: BorderRadius.circular(18), child: Container(color: Colors.white, width: 200, height: 200, child: Image.asset('assets/stretch/$key.webp', fit: BoxFit.contain, errorBuilder: (_, __, ___) => SizedBox.shrink()))),
            SizedBox(height: 14),
            Text((_stretchName[key] ?? 'Stretch').toUpperCase(), style: TextStyle(fontFamily: 'Oswald', fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: 1, color: txt)),
            SizedBox(height: 6),
            Text('Hold 30 seconds, breathe slowly. Repeat on the other side.', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: dim, height: 1.4)),
          ]),
        ),
      ),
    );

// ---------------------------------------------------------------- coach

const _focusMuscles = {
  'Push': ['Chest', 'Shoulders', 'Triceps'],
  'Pull': ['Back', 'Biceps'],
  'Legs': ['Quads', 'Hamstrings', 'Glutes', 'Calves'],
  'Upper': ['Chest', 'Back', 'Shoulders', 'Biceps', 'Triceps'],
  'Full body': ['Quads', 'Chest', 'Back', 'Shoulders', 'Hamstrings', 'Abs'],
};

/// Plan from your own history first (what you log most), then the library. Local only, no AI.
List<Map<String, dynamic>> coachBuild(UserData data, String focus, String energy, int minutes) {
  final muscles = _focusMuscles[focus]!;
  final n = minutes <= 30 ? 4 : (minutes <= 45 ? 5 : 7);
  final sets = energy == 'Low' ? 2 : (energy == 'High' ? 4 : 3);
  final freq = <String, int>{};
  final mus = <String, String>{};
  for (final s in data.done) {
    for (final e in s.exercises) {
      if (e.cardio || e.sets.isEmpty) continue;
      freq[e.name] = (freq[e.name] ?? 0) + 1;
      mus[e.name] = e.muscle;
    }
  }
  List<LibEx> pool(String m) {
    final hist = freq.keys.where((k) => mus[k] == m).toList()..sort((a, b) => freq[b]!.compareTo(freq[a]!));
    final lib = ExLib.all.where((e) => e.muscle == m).toList();
    const order = ['Barbell', 'Dumbbell', 'Machine', 'Cable', 'Smith Machine', 'EZ-Bar', 'Kettlebell', 'Bodyweight', 'Other'];
    lib.sort((a, b) => order.indexOf(a.equipment).compareTo(order.indexOf(b.equipment)));
    return [for (final h in hist) LibEx(h, m, ''), ...lib];
  }

  final pools = {for (final m in muscles) m: pool(m)};
  final chosen = <LibEx>[];
  var guard = 0;
  while (chosen.length < n && guard++ < 60) {
    var added = false;
    for (final m in muscles) {
      if (chosen.length >= n) break;
      final p = pools[m]!;
      while (p.isNotEmpty && chosen.any((c) => c.name == p.first.name)) {
        p.removeAt(0);
      }
      if (p.isEmpty) continue;
      chosen.add(p.removeAt(0));
      added = true;
    }
    if (!added) break;
  }
  return [for (final c in chosen) {'name': c.name, 'muscle': c.muscle, 'targetSets': sets}];
}

String coachSuggestFocus(UserData data) {
  final last = <String, DateTime>{};
  for (final s in data.done) {
    if (s.when == null) continue;
    for (final e in s.exercises) {
      if (e.sets.isEmpty) continue;
      for (final f in ['Push', 'Pull', 'Legs']) {
        if (_focusMuscles[f]!.contains(e.muscle) && (last[f] == null || s.when!.isAfter(last[f]!))) last[f] = s.when!;
      }
    }
  }
  var best = 'Push';
  DateTime? bt;
  for (final f in ['Push', 'Pull', 'Legs']) {
    final t = last[f];
    if (t == null) return f;
    if (bt == null || t.isBefore(bt)) {
      bt = t;
      best = f;
    }
  }
  return best;
}

Future<void> showCoachPlan(BuildContext context, UserData data, void Function(String title, List<Map<String, dynamic>> exercises) onStart) =>
    _sheet(context, _CoachPlan(data: data, onStart: onStart));

class _CoachPlan extends StatefulWidget {
  _CoachPlan({required this.data, required this.onStart});
  final UserData data;
  final void Function(String, List<Map<String, dynamic>>) onStart;
  @override
  State<_CoachPlan> createState() => _CoachPlanState();
}

class _CoachPlanState extends State<_CoachPlan> {
  late String focus = coachSuggestFocus(widget.data);
  String energy = 'Normal';
  int minutes = 45;

  Widget _row(String label, List<String> items, String sel, void Function(String) f) => Padding(
        padding: EdgeInsets.only(top: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(fontFamily: 'JBMono', fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1.2, color: faint)),
          SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final i in items)
              GestureDetector(
                onTap: () => setState(() => f(i)),
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(color: sel == i ? gold : panel2, borderRadius: BorderRadius.circular(99), border: Border.all(color: sel == i ? gold : line)),
                  child: Text(i, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: sel == i ? ink : dim)),
                ),
              ),
          ]),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final plan = coachBuild(widget.data, focus, energy, minutes);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(18, 0, 18, 18),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Center(child: _grab()),
            Row(children: [
              Container(width: 34, height: 34, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: gold), child: Text('✦', style: TextStyle(fontSize: 17, color: ink))),
              SizedBox(width: 10),
              Text('COACH PLAN', style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: 1.5, color: txt)),
            ]),
            Padding(padding: EdgeInsets.only(top: 6), child: Text('Tell me how you feel. I build today’s workout from what you already log.', style: TextStyle(fontSize: 13, color: dim, height: 1.35))),
            _row('TRAIN', _focusMuscles.keys.toList(), focus, (v) => focus = v),
            _row('ENERGY', ['Low', 'Normal', 'High'], energy, (v) => energy = v),
            _row('TIME', ['30 min', '45 min', '60 min'], '$minutes min', (v) => minutes = int.parse(v.split(' ').first)),
            SizedBox(height: 16),
            Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(14)),
              child: Column(children: [
                for (final e in plan)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      Expanded(child: Text(e['name'] as String, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: txt))),
                      Text('${e['targetSets']} sets', style: TextStyle(fontFamily: 'JBMono', fontSize: 11, color: dim)),
                    ]),
                  ),
                if (plan.isEmpty) Text('No exercises found.', style: TextStyle(color: dim)),
              ]),
            ),
            SizedBox(height: 16),
            GestureDetector(
              onTap: plan.isEmpty
                  ? null
                  : () {
                      Navigator.pop(context);
                      widget.onStart('$focus · Coach', plan);
                    },
              child: Container(
                padding: EdgeInsets.symmetric(vertical: 15),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(16)),
                child: Text('START THIS WORKOUT', style: TextStyle(fontFamily: 'Oswald', fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: 1.6, color: ink)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// During a workout: what to aim for on each exercise today.
Future<void> showCoachTips(BuildContext context, UserData data, WorkoutSession s) => _sheet(
      context,
      SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(18, 0, 18, 18),
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Center(child: _grab()),
              Text('✦ COACH', style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: 1.5, color: txt)),
              SizedBox(height: 4),
              Text('What to aim for today, based on your last session.', style: TextStyle(fontSize: 13, color: dim)),
              SizedBox(height: 10),
              for (final e in s.exercises.where((e) => !e.cardio))
                Container(
                  margin: EdgeInsets.only(top: 8),
                  padding: EdgeInsets.all(12),
                  decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(14)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(e.name, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: txt)),
                    SizedBox(height: 3),
                    Text(_tip(data, e), style: TextStyle(fontSize: 13, color: dim, height: 1.35)),
                  ]),
                ),
            ]),
          ),
        ),
      ),
    );

String _tip(UserData data, Exercise e) {
  final r = data.repRange;
  final n = e.target ?? 3;
  final lb = data.lastBestFor(e.name);
  if (lb == null) return 'First time. $n sets of ${r.$1}–${r.$2} reps. Start light and focus on form.';
  final inc = data.unit == 'lb' ? 5 / 2.2046226 : 2.5;
  if (lb.reps >= r.$2) return '$n sets of ${r.$1}–${r.$2}. You hit ${lb.reps} reps at ${data.w(lb.kg)} ${data.unit}. Try ${data.w(lb.kg + inc)} ${data.unit} today.';
  return '$n sets of ${r.$1}–${r.$2}. Last best ${data.w(lb.kg)} ${data.unit} × ${lb.reps}. Same weight, aim for ${lb.reps + 1} reps.';
}


/// Small barbell icon button that opens the plate calculator.
class PlateButton extends StatelessWidget {
  PlateButton({super.key, required this.unit, this.start});
  final String unit;
  final double? start;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => showPlateCalc(context, unit: unit, startWeight: start),
        child: Container(
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: line)),
          child: CustomPaint(size: Size(18, 14), painter: _BarbellIcon(dim)),
        ),
      );
}

class _BarbellIcon extends CustomPainter {
  _BarbellIcon(this.c);
  final Color c;
  @override
  void paint(Canvas cv, Size s) {
    final p = Paint()..color = c;
    final w = s.width, h = s.height;
    RRect r(double x, double y, double ww, double hh) => RRect.fromRectAndRadius(Rect.fromLTWH(x, y, ww, hh), Radius.circular(1));
    cv.drawRRect(r(0, h * .25, w * .125, h * .5), p);
    cv.drawRRect(r(w * .17, 0, w * .125, h), p);
    cv.drawRRect(r(w * .33, h * .42, w * .34, h * .16), p);
    cv.drawRRect(r(w * .71, 0, w * .125, h), p);
    cv.drawRRect(r(w * .875, h * .25, w * .125, h * .5), p);
  }

  @override
  bool shouldRepaint(covariant _BarbellIcon o) => o.c != c;
}
