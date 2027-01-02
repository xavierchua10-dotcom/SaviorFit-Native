import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'ex_pic.dart';
import 'move_data.dart';
import 'theme.dart';

/// The 3D body doing one exercise over and over. Drag sideways to spin it.
class MoveBody extends StatefulWidget {
  const MoveBody({super.key, required this.name, required this.height});
  final String name;
  final double height;
  static bool has(String name) => MoveBook.names.contains(name);
  @override
  State<MoveBody> createState() => MoveBodyState();
}

class MoveBodyState extends State<MoveBody> with SingleTickerProviderStateMixin {
  final _paint = ValueNotifier<int>(0);
  late final Ticker _ticker = createTicker(_tick);
  final cam = MoveCam();
  MoveClip? _clip;
  MoveMesh? _mesh;
  void Function()? _stop;
  Duration _last = Duration.zero;
  double _clock = 0, _rep = 0, _v = 0;
  bool _drag = false, _touched = false, _calm = false, _failed = false, _skip = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    try {
      final m = await MoveMesh.load(), c = (await MoveBook.load()).clip(widget.name);
      if (!mounted) return;
      if (c == null) return setState(() => _failed = true);
      cam.yaw = c.yaw;
      cam.shapes = List.filled(c.frames, null);
      setState(() {
        _mesh = m;
        _clip = c;
      });
      _stop = MoveWorker.run(c, (i, s) {
        cam.shapes[i] = s;
        if (!mounted) return;
        if (i == 0) setState(() {});
        if (i == c.frames - 1) cam.ready = true;
        if (!_ticker.isActive) _ticker.start();
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _calm = MediaQuery.of(context).disableAnimations;
  }

  @override
  void dispose() {
    _stop?.call();
    _ticker.dispose();
    _paint.dispose();
    super.dispose();
  }

  void _tick(Duration el) {
    // a slow phone draws every second frame, so the rest of the screen stays smooth
    _skip = !_skip;
    if (cam.cost > 9 && _skip && !_drag) return;
    final dt = _last == Duration.zero ? 1 / 60 : math.min(.05, (el - _last).inMicroseconds / 1e6);
    _last = el;
    final c = _clip!;
    _clock += dt;
    if (!_drag) {
      if (_touched) {
        cam.yaw += _v;
        _v *= .94;
        if (_v.abs() < .0005) _v = 0;
      } else {
        cam.yaw += (c.yaw + (_calm ? 0 : math.sin(_clock / 3.2) * .22) - cam.yaw) * math.min(1, dt * 4);
      }
    }
    if (cam.ready && c.frames > 1 && !(_calm && !_touched)) {
      _rep += dt / c.slow;
      cam.t = at(_rep % 3.6);
    }
    _paint.value++;
  }

  static double _ease(double k) => k * k * (3 - 2 * k);

  /// Where in the move it is, [p] seconds into one rep: a short hold, down, a short hold, up, rest.
  static double at(double p) => p < .35 ? 0 : (p < 1.85 ? _ease((p - .35) / 1.5) : (p < 2.1 ? 1 : (p < 3.2 ? 1 - _ease((p - 2.1) / 1.1) : 0)));

  @visibleForTesting
  void freeze(double t, [double? yaw]) {
    _ticker.stop();
    cam.t = t;
    if (yaw != null) cam.yaw = yaw;
    _paint.value++;
  }

  @override
  Widget build(BuildContext context) {
    final c = _clip, m = _mesh;
    if (_failed || c == null || m == null || cam.shapes.isEmpty || cam.shapes[0] == null) {
      // the small picture until the body is ready
      return SizedBox(height: widget.height, child: Center(child: ExPic.isPhoto(widget.name) ? Opacity(opacity: _failed ? 1 : .55, child: ExPic(name: widget.name, size: math.min(150, widget.height), bare: true)) : null));
    }
    return Semantics(
      label: '3D body doing ${widget.name}, drag to spin it',
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (_) {
            _drag = _touched = true;
            _v = 0;
          },
          onHorizontalDragUpdate: (d) {
            final dx = d.delta.dx * .012;
            cam.yaw += dx;
            _v = dx * .6 + _v * .4;
          },
          onHorizontalDragEnd: (_) => _drag = false,
          onHorizontalDragCancel: () => _drag = false,
          child: RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: _MovePainter(m, c, cam, _paint))),
        ),
      ),
    );
  }
}

class MoveCam {
  double yaw = .8, t = 0, cost = 0;
  bool ready = false;
  List<MoveShape?> shapes = const [];
}

