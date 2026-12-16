import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Seasonal (Christmas) look, same rules as the web app: Off / Auto (15 Dec to 2 Jan) / On. Kept on this phone.
class SeasonCtl {
  static final mode = ValueNotifier<String>('auto');

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final m = p.getString('season_mode');
      if (m == 'off' || m == 'on') mode.value = m!;
    } catch (_) {}
  }

  static Future<void> set(String m) async {
    mode.value = m;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('season_mode', m);
    } catch (_) {}
  }

  static bool get datesNow {
    final n = DateTime.now();
    return (n.month == 12 && n.day >= 15) || (n.month == 1 && n.day <= 2);
  }

  static bool get active => mode.value == 'on' || (mode.value == 'auto' && datesNow);

  /// Greeting on the Log tab while the theme shows (null = normal greeting).
  static String? get greeting {
    if (!active) return null;
    final n = DateTime.now();
    return (n.month == 1 || (n.month == 12 && n.day == 31)) ? 'Happy New Year 🎉' : 'Merry Christmas 🎄';
  }
}

/// A few quiet snowflakes, drawn once.
class SnowOverlay extends StatelessWidget {
  const SnowOverlay({super.key});
  @override
  Widget build(BuildContext context) => const IgnorePointer(child: SizedBox.expand(child: CustomPaint(painter: _SnowPainter())));
}

