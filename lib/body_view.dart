import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'widgets.dart';
import 'package:flutter/scheduler.dart';

import 'body_model.dart';
import 'models.dart';
import 'muscle_volume.dart';
import 'theme.dart';

const _colOff = [209.0, 209.0, 214.0];
const _colBuild = [245.0, 176.0, 33.0];
const _colGood = [71.0, 199.0, 115.0];
const _colOver = [230.0, 71.0, 64.0];
const _colNone = [204.0, 204.0, 209.0];

List<double> _stCol(String st) => st == 'over' ? _colOver : (st == 'good' ? _colGood : (st == 'build' ? _colBuild : _colOff));
Color _stColor(String st) {
  final c = _stCol(st);
  return Color.fromARGB(255, c[0].round(), c[1].round(), c[2].round());
}

class _Dot {
  _Dot(this.key);
  final String key;
  double x = 0, y = 0, op = 0;
  bool vis = false;
}

/// Mutable camera + interaction state. The painter reads it every frame.
class _View {
  double yaw = 0, vyaw = 0, zoom = 1, tzoom = 1, ty = .5;
  bool tyAuto = true;
  double? yawGoal;
  String? sel;
  double w = 1, h = 1;
  double bot = _bot; // room kept free under the figure
  // the figure stands right of the words; zoomed in it moves to the middle
  double get ox => w * .165 * (1 - ((zoom - 1) / .35).clamp(0.0, 1.0));
  double get edge => zoom > 1.02 ? _gutter : 8;
  final dots = <_Dot>[for (final k in mgOrder) _Dot(k)];
  // filled by the painter, used to find the muscle under a tap
  Float32List sx = Float32List(0), sy = Float32List(0);
  Int32List order = Int32List(0);
  int visCount = 0;
  BodyMesh? mesh;
}

const _top = 12.0, _bot = 30.0, _gutter = 42.0;

class BodyView extends StatefulWidget {
  BodyView({super.key, required this.data, this.footer, this.expand = false, this.onDotTap});
  final VoidCallback? onDotTap;
  final UserData data;
  final Widget? footer; // sits inside the card at the bottom (the cardio strip)
  final bool expand;
  @override
  State<BodyView> createState() => _BodyViewState();
}

