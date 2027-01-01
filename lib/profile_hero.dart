import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'widgets.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'ex_lib.dart';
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
      final lift = !Eff.isBw(e.name) && !Eff.isHold(e.name);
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

class TrainMix {
  TrainMix(this.c, this.total);
  final Map<String, int> c;
  final int total;
}

/// "How you train": share of the last 4 weeks of sets by rep range (1-5 strength, 6-12 size, 13+ endurance). Needs 10+ sets.
TrainMix? trainMix(UserData d) {
  final from = DateTime.now().subtract(Duration(days: 28));
  final c = {'s': 0, 'm': 0, 'e': 0};
  for (final s in d.done) {
    final t = s.when;
    if (t == null || !t.isAfter(from) || t.isAfter(DateTime.now())) continue;
    for (final e in s.exercises) {
      if (e.cardio || Eff.isHold(e.name)) continue;
      for (final st in e.sets) {
        if (st.reps <= 0) continue;
        if (st.reps <= 5) {
          c['s'] = c['s']! + 1;
        } else if (st.reps <= 12) {
          c['m'] = c['m']! + 1;
        } else {
          c['e'] = c['e']! + 1;
        }
      }
    }
  }
  final total = c['s']! + c['m']! + c['e']!;
  return total < 10 ? null : TrainMix(c, total);
}

/// Top card of the Profile page, laid out like the web app: id card, 4 stat tiles, best lifts.
class ProfileHero extends StatefulWidget {
  ProfileHero({super.key, required this.data, this.uid, this.onData});
  final UserData data;
  final String? uid;
  final void Function(UserData)? onData;
  @override
  State<ProfileHero> createState() => _ProfileHeroState();
}

class _ProfileHeroState extends State<ProfileHero> with SingleTickerProviderStateMixin {
  late final AnimationController _flame = AnimationController(vsync: this, duration: Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _flame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final p = profileStats(data);
    final av = data.isGuest ? 'guest' : (data.rawSettings['avatar'] is String ? data.rawSettings['avatar'] as String : null);
    final canEdit = !data.isGuest && widget.uid != null && widget.onData != null;
    Widget stat(String v, String l, {bool flame = false}) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(v, style: disp(29, h: 1.2)))),
              if (flame && p.streak > 0)
                Transform.translate(
                  offset: Offset(0, -4),
                  child: IgnorePointer(child: SizedBox(width: 34, height: 36, child: AnimatedBuilder(animation: _flame, builder: (_, __) => CustomPaint(painter: _FlamePainter(_flame.value, p.streak))))),
                ),
            ]),
            Text(l, style: TextStyle(fontSize: 14, color: dim)),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        PressFx(child: GestureDetector(
          onTap: canEdit ? () => pickAvatar(context, data, widget.uid!, widget.onData!) : null,
          child: SizedBox(
            width: 74,
            height: 72,
            child: Stack(clipBehavior: Clip.none, children: [
              Container(
                width: 68,
                height: 68,
                clipBehavior: Clip.antiAlias,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(center: Alignment(-.3, -.5), radius: .9, colors: [Color(0xFF3A3A3A), Colors.black]),
                  boxShadow: [BoxShadow(color: Colors.black.withOpacity(Pal.light ? .18 : .45), blurRadius: 12, offset: Offset(0, 7))],
                ),
                child: av == null ? Image.asset('assets/logo-mark.png', width: 58, height: 58, fit: BoxFit.contain) : AvatarBadge(av, size: 44, bare: true),
              ),
              if (canEdit)
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(width: 28, height: 28, decoration: raisedDeco(14), child: Icon(Icons.edit_outlined, size: 14, color: txt, semanticLabel: 'Change picture')),
                ),
            ]),
          ),
        )),
        SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(profileName(data)[0].toUpperCase() + profileName(data).substring(1), maxLines: 1, style: disp(27, h: 1.2))),
            Text(p.since.isNotEmpty ? 'Lifting since ${p.since}' : 'Ready to log your first workout', style: TextStyle(fontSize: 14, color: dim)),
          ]),
        ),
        SizedBox(width: 10),
        PressFx(child: GestureDetector(
          onTap: () => shareProfile(context, data),
          child: Container(
            height: 46,
            padding: EdgeInsets.symmetric(horizontal: 20),
            alignment: Alignment.center,
            decoration: goldDeco(23),
            child: Text('Share', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: inkOnGold)),
          ),
        )),
      ]),
      SizedBox(height: 22),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text.rich(TextSpan(children: [TextSpan(text: _big(data, p.totalKg), style: disp(62)), TextSpan(text: ' ${data.unit}', style: disp(28, color: dim))])),
      ),
      Text('lifted in total', style: TextStyle(fontSize: 15, color: dim)),
      SizedBox(height: 18),
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        stat('${p.workouts}', p.workouts == 1 ? 'workout' : 'workouts'),
        SizedBox(width: 10),
        stat('${p.streak}', 'week streak', flame: true),
        SizedBox(width: 10),
        stat('${p.prs}', p.prs == 1 ? 'record' : 'records'),
      ]),
      SizedBox(height: 26),
      Text('Best lifts', style: disp(22)),
      SizedBox(height: 4),
      if (p.top.isEmpty) Padding(padding: EdgeInsets.only(top: 4, bottom: 14), child: Text('Log a few workouts and your heaviest lifts show up here.', style: TextStyle(fontSize: 14, color: dim))),
      for (final l in p.top)
        Container(
          padding: EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: line.withOpacity(.65)))),
          child: Row(children: [
            Expanded(child: Text(l.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, color: txt))),
            SizedBox(width: 10),
            Text.rich(TextSpan(children: [
              TextSpan(text: '${data.w(l.kg)} ${data.unit}', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: txt)),
              TextSpan(text: ' \u00d7 ${l.reps}', style: TextStyle(fontSize: 16, color: dim)),
            ])),
          ]),
        ),
    ]);
  }
}

