import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'extras.dart';
import 'rest_timer.dart';
import 'theme.dart';

/// The PWA's rest timer: a small round ring you can drag to either side of the screen.
/// Tap it for a little card with -15 / +15 / Skip / hourglass.
class RestBubble extends StatefulWidget {
  RestBubble({super.key, required this.timer, this.topInset = 60, this.bottomInset = 90});
  final RestTimer timer;
  final double topInset, bottomInset;
  @override
  State<RestBubble> createState() => _RestBubbleState();
}

class _RestBubbleState extends State<RestBubble> {
  static const size = 68.0, edge = 10.0;
  int side = 1; // 0 left, 1 right
  double fy = .55; // 0..1 of free height
  Offset? drag; // live position while dragging
  bool card = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final s = p.getInt('rb_side'), y = p.getDouble('rb_fy');
      if (mounted && (s != null || y != null)) setState(() {
        side = s ?? side;
        fy = y ?? fy;
      });
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt('rb_side', side);
      await p.setDouble('rb_fy', fy);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.timer,
      builder: (context, _) {
        final t = widget.timer;
        if (!t.running) {
          card = false;
          return SizedBox.shrink();
        }
        return LayoutBuilder(builder: (context, c) {
          final W = c.maxWidth, H = c.maxHeight;
          final maxY = math.max(0.0, H - size - widget.topInset - widget.bottomInset);
          final y = widget.topInset + fy.clamp(0.0, 1.0) * maxY;
          final x = side == 0 ? edge : W - size - edge;
          final pos = drag ?? Offset(x, y);
          final r = t.remaining;
          final frac = t.total <= 0 ? 0.0 : (r / t.total).clamp(0.0, 1.0);
          final low = r <= 5;
          final cardLeft = side == 0 || (drag != null && drag!.dx + size / 2 < W / 2);
          return Stack(clipBehavior: Clip.none, children: [
            AnimatedPositioned(
              duration: drag != null ? Duration.zero : Duration(milliseconds: 300),
              curve: Curves.easeOutBack,
              left: pos.dx,
              top: pos.dy,
              width: size,
              height: size,
              child: GestureDetector(
                onTap: () => setState(() => card = !card),
                onPanStart: (_) => setState(() {
                  drag = Offset(x, y);
                  card = false;
                }),
                onPanUpdate: (d) => setState(() => drag = Offset((drag!.dx + d.delta.dx).clamp(6.0, W - size - 6), (drag!.dy + d.delta.dy).clamp(widget.topInset, widget.topInset + maxY))),
                onPanEnd: (_) {
                  final d = drag!;
                  setState(() {
                    side = (d.dx + size / 2) < W / 2 ? 0 : 1;
                    fy = maxY <= 0 ? 0 : ((d.dy - widget.topInset) / maxY).clamp(0.0, 1.0);
                    drag = null;
                  });
                  _save();
                },
                child: Container(
                  decoration: BoxDecoration(shape: BoxShape.circle, color: Color(0xEB121316), border: Border.all(color: gold.withOpacity(.55)), boxShadow: [BoxShadow(color: Color(0x8C000000), blurRadius: 24, offset: Offset(0, 8))]),
                  child: Stack(alignment: Alignment.center, children: [
                    Positioned.fill(child: CustomPaint(painter: _Ring(frac, low))),
                    Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(fmtMMSS(r), style: TextStyle(fontFamily: 'JBMono', fontWeight: FontWeight.w700, fontSize: 16, color: low ? Color(0xFFFF8A80) : Colors.white, height: 1)),
                      SizedBox(height: 3),
                      Text('REST', style: TextStyle(fontFamily: 'JBMono', fontSize: 8.5, letterSpacing: 1.2, color: gold, fontWeight: FontWeight.w700, height: 1)),
                    ]),
                  ]),
                ),
              ),
            ),
            if (card && drag == null)
              Positioned(
                top: pos.dy + 6,
                left: cardLeft ? pos.dx + size + 8 : null,
                right: cardLeft ? null : W - pos.dx + 8,
                child: Container(
                  padding: EdgeInsets.all(5),
                  decoration: BoxDecoration(color: Color(0xF2121316), borderRadius: BorderRadius.circular(26), border: Border.all(color: gold.withOpacity(.45)), boxShadow: [BoxShadow(color: Color(0x80000000), blurRadius: 20)]),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    _b('−15', () => t.add(-15)),
                    _b('+15', () => t.add(15)),
                    _b('Skip', () {
                      setState(() => card = false);
                      t.stop();
                    }, accent: true),
                    _ib(Icons.hourglass_bottom, () {
                      setState(() => card = false);
                      showHourglass(context, t);
                    }),
                  ]),
                ),
              ),
          ]);
        });
      },
    );
  }

  Widget _b(String l, VoidCallback f, {bool accent = false}) => PressFx(child: GestureDetector(
        onTap: f,
        child: Container(
          height: 40,
          margin: EdgeInsets.symmetric(horizontal: 2),
          padding: EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: accent ? gold : Colors.white.withOpacity(.08), borderRadius: BorderRadius.circular(20)),
          child: Text(l, style: TextStyle(fontFamily: 'JBMono', fontWeight: FontWeight.w700, fontSize: 13, color: accent ? Color(0xFF1C1500) : Colors.white)),
        ),
      ));

  Widget _ib(IconData i, VoidCallback f) => PressFx(child: GestureDetector(
        onTap: f,
        child: Container(width: 40, height: 40, margin: EdgeInsets.symmetric(horizontal: 2), decoration: BoxDecoration(color: Colors.white.withOpacity(.08), shape: BoxShape.circle), child: Icon(i, size: 18, color: gold)),
      ));
}

class _Ring extends CustomPainter {
  _Ring(this.f, this.low);
  final double f;
  final bool low;
  @override
  void paint(Canvas c, Size s) {
    final r = (s.width - 4) / 2 - 1;
    final ctr = Offset(s.width / 2, s.height / 2);
    final base = Paint()..style = PaintingStyle.stroke..strokeWidth = 4..color = gold.withOpacity(.18);
    c.drawCircle(ctr, r, base);
    final p = Paint()..style = PaintingStyle.stroke..strokeWidth = 4..strokeCap = StrokeCap.round..color = low ? Color(0xFFFF8A80) : gold;
    c.drawArc(Rect.fromCircle(center: ctr, radius: r), -math.pi / 2, 2 * math.pi * f, false, p);
  }

  @override
  bool shouldRepaint(covariant _Ring old) => old.f != f || old.low != low;
}
