import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'ex_pic.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets.dart';

class _Pt {
  _Pt(this.when, this.e1rm, this.top, this.label);
  final DateTime when;
  final double e1rm; // kg
  final double top; // kg
  final String label;
}

class _Pr {
  _Pr(this.when, this.kg, this.reps);
  final DateTime when;
  final double kg;
  final int reps;
}

double _e1rm(double kg, int reps) {
  final r = reps < 1 ? 1 : reps;
  return r == 1 ? kg : kg * (1 + r / 30); // same formula as the web app
}

const _mon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _views = ['Session', 'Week', 'Month'];

class ProgressScreen extends StatefulWidget {
  ProgressScreen({super.key, required this.data, this.onStart});
  final UserData data;
  final VoidCallback? onStart;
  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  String? picked;
  int view = 0;
  int page = 0;
  final pc = PageController();

  UserData get data => widget.data;

  @override
  void dispose() {
    pc.dispose();
    super.dispose();
  }

  /// Exercise names with finished strength sets, most recently done first.
  List<String> _names() {
    final seen = <String>[];
    final sessions = [...data.done]..sort((a, b) => (b.when ?? DateTime(2000)).compareTo(a.when ?? DateTime(2000)));
    for (final s in sessions) {
      for (final e in s.exercises) {
        if (e.cardio || e.sets.isEmpty) continue;
        if (!seen.any((x) => x.toLowerCase() == e.name.toLowerCase())) seen.add(e.name);
      }
    }
    return seen;
  }

  List<_Pt> _points(String name) {
    final out = <_Pt>[];
    final sessions = [...data.done]..sort((a, b) => (a.when ?? DateTime(2000)).compareTo(b.when ?? DateTime(2000)));
    for (final s in sessions) {
      if (s.when == null) continue;
      for (final e in s.exercises) {
        if (e.cardio || e.name.toLowerCase() != name.toLowerCase()) continue;
        final sets = e.sets.where((x) => x.kg > 0 && x.reps > 0).toList();
        if (sets.isEmpty) continue;
        double best = 0, top = 0;
        for (final st in sets) {
          final v = _e1rm(st.kg, st.reps);
          if (v > best) best = v;
          if (st.kg > top) top = st.kg;
        }
        out.add(_Pt(s.when!, best, top, '${s.when!.day}/${s.when!.month}'));
      }
    }
    return out;
  }

  List<_Pt> _bucket(List<_Pt> pts, int v) {
    if (v == 0) return pts.length > 30 ? pts.sublist(pts.length - 30) : pts;
    final m = <String, List<_Pt>>{};
    final keys = <String>[];
    for (final p in pts) {
      String k;
      if (v == 1) {
        final d = DateTime(p.when.year, p.when.month, p.when.day).subtract(Duration(days: p.when.weekday - 1));
        k = '${d.year}-${d.month}-${d.day}';
      } else {
        k = '${p.when.year}-${p.when.month}';
      }
      if (!m.containsKey(k)) keys.add(k);
      m.putIfAbsent(k, () => []).add(p);
    }
    final out = <_Pt>[];
    for (final k in keys) {
      final l = m[k]!;
      final w = l.first.when;
      final lab = v == 1
          ? () {
              final d = DateTime(w.year, w.month, w.day).subtract(Duration(days: w.weekday - 1));
              return '${d.day} ${_mon[d.month - 1]}';
            }()
          : _mon[w.month - 1];
      out.add(_Pt(w, l.map((x) => x.e1rm).reduce((a, b) => a > b ? a : b), l.map((x) => x.top).reduce((a, b) => a > b ? a : b), lab));
    }
    return out.length > 12 ? out.sublist(out.length - 12) : out;
  }

  List<_Pr> _prs(String name) {
    final out = <_Pr>[];
    final sessions = [...data.done]..sort((a, b) => (a.when ?? DateTime(2000)).compareTo(b.when ?? DateTime(2000)));
    for (final s in sessions) {
      if (s.when == null) continue;
      for (final e in s.exercises) {
        if (e.name.toLowerCase() != name.toLowerCase()) continue;
        for (final st in e.sets) {
          if (st.isPR) out.add(_Pr(s.when!, st.kg, st.reps));
        }
      }
    }
    return out;
  }

