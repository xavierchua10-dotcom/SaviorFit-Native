import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'steps.dart';
import 'theme.dart';
import 'widgets.dart';

const _stepCol = Color(0xFF5FD0A3);

String fmtSteps(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.frac, this.width, this.track);
  final double frac, width;
  final Color track;
  @override
  void paint(Canvas c, Size s) {
    final r = Rect.fromLTWH(width / 2, width / 2, s.width - width, s.height - width);
    final t = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = track;
    c.drawArc(r, 0, math.pi * 2, false, t);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..color = _stepCol;
    c.drawArc(r, -math.pi / 2, math.pi * 2 * frac.clamp(0.0, 1.0), false, p);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.frac != frac || o.track != track;
}

/// Small chip for the Log home stat row.
class StepsChip extends StatelessWidget {
  StepsChip({super.key, required this.onTap, this.short = false});
  final VoidCallback onTap;
  final bool short;
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: StepsCtl.I,
      builder: (context, _) {
        final c = StepsCtl.I;
        if (!c.supported) return SizedBox.shrink();
        final on = c.enabled && c.granted;
        return PressFx(child: GestureDetector(
          onTap: onTap,
          child: Container(
            margin: EdgeInsets.only(right: 8),
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(color: _stepCol.withOpacity(on ? .16 : .08), borderRadius: BorderRadius.circular(99)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (on)
                Padding(
                  padding: EdgeInsets.only(right: 7),
                  child: SizedBox(width: 15, height: 15, child: CustomPaint(painter: _RingPainter(c.today / c.goal, 3, _stepCol.withOpacity(.25)))),
                )
              else
                Padding(padding: EdgeInsets.only(right: 6), child: Icon(Icons.directions_walk_rounded, size: 15, color: _stepCol)),
              Text(on ? (short ? fmtSteps(c.today) : '${fmtSteps(c.today)} steps') : 'Count steps', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: txt)),
            ]),
          ),
        ));
      },
    );
  }
}

Future<void> _goalSheet(BuildContext context) async {
  final v = await showModalBottomSheet<int>(
    context: context,
    backgroundColor: panel,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: EdgeInsets.all(20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('DAILY STEP GOAL', style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w600, color: txt)),
          SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final g in [4000, 6000, 8000, 10000, 12000, 15000])
              ChoiceChip(
                label: Text(fmtSteps(g)),
                selected: g == StepsCtl.I.goal,
                selectedColor: _stepCol,
                backgroundColor: panel2,
                labelStyle: TextStyle(color: g == StepsCtl.I.goal ? ink : txt, fontWeight: FontWeight.w700),
                onSelected: (_) => Navigator.pop(ctx, g),
              ),
          ]),
        ]),
      ),
    ),
  );
  if (v != null) StepsCtl.I.setGoal(v);
}

/// The steps page body (used on its own page and inside Progress).
class StepsView extends StatefulWidget {
  StepsView({super.key});
  @override
  State<StepsView> createState() => _StepsViewState();
}

class _StepsViewState extends State<StepsView> {
  int range = 0; // 0 week, 1 month
  Timer? _t;