class _FlamePainter extends CustomPainter {
  _FlamePainter(this.t, this.n);
  final double t;
  final int n;
  @override
  void paint(Canvas c, Size s) {
    final k = 0.82 + math.min(n, 20) / 20 * .18;
    final w = s.width * .62 * k, h = s.height * .78 * k;
    final cx = s.width / 2, base = s.height - 4;
    final sway = math.sin(t * 2 * math.pi) * 2.2, flick = 1 + math.sin(t * 4 * math.pi) * .035;
    Path flame(double sc, double wob) {
      final ww = w * sc, hh = h * sc * flick;
      final p = Path()..moveTo(cx, base);
      p.cubicTo(cx - ww * .62, base - hh * .12, cx - ww * .55, base - hh * .52, cx + sway * .6 * sc + wob, base - hh * .72);
      p.cubicTo(cx + sway * sc, base - hh * .86, cx + sway * 1.4 * sc, base - hh * .95, cx + sway * 1.6 * sc, base - hh);
      p.cubicTo(cx + ww * .15 + sway, base - hh * .8, cx + ww * .75, base - hh * .5, cx + ww * .55, base - hh * .22);
      p.cubicTo(cx + ww * .45, base - hh * .05, cx + ww * .2, base, cx, base);
      return p..close();
    }
    c.drawPath(flame(1, 0), Paint()..shader = ui.Gradient.linear(Offset(cx, base - h), Offset(cx, base), [Color(0xFFFF5A1F), Color(0xFFFF9B2E)]));
    c.drawPath(flame(.66, 1), Paint()..shader = ui.Gradient.linear(Offset(cx, base - h * .7), Offset(cx, base), [Color(0xFFFFB02E), Color(0xFFFFD866)]));
    c.drawPath(flame(.34, 0), Paint()..color = Color(0xFFFFF1B0));
  }

  @override
  bool shouldRepaint(covariant _FlamePainter old) => old.t != t || old.n != n;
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
