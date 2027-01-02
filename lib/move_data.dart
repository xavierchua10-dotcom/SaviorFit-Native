import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';

int _al(int v) => (v + 3) & ~3;

/// One exercise: how the bones and the gear stand in up to 17 moments, saved from the exercise maker.
class MoveClip {
  MoveClip._(this.frames, this.bones, this.hands, this.gear, this.on, this.also, this.yaw, this.cx, this.cy, this.cz, this.w, this.h, this.slow);
  final int frames;
  final Float32List bones; // frame, bone, x y z + turn (4)
  final Int8List hands; // frame, left and right: -1 at rest, 0 fist, 1 flat
  final List<MoveGear> gear;
  final int on, also;
  final double yaw, cx, cy, cz, w, h, slow;

  static const zones = ['Chest', 'Shoulders', 'Back', 'Biceps', 'Triceps', 'Forearms', 'Core', 'Glutes', 'Quads', 'Hamstrings', 'Calves', 'Traps'];
  static List<String> _names(int bits) => [for (int i = 0; i < 12; i++) if (bits >> i & 1 == 1) zones[i]];
  List<String> get main => _names(on);
  List<String> get helpers => _names(also);

  factory MoveClip.read(Uint8List packed) {
    final raw = Uint8List.fromList(zlib.decode(packed)), bd = ByteData.sublistView(raw);
    final hl = bd.getUint32(0, Endian.little), f = raw[4], nG = raw[5];
    double f32(int i) => bd.getFloat32(12 + i * 4, Endian.little);
    final hands = Int8List(f * 2);
    for (int i = 0; i < f * 2; i++) {
      hands[i] = bd.getInt8(44 + i);
    }
    // low bytes first, then high bytes
    final b0 = 4 + hl, n = (raw.length - b0) ~/ 2;
    var at = 0;
    int next() {
      final v = raw[b0 + at] | raw[b0 + n + at] << 8;
      at++;
      return v >= 32768 ? v - 65536 : v;
    }

    final bones = Float32List(f * nBones * 7);
    for (int c = 0; c < nBones * 7; c++) {
      final k = c % 7 < 3 ? 16000.0 : 30000.0;
      var v = 0;
      for (int i = 0; i < f; i++) {
        v += next();
        bones[i * nBones * 7 + c] = v / k;
      }
    }
    final gear = <MoveGear>[];
    for (int g = 0; g < nG; g++) {
      final p = 44 + f * 2 + g * 5, type = raw[p], moves = raw[p + 1] == 1, nv = type < 3 ? 7 : (type == 3 ? 10 : 4), fr = moves ? f : 1;
      final v = Float32List(fr * nv);
      for (int c = 0; c < nv; c++) {
        var x = 0;
        for (int i = 0; i < fr; i++) {
          x += next();
          v[i * nv + c] = x / 16000;
        }
      }
      gear.add(MoveGear(type, nv, fr, v, raw[p + 2], raw[p + 3], raw[p + 4]));
    }
    return MoveClip._(f, bones, hands, gear, bd.getUint16(8, Endian.little), bd.getUint16(10, Endian.little), f32(0), f32(1), f32(2), f32(3), f32(4), f32(5), f32(6));
  }
  static const nBones = 22;
}

/// A rod (0 round, 1 eight sides, 2 thin), a box (3) or a ball (4).
class MoveGear {
  MoveGear(this.type, this.nv, this.frames, this.v, this.r, this.g, this.b);
  final int type, nv, frames, r, g, b;
  final Float32List v;
}

/// All exercises in one file, unpacked one at a time.
class MoveBook {
  MoveBook._(this._raw, this._base, this._idx);
  final Uint8List _raw;
  final int _base;
  final Map<String, dynamic> _idx;
  static MoveBook? _cache;
  static Set<String> names = {}; // filled at start, so a screen knows right away if a move exists

  static Future<MoveBook> load() async {
    if (_cache != null) return _cache!;
    final d = await rootBundle.load('assets/moves.bin');
    final raw = d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes), n = ByteData.sublistView(raw).getUint32(0, Endian.little);
    final idx = jsonDecode(utf8.decode(Uint8List.sublistView(raw, 4, 4 + n))) as Map<String, dynamic>;
    names = idx.keys.toSet();
    return _cache = MoveBook._(raw, 4 + n, idx);
  }

  MoveClip? clip(String name) {
    final e = _idx[name] as List?;
    if (e == null) return null;
    final o = _base + (e[0] as int);
    return MoveClip.read(Uint8List.sublistView(_raw, o, o + (e[1] as int)));
  }
}