  @override
  void initState() {
    super.initState();
    StepsCtl.I.refresh();
    _t = Timer.periodic(Duration(seconds: 15), (_) => StepsCtl.I.refresh());
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: StepsCtl.I,
      builder: (context, _) {
        final c = StepsCtl.I;
        if (!c.supported) {
          return _msg('This phone has no step sensor.');
        }
        if (!c.enabled || !c.granted) return _intro(c);
        final n = range == 0 ? 7 : 30;
        final days = c.lastDays(n);
        final maxV = math.max(c.goal, days.fold<int>(0, (m, d) => math.max(m, d.steps))).toDouble();
        final past = days.where((d) => d.steps > 0).toList();
        final avg = past.isEmpty ? 0 : (past.fold<int>(0, (a, d) => a + d.steps) / past.length).round();
        final best = days.fold<int>(0, (m, d) => math.max(m, d.steps));
        final left = c.goal - c.today;
        const wd = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            SizedBox(
              width: 128,
              height: 128,
              child: Stack(alignment: Alignment.center, children: [
                CustomPaint(size: Size(128, 128), painter: _RingPainter(c.today / c.goal, 13, panel3)),
                Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(fmtSteps(c.today), style: TextStyle(fontFamily: 'Oswald', fontSize: 26, fontWeight: FontWeight.w600, color: txt)),
                  Text('steps today', style: TextStyle(fontSize: 11.5, color: dim)),
                ]),
              ]),
            ),
            SizedBox(width: 22),
            Expanded(
              child: PressFx(child: GestureDetector(
                onTap: () => _goalSheet(context),
                behavior: HitTestBehavior.opaque,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Goal', style: TextStyle(fontSize: 12, color: dim)),
                  SizedBox(height: 2),
                  Text(fmtSteps(c.goal), style: TextStyle(fontFamily: 'Oswald', fontSize: 22, fontWeight: FontWeight.w600, color: txt)),
                  SizedBox(height: 6),
                  Text(left > 0 ? '${fmtSteps(left)} to go · tap to change' : 'Goal reached · tap to change', style: TextStyle(fontSize: 12, color: _stepCol, fontWeight: FontWeight.w600)),
                ]),
              )),
            ),
          ]),
          SizedBox(height: 20),
          SizedBox(
            width: 200,
            child: Seg(options: ['Week', 'Month'], selected: range, onChanged: (i) => setState(() => range = i)),
          ),
          SizedBox(height: 12),
          Container(
            padding: EdgeInsets.fromLTRB(14, 16, 14, 12),
            decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(24)),
            child: LayoutBuilder(builder: (context, box) {
              const h = 130.0;
              final goalY = h - (c.goal / maxV) * h;
              return Column(children: [
                SizedBox(
                  height: h,
                  child: Stack(children: [
                    Positioned(left: 0, right: 0, top: goalY, child: Container(height: 1, color: _stepCol.withOpacity(.55))),
                    Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      for (var i = 0; i < days.length; i++)
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.symmetric(horizontal: n == 7 ? 6 : 1.5),
                            child: Container(
                              height: math.max(3, days[i].steps / maxV * h),
                              decoration: BoxDecoration(color: i == days.length - 1 ? _stepCol : (days[i].steps >= c.goal ? _stepCol.withOpacity(.65) : panel3), borderRadius: BorderRadius.circular(n == 7 ? 6 : 3)),
                            ),
                          ),
                        ),
                    ]),
                  ]),
                ),
                SizedBox(height: 8),
                if (n == 7)
                  Row(children: [
                    for (final d in days) Expanded(child: Center(child: Text(wd[d.day.weekday - 1], style: TextStyle(fontSize: 11, color: dim, fontWeight: FontWeight.w600)))),
                  ])
                else
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Text('${days.first.day.day}/${days.first.day.month}', style: TextStyle(fontSize: 11, color: dim)),
                    Text('Today', style: TextStyle(fontSize: 11, color: dim)),
                  ]),
              ]);
            }),
          ),
          SizedBox(height: 12),
          Row(children: [
            Expanded(child: _stat(fmtSteps(avg), 'Daily average')),
            SizedBox(width: 10),
            Expanded(child: _stat(fmtSteps(best), 'Best day')),
          ]),
          SizedBox(height: 14),
          Center(
            child: PressFx(child: TextButton(
              onPressed: () => StepsCtl.I.turnOff(),
              child: Text('Turn off step counting', style: TextStyle(color: dim, fontSize: 12.5)),
            )),
          ),
        ]);
      },
    );
  }

  Widget _stat(String v, String l) => Container(
        padding: EdgeInsets.all(16),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(20)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(v, style: TextStyle(fontFamily: 'Oswald', fontSize: 22, fontWeight: FontWeight.w600, color: txt)),
          SizedBox(height: 2),
          Text(l, style: TextStyle(fontSize: 12, color: dim)),
        ]),
      );

  Widget _msg(String t) => Padding(padding: EdgeInsets.symmetric(vertical: 40), child: Center(child: Text(t, style: TextStyle(color: dim))));

  Widget _intro(StepsCtl c) => Container(
        padding: EdgeInsets.all(22),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(24)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(width: 52, height: 52, decoration: BoxDecoration(shape: BoxShape.circle, color: _stepCol.withOpacity(.16)), child: Icon(Icons.directions_walk_rounded, color: _stepCol, size: 28)),
          SizedBox(height: 14),
          Text('Count your steps', style: TextStyle(fontFamily: 'Oswald', fontSize: 22, fontWeight: FontWeight.w600, color: txt)),
          SizedBox(height: 6),
          Text('Uses your phone’s step sensor, so it counts with the app closed. Needs the Physical activity permission.', style: TextStyle(fontSize: 13.5, height: 1.45, color: dim)),
          SizedBox(height: 18),
          PressFx(child: GestureDetector(
            onTap: () async {
              final ok = await c.turnOn();
              if (!ok && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Allow Physical activity for SaviorFit in your phone settings to count steps.')));
              }
            },
            child: Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(color: _stepCol, borderRadius: BorderRadius.circular(16)),
              child: Text('Turn on', textAlign: TextAlign.center, style: TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 15)),
            ),
          )),
        ]),
      );
}

class StepsScreen extends StatelessWidget {
  StepsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        iconTheme: IconThemeData(color: txt),
        title: Text('Steps', style: TextStyle(fontFamily: 'Oswald', fontSize: 24, fontWeight: FontWeight.w600, color: txt)),
      ),
      body: ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, 40), children: [StepsView()]),
    );
  }
}
