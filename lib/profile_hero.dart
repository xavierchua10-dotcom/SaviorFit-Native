import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'models.dart';
import 'pro.dart';
import 'profile_extra.dart';
import 'theme.dart';

final _holdRe = RegExp(r'plank|wall sit|dead hang|l-sit|hollow|\bhold\b|hang\b', caseSensitive: false);

class ProfileStats {
  ProfileStats(this.workouts, this.totalKg, this.prs, this.streak, this.top, this.since);
  final int workouts;
  final double totalKg;
  final int prs;
  final int streak;
  final List<({String name, double kg, int reps})> top;
  final String since;
}

ProfileStats profileStats(UserData d) {
  final done = d.done;
  double total = 0;
  int prs = 0;
  final best = <String, ({String name, double kg, int reps, double e})>{};
  final weeks = <String>{};
  DateTime? first;
  String monKey(DateTime x) {
    final m = DateTime(x.year, x.month, x.day).subtract(Duration(days: x.weekday - 1));
    return '${m.year}-${m.month}-${m.day}';
  }

  for (final s in done) {
    if (s.when != null) {
      if (first == null || s.when!.isBefore(first)) first = s.when;
      weeks.add(monKey(s.when!));
    }
    total += s.volumeKg;
    for (final e in s.exercises) {
      if (e.cardio) continue;
      final lift = !_holdRe.hasMatch(e.name);
      for (final st in e.sets) {
        if (st.isPR) prs++;
        if (!lift || st.kg <= 0 || st.reps <= 0) continue;
        final e1 = st.kg * (1 + st.reps / 30);
        final cur = best[e.name];
        if (cur == null || st.kg > cur.kg || (st.kg == cur.kg && e1 > cur.e)) best[e.name] = (name: e.name, kg: st.kg, reps: st.reps, e: e1);
      }
    }
  }
  var cur = DateTime.now();
  cur = DateTime(cur.year, cur.month, cur.day).subtract(Duration(days: cur.weekday - 1));
  if (!weeks.contains(monKey(cur))) cur = cur.subtract(Duration(days: 7));
  int streak = 0;
  while (weeks.contains(monKey(cur))) {
    streak++;
    cur = cur.subtract(Duration(days: 7));
  }
  final top = best.values.toList()..sort((a, b) => b.e.compareTo(a.e));
  const mo = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return ProfileStats(done.length, total, prs, streak, [for (final t in top.take(3)) (name: t.name, kg: t.kg, reps: t.reps)], first == null ? '' : '${mo[first.month - 1]} ${first.year}');
}

String profileName(UserData d) {
  if (d.isGuest) return 'Guest';
  final em = FirebaseAuth.instance.currentUser?.email ?? d.email;
  final n = em.split('@').first;
  return n.isEmpty ? 'Lifter' : n;
}

String _big(UserData d, double kg) {
  final v = (kg * d.factor).round();
  final s = v.toString();
  final b = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

/// Top card of the Profile page: icon, name, 4 stats, best lifts, Share profile.
class ProfileHero extends StatelessWidget {
  ProfileHero({super.key, required this.data});
  final UserData data;

  @override
  Widget build(BuildContext context) {
    final p = profileStats(data);
    final av = data.isGuest ? 'guest' : (data.rawSettings['avatar'] is String ? data.rawSettings['avatar'] as String : null);
    Widget stat(String v, String u, String l) => Expanded(
          child: Container(
            margin: EdgeInsets.symmetric(horizontal: 3),
            padding: EdgeInsets.symmetric(vertical: 11, horizontal: 8),
            decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(14)),
            child: Column(children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: v, style: TextStyle(fontFamily: 'Oswald', fontSize: 20, fontWeight: FontWeight.w700, color: txt)),
                  if (u.isNotEmpty) TextSpan(text: ' $u', style: TextStyle(fontFamily: 'JBMono', fontSize: 10, color: faint)),
                ])),
              ),
              SizedBox(height: 3),
              Text(l, textAlign: TextAlign.center, style: TextStyle(fontSize: 9.5, color: dim, fontWeight: FontWeight.w600, letterSpacing: .4)),
            ]),
          ),
        );
    return Container(
      margin: EdgeInsets.only(bottom: 6),
      padding: EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [gold.withOpacity(.14), panel]),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: gold.withOpacity(.32)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          av == null ? ClipOval(child: Image.asset('assets/logo-mark.png', width: 44, height: 44)) : AvatarBadge(av, size: 44),
          SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(profileName(data), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Oswald', fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: .4)),
              SizedBox(height: 2),
              Text(p.since.isNotEmpty ? 'Lifting since ${p.since}' : 'Ready to log your first workout', style: TextStyle(fontSize: 12, color: dim)),
            ]),
          ),
          GestureDetector(
            onTap: () => shareProfile(context, data),
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(99), border: Border.all(color: gold.withOpacity(.6))),
              child: Text('Share profile', style: TextStyle(color: gold, fontWeight: FontWeight.w700, fontSize: 12)),
            ),
          ),
        ]),
        SizedBox(height: 12),
        Row(children: [
          stat(_big(data, p.totalKg), data.unit, 'Total lifted'),
          stat('${p.workouts}', '', 'Workouts'),
          stat('${p.streak}', p.streak == 1 ? 'wk' : 'wks', 'Week streak'),
          stat('${p.prs}', '', 'Personal records'),
        ]),
        SizedBox(height: 12),
        Text('BEST LIFTS', style: TextStyle(fontFamily: 'JBMono', fontSize: 10, letterSpacing: 1.6, color: gold, fontWeight: FontWeight.w700)),
        SizedBox(height: 6),
        if (p.top.isEmpty) Text('Just getting started.', style: TextStyle(color: dim, fontSize: 13)),
        for (final l in p.top)
          Container(
            padding: EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: txt.withOpacity(.07)))),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(l.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  Text('× ${l.reps} rep${l.reps == 1 ? '' : 's'}', style: TextStyle(fontSize: 11, color: faint)),
                ]),
              ),
              Text.rich(TextSpan(children: [
                TextSpan(text: data.w(l.kg), style: TextStyle(fontFamily: 'JBMono', fontWeight: FontWeight.w700, fontSize: 17, color: gold)),
                TextSpan(text: ' ${data.unit}', style: TextStyle(fontFamily: 'JBMono', fontSize: 10.5, color: faint)),
              ])),
            ]),
          ),
      ]),
    );
  }
}

