import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';
import 'widgets.dart';

/// Round numbers for the side of a chart: 1, 2, 2.5, 5, 10 and so on. [time]: the values are seconds, so the gaps are 5, 10, 15, 30 seconds or whole minutes.
double niceGap(double range, {bool time = false}) {
  final raw = range <= 0 ? 1.0 : range / 3;
  if (time) {
    for (final s in const [5, 10, 15, 30, 60, 120, 300, 600, 900, 1800, 3600, 7200]) {
      if (s >= raw) return s.toDouble();
    }
    return (raw / 3600).ceil() * 3600.0;
  }
  final mag = math.pow(10, (math.log(raw) / math.ln10).floorToDouble()).toDouble();
  for (final k in const [1.0, 2.0, 2.5, 5.0, 10.0]) {
    if (k * mag >= raw - 1e-9) return k * mag;
  }
  return 10 * mag;
}

/// The one chart of the Strength and Cardio pages: one line or one row of bars. Tap a point or a bar to pick it.
class TapChart extends StatelessWidget {
  const TapChart({super.key, required this.values, required this.labels, required this.color, required this.selected, required this.onSelect, this.bars = false, this.time = false, this.height = 176, this.picked = false, this.semantics});
  final List<double> values;
  final List<String> labels;
  final Color color;
  final int selected;
  final bool picked; // the person tapped it (shows the thin line)
  final void Function(int) onSelect;
  final bool bars, time;
  final double height;
  final String? semantics;

  @override
  Widget build(BuildContext context) => Semantics(
        label: semantics,
        child: LayoutBuilder(builder: (context, box) {
          final p = _TapPainter(values, labels, color, selected, picked, bars, time, MediaQuery.textScalerOf(context));
          final size = Size(box.maxWidth, height);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => onSelect(p.nearest(d.localPosition.dx, size)),
            child: CustomPaint(size: size, painter: p),
          );
        }),
      );
}

class _TapPainter extends CustomPainter {
  _TapPainter(this.v, this.labels, this.color, this.sel, this.picked, this.bars, this.time, this.scaler) {
    final top = v.reduce(math.max), low = bars ? 0.0 : v.reduce(math.min);
    gap = niceGap(top - low, time: time);
    lo = bars ? 0 : (low / gap).floor() * gap;
    hi = math.max(lo + gap, (top / gap - .03).ceil() * gap);
    for (var a = lo; a <= hi + gap / 9; a += gap) {
      ticks.add(a);
    }
    for (final t in ticks) {
      left = math.max(left, _tp(_num(t)).width + 9);
    }
  }
  final List<double> v;
  final List<String> labels;
  final Color color;
  final int sel;
  final bool picked, bars, time;
  final TextScaler scaler;
  late final double gap, lo, hi;
  double left = 20;
  final ticks = <double>[];

  String _num(double a) {
    if (time) {
      final s = a.round();
      return s >= 3600 ? '${s ~/ 3600}:${(s % 3600 ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}' : '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
    }
    final r = (a * 100).round() / 100;
    return r == r.roundToDouble() ? '${r.round()}' : '$r';
  }

  TextPainter _tp(String t) => TextPainter(text: TextSpan(text: t, style: TextStyle(fontFamily: 'Figtree', fontSize: 12.5, color: dim)), textDirection: TextDirection.ltr, textScaler: scaler)..layout();

  double _x(int i, Size s) {
    final n = v.length, w = s.width - left - (bars ? 0 : 8);
    if (bars) return left + w * (i + .5) / n;
    return n == 1 ? left + w / 2 : left + w * i / (n - 1);
  }

  int nearest(double dx, Size s) {
    var best = 0;
    for (var i = 1; i < v.length; i++) {
      if ((_x(i, s) - dx).abs() < (_x(best, s) - dx).abs()) best = i;
    }
    return best;
  }

