import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'steps.dart';
import 'theme.dart';
import 'widgets.dart';

Color get _stepCol => blueTxt;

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
              Text(on ? (short ? fmtSteps(c.today) : '${fmtSteps(c.today)} steps') : 'Count steps', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: txt)),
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
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: EdgeInsets.all(20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Daily step goal', style: disp(25)),
          SizedBox(height: 14),
          PickGrid(items: [4000, 6000, 8000, 10000, 12000, 15000], selected: StepsCtl.I.goal, label: fmtSteps, columns: 3, onPick: (g) => Navigator.pop(ctx, g)),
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
          Center(
            child: Column(children: [
              SizedBox(height: 10),
              Text(fmtSteps(c.today), style: disp(70, h: 1.15, color: blueTxt)),
              Text(left > 0 ? 'steps today, goal ${fmtSteps(c.goal)}' : 'steps today, goal reached', style: TextStyle(fontSize: 17, color: dim)),
            ]),
          ),
          SizedBox(height: 18),
          ClipRRect(borderRadius: BorderRadius.circular(7), child: LinearProgressIndicator(value: (c.today / c.goal).clamp(0.0, 1.0), minHeight: 14, color: _stepCol, backgroundColor: panel2)),
          SizedBox(height: 20),
          SizedBox(
            width: 200,
            child: Seg(options: ['Week', 'Month'], selected: range, onChanged: (i) => setState(() => range = i)),
          ),
          SizedBox(height: 12),
          Container(
            padding: EdgeInsets.fromLTRB(14, 16, 14, 12),
            decoration: cardDeco(24),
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
                    for (final d in days) Expanded(child: Center(child: Text(wd[d.day.weekday - 1], style: TextStyle(fontSize: 12.5, color: dim, fontWeight: FontWeight.w600)))),
                  ])
                else
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Text('${days.first.day.day}/${days.first.day.month}', style: TextStyle(fontSize: 12.5, color: dim)),
                    Text('Today', style: TextStyle(fontSize: 12.5, color: dim)),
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
          SizedBox(width: double.infinity, child: TileBtn('Change step goal', card: true, onTap: () => _goalSheet(context))),
          SizedBox(height: 4),
          Center(
            child: PressFx(child: TextButton(
              onPressed: () => StepsCtl.I.turnOff(),
              child: Text('Turn off step counting', style: TextStyle(color: dim, fontSize: 13)),
            )),
          ),
        ]);
      },
    );
  }

  Widget _stat(String v, String l) => Container(
        padding: EdgeInsets.all(16),
        decoration: cardDeco(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(v, style: TextStyle(fontFamily: 'Figtree', fontSize: 22, fontWeight: FontWeight.w600, color: txt)),
          SizedBox(height: 2),
          Text(l, style: TextStyle(fontSize: 13, color: dim)),
        ]),
      );

  Widget _msg(String t) => Padding(padding: EdgeInsets.symmetric(vertical: 40), child: Center(child: Text(t, style: TextStyle(color: dim))));

  Widget _intro(StepsCtl c) => EmptyPage(
        icon: Icons.directions_walk_rounded,
        title: 'Count your steps',
        text: 'Uses your phone\u2019s step sensor. It counts even when the app is closed.',
        button: 'Turn on',
        top: 40,
        onTap: () async {
          final ok = await c.turnOn();
          if (!ok && context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Allow Physical activity for SaviorFit in your phone settings to count steps.')));
          }
        },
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
        title: Text('Steps'),
      ),
      body: ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, 40), children: [StepsView()]),
    );
  }
}
