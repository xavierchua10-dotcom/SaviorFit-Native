import 'package:flutter/material.dart';

import 'cardio_view.dart';
import 'models.dart';
import 'repo.dart';
import 'pro.dart';
import 'theme.dart';
import 'widgets.dart';

const _cpColor = Color(0xFF4FC3D9);
const _mon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

class _Act {
  _Act(this.name);
  final String name;
  int n = 0;
  bool hasDist = false;
}

class _Pt {
  _Pt(this.t, this.label, this.sec, this.km, this.distSec);
  final DateTime t;
  final String label;
  final double sec, km, distSec;
}

/// Names of cardio activities that were finished at least once, most used first.
List<String> cardioActivityNames(UserData d) => _acts(d).map((a) => a.name).toList();

List<_Act> _acts(UserData d) {
  final m = <String, _Act>{};
  for (final s in d.done) {
    final seen = <String>{};
    for (final e in s.exercises) {
      if (e.cardioList.isEmpty) continue;
      final k = e.name.trim().toLowerCase();
      if (k.isEmpty) continue;
      final a = m.putIfAbsent(k, () => _Act(e.name));
      if (seen.add(k)) a.n++;
      if (e.cardioList.any((c) => (c.km ?? 0) > 0)) a.hasDist = true;
    }
  }
  final l = m.values.toList()..sort((a, b) => b.n != a.n ? b.n.compareTo(a.n) : a.name.compareTo(b.name));
  return l;
}

bool hasCardioHistory(UserData d) => _acts(d).isNotEmpty;

String _clock(num s) {
  final v = s.round().clamp(0, 99999999);
  final h = v ~/ 3600, m = (v % 3600) ~/ 60, sc = v % 60;
  String p(int n) => n < 10 ? '0$n' : '$n';
  return h > 0 ? '$h:${p(m)}:${p(sc)}' : '${m}:${p(sc)}';
}

class CardioProgress extends StatefulWidget {
  CardioProgress({super.key, required this.data, required this.act, required this.onPick, required this.onPro, required this.onAct, this.uid, this.onData});
  final String? uid;
  final void Function(UserData)? onData;
  final UserData data;
  final String? act; // null / '__all' = every cardio activity
  final VoidCallback onPick;
  final VoidCallback onPro;
  final void Function(String) onAct;
  @override
  State<CardioProgress> createState() => _CardioProgressState();
}

class _CardioProgressState extends State<CardioProgress> {
  String metric = 'time';
  String range = 'session';

  UserData get d => widget.data;
  bool get mi => d.unit == 'lb';
  String get u => mi ? 'mi' : 'km';
  double kmD(double km) => mi ? km * 0.621371 : km;

  List<_Pt> _points(String? want) {
    final w = want?.trim().toLowerCase();
    final out = <_Pt>[];
    final ss = [...d.done]..sort((a, b) => (a.when ?? DateTime(2000)).compareTo(b.when ?? DateTime(2000)));
    for (final s in ss) {
      final t = s.when;
      if (t == null) continue;
      double sec = 0, km = 0, ds = 0;
      int n = 0;
      for (final e in s.exercises) {
        if (w != null && e.name.trim().toLowerCase() != w) continue;
        for (final c in e.cardioList) {
          n++;
          sec += c.sec;
          final k = c.km ?? 0;
          if (k > 0) {
            km += k;
            ds += c.sec;
          }
        }
      }
      if (n == 0) continue;
      out.add(_Pt(t, '${t.day} ${_mon[t.month - 1]}', sec, km, ds));
    }
    return out;
  }