class _BodyViewState extends State<BodyView> with SingleTickerProviderStateMixin {
  final _v = _View();
  final _repaint = ValueNotifier<int>(0);
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  BodyMesh? _mesh;
  bool _failed = false;
  double _zoom0 = 1, _dist = 0;
  int _lastTap = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    BodyMesh.load().then((m) {
      if (!mounted) return;
      _v.mesh = m;
      setState(() => _mesh = m);
      _wake();
    }).catchError((_) {
      if (mounted) setState(() => _failed = true);
    });
  }

  @override
  void didUpdateWidget(BodyView old) {
    super.didUpdateWidget(old);
    _wake();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _repaint.dispose();
    super.dispose();
  }

  void _wake() {
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  bool _dragging = false;

  void _tick(Duration el) {
    final dt = _last == Duration.zero ? 1 / 60 : math.min(.05, (el - _last).inMicroseconds / 1e6);
    _last = el;
    final v = _v;
    var moving = false;
    if (_dragging) {
      moving = true;
    } else if (v.vyaw != 0) {
      v.yaw += v.vyaw;
      v.vyaw *= .94;
      if (v.vyaw.abs() < .0004) v.vyaw = 0;
      moving = true;
    }
    if ((v.tzoom - v.zoom).abs() > .0008) {
      v.zoom += (v.tzoom - v.zoom) * math.min(1, dt * 12);
      moving = true;
    } else if (v.zoom != v.tzoom) {
      v.zoom = v.tzoom;
      moving = true;
    }
    if (v.tyAuto) v.ty = .5 + .16 * (v.zoom - 1);
    if (v.yawGoal != null) {
      v.yaw += (v.yawGoal! - v.yaw) * math.min(1, dt * 8);
      if ((v.yawGoal! - v.yaw).abs() < .002) {
        v.yaw = v.yawGoal!;
        v.yawGoal = null;
      }
      moving = true;
    }
    final lo = .5 - .5 * (1 - 1 / v.zoom) - .04, hi = .5 + .5 * (1 - 1 / v.zoom) + .04;
    v.ty = v.ty.clamp(lo, hi).toDouble();
    _repaint.value++;
    if (!moving) _ticker.stop();
  }

  void _reset() {
    final v = _v;
    v.tzoom = 1;
    v.ty = .5;
    v.tyAuto = true;
    v.vyaw = 0;
    v.yawGoal = (v.yaw / (math.pi * 2)).round() * math.pi * 2;
    v.sel = null;
    _wake();
  }

  void _tap(Offset p) {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastTap < 380) {
      _lastTap = 0;
      _reset();
      return;
    }
    _lastTap = now;
    final v = _v;
    String? hit;
    var best = 24.0;
    for (final d in v.dots) {
      if (!d.vis || d.op <= .5) continue;
      final dd = math.sqrt((d.x - p.dx) * (d.x - p.dx) + (d.y - p.dy) * (d.y - p.dy));
      if (dd < best) {
        best = dd;
        hit = d.key;
      }
    }
    if (hit != null) widget.onDotTap?.call();
    if (hit == null && v.mesh != null) {
      final m = v.mesh!;
      for (int i = v.visCount - 1; i >= 0; i--) {
        final t = v.order[i];
        final a = m.faces[t * 3], b = m.faces[t * 3 + 1], c = m.faces[t * 3 + 2];
        final ax = v.sx[a], ay = v.sy[a], bx = v.sx[b], by = v.sy[b], cx = v.sx[c], cy = v.sy[c];
        final d1 = (p.dx - bx) * (ay - by) - (ax - bx) * (p.dy - by);
        final d2 = (p.dx - cx) * (by - cy) - (bx - cx) * (p.dy - cy);
        final d3 = (p.dx - ax) * (cy - ay) - (cx - ax) * (p.dy - ay);
        final neg = d1 < 0 || d2 < 0 || d3 < 0, pos = d1 > 0 || d2 > 0 || d3 > 0;
        if (!(neg && pos)) {
          final name = BodyMesh.zoneNames[m.tzone[t]];
          if (_shown.contains(name)) hit = name;
          break;
        }
      }
    }
    v.sel = (hit != null && v.sel != hit) ? hit : null;
    _wake();
  }

  Set<String> _shown = {}; // muscles that are tracked

  void _bannerSheet(Map<String, MgStat> stats) {
    final list = stats.values.toList();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * .8),
          child: ListView(shrinkWrap: true, padding: EdgeInsets.fromLTRB(18, 18, 18, 18), children: [
            Text('THIS WEEK BY MUSCLE', style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w600)),
            SizedBox(height: 10),
            for (final st in list)
              Padding(
                padding: EdgeInsets.symmetric(vertical: 7),
                child: Row(children: [
                  Container(width: 10, height: 10, decoration: BoxDecoration(color: _stColor(st.sets > st.cap ? 'over' : (st.sets == 0 ? 'off' : (st.sets < st.floor ? 'build' : 'good'))), shape: BoxShape.circle)),
                  SizedBox(width: 10),
                  Expanded(child: Text(st.key, style: TextStyle(fontWeight: FontWeight.w600))),
                  Text('${st.sets} / ${st.cap} sets', style: TextStyle(fontFamily: 'JBMono', fontSize: 12.5, color: dim)),
                ]),
              ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // muscles switched off in Custom mode are left out everywhere, like the web app
    final stats = {for (final e in weeklyMuscleVolume(widget.data).entries) if (e.value.on) e.key: e.value};
    _shown = stats.keys.toSet();
    if (!_shown.contains(_v.sel)) _v.sel = null;
    final height = math.min(MediaQuery.of(context).size.height * .62, 560.0);
    final hasFooter = widget.footer != null;
    // the colour key and cardio strip must not cover the feet
    _v.bot = hasFooter ? 92 : _bot;
    return Container(
      height: widget.expand ? null : height,
      constraints: widget.expand ? BoxConstraints(minHeight: 380) : null,
      child: ClipRect(
        child: _failed
            ? Center(child: Text('Model failed to load', style: TextStyle(color: dim)))
            : _mesh == null
                ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [CircularProgressIndicator(color: gold, strokeWidth: 3), SizedBox(height: 12), Text('Loading model…', style: TextStyle(color: dim, fontSize: 12))]))
                : Stack(children: [
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onScaleStart: (d) {
                          _dragging = true;
                          _dist = 0;
                          _zoom0 = _v.tzoom;
                          _v.vyaw = 0;
                          _v.yawGoal = null;
                          _wake();
                        },
                        onScaleUpdate: (d) {
                          final v = _v;
                          if (d.pointerCount >= 2) {
                            v.tzoom = (_zoom0 * d.scale).clamp(1.0, 2.0).toDouble();
                          } else {
                            _dist += d.focalPointDelta.distance;
                            if (_dist > 7) {
                              final dx = d.focalPointDelta.dx, dy = d.focalPointDelta.dy;
                              v.yaw += dx * .012;
                              v.vyaw = dx * .012 * .6 + v.vyaw * .4;
                              if (v.tzoom > 1.02) {
                                v.tyAuto = false;
                                v.ty += dy * .0012 / v.tzoom;
                              }
                            }
                          }
                          _wake();
                        },
                        onScaleEnd: (d) {
                          _dragging = false;
                          _wake();
                        },
                        onTapUp: (d) => _tap(d.localPosition),
                        child: CustomPaint(size: Size.infinite, painter: _BodyPainter(_v, _mesh!, stats, _repaint)),
                      ),
                    ),
                    Positioned(
                      left: 20,
                      top: 6,
                      bottom: hasFooter ? 92 : 10,
                      width: math.max(130.0, MediaQuery.of(context).size.width * .36),
                      child: ValueListenableBuilder<int>(
                        valueListenable: _repaint,
                        child: LayoutBuilder(builder: (context, box) => FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.topLeft, child: SizedBox(width: box.maxWidth, child: _SideWords(stats: stats, onTap: () => _bannerSheet(stats))))),
                        builder: (context, _, child) {
                          final away = _v.sel != null || _v.tzoom > 1.02;
                          return IgnorePointer(ignoring: away, child: AnimatedOpacity(opacity: away ? 0 : 1, duration: Duration(milliseconds: 180), child: child));
                        },
                      ),
                    ),
                    Positioned(
                      right: 20,
                      bottom: hasFooter ? 98 : 20,
                      child: ValueListenableBuilder<int>(
                        valueListenable: _repaint,
                        builder: (context, _, __) {
                          final zoomed = _v.tzoom > 1.02 || _v.zoom > 1.02;
                          return IgnorePointer(
                            ignoring: !zoomed,
                            child: AnimatedOpacity(
                              opacity: zoomed ? 1 : 0,
                              duration: Duration(milliseconds: 200),
                              child: PressFx(child: GestureDetector(
                                onTap: _reset,
                                child: Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(color: Color(0xD1141A1E), shape: BoxShape.circle, border: Border.all(color: line)),
                                  child: Icon(Icons.refresh_rounded, size: 18, color: gold),
                                ),
                              )),
                            ),
                          );
                        },
                      ),
                    ),
                    if (hasFooter) Positioned(left: 20, right: 20, bottom: 0, child: widget.footer!),
                  ]),
      ),
    );
  }
}