/// The body that can bend.
class MoveMesh {
  MoveMesh._(this.nV, this.nF, this.faces, this.zone, this.trap);
  final int nV, nF;
  final Uint16List faces;
  final Uint8List zone;
  final Uint8List trap; // the part of the back that is the traps
  static MoveMesh? _cache;
  static Uint8List? bytes;

  static Future<MoveMesh> load() async {
    if (_cache != null) return _cache!;
    final d = await rootBundle.load('assets/move_body.bin');
    final b = bytes = Uint8List.fromList(d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes)), p = _Parts(b);
    final trap = Uint8List(p.nV);
    for (int i = 0; i < p.nV; i++) {
      if (p.zone[i] == 2 && (p.pos[i * 3] / 30000).abs() < (p.pos[i * 3 + 1] / 30000 - .65) * .72) trap[i] = 1;
    }
    return _cache = MoveMesh._(p.nV, p.nF, p.faces, p.zone, trap);
  }
}

class _Parts {
  _Parts(Uint8List b) {
    final bd = ByteData.sublistView(b), rl = bd.getUint32(0, Endian.little), wn = bd.getUint32(4, Endian.little);
    nHand = bd.getUint32(8, Endian.little);
    final buf = b.buffer, s = b.offsetInBytes;
    joints = Float32List.view(buf, s + 16, 66);
    dir = Float32List.view(buf, s + 16 + 264, 3);
    final o = s + 16 + 264 + 12;
    nV = bd.getUint32(o - s, Endian.little);
    nF = bd.getUint32(o - s + 4, Endian.little);
    var q = o + 8;
    pos = Int16List.view(buf, q, nV * 3);
    q = o + _al(q - o + nV * 6);
    nrm = Int8List.view(buf, q, nV * 3);
    q = o + _al(q - o + nV * 3);
    faces = Uint16List.view(buf, q, nF * 3);
    q = o + _al(q - o + nF * 6);
    zone = Uint8List.view(buf, q, nV);
    q = o + _al(q - o + nV);
    bone = Uint8List.view(buf, q, nV * 3);
    wgt = Uint8List.view(buf, q + nV * 3, nV * 2);
    q = o + _al(rl);
    weld = Uint16List.view(buf, q, wn ~/ 2);
    q += _al(wn);
    handAt = Uint16List.view(buf, q, nHand);
    handPos = [for (int k = 0; k < 2; k++) Int16List.sublistView(Uint8List.fromList(Uint8List.view(buf, q + nHand * (2 + 6 * k), nHand * 6)))];
    handNrm = [for (int k = 0; k < 2; k++) Int8List.view(buf, q + nHand * (14 + 3 * k), nHand * 3)];
  }
  late final int nV, nF, nHand;
  late final Float32List joints, dir;
  late final Int16List pos;
  late final Int8List nrm;
  late final Uint16List faces, weld, handAt;
  late final Uint8List zone, bone, wgt;
  late final List<Int16List> handPos;
  late final List<Int8List> handNrm;
}

/// One moment of a move: every point of the body, ready to draw.
class MoveShape {
  MoveShape(this.pos, this.nrm);
  final Float32List pos;
  final Int8List nrm;
}

