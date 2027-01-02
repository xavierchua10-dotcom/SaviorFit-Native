import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'body_model.dart';

/// Where the camera looks: [z] how close, [f] how high (0 feet, 1 head), [yaw] which side, [turn] one slow full turn first.
class BodyLook {
  const BodyLook(this.on, {this.z = 1, this.f = .5, this.yaw = .35, this.turn = false});
  final Set<String> on; // muscles that light up
  final double z, f, yaw;
  final bool turn;

  static const _low = {'Quads', 'Hamstrings', 'Glutes', 'Calves'};
  static const _behind = {'Back', 'Triceps', 'Hamstrings', 'Glutes'};
  static String zoneOf(String muscle) => muscle == 'Abs' ? 'Core' : (muscle == 'Traps' ? 'Back' : muscle);

  /// Picks the view from the muscles of the exercises themselves (never from the workout's name).
  /// [sets] = how much each muscle gets, so the camera goes to the side that is trained most.
  factory BodyLook.of(Map<String, num> sets) {
    final c = <String, num>{};
    for (final e in sets.entries) {
      final z = zoneOf(e.key);
      if (BodyMesh.zoneNames.contains(z) && z != 'none') c[z] = (c[z] ?? 0) + math.max(1, e.value);
    }
    final on = c.keys.toSet();
    if (on.isEmpty) return BodyLook(on);
    final low = on.where(_low.contains).toList(), top = on.where((m) => !_low.contains(m)).toList();
    num sum(Iterable<String> l) => l.fold<num>(0, (a, m) => a + c[m]!);
    if (low.isNotEmpty && top.where((m) => m != 'Core').length > 1) return BodyLook(on, yaw: -.3, turn: true);
    if (low.isNotEmpty && sum(low) >= sum(top)) return BodyLook(on, z: 1.75, f: .285, yaw: .5);
    if (low.isNotEmpty) return BodyLook(on, yaw: -.3, turn: true);
    if (top.contains('Back') && top.contains('Chest')) return BodyLook(on, z: 1.6, f: .74, yaw: -.3, turn: true);
    final bk = sum(top.where(_behind.contains)), fr = sum(top) - bk;
    return bk > fr ? BodyLook(on, z: 1.62, f: .735, yaw: 3.5) : BodyLook(on, z: 1.62, f: .755, yaw: -.45);
  }
}

const bodyAmber = [255.0, 178.0, 41.0];
const bodyTeal = [64.0, 219.0, 194.0];
const _rest = [128.0, 135.0, 150.0];

/// The app's 3D body as a picture that moves by itself: the whole body first, then it glides to the muscles of the day.
/// It only draws while something moves. Drag sideways to spin it.
class BodyStage extends StatefulWidget {
  const BodyStage({super.key, required this.id, this.look = const BodyLook({}), this.lit = bodyAmber, this.x = 0, this.foot = 0, this.fill = .97, this.glide = true, this.reel, this.onStep});
  final Object id; // a new id starts the move again
  final BodyLook look;
  final List<double> lit;
  final double x; // -1 left edge, 0 middle, 1 right edge
  final double foot; // room kept free at the bottom (buttons)
  final double fill;
  final bool glide; // false = stand still on the look
  final List<BodyLook>? reel; // the login page: slow turn on one day, fast spin into the next
  final ValueChanged<int>? onStep;
  @override
  State<BodyStage> createState() => _BodyStageState();
}

class _BodyStageState extends State<BodyStage> with SingleTickerProviderStateMixin {
  final _cam = _Cam();
  final _paint = ValueNotifier<int>(0);
  late final Ticker _ticker = createTicker(_tick);
  BodyMesh? _mesh;
  Duration _last = Duration.zero;
  double _t = 0; // ms since this move began
  double _goal = 0, _v = 0, _off = 0;
  bool _drag = false, _touched = false, _calm = false, _half = false;
  int _step = -1;

  @override
  void initState() {
    super.initState();
    _cam.yaw = widget.look.yaw - .7;
    _begin(first: true);
    BodyMesh.load().then((m) {
      if (!mounted) return;
      setState(() => _mesh = m);
      _wake();
    }).catchError((_) {});
  }