/// Left of the body: how many muscles still need work, and what the colours mean. Tap the number for the full list.
class _SideWords extends StatelessWidget {
  _SideWords({required this.stats, required this.onTap});
  final Map<String, MgStat> stats;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final over = <String>[], under = <String>[];
    var zero = 0;
    for (final s in stats.values) {
      if (s.sets > s.cap) {
        over.add(s.key);
      } else if (s.sets < s.floor) {
        under.add(s.key);
        if (s.sets == 0) zero++;
      }
    }
    final list = over.isNotEmpty ? over : under;
    final n = list.length;
    final m = n == 1 ? 'muscle' : 'muscles';
    final words = over.isNotEmpty
        ? '$m past the weekly cap'
        : under.isNotEmpty
            ? (zero == under.length ? '$m not trained this week' : '$m still ${n == 1 ? 'needs' : 'need'} work this week')
            : 'Every muscle is in range this week';
    Widget item(String t, String st) => Padding(
          padding: EdgeInsets.only(top: 11),
          child: Row(children: [
            Container(width: 13, height: 13, decoration: BoxDecoration(color: _stColor(st), shape: BoxShape.circle, border: Pal.light ? Border.all(color: Color(0x33000000)) : null)),
            SizedBox(width: 10),
            Flexible(child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: txt))),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      PressFx(child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (n > 0) Text('$n', style: disp(80, h: 1.1)) else Padding(padding: EdgeInsets.only(bottom: 6), child: Icon(Icons.check_rounded, size: 64, color: ok)),
          Text(words, style: TextStyle(fontSize: 16, height: 1.35, color: txt)),
          if (n > 0 && n <= 2) Padding(padding: EdgeInsets.only(top: 4), child: Text(list.join(' and '), style: TextStyle(fontSize: 14, color: dim))),
          Padding(padding: EdgeInsets.only(top: 6), child: Text('See all  \u203a', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Pal.light ? Color(0xFF9A6700) : gold))),
        ]),
      )),
      SizedBox(height: 14),
      IgnorePointer(child: Column(children: [item('On target', 'good'), item('Building', 'build'), item('Untrained', 'off'), item('Over cap', 'over')])),
    ]);
  }
}

