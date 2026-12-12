import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'models.dart';
import 'repo.dart';
import 'theme.dart';
import 'widgets.dart';

const cardioBlue = Color(0xFF4FC3D9);

class WeeklyCardio {
  int totalSec = 0, sessions = 0, distSec = 0, pSec = 0;
  double km = 0, pKm = 0;
  final days = List<int>.filled(7, 0);
  final byAct = <String, ({int sec, double km})>{};
}

int cardioGoalMin(UserData d) {
  final g = d.rawSettings['cardioGoalMin'];
  final n = g is num ? g.toInt() : int.tryParse('$g') ?? 0;
  return n > 0 ? n : 150;
}

WeeklyCardio computeWeeklyCardio(UserData d) {
  final now = DateTime.now();
  final monday = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
  final out = WeeklyCardio();
  for (final s in d.done) {
    final t = s.when;
    if (t == null || t.isBefore(monday)) continue;
    var had = false;
    for (final ex in s.exercises) {
      for (final e in ex.cardioList) {
        had = true;
        out.totalSec += e.sec;
        out.days[t.weekday - 1] += e.sec;
        final km = e.km ?? 0;
        if (km > 0) {
          out.km += km;
          out.distSec += e.sec;
          if (!RegExp('bike|cycl|rowing|rower', caseSensitive: false).hasMatch(ex.name)) {
            out.pKm += km;
            out.pSec += e.sec;
          }
        }
        final cur = out.byAct[ex.name];
        out.byAct[ex.name] = (sec: (cur?.sec ?? 0) + e.sec, km: (cur?.km ?? 0) + km);
      }
    }
    if (had) out.sessions++;
  }
  return out;
}

String _clock(int sec) {
  final h = sec ~/ 3600, m = (sec % 3600) ~/ 60, s = sec % 60;
  String p(int n) => n < 10 ? '0$n' : '$n';
  return h > 0 ? '$h:${p(m)}:${p(s)}' : '$m:${p(s)}';
}

class _Ring extends CustomPainter {
  _Ring(this.pct, this.stroke);
  final double pct, stroke;
  @override
  void paint(Canvas c, Size s) {
    final r = Rect.fromCircle(center: s.center(Offset.zero), radius: s.width / 2 - stroke / 2);
    c.drawArc(r, 0, math.pi * 2, false, Paint()..style = PaintingStyle.stroke..strokeWidth = stroke..color = line);
    c.drawArc(r, -math.pi / 2, math.pi * 2 * pct, false, Paint()..style = PaintingStyle.stroke..strokeWidth = stroke..strokeCap = StrokeCap.round..color = cardioBlue);
  }

  @override
  bool shouldRepaint(covariant _Ring o) => o.pct != pct;
}

/// Slim "Cardio this week" strip, bottom of the Muscle view. Tap opens the full cardio page.
class CardioStrip extends StatelessWidget {
  CardioStrip({super.key, required this.data, required this.onTap});
  final UserData data;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final w = computeWeeklyCardio(data), goal = cardioGoalMin(data);
    final mins = (w.totalSec / 60).round();
    final pct = (w.totalSec / 60 / goal).clamp(0, 1).toDouble();
    final dayMax = math.max(30 * 60, w.days.reduce(math.max));
    final today = DateTime.now().weekday - 1;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.fromLTRB(14, 9, 14, 9),
        decoration: BoxDecoration(color: Color(0xF01C1F24), borderRadius: BorderRadius.circular(16), border: Border.all(color: Color(0x594FC3D9))),
        child: Row(children: [
          SizedBox(width: 40, height: 40, child: CustomPaint(painter: _Ring(pct, 5))),
          SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('CARDIO THIS WEEK', style: TextStyle(fontFamily: 'JBMono', fontSize: 10, letterSpacing: 1.1, fontWeight: FontWeight.w700, color: faint)),
            SizedBox(height: 2),
            Text.rich(TextSpan(children: [
              TextSpan(text: '$mins ', style: TextStyle(fontFamily: 'Oswald', fontSize: 20, fontWeight: FontWeight.w700, color: txt)),
              TextSpan(text: 'of $goal min', style: TextStyle(fontSize: 12, color: dim)),
            ])),
          ])),
          if (false) Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (int i = 0; i < 7; i++)
              Container(
                width: 5,
                height: w.days[i] > 0 ? math.max(6, (w.days[i] / dayMax * 28)).toDouble() : 4,
                margin: EdgeInsets.symmetric(horizontal: 1.5),
                decoration: BoxDecoration(color: w.days[i] > 0 ? cardioBlue : (i == today ? gold.withOpacity(.6) : line), borderRadius: BorderRadius.circular(3)),
              ),
          ]),
          SizedBox(width: 8),
          Text('\u203a', style: TextStyle(fontSize: 22, color: cardioBlue)),
        ]),
      ),
    );
  }
}