class _SnowPainter extends CustomPainter {
  const _SnowPainter();
  @override
  void paint(Canvas c, Size s) {
    final r = math.Random(7);
    final p = Paint();
    for (int i = 0; i < 34; i++) {
      p.color = Colors.white.withOpacity(.18 + r.nextDouble() * .24);
      c.drawCircle(Offset(r.nextDouble() * s.width, r.nextDouble() * s.height * .8), .8 + r.nextDouble() * .9, p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// String of coloured lights under the top bar (Log tab).
class Garland extends StatelessWidget {
  const Garland({super.key});
  @override
  Widget build(BuildContext context) => const IgnorePointer(child: SizedBox(height: 30, width: double.infinity, child: CustomPaint(painter: _GarlandPainter())));
}

class _GarlandPainter extends CustomPainter {
  const _GarlandPainter();
  @override
  void paint(Canvas c, Size s) {
    final wire = Paint()
      ..color = const Color(0xFF2A3A31)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()..moveTo(0, 3);
    for (double x = 0; x < s.width + 40; x += 40) {
      path.quadraticBezierTo(x + 20, 15, x + 40, 3);
    }
    c.drawPath(path, wire);
    const cols = [Color(0xFFFF4D4D), Color(0xFFFFC83D), Color(0xFF3DDC84), Color(0xFF4DB8FF)];
    int i = 0;
    for (double x = 20; x < s.width; x += 40) {
      c.drawLine(Offset(x, 9), Offset(x, 12), wire);
      final col = cols[i++ % 4];
      c.drawCircle(Offset(x, 17), 7.5, Paint()..color = col.withOpacity(.22));
      c.drawCircle(Offset(x, 17), 4.2, Paint()..color = col);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// Little Santa hat that sits on the logo.
class SantaHat extends StatelessWidget {
  const SantaHat({super.key});
  @override
  Widget build(BuildContext context) => Transform.rotate(angle: -.245, child: const SizedBox(width: 34, height: 26, child: CustomPaint(painter: _HatPainter())));
}

class _HatPainter extends CustomPainter {
  const _HatPainter();
  @override
  void paint(Canvas c, Size s) {
    final red = Paint()..color = const Color(0xFFE53935);
    final white = Paint()..color = Colors.white;
    final hat = Path()
      ..moveTo(3, 22)
      ..quadraticBezierTo(8, 4, 24, 3)
      ..quadraticBezierTo(22, 10, 31, 20)
      ..close();
    c.drawPath(hat, red);
    final brim = Path()
      ..moveTo(1, 21)
      ..quadraticBezierTo(17, 27, 33, 20)
      ..lineTo(33, 24)
      ..quadraticBezierTo(17, 30, 1, 25)
      ..close();
    c.drawPath(brim, white);
    c.drawCircle(const Offset(26, 4), 4, white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}


/// Christmas background behind the pages: two strings of lights, candy canes and round candies.
class XmasBackdrop extends StatefulWidget {
  const XmasBackdrop({super.key});
  @override
  State<XmasBackdrop> createState() => _XmasBackdropState();
}

class _XmasBackdropState extends State<XmasBackdrop> {
  Timer? _t;
  int _ph = 0;
  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 900), (_) {
      if (mounted) setState(() => _ph = (_ph + 1) % 3);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(child: RepaintBoundary(child: SizedBox.expand(child: CustomPaint(painter: _XmasPainter(_ph)))));
}

class _XmasPainter extends CustomPainter {
  _XmasPainter(this.ph);
  final int ph;
  static const _cols = [Color(0xFFE24B4A), Color(0xFFF0B43C), Color(0xFF3FB37A), Color(0xFF4A9BE8)];

  void _strand(Canvas c, double w, double y0, double sag, List<double> xs) {
    final wire = Paint()
      ..color = const Color(0xFF2C3A30)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;
    final path = Path()..moveTo(-6, y0);
    final seg = w / 4;
    for (int i = 0; i < 4; i++) {
      path.quadraticBezierTo(i * seg + seg / 2, y0 + sag * (i.isEven ? 1 : .55), (i + 1) * seg + (i == 3 ? 6 : 0), y0 + (i == 3 ? -sag * .3 : 0));
    }
    c.drawPath(path, wire);
    int k = 0;
    for (final fx in xs) {
      final x = fx * w;
      // find wire y near x by sampling the path
      double y = y0;
      for (final m in path.computeMetrics()) {
        double best = 1e9;
        for (double d = 0; d < m.length; d += 4) {
          final t = m.getTangentForOffset(d)!;
          final dx = (t.position.dx - x).abs();
          if (dx < best) {
            best = dx;
            y = t.position.dy;
          }
        }
      }
      final col = _cols[k % 4];
      final dim = ((k + ph) % 3 == 0) ? .45 : 1.0;
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x - 2.5, y, 5, 5), const Radius.circular(1)), Paint()..color = const Color(0xFF3A3A40));
      final bulb = Path()
        ..moveTo(x, y + 5)
        ..cubicTo(x - 7, y + 11, x - 7, y + 22, x, y + 24)
        ..cubicTo(x + 7, y + 22, x + 7, y + 11, x, y + 5)
        ..close();
      c.drawPath(bulb, Paint()..color = col.withOpacity(.9 * dim));
      k++;
    }
  }

  void _cane(Canvas c, Offset o, double ang, double sc) {
    c.save();
    c.translate(o.dx, o.dy);
    c.rotate(ang);
    c.scale(sc);
    final p = Path()
      ..moveTo(11, 28)
      ..lineTo(11, 9)
      ..arcToPoint(const Offset(3, 9), radius: const Radius.circular(4), clockwise: false);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFF4EFE6);
    c.drawPath(p, base);
    final red = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.butt
      ..color = const Color(0xFFC8372D);
    for (final m in p.computeMetrics()) {
      for (double d = 1; d < m.length; d += 7.5) {
        c.drawPath(m.extractPath(d, math.min(d + 3.2, m.length)), red);
      }
    }
    c.restore();
  }

  void _candy(Canvas c, Offset o, double ang) {
    c.save();
    c.translate(o.dx, o.dy);
    c.rotate(ang);
    final wrap = Paint()..color = const Color(0xFFF4EFE6);
    c.drawPath(
        Path()
          ..moveTo(-15, -5)
          ..lineTo(-9, 0)
          ..lineTo(-15, 5)
          ..close(),
        wrap);
    c.drawPath(
        Path()
          ..moveTo(15, -5)
          ..lineTo(9, 0)
          ..lineTo(15, 5)
          ..close(),
        wrap);
    c.drawCircle(Offset.zero, 9, Paint()..color = const Color(0xFFC8372D));
    final st = Paint()
      ..color = const Color(0xFFF4EFE6)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.butt;
    c.drawLine(const Offset(-9, 0), const Offset(9, 0), st);
    c.drawLine(const Offset(0, -9), const Offset(0, 9), st);
    c.restore();
  }

  @override
  void paint(Canvas c, Size s) {
    final w = s.width, h = s.height;
    _strand(c, w, 6, 30, [.07, .15, .24, .33, .42, .52, .62, .72, .82, .92]);
    _strand(c, w, math.min(h * .34, 190), 26, [.08, .18, .28, .38, .5, .62, .72, .82, .92]);
    _cane(c, Offset(w * .88, h * .17), .31, 1);
    _cane(c, Offset(w * .02, h * .2), -.35, 1.2);
    _candy(c, Offset(w * .93, h * .48), .35);
    _cane(c, Offset(w * .86, h * .62), -.25, 1.1);
    _candy(c, Offset(w * .07, h * .6), -.18);
    _cane(c, Offset(w * .08, h * .78), .42, 1);
    _candy(c, Offset(w * .9, h * .86), 0);
  }

  @override
  bool shouldRepaint(covariant _XmasPainter old) => old.ph != ph;
}
