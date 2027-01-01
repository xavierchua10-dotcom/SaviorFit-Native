import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';

import 'body_stage.dart';
import 'ex_pic.dart';
import 'theme.dart';

/// The moving screen on the Pro page: five short scenes that show what Pro does.
/// Changes by itself every few seconds, and the finger can swipe it.
class ProShow extends StatefulWidget {
  const ProShow({super.key, required this.unit});
  final String unit;
  static const double height = 236;
  static const names = [
    ('Coach plan', 'Your workout, ready to go'),
    ('Next-time tips', 'Know what to beat'),
    ('Full charts', 'See all your history'),
    ('Ask your coach', 'Up to 60 messages a day'),
    ('Photo notes', 'It logs the sets for you'),
  ];
  @override
  State<ProShow> createState() => _ProShowState();
}

class _ProShowState extends State<ProShow> {
  static final _n = ProShow.names.length;
  late final _pages = PageController(initialPage: _n * 1000); // far from both ends, so it goes round both ways
  late final Timer _clock;
  int _at = 0, _wait = 0;
  bool _held = false;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(milliseconds: 500), (_) => _tick());
  }

  @override
  void dispose() {
    _clock.cancel();
    _pages.dispose();
    super.dispose();
  }

  void _tick() {
    if (!mounted || _held || !_pages.hasClients || MediaQuery.of(context).disableAnimations) return;
    final life = WidgetsBinding.instance.lifecycleState;
    if (life != null && life != AppLifecycleState.resumed) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    if (++_wait < 9) return;
    _wait = 0;
    _pages.nextPage(duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
  }

  void _go(int i) {
    final p = _pages.page?.round() ?? 0;
    _wait = 0;
    final to = p - p % _n + i;
    if (MediaQuery.of(context).disableAnimations) {
      _pages.jumpToPage(to);
    } else {
      _pages.animateToPage(to, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
    }
  }

  void _free() {
    _held = false;
    _wait = 0;
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => _held = true,
        onPointerUp: (_) => _free(),
        onPointerCancel: (_) => _free(),
        child: Container(
          height: ProShow.height,
          clipBehavior: Clip.antiAlias,
          decoration: cardDeco(),
          child: Stack(children: [
            PageView.builder(
              controller: _pages,
              onPageChanged: (p) => setState(() {
                _at = p % _n;
                _wait = 0;
              }),
              itemBuilder: (_, p) => _Scene(key: ValueKey(p), i: p % _n, unit: widget.unit),
            ),
            Positioned(
              right: 10,
              bottom: 12,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                for (int i = 0; i < _n; i++)
                  Semantics(
                    button: true,
                    selected: i == _at,
                    label: ProShow.names[i].$1,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _go(i),
                      child: SizedBox(
                        width: i == _at ? 20 : 14,
                        height: 38,
                        child: Center(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            width: i == _at ? 12 : 6,
                            height: 6,
                            decoration: BoxDecoration(color: i == _at ? gold : dim.withValues(alpha: .4), borderRadius: BorderRadius.circular(3)),
                          ),
                        ),
                      ),
                    ),
                  ),
              ]),
            ),
          ]),
        ),
      );
}

class _Scene extends StatefulWidget {
  const _Scene({super.key, required this.i, required this.unit});
  final int i;
  final String unit;
  @override
  State<_Scene> createState() => _SceneState();
}