Future<ui.Image?> _logo() async {
  try {
    final bd = await rootBundle.load('assets/logo-mark.png');
    final codec = await ui.instantiateImageCodec(bd.buffer.asUint8List());
    return (await codec.getNextFrame()).image;
  } catch (_) {
    return null;
  }
}

void _text(ui.Canvas c, String t, Offset o, {required double size, required Color color, String font = 'Inter', FontWeight w = FontWeight.w500, double spacing = 0, double? maxW, TextAlign align = TextAlign.left}) {
  final tp = TextPainter(
    text: TextSpan(text: t, style: TextStyle(fontFamily: font, fontSize: size, fontWeight: w, color: color, letterSpacing: spacing)),
    textDirection: TextDirection.ltr,
    maxLines: 1,
    ellipsis: '…',
  )..layout(maxWidth: maxW ?? double.infinity);
  final dx = align == TextAlign.right ? o.dx - tp.width : o.dx;
  tp.paint(c, Offset(dx, o.dy - tp.height * .78));
}

double _textW(String t, double size, String font, FontWeight w, double spacing) {
  final tp = TextPainter(text: TextSpan(text: t, style: TextStyle(fontFamily: font, fontSize: size, fontWeight: w, letterSpacing: spacing)), textDirection: TextDirection.ltr)..layout();
  return tp.width;
}

