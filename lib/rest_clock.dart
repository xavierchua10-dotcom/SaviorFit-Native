import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'rest_timer.dart';
import 'theme.dart';
import 'widgets.dart';

/// The rest timer in the top bar. Idle: the normal clock button. Resting: a pill with a ring and the time (tap for +15s / Skip).
/// When the rest runs out: a green GO for a few seconds. It lives in the shared top bar, so it shows on every tab.
class RestClock extends StatelessWidget {
  RestClock({super.key, required this.timer, required this.idle});
  final RestTimer timer;
  final Widget idle;

  @override
  Widget build(BuildContext context) {
    if (timer.running) {
      final r = timer.remaining;
      final frac = timer.total == 0 ? 0.0 : (r / timer.total).clamp(0.0, 1.0);
      return PressFx(child: GestureDetector(
        onTap: () => showRestPopover(context, timer),
        child: AnimatedScale(
          scale: r <= 5 && r.isOdd ? 1.08 : 1,
          duration: Duration(milliseconds: 160),
          child: Container(
            height: 38,
            padding: EdgeInsets.fromLTRB(8, 0, 14, 0),
            decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(99), border: Border.all(color: gold.withOpacity(.5))),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(width: 24, height: 24, child: CustomPaint(painter: _RingPainter(frac))),
              SizedBox(width: 8),
              Text(fmtMMSS(r), style: TextStyle(fontFamily: 'JBMono', fontSize: 16, fontWeight: FontWeight.w700, color: gold)),
            ]),
          ),
        ),
      ));
    }
    if (timer.justDone) {
      return Container(
        height: 38,
        padding: EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: ok, borderRadius: BorderRadius.circular(99)),
        child: Text('GO!', style: TextStyle(fontFamily: 'Oswald', fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: 1.2, color: Color(0xFF10261C))),
      );
    }
    return idle;
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.frac);
  final double frac;
  @override
  void paint(Canvas c, Size s) {
    final rect = Rect.fromLTWH(2.5, 2.5, s.width - 5, s.height - 5);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..color = line;
    final fill = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..color = gold;
    c.drawArc(rect, 0, math.pi * 2, false, base);
    c.drawArc(rect, -math.pi / 2, math.pi * 2 * frac, false, fill);
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => old.frac != frac;
}

void showRestPopover(BuildContext context, RestTimer timer) {
  showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: Colors.transparent,
    transitionDuration: Duration(milliseconds: 160),
    pageBuilder: (ctx, a, b) => SafeArea(
      child: Align(
        alignment: Alignment.topRight,
        child: Padding(padding: EdgeInsets.fromLTRB(0, 54, 18, 0), child: _RestCard(timer: timer)),
      ),
    ),
    transitionBuilder: (ctx, a, b, child) => FadeTransition(
      opacity: a,
      child: ScaleTransition(scale: Tween<double>(begin: .96, end: 1).animate(CurvedAnimation(parent: a, curve: Curves.easeOut)), alignment: Alignment.topRight, child: child),
    ),
  );
}

class _RestCard extends StatefulWidget {
  _RestCard({required this.timer});
  final RestTimer timer;
  @override
  State<_RestCard> createState() => _RestCardState();
}

class _RestCardState extends State<_RestCard> {
  bool _closing = false;

  @override
  Widget build(BuildContext context) {
    final timer = widget.timer;
    return AnimatedBuilder(
      animation: timer,
      builder: (ctx, _) {
        if (!timer.running && !_closing) {
          _closing = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
          });
        }
        Widget btn(String label, VoidCallback onTap, {bool main = false}) => Expanded(
              child: PressFx(child: GestureDetector(
                onTap: onTap,
                child: Container(
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: main ? gold : panel3, borderRadius: BorderRadius.circular(13)),
                  child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: main ? Color(0xFF1C1500) : txt)),
                ),
              )),
            );
        return Material(
          color: Colors.transparent,
          child: Container(
            width: 236,
            padding: EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: panel2,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: line),
              boxShadow: [BoxShadow(color: Color(0x73000000), blurRadius: 30, offset: Offset(0, 12))],
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text('RESTING', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.8, color: dim)),
                Text(fmtMMSS(timer.remaining), style: TextStyle(fontFamily: 'JBMono', fontSize: 26, fontWeight: FontWeight.w700, color: gold)),
              ]),
              SizedBox(height: 12),
              Row(children: [
                btn('\u221215s', () {
                  final cut = math.min(15, timer.remaining - 1);
                  if (cut > 0) timer.add(-cut);
                }),
                SizedBox(width: 8),
                btn('+15s', () => timer.add(15)),
                SizedBox(width: 8),
                btn('Skip', timer.stop, main: true),
              ]),
            ]),
          ),
        );
      },
    );
  }
}