class _SceneState extends State<_Scene> with SingleTickerProviderStateMixin {
  static const _len = 3.2; // seconds
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200));
  bool _on = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_on) return;
    _on = true;
    MediaQuery.of(context).disableAnimations ? _c.value = 1 : _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// How far a part is that starts at [from] seconds and takes [take] seconds.
  double _p(double from, [double take = .45, Curve curve = Curves.easeOutCubic]) => curve.transform(((_c.value * _len - from) / take).clamp(0.0, 1.0));

  Widget _up(double from, Widget w) {
    final p = _p(from);
    return Opacity(opacity: p, child: Transform.translate(offset: Offset(0, 10 * (1 - p)), child: w));
  }

  Widget _side(double from, Widget w) {
    final p = _p(from, .5);
    return Opacity(opacity: p, child: Transform.translate(offset: Offset(40 * (1 - p), 0), child: w));
  }

  Widget _pop(double from, Widget w) => Opacity(opacity: _p(from, .2), child: Transform.scale(scale: .6 + .4 * _p(from, .5, Curves.easeOutBack), child: w));

  @override
  Widget build(BuildContext context) {
    final name = ProShow.names[widget.i];
    return Stack(children: [
      if (widget.i == 0)
        const Positioned(
          left: 8,
          top: 6,
          bottom: 66,
          width: 120,
          child: IgnorePointer(child: BodyStage(id: 'pro', look: BodyLook({'Chest', 'Shoulders', 'Triceps'}, yaw: -.45, turn: true), fill: 1)),
        ),
      Positioned.fill(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) => Stack(children: [
            Positioned(left: 18, right: 18, top: 14, bottom: 72, child: _part()),
            Positioned(
              left: 18,
              right: 104,
              bottom: 14,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name.$1, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, height: 1.25, color: txt)),
                  Text(name.$2, style: TextStyle(fontSize: 13.5, height: 1.35, color: dim)),
                ]),
              ),
            ),
          ]),
        ),
      ),
    ]);
  }

  Widget _part() => switch (widget.i) { 0 => _plan(), 1 => _tip(), 2 => CustomPaint(size: Size.infinite, painter: _LinePainter(_p(.2, 1.8, Curves.easeInOut), _p(1.6, .7), _p(1.95, .45, Curves.easeOutBack), line, gold)), 3 => _chat(), _ => _photo() };

  Widget _plan() {
    const list = [('Barbell Bench Press', 'Bench Press', '4 × 8'), ('Dumbbell Lateral Raise', 'Lateral Raise', '3 × 12'), ('Tricep Pushdown', 'Pushdown', '3 × 12')];
    return Align(
      alignment: Alignment.topRight,
      child: FractionallySizedBox(
        widthFactor: .6,
        child: Column(children: [
          for (int i = 0; i < 3; i++)
            Expanded(
              child: _side(
                .35 + i * .45,
                Container(
                  margin: EdgeInsets.only(bottom: i == 2 ? 0 : 5),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: raisedDeco(13),
                  child: Row(children: [
                    ExPic(name: list[i].$1, size: 34),
                    const SizedBox(width: 9),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(list[i].$2, style: TextStyle(fontSize: 14, height: 1.2, fontWeight: FontWeight.w600, color: txt)),
                          Text(list[i].$3, style: TextStyle(fontSize: 12.5, height: 1.3, color: dim)),
                        ]),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _tip() {
    final w = widget.unit == 'lb' ? '240 lb' : '110 kg';
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _up(0, Text('Last time', style: TextStyle(fontSize: 13, color: dim))),
          _up(.1, Text('$w × 10', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w600, height: 1.3, color: dim))),
          _up(.6, Icon(Icons.keyboard_arrow_down_rounded, size: 26, color: goldTxt)),
          _pop(
            .95,
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
              decoration: raisedDeco(16),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('$w × ', style: TextStyle(fontSize: 35, fontWeight: FontWeight.w700, height: 1.1, color: txt)),
                _pop(1.5, Text('11', style: TextStyle(fontSize: 35, fontWeight: FontWeight.w700, height: 1.1, color: okTxt))),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _chat() {
    Widget bubble(Widget child, Color c) => Container(constraints: const BoxConstraints(maxWidth: 230), padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9), decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(17)), child: child);
    final now = _c.value * _len, typing = now > .8 && now < 2.05;
    return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Align(alignment: Alignment.centerRight, child: _up(.15, bubble(const Text('I feel tired today', style: TextStyle(fontSize: 15, height: 1.3, fontWeight: FontWeight.w600, color: inkOnGold)), gold))),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: Stack(children: [
          _up(2.05, bubble(Text('No problem. Let’s do 30 minutes, just upper body.', style: TextStyle(fontSize: 15, height: 1.3, color: txt)), panel2)),
          if (typing)
            bubble(
              SizedBox(
                height: 19,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  for (int i = 0; i < 3; i++) Container(width: 7, height: 7, margin: EdgeInsets.only(left: i == 0 ? 0 : 5), decoration: BoxDecoration(color: dim.withValues(alpha: .6 + .4 * math.sin(now * 9 - i * 1.3)), shape: BoxShape.circle)),
                ]),
              ),
              panel2,
            ),
        ]),
      ),
    ]);
  }

  Widget _photo() {
    final lb = widget.unit == 'lb', a = lb ? '180' : '80', b = lb ? '155' : '70', p = _p(0, .5), scan = _p(.45, .95, Curves.easeInOut);
    const ink = TextStyle(fontFamily: 'casual', fontFamilyFallback: ['Figtree'], fontSize: 16, height: 1.65, fontWeight: FontWeight.w600, color: Color(0xFF3A3A3A));
    return Row(children: [
      Expanded(
        child: Opacity(
          opacity: p,
          child: Transform.translate(
            offset: Offset(0, 30 * (1 - p)),
            child: Transform.rotate(
              angle: -.05 - .15 * (1 - p),
              child: Container(
                height: 122,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(color: const Color(0xFFF4EFE2), borderRadius: BorderRadius.circular(8)),
                child: Stack(children: [
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('bench $a x 8', style: ink), Text('bench $a x 8', style: ink), Text('row $b x 10', style: ink)]),
                      ),
                    ),
                  ),
                  if (scan > 0 && scan < 1)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: -34 + 156 * scan,
                      height: 34,
                      child: const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00FFBF3F), Color(0xBFFFBF3F)]))),
                    ),
                ]),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(width: 16),
      Expanded(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (final (i, t) in ['$a ${widget.unit} × 8', '$a ${widget.unit} × 8', '$b ${widget.unit} × 10'].indexed)
            _side(
              1.3 + i * .28,
              SizedBox(
                height: 38,
                child: Row(children: [
                  Icon(Icons.check_rounded, size: 19, color: okTxt),
                  const SizedBox(width: 7),
                  Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(t, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: txt)))),
                ]),
              ),
            ),
        ]),
      ),
    ]);
  }
}