/// Draws the 1080x1350 share picture (same layout as the web app) and hands it to the share sheet.
Future<void> shareProfile(BuildContext context, UserData d) async {
  final p = profileStats(d);
  const W = 1080.0, H = 1350.0;
  final gold0 = Color(0xFFF2B134), ink0 = Color(0xFFE9E6DF), mute = Color(0xFF8B9098), card = Color(0xFF14161A);
  final rec = ui.PictureRecorder();
  final c = Canvas(rec, Rect.fromLTWH(0, 0, W, H));
  c.drawRect(Rect.fromLTWH(0, 0, W, H), Paint()..color = Color(0xFF0B0C0E));
  c.drawRect(Rect.fromLTWH(0, 0, W, H), Paint()..shader = ui.Gradient.radial(Offset(W / 2, -100), 900, [Color(0x33F2B134), Color(0x00F2B134)]));
  final logo = await _logo();
  void circLogo(double cx, double cy, double r, double bw) {
    c.drawCircle(Offset(cx, cy), r, Paint()..color = Colors.black);
    if (logo != null) {
      c.save();
      c.clipPath(Path()..addOval(Rect.fromCircle(center: Offset(cx, cy), radius: r)));
      c.drawImageRect(logo, Rect.fromLTWH(0, 0, logo.width.toDouble(), logo.height.toDouble()), Rect.fromCircle(center: Offset(cx, cy), radius: r), Paint()..filterQuality = FilterQuality.high);
      c.restore();
    }
    c.drawCircle(Offset(cx, cy), r, Paint()..style = PaintingStyle.stroke..strokeWidth = bw..color = gold0);
  }

  circLogo(95, 85, 31, 2.5);
  _text(c, 'SAVIORFIT LOGGER', Offset(143, 94), size: 26, color: gold0, font: 'JBMono', w: FontWeight.w700, spacing: 4);
  circLogo(139, 245, 75, 5);
  _text(c, profileName(d).toUpperCase(), Offset(250, 262), size: 100, color: ink0, font: 'Oswald', w: FontWeight.w700, maxW: 760);
  var sub = p.since.isNotEmpty ? 'Lifting since ${p.since}' : 'SaviorFit Logger';
  final pro = d.isPro;
  if (pro) sub += ' · ';
  _text(c, sub, Offset(250, 312), size: 32, color: mute);
  if (pro) _text(c, 'PRO', Offset(250 + _textW(sub, 32, 'Inter', FontWeight.w500, 0), 312), size: 32, color: gold0, w: FontWeight.w700);
  final cells = [
    [_big(d, p.totalKg), d.unit, 'TOTAL LIFTED'],
    ['${p.workouts}', '', 'WORKOUTS'],
    ['${p.streak}', p.streak == 1 ? 'wk' : 'wks', 'WEEK STREAK'],
    ['${p.prs}', '', 'RECORDS'],
  ];
  for (int i = 0; i < 4; i++) {
    final l = 64.0 + (i % 2) * 486, t = 380.0 + (i ~/ 2) * 230, w = 464.0, h = 208.0;
    final rr = RRect.fromRectAndRadius(Rect.fromLTWH(l, t, w, h), Radius.circular(28));
    c.drawRRect(rr, Paint()..color = card);
    c.drawRRect(rr, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = Color(0x1AFFFFFF));
    _text(c, cells[i][0], Offset(l + 34, t + 108), size: 92, color: ink0, font: 'Oswald', w: FontWeight.w700);
    if (cells[i][1].isNotEmpty) _text(c, cells[i][1], Offset(l + 34 + _textW(cells[i][0], 92, 'Oswald', FontWeight.w700, 0) + 12, t + 108), size: 32, color: mute);
    _text(c, cells[i][2], Offset(l + 34, t + 164), size: 24, color: mute, font: 'JBMono', w: FontWeight.w700, spacing: 3);
  }
  const bt = 850.0, bh = 380.0;
  final br = RRect.fromRectAndRadius(Rect.fromLTWH(64, bt, 952, bh), Radius.circular(28));
  c.drawRRect(br, Paint()..color = card);
  c.drawRRect(br, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = Color(0x1AFFFFFF));
  _text(c, 'BEST LIFTS', Offset(98, bt + 56), size: 24, color: gold0, font: 'JBMono', w: FontWeight.w700, spacing: 4);
  if (p.top.isEmpty) _text(c, 'Just getting started.', Offset(98, bt + 140), size: 30, color: mute);
  for (int i = 0; i < p.top.length; i++) {
    final y = bt + 78 + i * 100;
    c.drawRect(Rect.fromLTWH(98, y, 884, 2), Paint()..color = Color(0x14FFFFFF));
    final nm = p.top[i].name.length > 24 ? '${p.top[i].name.substring(0, 23)}…' : p.top[i].name;
    _text(c, nm, Offset(98, y + 62), size: 34, color: ink0);
    final val = d.w(p.top[i].kg), unit = ' ${d.unit}';
    final uw = _textW(unit, 24, 'JBMono', FontWeight.w700, 0), vw = _textW(val, 46, 'JBMono', FontWeight.w700, 0);
    _text(c, val, Offset(982 - uw - vw, y + 62), size: 46, color: gold0, font: 'JBMono', w: FontWeight.w700);
    _text(c, unit, Offset(982 - uw, y + 62), size: 24, color: mute, font: 'JBMono', w: FontWeight.w700);
  }
  _text(c, '@SAVIORFITLOGGER.APP', Offset(64, 1300), size: 27, color: mute, font: 'JBMono', w: FontWeight.w700, spacing: 3);
  _text(c, 'SAVIORFITLOGGER.COM', Offset(1016, 1300), size: 27, color: gold0, font: 'JBMono', w: FontWeight.w700, spacing: 3, align: TextAlign.right);
  try {
    final img = await rec.endRecording().toImage(W.toInt(), H.toInt());
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) throw 'x';
    await Share.shareXFiles([XFile.fromData(Uint8List.view(bytes.buffer), mimeType: 'image/png', name: 'saviorfit-profile.png')], fileNameOverrides: ['saviorfit-profile.png']);
  } catch (_) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not make the image')));
  }
}
