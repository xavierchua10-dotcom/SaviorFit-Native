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