/// A line that draws itself, then fills and ends with a dot.
class _LinePainter extends CustomPainter {
  _LinePainter(this.p, this.fill, this.dot, this.grid, this.color);
  final double p, fill, dot;
  final Color grid, color;
  static const _y = [.82, .70, .74, .53, .58, .36, .40, .08];

  @override
  void paint(Canvas canvas, Size s) {
    final g = Paint()..color = grid;
    for (final y in const [.2, .55, .9]) {
      canvas.drawRect(Rect.fromLTWH(0, s.height * y, s.width, 1), g);
    }
    Offset at(int i) => Offset(6 + (s.width - 14) * i / (_y.length - 1), s.height * (.06 + _y[i] * .88));
    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (int i = 1; i < _y.length; i++) {
      path.lineTo(at(i).dx, at(i).dy);
    }
    if (fill > 0) {
      final f = Path.from(path)
        ..lineTo(at(_y.length - 1).dx, s.height)
        ..lineTo(at(0).dx, s.height)
        ..close();
      canvas.drawPath(f, Paint()..color = color.withValues(alpha: .16 * fill));
    }
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (p > 0) {
      for (final PathMetric m in path.computeMetrics()) {
        canvas.drawPath(m.extractPath(0, m.length * p), pen);
      }
    }
    if (dot > 0) canvas.drawCircle(at(_y.length - 1), 7 * dot, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_LinePainter o) => o.p != p || o.fill != fill || o.dot != dot || o.grid != grid;
}