/// The full cardio page: ring, sessions/distance/pace, minutes per day, activities, banner.
class CardioOverview extends StatefulWidget {
  CardioOverview({super.key, required this.data, required this.uid, required this.onData});
  final UserData data;
  final String uid;
  final void Function(UserData) onData;
  @override
  State<CardioOverview> createState() => _CardioOverviewState();
}

class _CardioOverviewState extends State<CardioOverview> {
  bool goalOpen = false;

  Future<void> _setGoal(int g) async {
    widget.onData(widget.data.copyWith(settingsPatch: {'cardioGoalMin': g}));
    try {
      await Repo(widget.uid).setSetting('cardioGoalMin', g);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final w = computeWeeklyCardio(d), goal = cardioGoalMin(d);
    final mins = (w.totalSec / 60).round();
    final pct = (w.totalSec / 60 / goal).clamp(0, 1).toDouble();
    final mi = d.unit == 'lb';
    String dist(double km) => ((mi ? km * 0.621371 : km) * 100).round() / 100 == 0 ? '–' : '${((mi ? km * 0.621371 : km) * 100).round() / 100}';
    final u = mi ? 'mi' : 'km';
    final pace = w.pKm > 0 && w.pSec > 0 ? (w.pSec / (mi ? w.pKm * 0.621371 : w.pKm)).round() : null;
    final dayMax = math.max(30 * 60, w.days.reduce(math.max));
    final today = DateTime.now().weekday - 1;
    const letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    final left = math.max(0, goal - mins);
    final acts = w.byAct.entries.toList()..sort((a, b) => b.value.sec.compareTo(a.value.sec));
    final top = acts.isEmpty ? 1 : math.max(1, acts.first.value.sec);
    Widget kp(String l, String v, String s) => Expanded(child: Column(children: [
          Text(l, style: TextStyle(fontFamily: 'JBMono', fontSize: 9.5, letterSpacing: 1, color: faint, fontWeight: FontWeight.w700)),
          SizedBox(height: 3),
          Text.rich(TextSpan(children: [TextSpan(text: v, style: TextStyle(fontFamily: 'Oswald', fontSize: 20, fontWeight: FontWeight.w700, color: txt)), TextSpan(text: s.isEmpty ? '' : ' $s', style: TextStyle(fontSize: 11, color: dim))])),
        ]));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text('CARDIO OVERVIEW', style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: .8, color: txt))),
        GestureDetector(
          onTap: () => setState(() => goalOpen = !goalOpen),
          child: Container(width: 36, height: 36, decoration: BoxDecoration(color: panel, shape: BoxShape.circle, border: Border.all(color: line)), child: Icon(Icons.tune, size: 18, color: dim)),
        ),
      ]),
      SizedBox(height: 4),
      Text('This week · Goal $goal min', style: TextStyle(fontSize: 12, color: dim)),
      if (goalOpen) ...[
        SizedBox(height: 10),
        Wrap(spacing: 8, children: [
          for (final g in [90, 120, 150, 200, 300])
            ChoiceChip(label: Text('$g'), selected: g == goal, selectedColor: gold, labelStyle: TextStyle(color: g == goal ? ink : txt, fontWeight: FontWeight.w700), onSelected: (_) => _setGoal(g)),
        ]),
      ],
      SizedBox(height: 16),
      Container(
        padding: EdgeInsets.all(16),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(20), border: Border.all(color: line)),
        child: Column(children: [
          SizedBox(
            width: 130,
            height: 130,
            child: CustomPaint(painter: _Ring(pct, 11), child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('$mins', style: TextStyle(fontFamily: 'Oswald', fontSize: 32, fontWeight: FontWeight.w700, color: txt, height: 1)),
              Text('OF $goal MIN', style: TextStyle(fontFamily: 'JBMono', fontSize: 9, letterSpacing: 1, color: dim)),
            ]))),
          ),
          SizedBox(height: 16),
          Row(children: [
            kp('SESSIONS', '${w.sessions}', ''),
            kp('DISTANCE', w.km > 0 ? dist(w.km) : '–', w.km > 0 ? u : ''),
            kp('AVG PACE', pace != null ? _clock(pace) : '–', pace != null ? '/$u' : ''),
          ]),
        ]),
      ),
      SizedBox(height: 12),
      Container(
        padding: EdgeInsets.all(16),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(20), border: Border.all(color: line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('MINUTES PER DAY', style: TextStyle(fontFamily: 'JBMono', fontSize: 10.5, letterSpacing: 1.1, fontWeight: FontWeight.w700, color: faint)),
            Spacer(),
            Text(left > 0 ? '$left TO GO' : '✓ GOAL HIT', style: TextStyle(fontFamily: 'JBMono', fontSize: 10.5, color: left > 0 ? dim : ok, fontWeight: FontWeight.w700)),
          ]),
          SizedBox(height: 14),
          SizedBox(
            height: 84,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (int i = 0; i < 7; i++)
                Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Container(width: 18, height: w.days[i] > 0 ? math.max(8, w.days[i] / dayMax * 60).toDouble() : 4, decoration: BoxDecoration(color: w.days[i] > 0 ? cardioBlue : line, borderRadius: BorderRadius.circular(5))),
                  SizedBox(height: 6),
                  Text(letters[i], style: TextStyle(fontSize: 11, fontWeight: i == today ? FontWeight.w800 : FontWeight.w500, color: i == today ? gold : dim)),
                ])),
            ]),
          ),
        ]),
      ),
      SizedBox(height: 12),
      if (acts.isNotEmpty)
        Container(
          padding: EdgeInsets.all(14),
          decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(20), border: Border.all(color: line)),
          child: Column(children: [
            for (final a in acts)
              Padding(
                padding: EdgeInsets.symmetric(vertical: 7),
                child: Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(a.key, style: TextStyle(fontWeight: FontWeight.w700, color: txt)),
                    SizedBox(height: 5),
                    FractionallySizedBox(widthFactor: math.max(.06, a.value.sec / top).clamp(0, 1).toDouble(), child: Container(height: 4, decoration: BoxDecoration(color: cardioBlue, borderRadius: BorderRadius.circular(3)))),
                  ])),
                  SizedBox(width: 10),
                  if (a.value.km > 0) Text('${dist(a.value.km)} $u', style: TextStyle(fontSize: 12, color: dim)),
                  SizedBox(width: 10),
                  Text('${(a.value.sec / 60).round()} min', style: TextStyle(fontFamily: 'JBMono', fontWeight: FontWeight.w700, color: txt)),
                ]),
              ),
          ]),
        )
      else
        Container(
          width: double.infinity,
          padding: EdgeInsets.all(16),
          decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(20), border: Border.all(color: line)),
          child: Column(children: [
            Text('No cardio logged this week', style: TextStyle(fontWeight: FontWeight.w800, color: txt)),
            SizedBox(height: 4),
            Text('Add Exercise → Cardio, then log a Treadmill, Bike or Walk.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: dim)),
          ]),
        ),
      SizedBox(height: 12),
      Container(
        width: double.infinity,
        padding: EdgeInsets.all(14),
        decoration: BoxDecoration(color: cardioBlue.withOpacity(.1), borderRadius: BorderRadius.circular(16)),
        child: Text(mins >= goal ? 'Goal hit · nice work this week' : (mins == 0 ? '$goal min to your weekly goal · a 20-minute session is a good start' : '$left min to your weekly goal'), style: TextStyle(color: txt, fontWeight: FontWeight.w600)),
      ),
    ]);
  }
}