  List<_Pt> _bucket(List<_Pt> pts, String view) {
    if (view == 'session') return pts;
    final m = <int, _Pt>{};
    final keys = <int>[];
    for (final p in pts) {
      int key;
      DateTime t0;
      String label;
      if (view == 'week') {
        t0 = DateTime(p.t.year, p.t.month, p.t.day).subtract(Duration(days: p.t.weekday - 1));
        key = t0.millisecondsSinceEpoch;
        label = '${t0.day} ${_mon[t0.month - 1]}';
      } else {
        t0 = DateTime(p.t.year, p.t.month, 1);
        key = p.t.year * 12 + p.t.month;
        label = _mon[p.t.month - 1];
      }
      final c = m[key];
      if (c == null) {
        keys.add(key);
        m[key] = _Pt(t0, label, p.sec, p.km, p.distSec);
      } else {
        m[key] = _Pt(t0, label, c.sec + p.sec, c.km + p.km, c.distSec + p.distSec);
      }
    }
    keys.sort();
    return [for (final k in keys) m[k]!];
  }

  double? _val(_Pt p, String mt) {
    if (mt == 'time') return p.sec / 60;
    if (mt == 'dist') return p.km > 0 ? kmD(p.km) : 0;
    return (p.km > 0 && p.distSec > 0) ? p.distSec / kmD(p.km) : null;
  }

