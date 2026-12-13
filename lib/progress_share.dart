import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'theme.dart';

/// One session of one exercise (weights in kg).
class SharePt {
  const SharePt(this.when, this.e1rm, this.top);
  final DateTime when;
  final double e1rm;
  final double top;
}

const _mon = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
String _short(DateTime d) => '${d.day} ${_mon[d.month - 1]}';
String _long(DateTime d) => '${d.day} ${_mon[d.month - 1]} ${d.year}';

String _span(DateTime a, DateTime b) {
  final days = math.max(1, b.difference(a).inDays + 1);
  if (days < 14) return '$days ${days == 1 ? 'DAY' : 'DAYS'}';
  if (days < 70) return '${(days / 7).round()} WEEKS';
  return '${math.max(2, (days / 30.44).round())} MONTHS';
}

double _baseline(TextPainter tp) => tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);

TextPainter _tp(String t, double size, Color color, String font, FontWeight w, double spacing, {double? maxW}) {
  return TextPainter(
    text: TextSpan(text: t, style: TextStyle(fontFamily: font, fontSize: size, fontWeight: w, color: color, letterSpacing: spacing)),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout(maxWidth: maxW ?? double.infinity);
}

double _w(String t, double size, String font, FontWeight w, double spacing) => _tp(t, size, Colors.white, font, w, spacing).width;

/// Draws text with its baseline at o.dy.
void _txt(Canvas c, String t, Offset o, double size, Color color, {String font = 'Inter', FontWeight w = FontWeight.w500, double spacing = 0, TextAlign align = TextAlign.left}) {
  final tp = _tp(t, size, color, font, w, spacing);
  final dx = align == TextAlign.right ? o.dx - tp.width : (align == TextAlign.center ? o.dx - tp.width / 2 : o.dx);
  tp.paint(c, Offset(dx, o.dy - _baseline(tp)));
}

List<String> _wrap(String text, double maxW, int maxLines, double size, String font, FontWeight w, double spacing) {
  final words = text.split(RegExp(r'\s+'));
  var lines = <String>[];
  var cur = '';
  for (final x in words) {
    final test = cur.isEmpty ? x : '$cur $x';
    if (_w(test, size, font, w, spacing) > maxW && cur.isNotEmpty) {
      lines.add(cur);
      cur = x;
    } else {
      cur = test;
    }
  }
  if (cur.isNotEmpty) lines.add(cur);
  if (lines.length > maxLines) {
    lines = lines.sublist(0, maxLines);
    var last = lines[maxLines - 1];
    while (last.length > 1 && _w('$last…', size, font, w, spacing) > maxW) {
      last = last.substring(0, last.length - 1);
    }
    lines[maxLines - 1] = '$last…';
  }
  return lines;
}

/// Branded 1080x1350 progress picture (same layout as the web app), handed to the phone's share sheet.
/// [fmt] turns kg into the shown number (already in the person's unit, no unit text).
Future<void> shareProgressCard(
  BuildContext context, {
  required String name,
  required String muscle,
  required List<SharePt> pts,
  required int prCount,
  required String Function(double kg) fmt,
  required String unit,
}) async {
  if (pts.length < 2) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Log this exercise at least twice to share a picture')));
    return;
  }
  const W = 1080.0, H = 1350.0;
  const good = Color(0xFF5FB86A), bad = Color(0xFFC1443C), ink = Color(0xFFF4F1EA), dim = Color(0xFF9AA1AB), faint = Color(0xFF8B929C);
  final acc = gold;
  final first = pts.first, last = pts.last;
  final best = pts.reduce((a, b) => b.e1rm > a.e1rm ? b : a);
  final e1Delta = best.e1rm - first.e1rm, topDelta = last.top - first.top;
  String delta(double kg) {
    final sign = kg > 0.04 ? '+' : (kg < -0.04 ? '−' : '');
    return '$sign${fmt(kg.abs())} ${unit.toLowerCase()}';
  }

  final rec = ui.PictureRecorder();
  final c = Canvas(rec, Rect.fromLTWH(0, 0, W, H));
  c.drawRect(Rect.fromLTWH(0, 0, W, H), Paint()..color = Color(0xFF0F1114));

  // background: faint grid, fade, soft glow, a few rays, big rings
  final grid = Paint()..color = Color(0x06FFFFFF)..strokeWidth = 1;
  for (double x = 0; x <= W; x += 54) {
    c.drawLine(Offset(x + .5, 0), Offset(x + .5, H), grid);
  }
  for (double y = 0; y <= H; y += 54) {
    c.drawLine(Offset(0, y + .5), Offset(W, y + .5), grid);
  }
  c.drawRect(Rect.fromLTWH(0, H * .4, W, H * .6), Paint()..shader = ui.Gradient.linear(Offset(0, H * .4), Offset(0, H * .9), [Color(0x000F1114), Color(0xFF0F1114)]));
  c.drawRect(
    Rect.fromLTWH(0, 0, W, H),
    Paint()..shader = ui.Gradient.radial(Offset(W / 2, -80), 940, [acc.withValues(alpha: .22), acc.withValues(alpha: .07), acc.withValues(alpha: 0)], [0, .4, .7]),
  );
  for (final r in [[.26, -11.0], [.5, 0.0], [.74, 11.0]]) {
    c.save();
    c.translate(W * r[0], -30);
    c.rotate(r[1] * math.pi / 180);
    c.drawRect(Rect.fromLTWH(-1.5, 0, 3, 560), Paint()..shader = ui.Gradient.linear(Offset(0, 0), Offset(0, 560), [acc.withValues(alpha: .12), acc.withValues(alpha: 0)]));
    c.restore();
  }
  final ring = Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = Color(0x0AFFFFFF);
  for (final px in [.12, .5, .88]) {
    c.drawCircle(Offset(W * px, H + 190), 400, ring);
  }

  // header
  _txt(c, 'SAVIORFIT', Offset(72, 112), 42, Color(0xFFE9E6DF), font: 'Oswald', w: FontWeight.w700, spacing: 3);
  _txt(c, 'LOGGER', Offset(72 + _w('SAVIORFIT ', 42, 'Oswald', FontWeight.w700, 3), 112), 42, acc, font: 'Oswald', w: FontWeight.w700, spacing: 3);
  _txt(c, '${_short(first.when)} – ${_long(last.when)}', Offset(W - 72, 108), 25, dim, font: 'JBMono', w: FontWeight.w500, spacing: 1, align: TextAlign.right);
  c.drawRect(Rect.fromLTWH(72, 152, W - 144, 2), Paint()..color = Color(0x17FFFFFF));

  // middle block, centred between header and footer
  final nameLines = _wrap(name.toUpperCase(), W - 144, 2, 96, 'Oswald', FontWeight.w700, 1);
  final hMuscle = muscle.isNotEmpty ? 52.0 : 0.0;
  final blockH = hMuscle + (nameLines.length - 1) * 100 + 666;
  const areaTop = 190.0, areaBottom = 1195.0;
  final y0 = areaTop + math.max(0.0, (areaBottom - areaTop - blockH) * .42);
  if (muscle.isNotEmpty) _txt(c, muscle.toUpperCase(), Offset(72, y0 + 30), 29, acc, font: 'JBMono', w: FontWeight.w600, spacing: 4);
  for (var i = 0; i < nameLines.length; i++) {
    _txt(c, nameLines[i], Offset(72, y0 + hMuscle + 96 + i * 100), 96, ink, font: 'Oswald', w: FontWeight.w700, spacing: 1);
  }
  final nameBottom = y0 + hMuscle + 96 + (nameLines.length - 1) * 100;

  // two headline numbers
  final labelY = nameBottom + 100;
  void stat(double x, String label, double kg, double dk, Color vc, double colW) {
    _txt(c, label, Offset(x, labelY), 27, Color(0xFFC7CCD3), font: 'JBMono', w: FontWeight.w500, spacing: 2);
    final val = fmt(kg), u = unit.toUpperCase();
    double fs = 170, vw = 0, uw = 0;
    for (; fs >= 70; fs -= 4) {
      vw = _w(val, fs, 'Oswald', FontWeight.w700, 0);
      uw = _w(u, (fs * .35).roundToDouble(), 'Oswald', FontWeight.w600, 0);
      if (vw + 14 + uw <= colW) break;
    }
    _txt(c, val, Offset(x, labelY + 160), fs, vc, font: 'Oswald', w: FontWeight.w700);
    _txt(c, u, Offset(x + vw + 14, labelY + 160), (fs * .35).roundToDouble(), dim, font: 'Oswald', w: FontWeight.w600);
    _txt(c, '${delta(dk)} since ${_short(first.when)}', Offset(x, labelY + 228), 33, dk > .04 ? good : (dk < -.04 ? bad : dim), font: 'JBMono', w: FontWeight.w600);
  }

  stat(72, 'EST. BEST 1RM', best.e1rm, e1Delta, acc, 468);
  stat(580, 'LATEST TOP SET', last.top, topDelta, ink, 428);

  // three small facts
  final divY = labelY + 228 + 70;
  c.drawRect(Rect.fromLTWH(72, divY, W - 144, 2), Paint()..color = Color(0x17FFFFFF));
  final tileW = (W - 144) / 3, tileY = divY + 120;
  final tiles = [
    ['${pts.length}', pts.length == 1 ? 'SESSION' : 'SESSIONS'],
    ['$prCount', prCount == 1 ? 'PERSONAL RECORD' : 'PERSONAL RECORDS'],
    [_span(first.when, last.when), 'TRACKED'],
  ];
  for (var i = 0; i < 3; i++) {
    final tx = 72 + i * tileW + (i > 0 ? 28 : 0);
    if (i > 0) c.drawRect(Rect.fromLTWH(72 + i * tileW - 1, tileY - 56, 2, 100), Paint()..color = Color(0x17FFFFFF));
    double fs = 64;
    for (; fs >= 36; fs -= 4) {
      if (_w(tiles[i][0], fs, 'Oswald', FontWeight.w700, 0) <= tileW - 56) break;
    }
    _txt(c, tiles[i][0], Offset(tx, tileY), fs, ink, font: 'Oswald', w: FontWeight.w700);
    _txt(c, tiles[i][1], Offset(tx, tileY + 40), 22, faint, font: 'JBMono', w: FontWeight.w500, spacing: 2);
  }

  // footer
  _txt(c, 'Tracked with SaviorFit Logger', Offset(W / 2, 1262), 26, faint, font: 'JBMono', w: FontWeight.w500, spacing: 1, align: TextAlign.center);
  _txt(c, 'saviorfitlogger.com', Offset(W / 2, 1302), 26, acc, font: 'JBMono', w: FontWeight.w500, spacing: 1, align: TextAlign.center);

  try {
    final img = await rec.endRecording().toImage(W.toInt(), H.toInt());
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) throw 'x';
    final slug = name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
    final file = '${slug.isEmpty ? 'exercise' : slug}-progress.png';
    final text = 'My $name progress: top set ${fmt(last.top)} ${unit.toLowerCase()}, est. 1RM ${fmt(best.e1rm)} ${unit.toLowerCase()} (${delta(e1Delta)}). Tracked with SaviorFit Logger — https://saviorfitlogger.com';
    await Share.shareXFiles(
      [XFile.fromData(Uint8List.view(bytes.buffer), mimeType: 'image/png', name: file)],
      fileNameOverrides: [file],
      subject: '$name progress',
      text: text,
    );
  } catch (_) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not make the image')));
  }
}