  Future<void> _choose(List<String> names) async {
    final v = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => _NamePicker(names: names),
    );
    if (v != null) setState(() => picked = v);
  }

  String _fmtDate(DateTime d) => '${d.day} ${_mon[d.month - 1]} ${d.year}';

  @override
  Widget build(BuildContext context) {
    final names = _names();
    final nDone = data.done.length;
    if (names.isEmpty) return _empty(nDone);
    final name = (picked != null && names.any((x) => x.toLowerCase() == picked!.toLowerCase())) ? picked! : names.first;
    final all = _points(name);
    final pts = _bucket(all, view);
    final last = all.isNotEmpty ? all.last : null;
    final prev = all.length > 1 ? all[all.length - 2] : null;
    final bestE = all.isEmpty ? 0.0 : all.map((p) => p.e1rm).reduce((a, b) => a > b ? a : b);
    final prs = _prs(name).reversed.toList();
    final muscle = () {
      for (final s in data.done) {
        for (final e in s.exercises) {
          if (e.name.toLowerCase() == name.toLowerCase() && e.muscle.trim().isNotEmpty) return e.muscle;
        }
      }
      return '';
    }();
    String d(double kg) => data.w(kg);

    Widget delta(double now, double before) {
      final diff = now - before;
      if (diff.abs() < 0.05) return SizedBox.shrink();
      final up = diff > 0;
      return Container(
        margin: EdgeInsets.only(left: 8),
        padding: EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(color: (up ? ok : Color(0xFFC1443C)).withValues(alpha: .15), borderRadius: BorderRadius.circular(8)),
        child: Text('${up ? '▲' : '▼'} ${d(diff.abs())}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: up ? ok : Color(0xFFE0645C))),
      );
    }

    Widget block(String label, Widget value) => Expanded(
          child: Container(
            padding: EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: TextStyle(fontSize: 10, color: faint, letterSpacing: 1.2, fontWeight: FontWeight.w700)),
              SizedBox(height: 6),
              value,
            ]),
          ),
        );

    final unit = data.unit.toUpperCase();
    return ListView(padding: EdgeInsets.fromLTRB(16, 16, 16, 130), children: [
      if (muscle.isNotEmpty) Padding(padding: EdgeInsets.only(bottom: 4), child: Text(muscle.toUpperCase(), style: TextStyle(fontSize: 11, color: faint, letterSpacing: 1.6, fontWeight: FontWeight.w700))),
      GestureDetector(
        onTap: () => _choose(names),
        child: Container(
          padding: EdgeInsets.fromLTRB(10, 10, 14, 10),
          decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
          child: Row(children: [
            ExPic(name: name, size: 44),
            SizedBox(width: 12),
            Expanded(child: Text(name.toUpperCase(), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Oswald', fontSize: 19, fontWeight: FontWeight.w600, letterSpacing: .6))),
            Icon(Icons.keyboard_arrow_down_rounded, color: gold),
          ]),
        ),
      ),
      SizedBox(height: 12),
      Row(children: [
        block('EST. BEST 1RM', Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(d(bestE), style: TextStyle(fontFamily: 'Oswald', fontSize: 26, fontWeight: FontWeight.w700, color: gold, height: 1)),
          Padding(padding: EdgeInsets.only(left: 4, bottom: 2), child: Text(unit, style: TextStyle(fontSize: 11, color: faint))),
          if (last != null && prev != null) delta(last.e1rm, prev.e1rm),
        ])),
        SizedBox(width: 10),
        block('LATEST TOP SET', Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(last == null ? '-' : d(last.top), style: TextStyle(fontFamily: 'Oswald', fontSize: 26, fontWeight: FontWeight.w700, height: 1)),
          Padding(padding: EdgeInsets.only(left: 4, bottom: 2), child: Text(unit, style: TextStyle(fontSize: 11, color: faint))),
          if (last != null && prev != null) delta(last.top, prev.top),
        ])),
      ]),
      SizedBox(height: 14),
      Row(children: [
        Expanded(child: Text(page == 0 ? 'Est. 1RM trend' : 'Weight & 1RM bars', style: TextStyle(fontSize: 12, color: dim, fontWeight: FontWeight.w600))),
        if (last != null)
          GestureDetector(
            onTap: () {
              final dtxt = prev == null ? '' : ' (${last.e1rm >= prev.e1rm ? '+' : '-'}${d((last.e1rm - prev.e1rm).abs())} $unit vs last time)';
              Share.share('My $name progress: top set ${d(last.top)} $unit, est. 1RM ${d(bestE)} $unit$dtxt. Tracked with SaviorFit Logger.');
            },
            child: Container(
              margin: EdgeInsets.only(right: 8),
              padding: EdgeInsets.all(7),
              decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(12), border: Border.all(color: line)),
              child: Icon(Icons.ios_share, size: 15, color: gold),
            ),
          ),
        GestureDetector(
          onTap: () => setState(() => view = (view + 1) % 3),
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(12), border: Border.all(color: line)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Svg(svgCalendar, size: 11, color: gold),
              SizedBox(width: 6),
              Text(_views[view], style: TextStyle(fontSize: 12, color: gold, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      ]),
      SizedBox(height: 8),
      Container(
        height: 220,
        padding: EdgeInsets.fromLTRB(6, 12, 12, 8),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
        child: pts.length < 2
            ? Center(child: Text(view == 0 ? 'Log this exercise once more to see a chart' : 'Not enough history for a ${view == 1 ? 'weekly' : 'monthly'} view yet', textAlign: TextAlign.center, style: TextStyle(color: faint, fontSize: 13)))
            : PageView(
                controller: pc,
                onPageChanged: (i) => setState(() => page = i),
                children: [
                  CustomPaint(size: Size.infinite, painter: _ChartPainter(pts, data.factor, bars: false)),
                  CustomPaint(size: Size.infinite, painter: _ChartPainter(pts, data.factor, bars: true)),
                ],
              ),
      ),
      SizedBox(height: 8),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (int i = 0; i < 2; i++)
          AnimatedContainer(
            duration: Duration(milliseconds: 200),
            margin: EdgeInsets.symmetric(horizontal: 3),
            width: i == page ? 16 : 6,
            height: 6,
            decoration: BoxDecoration(color: i == page ? gold : line, borderRadius: BorderRadius.circular(3)),
          ),
      ]),
      SectionTitle('Personal Records'),
      if (prs.isEmpty)
        Padding(padding: EdgeInsets.symmetric(vertical: 14), child: Text('No PRs on this exercise yet.', style: TextStyle(color: faint, fontSize: 13)))
      else
        Container(
          padding: EdgeInsets.fromLTRB(14, 6, 14, 6),
          decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
          child: Column(children: [
            for (int i = 0; i < prs.length && i < 20; i++)
              Container(
                padding: EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: line))),
                child: Row(children: [
                  Text('🏆', style: TextStyle(fontSize: 15)),
                  SizedBox(width: 10),
                  Expanded(child: Text('${d(prs[i].kg)} ${data.unit} × ${prs[i].reps}', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700))),
                  Text(_fmtDate(prs[i].when), style: TextStyle(fontSize: 11.5, color: faint)),
                ]),
              ),
          ]),
        ),
    ]);
  }

  /// Web app empty state: "Your progress starts here" with steps toward the first 3 sessions.
  Widget _empty(int n) {
    final shown = n.clamp(0, 3);
    return ListView(padding: EdgeInsets.fromLTRB(16, 40, 16, 130), children: [
      Container(
        padding: EdgeInsets.all(22),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(20), border: Border.all(color: line)),
        child: Column(children: [
          Text('Your progress starts here', textAlign: TextAlign.center, style: TextStyle(fontFamily: 'Oswald', fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: .6)),
          SizedBox(height: 8),
          Text('Log a few sessions and your charts and records appear.', textAlign: TextAlign.center, style: TextStyle(color: faint, fontSize: 13, height: 1.4)),
          SizedBox(height: 18),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(value: shown / 3, minHeight: 6, backgroundColor: panel2, color: gold),
          ),
          SizedBox(height: 8),
          Text('$shown of 3 sessions', style: TextStyle(fontSize: 12, color: dim)),
          SizedBox(height: 18),
          if (widget.onStart != null)
            GestureDetector(
              onTap: widget.onStart,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 26, vertical: 12),
                decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(14)),
                child: Text('Start session ${shown + 1}', style: TextStyle(fontFamily: 'Oswald', fontSize: 15, letterSpacing: 2, fontWeight: FontWeight.w600, color: ink)),
              ),
            ),
        ]),
      ),
    ]);
  }
}