class _BodyPainter extends CustomPainter {
  _BodyPainter(this.v, this.m, this.stats, Listenable repaint) : super(repaint: repaint) {
    sx = Float32List(m.nV);
    sy = Float32List(m.nV);
    zc = Float32List(m.nV);
    light = Float32List(m.nV);
    vis = Int32List(m.nF);
    sorted = Int32List(m.nF);
    tz = Float32List(m.nF);
    pos = Float32List(m.nF * 6);
    cols = Int32List(m.nF * 3);
  }
  final _View v;
  final BodyMesh m;
  final Map<String, MgStat> stats;
  late final Float32List sx, sy, zc, light, tz, pos;
  late final Int32List vis, sorted, cols;
  final _counts = Int32List(1025);

  static const _kx = 0.3841, _ky = 0.5121, _kz = 0.7682; // key light
  static const _rx = -0.6667, _ry = 0.3333, _rz = -0.6667; // rim light

  @override
  void paint(Canvas canvas, Size size) {
    final W = size.width, H = size.height;
    v.w = W;
    v.h = H;
    final tanH = math.tan(11 * math.pi / 180);
    final dist = (0.55 / tanH) * (H / math.max(80.0, H - _top - v.bot)) / v.zoom;
    final c = math.cos(v.yaw), s = math.sin(v.yaw);
    final shift = (_top - v.bot) / H, aspect = W / H, ty = v.ty, ox = v.ox;
    _paintFloor(canvas, W, H, tanH, dist, shift, aspect, ox);
    final pp = m.pos, nn = m.nrm;
    for (int i = 0; i < m.nV; i++) {
      final x = pp[i * 3], y = pp[i * 3 + 1], z = pp[i * 3 + 2];
      final wx = x * c + z * s, wz = -x * s + z * c;
      final zcv = dist - wz;
      final inv = 1 / (zcv * tanH);
      sx[i] = (wx * inv / aspect * .5 + .5) * W + ox;
      sy[i] = (1 - (((y - ty) * inv - shift) * .5 + .5)) * H;
      zc[i] = zcv;
      final nx = nn[i * 3] * c + nn[i * 3 + 2] * s, ny = nn[i * 3 + 1], nz = -nn[i * 3] * s + nn[i * 3 + 2] * c;
      final kd = nx * _kx + ny * _ky + nz * _kz, rd = nx * _rx + ny * _ry + nz * _rz;
      var l = .36 + (.5 + .5 * ny) * .26 + (kd > 0 ? kd * .55 : 0) + (rd > 0 ? rd * .22 : 0);
      if (l > 1.12) l = 1.12;
      light[i] = l;
    }

    // visible (front-facing) triangles, sorted far -> near with a counting sort
    final f = m.faces;
    var cnt = 0;
    var zmin = 1e9, zmax = -1e9;
    for (int t = 0; t < m.nF; t++) {
      final a = f[t * 3], b = f[t * 3 + 1], d = f[t * 3 + 2];
      final area = (sx[b] - sx[a]) * (sy[d] - sy[a]) - (sx[d] - sx[a]) * (sy[b] - sy[a]);
      if (area >= 0) continue;
      final z = zc[a] + zc[b] + zc[d];
      tz[t] = z;
      if (z < zmin) zmin = z;
      if (z > zmax) zmax = z;
      vis[cnt++] = t;
    }
    final scale = 1023 / (zmax - zmin + 1e-6);
    _counts.fillRange(0, 1025, 0);
    for (int i = 0; i < cnt; i++) {
      _counts[((tz[vis[i]] - zmin) * scale).toInt() + 1]++;
    }
    // far (big bucket) is painted first: start offsets count buckets from the far end
    var run = 0;
    for (int k = 1023; k >= 0; k--) {
      final n = _counts[k + 1];
      _counts[k + 1] = run;
      run += n;
    }
    for (int i = 0; i < cnt; i++) {
      final t = vis[i];
      final k = ((tz[t] - zmin) * scale).toInt() + 1;
      sorted[_counts[k]++] = t;
    }

    // zone colours (dimmed when one muscle is selected)
    final zr = List<double>.filled(12, 0), zg = List<double>.filled(12, 0), zb = List<double>.filled(12, 0);
    for (int z = 0; z < 12; z++) {
      final name = BodyMesh.zoneNames[z];
      final st = stats[name];
      final col = st != null ? _stCol(st.st) : (z == 11 ? _colNone : _colOff);
      final f2 = (v.sel != null && name != v.sel) ? .28 : 1.0;
      zr[z] = col[0] * f2;
      zg[z] = col[1] * f2;
      zb[z] = col[2] * f2;
    }
    var o = 0;
    for (int i = 0; i < cnt; i++) {
      final t = sorted[i];
      final z = m.tzone[t];
      final k = m.tmix[t] == 1 ? .7 : 1.0;
      final br = zr[z] * k, bg = zg[z] * k, bb = zb[z] * k;
      for (int j = 0; j < 3; j++) {
        final vi = f[t * 3 + j];
        final l = light[vi];
        pos[o * 2] = sx[vi];
        pos[o * 2 + 1] = sy[vi];
        final r = (br * l).clamp(0, 255).toInt(), g = (bg * l).clamp(0, 255).toInt(), b = (bb * l).clamp(0, 255).toInt();
        cols[o] = (255 << 24) | (r << 16) | (g << 8) | b;
        o++;
      }
    }
    v.sx = sx;
    v.sy = sy;
    v.order = sorted;
    v.visCount = cnt;
    if (cnt > 0) {
      final verts = ui.Vertices.raw(ui.VertexMode.triangles, Float32List.sublistView(pos, 0, cnt * 6), colors: Int32List.sublistView(cols, 0, cnt * 3));
      canvas.drawVertices(verts, BlendMode.modulate, Paint()..color = Colors.white);
      verts.dispose();
    }

    _paintDots(canvas, size, c, s, tanH, dist, shift, aspect);
    _paintZoom(canvas, size);
  }