  @override
  Widget build(BuildContext context) {
    final acts = _acts(d);
    if (acts.isEmpty) {
      return Padding(
        padding: EdgeInsets.fromLTRB(24, 60, 24, 0),
        child: Column(children: [
          Icon(Icons.favorite_border, size: 40, color: faint),
          SizedBox(height: 12),
          Text('No cardio logged yet.\nAdd Exercise → filter → Cardio, then finish a session.', textAlign: TextAlign.center, style: TextStyle(color: dim, fontSize: 14, height: 1.45)),
        ]),
      );
    }
    final pro = d.isPro;
    String? actName;
    if (widget.act == '__all' && acts.length > 1) {
      actName = null;
    } else {
      final hit = acts.where((a) => widget.act != null && a.name.trim().toLowerCase() == widget.act!.trim().toLowerCase()).toList();
      actName = (hit.isNotEmpty ? hit.first : acts.first).name;
    }
    final info = actName == null ? null : acts.firstWhere((a) => a.name == actName);
    final anyDist = actName != null ? (info?.hasDist ?? false) : acts.any((a) => a.hasDist);
    final canPace = actName != null && anyDist;
    var mt = metric;
    if (mt == 'dist' && !anyDist) mt = 'time';
    if (mt == 'pace' && !canPace) mt = 'time';
    final rg = pro ? range : 'session';

    final all = _points(actName);
    var win = all;
    if (!pro && all.length > 2) {
      final cutoff = all.last.t.subtract(Duration(days: 90));
      final w = all.where((p) => !p.t.isBefore(cutoff)).toList();
      win = w.length >= 2 ? w : all.sublist(all.length - 2);
    }
    var items = _bucket(win, rg);
    final cap = rg == 'session' ? 20 : 12;
    if (items.length > cap) items = items.sublist(items.length - cap);
    final vals = items.map((p) => _val(p, mt)).whereType<double>().toList();

    final aVals = _bucket(all, 'session').map((p) => _val(p, mt)).whereType<double>().where((v) => mt == 'pace' || v > 0).toList();
    String? statL, statR, statLabel;
    if (aVals.isNotEmpty) {
      final bestV = mt == 'pace' ? aVals.reduce((a, b) => a < b ? a : b) : aVals.reduce((a, b) => a > b ? a : b);
      final latestV = aVals.last;
      statLabel = mt == 'time' ? 'Longest session' : mt == 'dist' ? 'Furthest' : 'Best pace';
      final unitTxt = mt == 'time' ? ' min' : mt == 'dist' ? ' $u' : ' /$u';
      String big(double v) => mt == 'time' ? _clock(v * 60) : mt == 'dist' ? '${(v * 100).round() / 100}' : _clock(v);
      statL = '${big(bestV)}$unitTxt';
      statR = '${big(latestV)}$unitTxt';
    }

    Widget tab(String k, String t) => Expanded(
          child: PressFx(child: GestureDetector(
            onTap: () => setState(() => metric = k),
            child: Container(
              padding: EdgeInsets.symmetric(vertical: 9),
              decoration: BoxDecoration(color: mt == k ? gold : Colors.transparent, borderRadius: BorderRadius.circular(10)),
              alignment: Alignment.center,
              child: Text(t.toUpperCase(), style: TextStyle(fontFamily: 'Oswald', fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: 1, color: mt == k ? ink : dim)),
            ),
          )),
        );

    Widget chip(String label, bool on, VoidCallback f) => PressFx(child: GestureDetector(
          onTap: f,
          child: Container(
            margin: EdgeInsets.only(right: 8),
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(color: on ? _cpColor.withOpacity(.16) : panel, borderRadius: BorderRadius.circular(20), border: Border.all(color: on ? _cpColor : line)),
            child: Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: on ? _cpColor : dim)),
          ),
        ));

    double tSec = 0, tKm = 0;
    for (final p in all) {
      tSec += p.sec;
      tKm += p.km;
    }
    final tMin = (tSec / 60).round();
    _Pt? longest, furthest;
    for (final p in all) {
      if (longest == null || p.sec > longest.sec) longest = p;
      if (p.km > 0 && (furthest == null || p.km > furthest.km)) furthest = p;
    }
    // fastest pace inside any single entry of the activity
    double? fastPace;
    DateTime? fastDate;
    if (actName != null) {
      for (final s in d.done) {
        for (final e in s.exercises) {
          if (e.name != actName) continue;
          for (final c in e.cardioList) {
            if ((c.km ?? 0) > 0 && c.sec > 0) {
              final p = c.sec / kmD(c.km!);
              if (fastPace == null || p < fastPace) {
                fastPace = p;
                fastDate = s.when;
              }
            }
          }
        }
      }
    }
    String dshort(DateTime? t) => t == null ? '' : '${t.day} ${_mon[t.month - 1]}';

    Widget pbTile(IconData ic, String k, String v, String small, String when) => Expanded(
          child: Container(
            margin: EdgeInsets.symmetric(horizontal: 4),
            padding: EdgeInsets.fromLTRB(12, 12, 10, 12),
            decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(22)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(ic, size: 16, color: _cpColor),
              SizedBox(height: 8),
              Text(k.toUpperCase(), style: TextStyle(fontFamily: 'JBMono', fontSize: 9.5, letterSpacing: 1.1, color: faint, fontWeight: FontWeight.w700)),
              SizedBox(height: 3),
              Text.rich(TextSpan(children: [
                TextSpan(text: v, style: TextStyle(fontFamily: 'Oswald', fontSize: 20, fontWeight: FontWeight.w700, color: txt)),
                TextSpan(text: ' $small', style: TextStyle(fontSize: 10.5, color: faint)),
              ])),
              SizedBox(height: 2),
              Text(when, style: TextStyle(fontSize: 10.5, color: faint)),
            ]),
          ),
        );

    Widget statBlock(String l, String v) => Expanded(
          child: Container(
            padding: EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(18)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l.toUpperCase(), style: TextStyle(fontSize: 10, color: faint, letterSpacing: 1.2, fontWeight: FontWeight.w700)),
              SizedBox(height: 6),
              Text(v, style: TextStyle(fontFamily: 'Oswald', fontSize: 22, fontWeight: FontWeight.w700, color: _cpColor, height: 1)),
            ]),
          ),
        );

    final pbs = <Widget>[
      if (longest != null) pbTile(Icons.timer_outlined, 'Longest', _clock(longest.sec), longest.sec >= 3600 ? 'h:m:s' : 'min', dshort(longest.t)),
      if (furthest != null) pbTile(Icons.trending_up, 'Furthest', '${(kmD(furthest.km) * 100).round() / 100}', u, dshort(furthest.t)),
      if (fastPace != null) pbTile(Icons.bolt, 'Fastest', _clock(fastPace), '/$u', dshort(fastDate)),
    ];

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: EdgeInsets.only(bottom: 4), child: Text('CARDIO', style: TextStyle(fontSize: 11, color: faint, letterSpacing: 1.6, fontWeight: FontWeight.w700))),
      PressFx(child: GestureDetector(
        onTap: widget.onPick,
        child: Container(
          padding: EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(22)),
          child: Row(children: [
            Container(width: 40, height: 40, decoration: BoxDecoration(color: _cpColor.withOpacity(.14), shape: BoxShape.circle), child: Icon(Icons.favorite, color: _cpColor, size: 20)),
            SizedBox(width: 12),
            Expanded(child: Text((actName ?? 'All cardio').toUpperCase(), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Oswald', fontSize: 19, fontWeight: FontWeight.w600, letterSpacing: .6))),
            Icon(Icons.keyboard_arrow_down_rounded, color: gold),
          ]),
        ),
      )),
      SizedBox(height: 12),
      _CpWeek(data: widget.data, uid: widget.uid, onData: widget.onData),
      if (acts.length > 1)
        Padding(
          padding: EdgeInsets.only(top: 12),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              chip('All cardio', actName == null, () => widget.onAct('__all')),
              for (final a in acts) chip(a.name, actName == a.name, () => widget.onAct(a.name)),
            ]),
          ),
        ),
      SizedBox(height: 12),
      Container(
        padding: EdgeInsets.all(4),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(22)),
        child: Row(children: [
          tab('time', 'Time'),
          if (anyDist) tab('dist', 'Distance'),
          if (canPace) tab('pace', 'Pace'),
        ]),
      ),
      SizedBox(height: 12),
      Container(
        padding: EdgeInsets.fromLTRB(12, 12, 12, 10),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(22)),
        child: Column(children: [
          if (statL != null) Row(children: [statBlock(statLabel!, statL), SizedBox(width: 10), statBlock('Latest', statR!)]),
          SizedBox(height: 12),
          SizedBox(
            height: 176,
            child: (vals.length >= 2 || (vals.length == 1 && mt != 'pace'))
                ? CustomPaint(size: Size.infinite, painter: _CardioChart(items.map((p) => (p.label, _val(p, mt))).toList(), mt, rg == 'session'))
                : Center(child: Text(mt == 'pace' ? 'Log this with a distance on two sessions to see your pace trend.' : 'Log one more session to start seeing a trend.', textAlign: TextAlign.center, style: TextStyle(color: faint, fontSize: 13))),
          ),
          SizedBox(height: 8),
          if (pro)
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (final r in ['session', 'week', 'month'])
                PressFx(child: GestureDetector(
                  onTap: () => setState(() => range = r),
                  child: Container(
                    margin: EdgeInsets.symmetric(horizontal: 4),
                    padding: EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(color: rg == r ? gold.withOpacity(.16) : Colors.transparent, borderRadius: BorderRadius.circular(12), border: Border.all(color: rg == r ? gold : line)),
                    child: Text(r == 'session' ? 'Session' : r == 'week' ? 'Week' : 'Month', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: rg == r ? gold : dim)),
                  ),
                )),
            ])
          else
            PressFx(child: GestureDetector(
              onTap: widget.onPro,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: line)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.lock_outline, size: 12, color: gold), SizedBox(width: 6), Text('Pro views', style: TextStyle(fontSize: 12, color: gold, fontWeight: FontWeight.w700))]),
              ),
            )),
          if (!pro && win.length < all.length) Padding(padding: EdgeInsets.only(top: 8), child: Text('Showing your last 3 months · Pro shows your full history', style: TextStyle(fontSize: 11, color: faint))),
        ]),
      ),
      SizedBox(height: 12),
      Row(children: [
        statBlock('Sessions', '${all.length}'),
        SizedBox(width: 8),
        statBlock('Total time', tMin >= 120 ? '${(tMin / 6).round() / 10} h' : '$tMin min'),
        SizedBox(width: 8),
        statBlock('Total dist', tKm > 0 ? '${(kmD(tKm) * 100).round() / 100} $u' : '–'),
      ]),
      SectionTitle('Personal Bests'),
      if (pbs.isNotEmpty) Row(children: pbs),
    ]);
  }

}