/// Bends the body: bones first, then the big shape is smoothed and the muscle detail goes back on top.
class MoveBender {
  MoveBender(Uint8List bytes) : _p = _Parts(bytes) {
    final p = _p, n3 = p.nV * 3;
    _pos = Float32List(n3);
    _nrm = Float32List(n3);
    for (int i = 0; i < n3; i++) {
      _pos[i] = p.pos[i] / 30000;
      _nrm[i] = p.nrm[i] / 127;
    }
    _pos0 = Float32List.fromList(_pos);
    _nrm0 = Float32List.fromList(_nrm);
    _ep = Float32List(n3);
    _en = Float32List(n3);
    _fold = Float32List(p.nV);
    for (int i = 0; i < p.nV; i++) {
      var tr = 0.0, ar = 0.0;
      for (int k = 0; k < 3; k++) {
        final b = p.bone[p.nV * k + i], w = k == 0 ? 255 - p.wgt[i] - p.wgt[p.nV + i] : p.wgt[p.nV * (k - 1) + i];
        if (b < 6) {
          tr += w / 255;
        } else if (b < 10 || b >= 20) {
          ar += w / 255;
        }
      }
      final y = _pos[i * 3 + 1];
      if (y > .6) _fold[i] = math.min(1.0, 5 * tr * ar) * ((.79 - y) / .05).clamp(0.0, 1.0);
    }
    _handW = Float32List(p.nHand);
    _keep = Float32List(p.nHand * 6);
    for (int i = 0; i < p.nHand; i++) {
      final j = p.handAt[i] * 3, s = _pos0[j] < 0 ? -1.0 : 1.0;
      final d = (_pos0[j] * s - p.joints[30]) * p.dir[0] + (_pos0[j + 1] - p.joints[31]) * p.dir[1] + (_pos0[j + 2] - p.joints[32]) * p.dir[2];
      final k = ((d - .004) / .016).clamp(0.0, 1.0);
      _handW[i] = k * k * (3 - 2 * k);
    }
    _links();
    _smooth(_pos);
    _frames();
    _dPos = Float32List(n3);
    _dNrm = Float32List(n3);
    for (int i = 0; i < p.nV; i++) {
      final w = p.weld[i], o = w * 9, j = i * 3;
      final x = _pos[j] - _a[w * 3], y = _pos[j + 1] - _a[w * 3 + 1], z = _pos[j + 2] - _a[w * 3 + 2];
      for (int k = 0; k < 3; k++) {
        final a = _fr[o + k * 3], b = _fr[o + k * 3 + 1], c = _fr[o + k * 3 + 2];
        _dPos[j + k] = x * a + y * b + z * c;
        _dNrm[j + k] = _nrm[j] * a + _nrm[j + 1] * b + _nrm[j + 2] * c;
      }
    }
  }
  final _Parts _p;
  late final Float32List _pos, _nrm, _pos0, _nrm0, _ep, _en, _fold, _handW, _keep, _dPos, _dNrm, _fr;
  late final Uint16List _tri, _nb, _rep;
  late final Uint32List _st;
  late Float32List _a, _b;
  late final int _n;
  final _now = [-1, -1];
  final _d = Float64List(MoveClip.nBones * 8);

  // which points are joined
  void _links() {
    final p = _p, wl = p.weld;
    var mx = 0;
    for (final w in wl) {
      if (w > mx) mx = w;
    }
    final n = _n = mx + 1, t = _tri = Uint16List(p.nF * 3), cnt = Uint32List(n + 1);
    for (int i = 0; i < t.length; i++) {
      t[i] = wl[p.faces[i]];
    }
    for (int i = 0; i < t.length; i += 3) {
      for (int k = 0; k < 3; k++) {
        cnt[t[i + k] + 1] += 2;
      }
    }
    for (int i = 0; i < n; i++) {
      cnt[i + 1] += cnt[i];
    }
    final all = Uint16List(cnt[n]), len = Uint32List(n);
    void add(int a, int b) {
      if (a == b) return;
      final s = cnt[a], l = len[a];
      for (int k = 0; k < l; k++) {
        if (all[s + k] == b) return;
      }
      all[s + l] = b;
      len[a] = l + 1;
    }

    for (int i = 0; i < t.length; i += 3) {
      for (int k = 0; k < 3; k++) {
        final a = t[i + k], b = t[i + (k + 1) % 3];
        add(a, b);
        add(b, a);
      }
    }
    _st = Uint32List(n + 1);
    for (int i = 0; i < n; i++) {
      _st[i + 1] = _st[i] + len[i];
    }
    _nb = Uint16List(_st[n]);
    for (int i = 0; i < n; i++) {
      _nb.setRange(_st[i], _st[i + 1], all, cnt[i]);
    }
    _rep = Uint16List(n);
    for (int i = p.nV - 1; i >= 0; i--) {
      _rep[wl[i]] = i;
    }
    _a = Float32List(n * 3);
    _b = Float32List(n * 3);
    _fr = Float32List(n * 9);
  }

  void _smooth(Float32List src) {
    for (int i = 0; i < _n; i++) {
      final r = _rep[i] * 3;
      _a[i * 3] = src[r];
      _a[i * 3 + 1] = src[r + 1];
      _a[i * 3 + 2] = src[r + 2];
    }
    final st = _st, nb = _nb;
    for (int q = 0; q < 26; q++) {
      final a = _a, b = _b;
      for (int i = 0; i < _n; i++) {
        var x = 0.0, y = 0.0, z = 0.0;
        final s = st[i], e = st[i + 1];
        for (int k = s; k < e; k++) {
          final j = nb[k] * 3;
          x += a[j];
          y += a[j + 1];
          z += a[j + 2];
        }
        final m = .6 / (e > s ? e - s : 1), i3 = i * 3;
        b[i3] = a[i3] * .4 + x * m;
        b[i3 + 1] = a[i3 + 1] * .4 + y * m;
        b[i3 + 2] = a[i3 + 2] * .4 + z * m;
      }
      _a = b;
      _b = a;
    }
  }