  /// A soft light behind the body and its shadow on the floor.
  void _paintFloor(Canvas canvas, double W, double H, double tanH, double dist, double shift, double aspect, double ox) {
    final inv = 1 / (dist * tanH);
    double yAt(double wy) => (1 - (((wy - v.ty) * inv - shift) * .5 + .5)) * H;
    final cx = W / 2 + ox, foot = yAt(0), tall = foot - yAt(1);
    void spot(double y, double rx, double ry, List<Color> c) {
      final r = Rect.fromCircle(center: Offset.zero, radius: rx);
      canvas.save();
      canvas.translate(cx, y);
      canvas.scale(1, ry / rx);
      canvas.drawCircle(Offset.zero, rx, Paint()..shader = RadialGradient(colors: c).createShader(r));
      canvas.restore();
    }

    spot(yAt(.58), tall * .42, tall * .58, Pal.light ? [Color(0xCCFFFFFF), Color(0x00FFFFFF)] : [Color(0x528098B8), Color(0x008098B8)]);
    spot(foot, tall * .27, tall * .034, [Colors.black.withValues(alpha: Pal.light ? .28 : .70), Colors.black.withValues(alpha: 0)]);
  }

  void _paintDots(Canvas canvas, Size size, double c, double s, double tanH, double dist, double shift, double aspect) {
    final W = size.width, H = size.height;
    _Dot? selDot;
    for (final d in v.dots) {
      final st = stats[d.key];
      final list = m.anchors[d.key];
      if (st == null || list == null) {
        d.vis = false;
        continue;
      }
      List<double>? best;
      var bestDir = -2.0;
      for (final a in list) {
        final nx = a[3] * c + a[5] * s, nz = -a[3] * s + a[5] * c, ny = a[4];
        final dir = nz / math.max(.0001, math.sqrt(nx * nx + ny * ny + nz * nz));
        if (dir > bestDir) {
          bestDir = dir;
          best = a;
        }
      }
      final a = best!;
      final wx = a[0] * c + a[2] * s, wz = -a[0] * s + a[2] * c;
      final inv = 1 / ((dist - wz) * tanH);
      final px = (wx * inv / aspect * .5 + .5) * W + v.ox;
      final py = (1 - (((a[1] - v.ty) * inv - shift) * .5 + .5)) * H;
      final ok = bestDir > .38 && py > _top - 10 && py < H - v.bot + 10 && px > 8 && px < W - v.edge + 6;
      final double op = ((bestDir - .38) / .25).clamp(0.0, 1.0).toDouble();
      d.x = px;
      d.y = py;
      d.op = op;
      d.vis = ok && op > .5;
      if (!ok) continue;
      final dim2 = (v.sel != null && v.sel != d.key) ? .55 : 1.0;
      final col = _stColor(st.st);
      final isSel = v.sel == d.key;
      canvas.drawCircle(Offset(px, py), isSel ? 11 : 8.5, Paint()..color = sceneBg.withValues(alpha: .7 * op * dim2));
      canvas.drawCircle(Offset(px, py), isSel ? 8 : 6, Paint()..color = col.withValues(alpha: op * dim2));
      canvas.drawCircle(Offset(px, py), isSel ? 8 : 6, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.6..color = txt.withValues(alpha: op * dim2));
      if (isSel) selDot = d;
    }
    final sd = selDot;
    if (sd != null && v.sel != null) _paintCard(canvas, size, sd, stats[v.sel!]!);
  }