  void _begin({bool first = false}) {
    _t = 0;
    _touched = false;
    _v = 0;
    _step = -1;
    final l = widget.look;
    _goal = l.yaw;
    const turn = math.pi * 2;
    final y = (_cam.yaw + math.pi) % turn - math.pi;
    _cam.yaw = y;
    while (_goal - y > math.pi) {
      _goal -= turn;
    }
    while (_goal - y < -math.pi) {
      _goal += turn;
    }
    _cam.want(l.on, widget.lit);
    if (first) {
      _cam
        ..s = widget.glide ? widget.fill : widget.fill * l.z
        ..y = widget.glide ? .5 : l.f
        ..snap();
      if (!widget.glide) _cam.yaw = _goal;
    }
    _wake();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _calm = MediaQuery.of(context).disableAnimations;
  }

  @override
  void didUpdateWidget(covariant BodyStage old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) {
      _begin();
    } else {
      final r = widget.reel;
      _cam.want(r == null ? widget.look.on : r[math.max(0, _step)].on, widget.lit);
      _wake();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _paint.dispose();
    super.dispose();
  }

  void _wake() {
    if (_mesh == null || _ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  void _tick(Duration el) {
    final gap = _last == Duration.zero ? 1 / 60 : math.min(.25, (el - _last).inMicroseconds / 1e6), dt = math.min(.05, gap);
    if (widget.reel != null) {
      // the slow part is fine at half speed, so a phone that sits on the login page stays cool
      _half = !_half;
      if (_half && !_drag && !_calm && _t % (_hold + _go) < _hold - 60) return;
      _last = el;
      _t += gap * 1000;
      _reel(dt);
      _cam.ease(dt, _calm);
      _paint.value++;
      return;
    }
    _last = el;
    _t += gap * 1000;
    var moving = _t < 800;
    final l = widget.look, c = _cam;
    if (_drag) {
      moving = true;
    } else if (_touched) {
      c.yaw += _v;
      _v *= .94;
      if (_v.abs() < .0006) _v = 0;
      if (_v != 0) moving = true;
    } else if (l.turn && widget.glide && !_calm && _t > 1100 && _t < 6100) {
      final p = (_t - 1100) / 5000;
      c.yaw = _goal + math.pi * 2 * p * p * (3 - 2 * p);
      moving = true;
    } else {
      if (l.turn && _t >= 6100 && c.yaw - _goal > math.pi) c.yaw -= math.pi * 2;
      c.yaw += (_goal - c.yaw) * math.min(1, dt * (_calm ? 60 : 4));
      if ((_goal - c.yaw).abs() > .002 || (l.turn && widget.glide && !_calm && _t < 1200)) moving = true;
    }
    // the whole body first, then glide in
    final near = !widget.glide || _calm || _t > 750;
    final h = c.h, free = math.max(.4, (h - widget.foot) / h), full = widget.fill * free, cut = 1 - free;
    final ts = near ? full * l.z : full, ty = (near ? l.f : .5) - cut / (1.84 * ts);
    final k = _calm || !widget.glide || !c.placed ? 1.0 : math.min(1.0, dt * 3.6);
    c.placed = true;
    c.s += (ts - c.s) * k;
    c.y += (ty - c.y) * k;
    if ((ts - c.s).abs() > .0006 || (ty - c.y).abs() > .0006) moving = true;
    if (c.ease(dt, _calm)) moving = true;
    _paint.value++;
    if (!moving) _ticker.stop();
  }

  static const _hold = 4200.0, _go = 1200.0, _sw = .42;
  void _reel(double dt) {
    final r = widget.reel!, n = (_t / (_hold + _go)).floor(), p = _t - n * (_hold + _go);
    final a = r[n % r.length], b = r[(n + 1) % r.length];
    final q = math.min(1.0, p / _hold), x = math.max(0.0, (p - _hold) / _go), e = x * x * x * (x * (6 * x - 15) + 10), dip = math.sin(math.pi * x);
    var d = b.yaw - a.yaw - 2 * _sw;
    while (d < 4) {
      d += math.pi * 2;
    }
    if (_drag) {
      // the finger turns it
    } else {
      final t = (_off / (math.pi * 2)).round() * math.pi * 2;
      _off += (t - _off) * math.min(1, dt * 2);
    }
    final l = x > .5 ? b : a, za = a.z * (1 + .05 * q);
    _cam
      ..yaw = (_calm ? l.yaw : a.yaw - _sw + 2 * _sw * q + d * e) + _off
      ..s = widget.fill * (_calm ? l.z : (za + (b.z - za) * e) * (1 - dip * .3))
      ..y = _calm ? l.f : a.f + (b.f - a.f) * e;
    final at = (n + (x > .4 ? 1 : 0)) % r.length;
    if (at != _step) {
      final first = _step < 0;
      _step = at;
      _cam.want(r[at].on, widget.lit);
      if (first) _cam.snap();
      widget.onStep?.call(at);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = _mesh;
    if (m == null) return const SizedBox.expand();
    return Semantics(
      label: '3D body, drag to spin it',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) {
          _drag = true;
          _touched = true;
          _v = 0;
          _wake();
        },
        onHorizontalDragUpdate: (d) {
          final dx = d.delta.dx * .012;
          if (widget.reel != null) {
            _off += dx;
          } else {
            _cam.yaw += dx;
          }
          _v = dx * .6 + _v * .4;
          _wake();
        },
        onHorizontalDragEnd: (_) {
          _drag = false;
          _wake();
        },
        onHorizontalDragCancel: () {
          _drag = false;
          _wake();
        },
        child: RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: _StagePainter(m, _cam, widget.x, _paint))),
      ),
    );
  }
}