  void _frames() {
    final t = _tri, a = _a, fr = _fr;
    fr.fillRange(0, fr.length, 0);
    for (int i = 0; i < t.length; i += 3) {
      final p = t[i] * 3, q = t[i + 1] * 3, r = t[i + 2] * 3;
      final ux = a[q] - a[p], uy = a[q + 1] - a[p + 1], uz = a[q + 2] - a[p + 2], vx = a[r] - a[p], vy = a[r + 1] - a[p + 1], vz = a[r + 2] - a[p + 2];
      final nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx;
      for (int k = 0; k < 3; k++) {
        final o = t[i + k] * 9;
        fr[o] += nx;
        fr[o + 1] += ny;
        fr[o + 2] += nz;
      }
    }
    for (int i = 0; i < _n; i++) {
      final o = i * 9;
      var l = math.sqrt(fr[o] * fr[o] + fr[o + 1] * fr[o + 1] + fr[o + 2] * fr[o + 2]);
      if (l == 0) l = 1;
      final p = fr[o] / l, q = fr[o + 1] / l, r = fr[o + 2] / l, j = _nb[_st[i]] * 3;
      var x = a[j] - a[i * 3], y = a[j + 1] - a[i * 3 + 1], z = a[j + 2] - a[i * 3 + 2];
      final d = x * p + y * q + z * r;
      x -= d * p;
      y -= d * q;
      z -= d * r;
      l = math.sqrt(x * x + y * y + z * z);
      if (l == 0) l = 1;
      x /= l;
      y /= l;
      z /= l;
      fr[o] = p;
      fr[o + 1] = q;
      fr[o + 2] = r;
      fr[o + 3] = x;
      fr[o + 4] = y;
      fr[o + 5] = z;
      fr[o + 6] = q * z - r * y;
      fr[o + 7] = r * x - p * z;
      fr[o + 8] = p * y - q * x;
    }
  }

  void _hands(int l, int r) {
    final p = _p;
    for (int s = 0; s < 2; s++) {
      final k = s == 0 ? l : r;
      if (k == _now[s]) continue;
      _now[s] = k;
      for (int i = 0; i < p.nHand; i++) {
        final j = p.handAt[i] * 3;
        if ((_pos0[j] < 0 ? 1 : 0) != s) continue;
        for (int c = 0; c < 3; c++) {
          _pos[j + c] = k < 0 ? _pos0[j + c] : p.handPos[k][i * 3 + c] / 30000;
          _nrm[j + c] = k < 0 ? _nrm0[j + c] : p.handNrm[k][i * 3 + c] / 127;
        }
      }
    }
  }