class _CardioChart extends CustomPainter {
  _CardioChart(this.items, this.metric, this.session);
  final List<(String, double?)> items;
  final String metric;
  final bool session;

  void _text(Canvas c, String t, Offset o, {bool right = false, bool center = false}) {
    final tp = TextPainter(text: TextSpan(text: t, style: TextStyle(color: faint, fontSize: 10)), textDirection: TextDirection.ltr)..layout();
    var dx = o.dx;
    if (right) dx -= tp.width;
    if (center) dx -= tp.width / 2;
    tp.paint(c, Offset(dx, o.dy - tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    const L = 40.0, T = 10.0, B = 22.0;
    final cw = size.width - L - 6, ch = size.height - T - B;
    final real = items.map((e) => e.$2).whereType<double>().toList();
    if (real.isEmpty) return;
    double lo, hi;
    if (metric == 'pace') {
      lo = real.reduce((a, b) => a < b ? a : b);
      hi = real.reduce((a, b) => a > b ? a : b);
      if (hi - lo < 20) {
        lo -= 15;
        hi += 15;
      }
      final pad = (hi - lo) * .12;
      lo = (lo - pad).clamp(0, double.infinity);
      hi += pad;
    } else {
      lo = 0;
      hi = real.reduce((a, b) => a > b ? a : b) * 1.15;
      if (hi <= 0) hi = 1;
    }
    double y(double v) => T + (hi - v) / (hi - lo) * ch;
    final n = items.length;
    double x(int i) => n == 1 ? L + cw / 2 : L + (i + .5) / n * cw;
    final grid = Paint()..color = line.withOpacity(.6)..strokeWidth = 1;
    for (int i = 0; i < 4; i++) {
      final v = lo + (hi - lo) * i / 3;
      canvas.drawLine(Offset(L, y(v)), Offset(size.width, y(v)), grid);
      final lab = metric == 'pace' ? '${v.round() ~/ 60}:${(v.round() % 60).toString().padLeft(2, '0')}' : (v >= 100 ? v.round().toString() : (v * 10).round() / 10 == (v).roundToDouble() ? v.round().toString() : '${(v * 10).round() / 10}');
      _text(canvas, lab, Offset(L - 6, y(v)), right: true);
    }
    final pts = <Offset>[];
    for (int i = 0; i < n; i++) {
      final v = items[i].$2;
      if (v != null) pts.add(Offset(x(i), y(v)));
    }
    if (metric == 'time' || metric == 'dist') {
      final bw = (cw / n * .5).clamp(4.0, 22.0);
      for (int i = 0; i < n; i++) {
        final v = items[i].$2 ?? 0;
        final r = Rect.fromLTRB(x(i) - bw / 2, y(v), x(i) + bw / 2, y(0));
        canvas.drawRRect(RRect.fromRectAndCorners(r, topLeft: Radius.circular(4), topRight: Radius.circular(4)), Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [_cpColor, _cpColor.withOpacity(.45)]).createShader(r));
      }
    } else {
      final path = Path();
      for (int i = 0; i < pts.length; i++) {
        i == 0 ? path.moveTo(pts[i].dx, pts[i].dy) : path.lineTo(pts[i].dx, pts[i].dy);
      }
      canvas.drawPath(path, Paint()..color = _cpColor..style = PaintingStyle.stroke..strokeWidth = 2.5..strokeJoin = StrokeJoin.round);
      for (final p in pts) {
        canvas.drawCircle(p, 4.5, Paint()..color = panel);
        canvas.drawCircle(p, 3.2, Paint()..color = _cpColor);
      }
    }
    final idx = <int>{0, n ~/ 2, n - 1};
    for (final i in idx) {
      _text(canvas, items[i].$1, Offset(x(i).clamp(L + 14, size.width - 16), size.height - 8), center: true);
    }
  }

  @override
  bool shouldRepaint(covariant _CardioChart old) => true;
}


/// "This week" card on the cardio Progress page: minutes vs the weekly goal plus a box per day.
class _CpWeek extends StatefulWidget {
  _CpWeek({required this.data, this.uid, this.onData});
  final UserData data;
  final String? uid;
  final void Function(UserData)? onData;
  @override
  State<_CpWeek> createState() => _CpWeekState();
}

class _CpWeekState extends State<_CpWeek> {
  bool open = false;