class _NamePicker extends StatefulWidget {
  _NamePicker({required this.names});
  final List<String> names;
  @override
  State<_NamePicker> createState() => _NamePickerState();
}

class _NamePickerState extends State<_NamePicker> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final l = widget.names.where((n) => n.toLowerCase().contains(q.toLowerCase())).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * .7,
        child: Column(children: [
          Padding(
            padding: EdgeInsets.all(14),
            child: TextField(
              onChanged: (v) => setState(() => q = v),
              decoration: InputDecoration(hintText: 'Search your exercises', filled: true, fillColor: panel2, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none)),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: l.length,
              itemBuilder: (ctx, i) => ListTile(
                leading: ExPic(name: l[i], size: 38),
                title: Text(l[i]),
                onTap: () => Navigator.pop(ctx, l[i]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter(this.pts, this.f, {required this.bars});
  final List<_Pt> pts;
  final double f;
  final bool bars;

  void _text(Canvas c, String t, Offset o, {Color? col, double sz = 10, bool center = false, bool right = false}) {
    final tp = TextPainter(text: TextSpan(text: t, style: TextStyle(color: col ?? faint, fontSize: sz)), textDirection: TextDirection.ltr)..layout();
    var dx = o.dx;
    if (center) dx -= tp.width / 2;
    if (right) dx -= tp.width;
    tp.paint(c, Offset(dx, o.dy - tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    const left = 38.0, bottom = 22.0, top = 8.0;
    final w = size.width - left;
    final h = size.height - bottom - top;
    double maxV = 0;
    for (final p in pts) {
      final a = (bars ? p.top : p.e1rm) * f;
      final b = p.e1rm * f;
      if (a > maxV) maxV = a;
      if (b > maxV) maxV = b;
    }
    double minV = 0;
    if (!bars) {
      minV = pts.map((p) => p.e1rm * f).reduce((a, b) => a < b ? a : b);
      final pad = (maxV - minV) * .15 + 1;
      minV = (minV - pad).clamp(0, maxV);
      maxV += pad;
    } else {
      maxV *= 1.1;
    }
    if (maxV - minV < 1) maxV = minV + 1;
    double y(double v) => top + h - (v - minV) / (maxV - minV) * h;

    final grid = Paint()..color = line.withValues(alpha: .6)..strokeWidth = 1;
    for (int i = 0; i < 4; i++) {
      final v = minV + (maxV - minV) * i / 3;
      canvas.drawLine(Offset(left, y(v)), Offset(size.width, y(v)), grid);
      _text(canvas, v.round().toString(), Offset(left - 6, y(v)), right: true);
    }
    final n = pts.length;
    double x(int i) => left + (n == 1 ? w / 2 : w * (i + .5) / n);

    if (bars) {
      final bw = (w / n * .32).clamp(3.0, 14.0);
      for (int i = 0; i < n; i++) {
        final cx = x(i);
        final r1 = Rect.fromLTRB(cx - bw - 1, y(pts[i].top * f), cx - 1, y(minV));
        final r2 = Rect.fromLTRB(cx + 1, y(pts[i].e1rm * f), cx + bw + 1, y(minV));
        canvas.drawRRect(RRect.fromRectAndCorners(r1, topLeft: Radius.circular(3), topRight: Radius.circular(3)), Paint()..color = txt.withValues(alpha: .85));
        canvas.drawRRect(RRect.fromRectAndCorners(r2, topLeft: Radius.circular(3), topRight: Radius.circular(3)), Paint()..color = gold);
      }
    } else {
      final path = Path();
      for (int i = 0; i < n; i++) {
        final o = Offset(x(i), y(pts[i].e1rm * f));
        i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
      }
      final fill = Path.from(path)..lineTo(x(n - 1), top + h)..lineTo(x(0), top + h)..close();
      canvas.drawPath(
        fill,
        Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [gold.withValues(alpha: .28), gold.withValues(alpha: 0)]).createShader(Rect.fromLTWH(left, top, w, h)),
      );
      canvas.drawPath(path, Paint()..color = gold..style = PaintingStyle.stroke..strokeWidth = 2.5..strokeJoin = StrokeJoin.round);
      for (int i = 0; i < n; i++) {
        final o = Offset(x(i), y(pts[i].e1rm * f));
        canvas.drawCircle(o, 4.5, Paint()..color = panel);
        canvas.drawCircle(o, 3.2, Paint()..color = gold);
      }
    }
    // x labels: first, middle, last (never crowded)
    final idx = <int>{0, n ~/ 2, n - 1};
    for (final i in idx) {
      _text(canvas, pts[i].label, Offset(x(i).clamp(left + 14, size.width - 16), size.height - 8), center: true);
    }
  }

  @override
  bool shouldRepaint(covariant _ChartPainter old) => old.pts != pts || old.bars != bars || old.f != f;
}