  MoveShape bend(Float32List bones, int hl, int hr) {
    final p = _p, nV = p.nV, d = _d, jo = p.joints, ps = _pos, ns = _nrm, ep = _ep, en = _en;
    _hands(hl, hr);
    for (int b = 0; b < MoveClip.nBones; b++) {
      final o = b * 7, x = bones[o + 3], y = bones[o + 4], z = bones[o + 5], w = bones[o + 6], jx = jo[b * 3], jy = jo[b * 3 + 1], jz = jo[b * 3 + 2];
      final ax = 2 * (y * jz - z * jy), ay = 2 * (z * jx - x * jz), az = 2 * (x * jy - y * jx);
      final tx = bones[o] - (jx + w * ax + y * az - z * ay), ty = bones[o + 1] - (jy + w * ay + z * ax - x * az), tz = bones[o + 2] - (jz + w * az + x * ay - y * ax);
      final e = b * 8;
      d[e] = x;
      d[e + 1] = y;
      d[e + 2] = z;
      d[e + 3] = w;
      d[e + 4] = .5 * (tx * w + ty * z - tz * y);
      d[e + 5] = .5 * (-tx * z + ty * w + tz * x);
      d[e + 6] = .5 * (tx * y - ty * x + tz * w);
      d[e + 7] = .5 * (-tx * x - ty * y - tz * z);
    }
    final bo = p.bone, wg = p.wgt;
    for (int i = 0; i < nV; i++) {
      final a = bo[i] * 8, b = bo[nV + i] * 8, c = bo[nV * 2 + i] * 8, w1 = wg[i] / 255, w2 = wg[nV + i] / 255, w = 1 - w1 - w2;
      final s1 = d[a] * d[b] + d[a + 1] * d[b + 1] + d[a + 2] * d[b + 2] + d[a + 3] * d[b + 3] < 0 ? -w1 : w1;
      final s2 = d[a] * d[c] + d[a + 1] * d[c + 1] + d[a + 2] * d[c + 2] + d[a + 3] * d[c + 3] < 0 ? -w2 : w2;
      var x = d[a] * w + d[b] * s1 + d[c] * s2, y = d[a + 1] * w + d[b + 1] * s1 + d[c + 1] * s2, z = d[a + 2] * w + d[b + 2] * s1 + d[c + 2] * s2, v = d[a + 3] * w + d[b + 3] * s1 + d[c + 3] * s2;
      final l = 1 / math.sqrt(x * x + y * y + z * z + v * v);
      x *= l;
      y *= l;
      z *= l;
      v *= l;
      final dx = (d[a + 4] * w + d[b + 4] * s1 + d[c + 4] * s2) * l, dy = (d[a + 5] * w + d[b + 5] * s1 + d[c + 5] * s2) * l, dz = (d[a + 6] * w + d[b + 6] * s1 + d[c + 6] * s2) * l, dw = (d[a + 7] * w + d[b + 7] * s1 + d[c + 7] * s2) * l;
      final j = i * 3, px = ps[j], py = ps[j + 1], pz = ps[j + 2], nx = ns[j], ny = ns[j + 1], nz = ns[j + 2];
      var tx = 2 * (y * pz - z * py), ty = 2 * (z * px - x * pz), tz = 2 * (x * py - y * px);
      var ex = px + v * tx + y * tz - z * ty + 2 * (v * dx - dw * x + y * dz - z * dy), ey = py + v * ty + z * tx - x * tz + 2 * (v * dy - dw * y + z * dx - x * dz), ez = pz + v * tz + x * ty - y * tx + 2 * (v * dz - dw * z + x * dy - y * dx);
      final f = _fold[i];
      if (f > .02) {
        // the skin under the arm, blended the plain way so it folds in
        var ax = 0.0, ay = 0.0, az = 0.0;
        for (int k = 0; k < 3; k++) {
          final e = k == 0 ? a : (k == 1 ? b : c), g = k == 0 ? w : (k == 1 ? w1 : w2);
          if (g == 0) continue;
          final qx = d[e], qy = d[e + 1], qz = d[e + 2], qw = d[e + 3], gx = d[e + 4], gy = d[e + 5], gz = d[e + 6], gw = d[e + 7];
          final ux = 2 * (qy * pz - qz * py), uy = 2 * (qz * px - qx * pz), uz = 2 * (qx * py - qy * px);
          ax += g * (px + qw * ux + qy * uz - qz * uy + 2 * (qw * gx - gw * qx + qy * gz - qz * gy));
          ay += g * (py + qw * uy + qz * ux - qx * uz + 2 * (qw * gy - gw * qy + qz * gx - qx * gz));
          az += g * (pz + qw * uz + qx * uy - qy * ux + 2 * (qw * gz - gw * qz + qx * gy - qy * gx));
        }
        ex += (ax - ex) * f;
        ey += (ay - ey) * f;
        ez += (az - ez) * f;
      }
      ep[j] = ex;
      ep[j + 1] = ey;
      ep[j + 2] = ez;
      tx = 2 * (y * nz - z * ny);
      ty = 2 * (z * nx - x * nz);
      tz = 2 * (x * ny - y * nx);
      en[j] = nx + v * tx + y * tz - z * ty;
      en[j + 1] = ny + v * ty + z * tx - x * tz;
      en[j + 2] = nz + v * tz + x * ty - y * tx;
    }
    // the hands keep their own shape, they are not smoothed
    final kp = _keep;
    for (int i = 0; i < p.nHand; i++) {
      final j = p.handAt[i] * 3;
      for (int k = 0; k < 3; k++) {
        kp[i * 6 + k] = ep[j + k];
        kp[i * 6 + 3 + k] = en[j + k];
      }
    }
    _smooth(ep);
    _frames();
    final a = _a, fr = _fr, dp = _dPos, dn = _dNrm;
    for (int i = 0; i < nV; i++) {
      final w = p.weld[i], o = w * 9, j = i * 3;
      for (int k = 0; k < 3; k++) {
        final f0 = fr[o + k], f1 = fr[o + 3 + k], f2 = fr[o + 6 + k];
        ep[j + k] = a[w * 3 + k] + dp[j] * f0 + dp[j + 1] * f1 + dp[j + 2] * f2;
        en[j + k] = dn[j] * f0 + dn[j + 1] * f1 + dn[j + 2] * f2;
      }
    }
    for (int i = 0; i < p.nHand; i++) {
      final j = p.handAt[i] * 3, f = _handW[i];
      for (int k = 0; k < 3; k++) {
        ep[j + k] += (kp[i * 6 + k] - ep[j + k]) * f;
        en[j + k] += (kp[i * 6 + 3 + k] - en[j + k]) * f;
      }
    }
    final outN = Int8List(nV * 3);
    for (int i = 0; i < nV * 3; i += 3) {
      if (ep[i + 1] < .0006) ep[i + 1] = .0006; // nothing goes through the floor
      for (int k = 0; k < 3; k++) {
        outN[i + k] = (en[i + k] * 127).round().clamp(-127, 127);
      }
    }
    return MoveShape(Float32List.fromList(ep), outN);
  }
}