class _Cam {
  double s = .97, y = .5, yaw = 0, h = 400;
  bool placed = false;
  final cur = [for (int i = 0; i < 12; i++) List<double>.of(_rest)];
  final goal = [for (int i = 0; i < 12; i++) _rest];
  final glow = List<double>.filled(12, 0); // how much each zone is lit, for the line round it

  void want(Set<String> on, List<double> lit) {
    for (int i = 0; i < 12; i++) {
      goal[i] = on.contains(BodyMesh.zoneNames[i]) ? lit : _rest;
    }
  }

  void snap() {
    for (int i = 0; i < 12; i++) {
      cur[i].setAll(0, goal[i]);
      glow[i] = goal[i] == _rest ? 0 : 1;
    }
  }

  bool ease(double dt, bool calm) {
    var moving = false;
    final k = calm ? 1.0 : math.min(1.0, dt * 7);
    for (int i = 0; i < 12; i++) {
      glow[i] += ((goal[i] == _rest ? 0 : 1) - glow[i]) * k;
      for (int j = 0; j < 3; j++) {
        final d = goal[i][j] - cur[i][j];
        if (d.abs() > 1) moving = true;
        cur[i][j] += d * k;
      }
    }
    return moving;
  }
}

/// Light on one point of the body, shared with the Insights body: soft key light from the upper right and a cool edge.
/// The light on the body. Only the points in [use] (the side that faces you) are worked out.
class BodyLight {
  void paint(BodyMesh m, double c, double s, List<List<double>> parts, Uint8List use, Int32List col) {
    final q = Float64List(parts.length * 3), nn = m.nrm, zone = m.zone, n = m.nV;
    for (int i = 0; i < parts.length; i++) {
      q.setAll(i * 3, parts[i]);
    }
    for (int i = 0; i < n; i++) {
      if (use[i] == 0) continue;
      use[i] = 0;
      final x = nn[i * 3], ny = nn[i * 3 + 1], z = nn[i * 3 + 2], nx = x * c + z * s, nz = -x * s + z * c;
      // (.5, .65, .75) made one long
      var a = nx * .4500 + ny * .5850 + nz * .6750;
      if (a < 0) a = 0;
      final e = nz > 0 ? 1 - nz : 1.0;
      final r = e <= 0 ? 0.0 : e * e * math.sqrt(e) * .34; // close to pow 2.5, much cheaper
      final a2 = a * a, a4 = a2 * a2, a8 = a4 * a4;
      final l = .2 + .14 * (ny * .5 + .5) + .78 * a, w = a8 * a8 * a2 * 30;
      final k = zone[i] * 3;
      var cr = (q[k] * l + 140 * r + w).toInt(), cg = (q[k + 1] * l + 158 * r + w).toInt(), cb = (q[k + 2] * l + 191 * r + w).toInt();
      if (cr > 255) cr = 255;
      if (cg > 255) cg = 255;
      if (cb > 255) cb = 255;
      col[i] = (255 << 24) | (cr << 16) | (cg << 8) | cb;
    }
  }
}