  Future<void> _setGoal(int g) async {
    widget.onData?.call(widget.data.copyWith(settingsPatch: {'cardioGoalMin': g}));
    final u = widget.uid;
    if (u == null) return;
    try {
      await Repo(u).setSetting('cardioGoalMin', g);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final w = computeWeeklyCardio(widget.data), goal = cardioGoalMin(widget.data);
    final mins = (w.totalSec / 60).round();
    final pct = (mins / goal).clamp(0.02, 1.0).toDouble();
    final left = goal - mins > 0 ? goal - mins : 0;
    final today = DateTime.now().weekday - 1;
    const letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return Container(
      padding: EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(color: Color.alphaBlend(_cpColor.withOpacity(Pal.light ? .16 : .12), panel), borderRadius: BorderRadius.circular(22)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('THIS WEEK', style: TextStyle(fontFamily: 'JBMono', fontSize: 10, letterSpacing: 1.6, color: _cpColor, fontWeight: FontWeight.w700))),
          PressFx(child: GestureDetector(
            onTap: () => setState(() => open = !open),
            child: Padding(padding: EdgeInsets.fromLTRB(8, 4, 0, 4), child: Text('GOAL $goal MIN', style: TextStyle(fontFamily: 'JBMono', fontSize: 10.5, letterSpacing: 1, color: _cpColor, fontWeight: FontWeight.w700))),
          )),
        ]),
        if (open) ...[
          SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            for (final g in [90, 120, 150, 200, 300])
              ChoiceChip(label: Text('$g'), selected: g == goal, selectedColor: _cpColor, labelStyle: TextStyle(color: g == goal ? ink : txt, fontWeight: FontWeight.w700), onSelected: (_) => _setGoal(g)),
          ]),
        ],
        SizedBox(height: 6),
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Text('$mins', style: TextStyle(fontFamily: 'Oswald', fontSize: 32, fontWeight: FontWeight.w600, color: txt)),
          SizedBox(width: 8),
          Text('of $goal min · ${left > 0 ? '$left to go' : 'goal hit'}', style: TextStyle(fontFamily: 'JBMono', fontSize: 11.5, color: dim, fontWeight: FontWeight.w500)),
        ]),
        SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Stack(children: [
            Container(height: 10, color: panel3),
            FractionallySizedBox(widthFactor: pct, child: Container(height: 10, color: _cpColor)),
          ]),
        ),
        SizedBox(height: 12),
        Row(children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Column(children: [
                Container(
                  height: 26,
                  margin: EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: w.days[i] > 0 ? _cpColor : panel3,
                    borderRadius: BorderRadius.circular(7),
                    border: i == today ? Border.all(color: _cpColor.withOpacity(.6), width: 2) : null,
                  ),
                ),
                SizedBox(height: 4),
                Text(letters[i], style: TextStyle(fontFamily: 'JBMono', fontSize: 9.5, color: dim, fontWeight: FontWeight.w600)),
              ]),
            ),
        ]),
      ]),
    );
  }
}