  @override
  void paint(Canvas c, Size s) {
    const top = 10.0;
    final h = s.height - top - 26, n = v.length;
    double y(double a) => top + h - (a - lo) / (hi - lo) * h;
    final grid = Paint()..color = line..strokeWidth = 1;
    for (final t in ticks) {
      c.drawLine(Offset(left, y(t)), Offset(s.width, y(t)), grid);
      final tp = _tp(_num(t));
      tp.paint(c, Offset(left - 9 - tp.width, y(t) - tp.height / 2));
    }
    if (bars) {
      final w = s.width - left, bw = math.min(26.0, w / n * .58), r = Radius.circular(math.min(7, bw / 3));
      for (var i = 0; i < n; i++) {
        final x = _x(i, s), t = math.min(y(v[i]), y(lo) - 2);
        c.drawRRect(RRect.fromRectAndCorners(Rect.fromLTRB(x - bw / 2, t, x + bw / 2, y(lo)), topLeft: r, topRight: r), Paint()..color = i == sel ? color : color.withValues(alpha: .38));
      }
    } else {
      final p = Path();
      for (var i = 0; i < n; i++) {
        i == 0 ? p.moveTo(_x(i, s), y(v[i])) : p.lineTo(_x(i, s), y(v[i]));
      }
      if (n > 1) {
        c.drawPath(
          Path.from(p)
            ..lineTo(_x(n - 1, s), y(lo))
            ..lineTo(_x(0, s), y(lo))
            ..close(),
          Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [color.withValues(alpha: .26), color.withValues(alpha: .03)]).createShader(Rect.fromLTWH(0, top, s.width, h)),
        );
        c.drawPath(p, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 3..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round);
      }
      final o = Offset(_x(sel, s), y(v[sel]));
      if (picked) c.drawLine(Offset(o.dx, top), Offset(o.dx, y(lo)), Paint()..color = color.withValues(alpha: .45)..strokeWidth = 1);
      c.drawCircle(o, 8, Paint()..color = panel);
      c.drawCircle(o, 5.5, Paint()..color = color);
    }
    final a = _tp(labels.first), b = _tp(labels.last), ty = s.height - a.height;
    a.paint(c, Offset(bars ? (_x(0, s) - a.width / 2).clamp(left - 9, s.width - a.width) : left, ty));
    if (n > 1) b.paint(c, Offset(bars ? math.min(_x(n - 1, s) - b.width / 2, s.width - b.width) : s.width - b.width, ty));
  }

  @override
  bool shouldRepaint(covariant _TapPainter o) => true;
}

/// A small row of choices. [locked] ones show a lock (they belong to Pro). [plain]: no box around it, for the time range.
class ChartTabs extends StatelessWidget {
  const ChartTabs({super.key, required this.options, required this.selected, required this.onChanged, this.locked = const {}, this.plain = false});
  final List<String> options;
  final int selected;
  final Set<int> locked;
  final bool plain;
  final void Function(int) onChanged;
  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.all(plain ? 0 : 3),
        decoration: plain ? null : BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          for (int i = 0; i < options.length; i++)
            Expanded(
              child: PressFx(child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  height: 38,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(color: i == selected ? (plain ? panel2 : panel) : Colors.transparent, borderRadius: BorderRadius.circular(plain ? 12 : 11)),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (locked.contains(i)) ...[Icon(Icons.lock_outline_rounded, size: 14, color: dim, semanticLabel: 'Pro'), const SizedBox(width: 4)],
                      Text(options[i], maxLines: 1, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: i == selected ? txt : dim)),
                    ]),
                  ),
                ),
              )),
            ),
        ]),
      );
}

/// The three dots beside a chart.
class ChartMenuBtn extends StatelessWidget {
  const ChartMenuBtn({super.key, required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Transform.translate(
        offset: const Offset(10, 0),
        child: PressFx(child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(width: 40, height: 46, child: Icon(Icons.more_vert_rounded, size: 23, color: dim, semanticLabel: 'Chart options')),
        )),
      );
}