class _StagePainter extends CustomPainter {
  _StagePainter(this.m, this.cam, this.x, Listenable repaint) : super(repaint: repaint) {
    sx = Float32List(m.nV);
    sy = Float32List(m.nV);
    zc = Float32List(m.nV);
    col = Int32List(m.nV);
    vis = Int32List(m.nF);
    sorted = Int32List(m.nF);
    tz = Float32List(m.nF);
    pos = Float32List(m.nF * 6);
    cols = Int32List(m.nF * 3);
  }
  final BodyMesh m;
  final _Cam cam;
  final double x;
  late final Float32List sx, sy, zc, tz, pos;
  late final Int32List vis, sorted, cols, col;
  final _counts = Int32List(1025);
  final _light = BodyLight();
  late final _use = Uint8List(m.nV);

  @override
  void paint(Canvas canvas, Size size) {
    final W = size.width, H = size.height;
    if (W <= 0 || H <= 0) return;
    cam.h = H;
    final c = math.cos(cam.yaw), s = math.sin(cam.yaw), k = .92 * cam.s * H, cx = W / 2 + x * W / 2;
    final pp = m.pos, use = _use;
    for (int i = 0; i < m.nV; i++) {
      final px = pp[i * 3], py = pp[i * 3 + 1], pz = pp[i * 3 + 2];
      final wx = px * c + pz * s, wz = -px * s + pz * c, d = 5.2 - wz, p = k * 5.2 / d;
      sx[i] = cx + wx * p;
      sy[i] = H / 2 - (py - cam.y) * p;
      zc[i] = d;
    }
    final f = m.faces;
    var cnt = 0;
    var zmin = 1e9, zmax = -1e9;
    for (int t = 0; t < m.nF; t++) {
      final a = f[t * 3], b = f[t * 3 + 1], d = f[t * 3 + 2];
      if ((sx[b] - sx[a]) * (sy[d] - sy[a]) - (sx[d] - sx[a]) * (sy[b] - sy[a]) >= 0) continue;
      if (sy[a] > H + 20 && sy[b] > H + 20 || sy[a] < -20 && sy[b] < -20) continue;
      final z = zc[a] + zc[b] + zc[d];
      tz[t] = z;
      if (z < zmin) zmin = z;
      if (z > zmax) zmax = z;
      vis[cnt++] = t;
      use[a] = use[b] = use[d] = 1;
    }
    if (cnt == 0) return;
    _light.paint(m, c, s, m.withLines(cam.cur, cam.glow), use, col);
    // far to near with a counting sort
    final scale = 1023 / (zmax - zmin + 1e-6);
    _counts.fillRange(0, 1025, 0);
    for (int i = 0; i < cnt; i++) {
      _counts[((tz[vis[i]] - zmin) * scale).toInt() + 1]++;
    }
    var run = 0;
    for (int q = 1023; q >= 0; q--) {
      final n = _counts[q + 1];
      _counts[q + 1] = run;
      run += n;
    }
    for (int i = 0; i < cnt; i++) {
      final t = vis[i];
      sorted[_counts[((tz[t] - zmin) * scale).toInt() + 1]++] = t;
    }
    var o = 0;
    for (int i = 0; i < cnt; i++) {
      final t = sorted[i] * 3;
      for (int j = 0; j < 3; j++) {
        final v = f[t + j];
        pos[o * 2] = sx[v];
        pos[o * 2 + 1] = sy[v];
        cols[o++] = col[v];
      }
    }
    final verts = ui.Vertices.raw(ui.VertexMode.triangles, Float32List.sublistView(pos, 0, cnt * 6), colors: Int32List.sublistView(cols, 0, cnt * 3));
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawVertices(verts, BlendMode.modulate, Paint()..color = Colors.white);
    canvas.restore();
    verts.dispose();
  }

  @override
  bool shouldRepaint(covariant _StagePainter old) => old.m != m || old.x != x;
}

/// The body in a tile, with the tile colour fading in where words (left) and buttons (bottom) sit.
class BodyFade extends StatelessWidget {
  const BodyFade({super.key, required this.color, this.left = true, this.bottomFrom = 62, this.bottomTo = 128});
  final Color color;
  final bool left;
  final double bottomFrom, bottomTo;
  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: LayoutBuilder(builder: (context, b) {
          final h = math.max(1.0, b.maxHeight), none = color.withValues(alpha: 0);
          return Stack(fit: StackFit.expand, children: [
            if (left) DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [color, none], stops: const [.26, .52]))),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [color, none], stops: [(bottomFrom / h).clamp(0.0, 1.0), (bottomTo / h).clamp(0.0, 1.0)]),
              ),
            ),
          ]);
        }),
      );
}