/// Bends the body away from the screen's own thread, so nothing stutters while it works.
class MoveWorker {
  MoveWorker._(this._send, this._iso, this._in);
  final SendPort _send;
  final Isolate _iso;
  final ReceivePort _in;
  static MoveWorker? _one;
  static Future<MoveWorker>? _coming;
  static int _users = 0, _id = 0;
  static final _wait = <int, void Function(int, MoveShape)>{};

  /// For tests: work on the same thread.
  static bool here = false;
  static MoveBender? _bender;

  /// Calls [onShape] for every moment of the move. Returns a function that stops it.
  static void Function() run(MoveClip clip, void Function(int frame, MoveShape shape) onShape) {
    final id = ++_id;
    _users++;
    _wait[id] = onShape;
    if (here) {
      final b = _bender ??= MoveBender(MoveMesh.bytes!);
      for (int i = 0; i < clip.frames; i++) {
        onShape(i, b.bend(Float32List.sublistView(clip.bones, i * MoveClip.nBones * 7, (i + 1) * MoveClip.nBones * 7), clip.hands[i * 2], clip.hands[i * 2 + 1]));
      }
    } else {
      (_coming ??= _start()).then((w) => _wait.containsKey(id) ? w._send.send([id, clip.frames, clip.bones, clip.hands]) : null).catchError((_) {});
    }
    var done = false;
    return () {
      if (done) return;
      done = true;
      _wait.remove(id);
      _one?._send.send(-id);
      if (--_users == 0) {
        // nobody is looking any more: give the memory back a little later
        Timer(const Duration(seconds: 20), () {
          if (_users > 0) return;
          _one?._in.close();
          _one?._iso.kill();
          _one = null;
          _coming = null;
        });
      }
    };
  }

  static Future<MoveWorker> _start() async {
    final port = ReceivePort(), ready = Completer<SendPort>();
    port.listen((m) {
      if (m is SendPort) {
        ready.complete(m);
      } else if (m is List) {
        final cb = _wait[m[0] as int];
        if (cb != null) cb(m[1] as int, MoveShape((m[2] as TransferableTypedData).materialize().asFloat32List(), (m[3] as TransferableTypedData).materialize().asInt8List()));
      }
    });
    final iso = await Isolate.spawn(_main, [port.sendPort, MoveMesh.bytes!]);
    return _one = MoveWorker._(await ready.future, iso, port);
  }

  static void _main(List<Object> a) {
    final out = a[0] as SendPort, port = ReceivePort(), stop = <int>{};
    final b = MoveBender(a[1] as Uint8List);
    out.send(port.sendPort);
    port.listen((m) async {
      if (m is int) {
        stop.add(-m);
        return;
      }
      final l = m as List, id = l[0] as int, f = l[1] as int, bones = l[2] as Float32List, hands = l[3] as Int8List;
      for (int i = 0; i < f; i++) {
        if (stop.contains(id)) break;
        final s = b.bend(Float32List.sublistView(bones, i * MoveClip.nBones * 7, (i + 1) * MoveClip.nBones * 7), hands[i * 2], hands[i * 2 + 1]);
        out.send([id, i, TransferableTypedData.fromList([s.pos]), TransferableTypedData.fromList([s.nrm])]);
        await Future<void>.delayed(Duration.zero); // a chance to hear "stop"
      }
    });
  }
}