  void _text(Canvas canvas, String t, TextStyle st, Offset o) {
    final tp = TextPainter(text: TextSpan(text: t, style: st), textDirection: TextDirection.ltr)..layout();
    tp.paint(canvas, o);
  }

  double _textW(String t, TextStyle st) {
    final tp = TextPainter(text: TextSpan(text: t, style: st), textDirection: TextDirection.ltr)..layout();
    return tp.width;
  }

  void _paintCard(Canvas canvas, Size size, _Dot d, MgStat st) {
    final W = size.width, H = size.height;
    const cw = 128.0, ch = 84.0;
    final maxX = W - v.edge;
    var left = d.x < W / 2;
    var cx = left ? d.x - 22 - cw : d.x + 22;
    if (cx < 4 || cx + cw > maxX) {
      left = !left;
      cx = left ? d.x - 22 - cw : d.x + 22;
    }
    cx = cx.clamp(4.0, math.max(4.0, maxX - cw)).toDouble();
    final double cy = (d.y - ch / 2).clamp(_top, math.max(_top, H - v.bot - ch - 6)).toDouble();
    final col = _stColor(st.st);
    final a = d.op;
    final ex = cx < d.x ? cx + cw : cx;
    final double ey = d.y.clamp(cy + 10, cy + ch - 10).toDouble();
    canvas.drawLine(Offset(ex, ey), Offset(d.x, d.y), Paint()..color = col.withValues(alpha: a)..strokeWidth = 1.4);
    final rr = RRect.fromRectAndRadius(Rect.fromLTWH(cx, cy, cw, ch), Radius.circular(12));
    canvas.drawRRect(rr, Paint()..color = panel.withValues(alpha: .95).withValues(alpha: .95 * a));
    canvas.drawRRect(rr, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2..color = col.withValues(alpha: .6 * a));
    _text(canvas, st.key.toUpperCase(), TextStyle(fontFamily: 'Oswald', fontSize: 12, letterSpacing: 1.4, fontWeight: FontWeight.w600, color: txt.withValues(alpha: a)), Offset(cx + 11, cy + 8));
    final big = TextStyle(fontFamily: 'Oswald', fontSize: 24, fontWeight: FontWeight.w700, color: (st.sets > st.cap ? Color(0xFFFF6B66) : txt).withValues(alpha: a), height: 1);
    _text(canvas, '${st.sets}', big, Offset(cx + 11, cy + 26));
    final bw = _textW('${st.sets}', big);
    _text(canvas, '/${st.cap}', TextStyle(fontSize: 12, color: dim.withValues(alpha: a)), Offset(cx + 12 + bw, cy + 38));
    final bar = Rect.fromLTWH(cx + 11, cy + 57, cw - 22, 5);
    canvas.drawRRect(RRect.fromRectAndRadius(bar, Radius.circular(3)), Paint()..color = panel2.withValues(alpha: a));
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(bar.left, bar.top, bar.width * math.min(1.0, st.sets / st.cap), bar.height), Radius.circular(3)), Paint()..color = col.withValues(alpha: a));
    _text(canvas, st.statusText, TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .8, color: col.withValues(alpha: a)), Offset(cx + 11, cy + 66));
  }

  void _paintZoom(Canvas canvas, Size size) {
    if (v.tzoom <= 1.02 && v.zoom <= 1.02) return;
    final x = size.width - 30, top = size.height * .38;
    final zt = TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: v.tzoom >= 1.999 ? gold : dim);
    _text(canvas, '${v.zoom.toStringAsFixed(1)}×', zt, Offset(x - 2, top));
    final trackTop = top + 16, trackH = 70.0;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x + 8, trackTop, 4, trackH), Radius.circular(2)), Paint()..color = txt.withValues(alpha: .13));
    final fh = trackH * (.06 + (v.zoom - 1) * .94);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x + 8, trackTop + trackH - fh, 4, fh), Radius.circular(2)), Paint()..color = gold);
    _text(canvas, 'MAX 2×', TextStyle(fontSize: 8, color: faint), Offset(x - 4, trackTop + trackH + 4));
  }

  @override
  bool shouldRepaint(covariant _BodyPainter old) => true;
}