/// "Quads, also hamstrings and core"
class MoveMuscles extends StatefulWidget {
  const MoveMuscles({super.key, required this.name});
  final String name;
  @override
  State<MoveMuscles> createState() => _MoveMusclesState();
}

class _MoveMusclesState extends State<MoveMuscles> {
  MoveClip? _c;
  @override
  void initState() {
    super.initState();
    MoveBook.load().then((b) {
      final c = b.clip(widget.name);
      if (mounted) setState(() => _c = c);
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (c == null) return const SizedBox(height: 22);
    final h = [for (final m in c.helpers) m.toLowerCase()];
    final more = h.isEmpty ? '' : ', also ${h.length == 1 ? h[0] : '${h.sublist(0, h.length - 1).join(', ')} and ${h.last}'}';
    return Text.rich(TextSpan(children: [TextSpan(text: c.main.join(', '), style: TextStyle(color: goldTxt, fontWeight: FontWeight.w600)), TextSpan(text: more)]), style: TextStyle(fontSize: 15.5, height: 1.4, color: dim));
  }
}

const _tilt = .1;
const _grey = [127.5, 135.0, 150.0], _lit = [255.0, 178.5, 41.0], _help = [184.0, 153.0, 97.0];

class _MovePainter extends CustomPainter {
  _MovePainter(this.m, this.c, this.cam, Listenable repaint) : super(repaint: repaint) {
    final n = m.nV;
    sx = Float32List(n);
    sy = Float32List(n);
    zc = Float32List(n);
    col = Int32List(n);
    nx = Float32List(n);
    ny = Float32List(n);
    nz = Float32List(n);
    use = Uint8List(n);
    base = Float32List(n * 3);
    for (int i = 0; i < n; i++) {
      var z = m.zone[i];
      if (m.trap[i] == 1 && c.on >> 11 & 1 == 1) z = 11;
      final none = m.zone[i] == 11;
      base.setAll(i * 3, none ? _grey : (c.on >> z & 1 == 1 ? _lit : (c.also >> z & 1 == 1 ? _help : _grey)));
    }
  }
  final MoveMesh m;
  final MoveClip c;
  final MoveCam cam;
  late final Float32List sx, sy, zc, nx, ny, nz, base;
  late final Int32List col;
  late final Uint8List use;
  final gear = _GearSink();
  static const _buckets = 4096;
  final _counts = Int32List(_buckets + 1);
  Int32List _vis = Int32List(0), _sorted = Int32List(0), _cols = Int32List(0);
  Float32List _tz = Float32List(0), _pos = Float32List(0);

  static int shade(double x, double y, double z, double r, double g, double b) {
    var a = x * .4500 + y * .5850 + z * .6750;
    if (a < 0) a = 0;
    final e = z > 0 ? 1 - z : 1.0, rim = e <= 0 ? 0.0 : e * e * math.sqrt(e) * .34;
    final a2 = a * a, a4 = a2 * a2, a8 = a4 * a4, l = .2 + .14 * (y * .5 + .5) + .78 * a, w = a8 * a8 * a2 * 30;
    var cr = (r * l + 140 * rim + w).toInt(), cg = (g * l + 158 * rim + w).toInt(), cb = (b * l + 191 * rim + w).toInt();
    if (cr > 255) cr = 255;
    if (cg > 255) cg = 255;
    if (cb > 255) cb = 255;
    return (255 << 24) | (cr << 16) | (cg << 8) | cb;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final sw = Stopwatch()..start();
    final W = size.width, H = size.height, shapes = cam.shapes;
    if (W <= 0 || H <= 0 || shapes.isEmpty || shapes[0] == null) return;
    // the two saved moments around now, and how far between them
    final last = c.frames - 1, at = cam.t * last, i0 = math.min(at.floor(), math.max(0, last - 1)), q = last == 0 ? 0.0 : at - i0;
    final s0 = shapes[i0] ?? shapes[0]!, s1 = shapes[math.min(last, i0 + 1)] ?? s0;
    final co = math.cos(cam.yaw), si = math.sin(cam.yaw), ce = math.cos(_tilt), se = math.sin(_tilt);
    final k = .9 * math.min(2 / c.h, 2 * (W / H) / c.w) * H / 2 * 5.2, hx = W / 2, hy = H / 2;
    final p0 = s0.pos, p1 = s1.pos, n = m.nV;
    for (int i = 0; i < n; i++) {
      final j = i * 3;
      final x = p0[j] + (p1[j] - p0[j]) * q - c.cx, y = p0[j + 1] + (p1[j + 1] - p0[j + 1]) * q - c.cy, z = p0[j + 2] + (p1[j + 2] - p0[j + 2]) * q - c.cz;
      final wx = x * co + z * si, z1 = -x * si + z * co, wy = y * ce - z1 * se, d = 5.2 - (y * se + z1 * ce), f = k / d;
      sx[i] = hx + wx * f;
      sy[i] = hy - wy * f;
      zc[i] = d;
    }
    final gr = gear..clear();
    gr.look(co, si, ce, se, k, hx, hy, c.cx, c.cy, c.cz);
    for (final g in c.gear) {
      gr.add(g, i0, q);
    }
    final f = m.faces, nF = m.nF, total = nF + gr.nT;
    if (_vis.length < total) {
      _vis = Int32List(total + 2000);
      _sorted = Int32List(total + 2000);
      _tz = Float32List(total + 2000);
      _pos = Float32List((total + 2000) * 6);
      _cols = Int32List((total + 2000) * 3);
    }
    final vis = _vis, tz = _tz;
    var cnt = 0, zmin = 1e9, zmax = -1e9;
    for (int t = 0; t < nF; t++) {
      final a = f[t * 3], b = f[t * 3 + 1], d = f[t * 3 + 2];
      if ((sx[b] - sx[a]) * (sy[d] - sy[a]) - (sx[d] - sx[a]) * (sy[b] - sy[a]) >= 0) continue;
      final z = zc[a] + zc[b] + zc[d];
      tz[t] = z;
      if (z < zmin) zmin = z;
      if (z > zmax) zmax = z;
      vis[cnt++] = t;
      use[a] = use[b] = use[d] = 1;
    }
    for (int t = 0; t < gr.nT; t++) {
      final z = gr.tz[t];
      tz[nF + t] = z;
      if (z < zmin) zmin = z;
      if (z > zmax) zmax = z;
      vis[cnt++] = nF + t;
    }
    if (cnt == 0) return;
    // the light, only on the side that faces you
    final n0 = s0.nrm, n1 = s1.nrm;
    for (int i = 0; i < n; i++) {
      if (use[i] == 0) continue;
      use[i] = 0;
      final j = i * 3;
      var x = n0[j] + (n1[j] - n0[j]) * q, y = n0[j + 1] + (n1[j + 1] - n0[j + 1]) * q, z = n0[j + 2] + (n1[j + 2] - n0[j + 2]) * q;
      final l2 = x * x + y * y + z * z, l = l2 > 0 ? 1 / math.sqrt(l2) : 0.0;
      x *= l;
      y *= l;
      z *= l;
      final wx = x * co + z * si, z1 = -x * si + z * co;
      col[i] = shade(wx, y, z1, base[j], base[j + 1], base[j + 2]);
    }
    // far to near with a counting sort
    final scale = (_buckets - 1) / (zmax - zmin + 1e-6), ct = _counts;
    ct.fillRange(0, _buckets + 1, 0);
    for (int i = 0; i < cnt; i++) {
      ct[((tz[vis[i]] - zmin) * scale).toInt() + 1]++;
    }
    var run = 0;
    for (int b = _buckets - 1; b >= 0; b--) {
      final v = ct[b + 1];
      ct[b + 1] = run;
      run += v;
    }
    final sorted = _sorted;
    for (int i = 0; i < cnt; i++) {
      final t = vis[i];
      sorted[ct[((tz[t] - zmin) * scale).toInt() + 1]++] = t;
    }
    final pos = _pos, cols = _cols;
    var o = 0;
    for (int i = 0; i < cnt; i++) {
      final t = sorted[i];
      if (t < nF) {
        for (int j = 0; j < 3; j++) {
          final v = f[t * 3 + j];
          pos[o * 2] = sx[v];
          pos[o * 2 + 1] = sy[v];
          cols[o++] = col[v];
        }
      } else {
        final g = (t - nF) * 3;
        for (int j = 0; j < 3; j++) {
          pos[o * 2] = gr.x[g + j];
          pos[o * 2 + 1] = gr.y[g + j];
          cols[o++] = gr.c[g + j];
        }
      }
    }
    final verts = ui.Vertices.raw(ui.VertexMode.triangles, Float32List.sublistView(pos, 0, cnt * 6), colors: Int32List.sublistView(cols, 0, cnt * 3));
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawVertices(verts, BlendMode.modulate, Paint()..color = Colors.white);
    canvas.restore();
    verts.dispose();
    final ms = sw.elapsedMicroseconds / 1000;
    cam.cost = cam.cost == 0 ? ms : cam.cost * .9 + ms * .1;
  }

  @override
  bool shouldRepaint(covariant _MovePainter old) => old.m != m || old.c != c;
}

/// Turns bars, plates, benches and balls into small triangles. They are small so they sort well against the body.
class _GearSink {
  int nT = 0;
  Float32List x = Float32List(9000), y = Float32List(9000), tz = Float32List(3000);
  Int32List c = Int32List(9000);
  double _co = 1, _si = 0, _ce = 1, _se = 0, _k = 1, _hx = 0, _hy = 0, _cx = 0, _cy = 0, _cz = 0;
  double _r = 0, _g = 0, _b = 0;
  double _near = 0; // parts that lie right on top of another part go a hair closer
  final _v = Float64List(10);

  void clear() => nT = 0;
  void look(double co, double si, double ce, double se, double k, double hx, double hy, double cx, double cy, double cz) {
    _co = co;
    _si = si;
    _ce = ce;
    _se = se;
    _k = k;
    _hx = hx;
    _hy = hy;
    _cx = cx;
    _cy = cy;
    _cz = cz;
  }

  // one grid: point (i, j) -> place and direction of the light
  final _gx = Float64List(4096), _gy = Float64List(4096), _gz = Float64List(4096);
  final _gc = Int32List(4096);
  void _put(int i, double px, double py, double pz, double nx, double ny, double nz) {
    final x0 = px - _cx, y0 = py - _cy, z0 = pz - _cz, wx = x0 * _co + z0 * _si, z1 = -x0 * _si + z0 * _co, d = 5.2 - (y0 * _se + z1 * _ce), f = _k / d;
    _gx[i] = _hx + wx * f;
    _gy[i] = _hy - (y0 * _ce - z1 * _se) * f;
    _gz[i] = d;
    _gc[i] = _MovePainter.shade(nx * _co + nz * _si, ny, -nx * _si + nz * _co, _r, _g, _b);
  }

  void _tri(int a, int b, int d) {
    if ((_gx[b] - _gx[a]) * (_gy[d] - _gy[a]) - (_gx[d] - _gx[a]) * (_gy[b] - _gy[a]) >= 0) return;
    if (nT * 3 + 3 > x.length) {
      x = Float32List(x.length * 2)..setAll(0, x);
      y = Float32List(y.length * 2)..setAll(0, y);
      c = Int32List(c.length * 2)..setAll(0, c);
      tz = Float32List(tz.length * 2)..setAll(0, tz);
    }
    final o = nT * 3;
    x[o] = _gx[a];
    x[o + 1] = _gx[b];
    x[o + 2] = _gx[d];
    y[o] = _gy[a];
    y[o + 1] = _gy[b];
    y[o + 2] = _gy[d];
    c[o] = _gc[a];
    c[o + 1] = _gc[b];
    c[o + 2] = _gc[d];
    tz[nT++] = _gz[a] + _gz[b] + _gz[d] - _near;
  }

  void _grid(int w, int h) {
    for (int j = 0; j < h; j++) {
      for (int i = 0; i < w; i++) {
        final a = j * (w + 1) + i, b = a + 1, d = a + w + 1, e = d + 1;
        _tri(a, b, e);
        _tri(a, e, d);
      }
    }
  }

  void add(MoveGear g, int i0, double q) {
    _r = g.r.toDouble();
    _g = g.g.toDouble();
    _b = g.b.toDouble();
    final v = _v, n = g.nv;
    if (g.frames == 1) {
      for (int i = 0; i < n; i++) {
        v[i] = g.v[i];
      }
    } else {
      final a = i0 * n, b = math.min(g.frames - 1, i0 + 1) * n;
      for (int i = 0; i < n; i++) {
        v[i] = g.v[a + i] + (g.v[b + i] - g.v[a + i]) * q;
      }
    }
    final thin = math.min(v[3], math.min(v[4], v[5]));
    _near = g.type == 4 ? .09 : (g.type == 3 && thin < .006 ? .03 : (g.type < 3 && v[6] > .03 && v[6] < .06 ? .03 : 0));
    if (g.type < 3) {
      _rod(g.type == 1 ? 8 : (v[6] > .03 ? 24 : (v[6] < .006 ? 5 : 10)));
    } else if (g.type == 3) {
      _box();
    } else {
      _ball();
    }
  }

  void _rod(int sides) {
    final v = _v, r = v[6];
    var ax = v[3] - v[0], ay = v[4] - v[1], az = v[5] - v[2];
    final len = math.sqrt(ax * ax + ay * ay + az * az);
    if (len < 1e-5) return;
    ax /= len;
    ay /= len;
    az /= len;
    // two directions across the rod
    final up = ay.abs() < .9;
    var bx = up ? -az : 0.0, by = up ? 0.0 : az, bz = up ? ax : -ay;
    final bl = math.sqrt(bx * bx + by * by + bz * bz);
    bx /= bl;
    by /= bl;
    bz /= bl;
    final dx = ay * bz - az * by, dy = az * bx - ax * bz, dz = ax * by - ay * bx;
    final seg = (len / (r < .03 ? .03 : .06)).ceil().clamp(1, 46);
    for (int j = 0; j <= seg; j++) {
      final t = len * j / seg, px = v[0] + ax * t, py = v[1] + ay * t, pz = v[2] + az * t;
      for (int i = 0; i <= sides; i++) {
        final w = i / sides * 2 * math.pi, cw = math.cos(w), sw = math.sin(w), nx = bx * cw + dx * sw, ny = by * cw + dy * sw, nz = bz * cw + dz * sw;
        _put(j * (sides + 1) + i, px + nx * r, py + ny * r, pz + nz * r, nx, ny, nz);
      }
    }
    _grid(sides, seg);
    if (r < .006) return;
    // the two ends
    final rings = r > .05 ? 4 : 1;
    for (int e = 0; e < 2; e++) {
      final s = e == 0 ? -1.0 : 1.0, px = v[e * 3], py = v[e * 3 + 1], pz = v[e * 3 + 2];
      for (int j = 0; j <= rings; j++) {
        final rr = r * (e == 0 ? j : rings - j) / rings;
        for (int i = 0; i <= sides; i++) {
          final w = i / sides * 2 * math.pi, cw = math.cos(w) * rr, sw = math.sin(w) * rr;
          _put(j * (sides + 1) + i, px + bx * cw + dx * sw, py + by * cw + dy * sw, pz + bz * cw + dz * sw, ax * s, ay * s, az * s);
        }
      }
      _grid(sides, rings);
    }
  }

  void _box() {
    final v = _v;
    var qx = v[6], qy = v[7], qz = v[8], qw = v[9];
    final l = math.sqrt(qx * qx + qy * qy + qz * qz + qw * qw);
    qx /= l;
    qy /= l;
    qz /= l;
    qw /= l;
    // the three directions of the box
    final m = [
      1 - 2 * (qy * qy + qz * qz), 2 * (qx * qy + qw * qz), 2 * (qx * qz - qw * qy), //
      2 * (qx * qy - qw * qz), 1 - 2 * (qx * qx + qz * qz), 2 * (qy * qz + qw * qx),
      2 * (qx * qz + qw * qy), 2 * (qy * qz - qw * qx), 1 - 2 * (qx * qx + qy * qy),
    ];
    for (int d = 0; d < 3; d++) {
      final e = (d + 1) % 3, f = (d + 2) % 3, se = v[3 + e], sf = v[3 + f], h = v[3 + d] / 2;
      final ne = (se / .06).ceil().clamp(1, 24), nf = (sf / .06).ceil().clamp(1, 24);
      for (final s in const [-1.0, 1.0]) {
        final nx = m[d * 3] * s, ny = m[d * 3 + 1] * s, nz = m[d * 3 + 2] * s;
        for (int j = 0; j <= nf; j++) {
          for (int i = 0; i <= ne; i++) {
            final a = (i / ne - .5) * se * s, b = (j / nf - .5) * sf; // turned over on the other side, so it faces out
            _put(j * (ne + 1) + i, v[0] + m[e * 3] * a + m[f * 3] * b + nx * h, v[1] + m[e * 3 + 1] * a + m[f * 3 + 1] * b + ny * h, v[2] + m[e * 3 + 2] * a + m[f * 3 + 2] * b + nz * h, nx, ny, nz);
          }
        }
        _grid(ne, nf);
      }
    }
  }

  void _ball() {
    final v = _v, r = v[3];
    const n = 24, h = 14;
    for (int j = 0; j <= h; j++) {
      final b = j / h * math.pi, sb = math.sin(b), cb = math.cos(b);
      for (int i = 0; i <= n; i++) {
        final a = -i / n * 2 * math.pi, x = sb * math.cos(a), z = sb * math.sin(a);
        _put(j * (n + 1) + i, v[0] + x * r, v[1] + cb * r, v[2] + z * r, x, cb, z);
      }
    }
    _grid(n, h);
  }
}
