import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'cardio_progress.dart';
import 'ex_lib.dart';
import 'ex_pic.dart';
import 'celebrate.dart';
import 'models.dart';
import 'pro.dart';
import 'steps.dart';
import 'steps_ui.dart';
import 'progress_share.dart';
import 'tips.dart';
import 'insights_tab.dart';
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
  ProgressScreen({super.key, required this.data, this.uid, this.onData, this.onStart, this.onPro, this.kind, this.onKind});
  final String? kind; // set by the Insights tab, which then draws the switch itself
  final void Function(String)? onKind;
  final UserData data;
  final String? uid;
  final void Function(UserData)? onData;
  final VoidCallback? onStart;
  final VoidCallback? onPro;
  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  String? picked;
  String win = '';
  bool prOpen = false;
  bool cardioMode = false;
  bool stepsMode = false;
  String? cardioAct;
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
        final hold = Eff.isHold(name);
        final sets = e.sets.where((x) => x.reps > 0 && (hold || Eff.load(e.name, x.kg) > 0)).toList();
        if (sets.isEmpty) continue;
        double best = 0, top = 0;
        for (final st in sets) {
          final ld = Eff.load(e.name, st.kg);
          final v = hold ? st.reps.toDouble() : _e1rm(ld, st.reps);
          if (v > best) best = v;
          if (hold ? v > top : ld > top) top = hold ? v : ld; // a hold's top set is its longest one, in seconds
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

  bool get _pro => data.isPro;

  String get _winKey {
    if (!_pro) return win == '1m' ? '1m' : '3m';
    return win.isEmpty ? 'all' : win;
  }

  List<_Pt> _applyWin(List<_Pt> pts) {
    final k = _winKey;
    if (k == 'all' || pts.length <= 2) return pts;
    final days = {'1m': 30, '3m': 90, '6m': 182}[k]!;
    final cutoff = pts.last.when.subtract(Duration(days: days));
    final w = pts.where((p) => !p.when.isBefore(cutoff)).toList();
    return w.length >= 2 ? w : pts.sublist(pts.length - 2);
  }

  Future<void> _choose(List<String> names) async {
    final cn = cardioActivityNames(data);
    final all = [...names, for (final c in cn) 'cardio:$c'];
    final v = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => _NamePicker(names: all),
    );
    if (v == null) return;
    setState(() {
      if (v.startsWith('cardio:')) {
        cardioMode = true;
        cardioAct = v.substring(7);
      } else {
        cardioMode = false;
        picked = v;
      }
    });
    widget.onKind?.call(v.startsWith('cardio:') ? 'Cardio' : 'Strength');
  }

  String _fmtDate(DateTime d) => '${d.day} ${_mon[d.month - 1]} ${d.year}';

  @override
  Widget build(BuildContext context) {
    if (widget.kind != null) {
      cardioMode = widget.kind == 'Cardio';
      stepsMode = widget.kind == 'Steps';
    }
    final names = _names();
    final nDone = data.done.length;
    final hasCardio = hasCardioHistory(data);
    final stepsOn = StepsCtl.I.supported;
    if (names.isEmpty && !hasCardio && !stepsOn && widget.kind == null) return _empty(nDone);
    final showSwitch = (hasCardio && names.isNotEmpty) || stepsOn;
    final kinds = <String>[if (names.isNotEmpty || !hasCardio) 'Strength', if (hasCardio) 'Cardio', if (stepsOn) 'Steps'];
    final kind = stepsMode ? 'Steps' : (cardioMode ? 'Cardio' : 'Strength');
    void setKind(String k) => setState(() {
          stepsMode = k == 'Steps';
          cardioMode = k == 'Cardio';
        });
    Widget seg(String label, bool on, bool cardioSide, VoidCallback tap) => Expanded(
          child: PressFx(child: GestureDetector(
            onTap: tap,
            child: Container(
              padding: EdgeInsets.symmetric(vertical: 9),
              decoration: BoxDecoration(color: on ? (label == 'Steps' ? Color(0x295FD0A3) : (cardioSide ? Color(0x294FC3D9) : panel3)) : Colors.transparent, borderRadius: BorderRadius.circular(11)),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                if (label == 'Cardio') Padding(padding: EdgeInsets.only(right: 6), child: Icon(Icons.favorite_rounded, size: 14, color: on ? Color(0xFF4FC3D9) : dim)),
                if (label == 'Steps') Padding(padding: EdgeInsets.only(right: 6), child: Icon(Icons.directions_walk_rounded, size: 14, color: on ? Color(0xFF5FD0A3) : dim)),
                Text(label, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: on ? (label == 'Steps' ? Color(0xFF5FD0A3) : (cardioSide ? Color(0xFF4FC3D9) : txt)) : dim)),
              ]),
            ),
          )),
        );
    Widget kindSwitch() => !showSwitch || widget.kind != null
        ? SizedBox.shrink()
        : Container(
            margin: EdgeInsets.only(bottom: 14),
            padding: EdgeInsets.all(3),
            decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(18)),
            child: Row(children: [
              for (final k in kinds) seg(k, kind == k, k != 'Strength', () => setKind(k)),
            ]),
          );
    if (stepsMode) {
      return ListView(padding: EdgeInsets.fromLTRB(16, 16, 16, 100), children: [kindSwitch(), StepsView()]);
    }
    if (names.isEmpty && !hasCardio && !cardioMode) {
      return ListView(padding: EdgeInsets.fromLTRB(16, 16, 16, 100), children: [kindSwitch(), EmptyPage(icon: Icons.show_chart_rounded, title: 'No lifts yet', text: 'Log an exercise and its chart starts here.', button: InsightsCtl.browse == null ? null : 'Browse templates', onTap: InsightsCtl.browse)]);
    }
    if (!cardioMode && names.isEmpty && widget.kind != null) {
      return ListView(padding: EdgeInsets.fromLTRB(16, 16, 16, 100), children: [EmptyPage(icon: Icons.show_chart_rounded, title: 'No lifts yet', text: 'Log an exercise and its chart starts here.', button: InsightsCtl.browse == null ? null : 'Browse templates', onTap: InsightsCtl.browse)]);
    }
    if (cardioMode || names.isEmpty) {
      return ListView(padding: EdgeInsets.fromLTRB(16, 16, 16, 100), children: [
        kindSwitch(),
        CardioProgress(
          data: data,
          act: cardioAct,
          onAdd: InsightsCtl.addCardio,
          onPick: () => _choose(names),
          onPro: widget.onPro ?? () {},
          uid: widget.uid,
          onData: widget.onData,
          onAct: (a) => setState(() => cardioAct = a),
        ),
      ]);
    }
    final name = (picked != null && names.any((x) => x.toLowerCase() == picked!.toLowerCase())) ? picked! : names.first;
    final hold = Eff.isHold(name);
    final all = _points(name);
    final vw = _pro ? view : 0;
    final pts = _bucket(_applyWin(all), vw);
    final showWeight = _pro && !hold && pts.length >= 2 && all.any((p) => p.top > 0);
    final trendCol = all.length >= 2 && all.last.e1rm < all.first.e1rm ? Color(0xFFE0645C) : gold; // red only when it went down
    final fac = hold ? 1.0 : data.factor;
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
    String d(double kg) => hold ? kg.round().toString() : data.w(kg);

    Widget delta(double now, double before) {
      final diff = now - before;
      if (diff.abs() < 0.05) return SizedBox.shrink();
      final up = diff > 0;
      return Container(
        margin: EdgeInsets.only(left: 8),
        padding: EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(color: (up ? ok : Color(0xFFC1443C)).withValues(alpha: .15), borderRadius: BorderRadius.circular(8)),
        child: Text('${up ? '▲' : '▼'} ${d(diff.abs())}', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: up ? ok : Color(0xFFE0645C))),
      );
    }

    final unit = hold ? 'sec' : data.unit;
    final up = last != null && prev != null ? last.e1rm - prev.e1rm : 0.0;
    return ListView(padding: EdgeInsets.fromLTRB(16, 16, 16, 100), children: [
      kindSwitch(),
      PressFx(child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _choose(names),
        child: Row(children: [
          ExPic(name: name, size: 56),
          SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: disp(23, h: 1.18)),
              if (muscle.isNotEmpty) Text(muscle, style: TextStyle(fontSize: 14, color: dim)),
            ]),
          ),
          Icon(Icons.keyboard_arrow_down_rounded, size: 28, color: dim),
        ]),
      )),
      SizedBox(height: 16),
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Flexible(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.bottomLeft, child: Text(d(bestE), style: disp(66, h: 1.1)))),
        SizedBox(width: 12),
        Padding(
          padding: EdgeInsets.only(bottom: 11),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (up.abs() >= .05) Text('${up > 0 ? 'up' : 'down'} ${d(up.abs())} $unit', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: up > 0 ? (okTxt) : (Pal.light ? Color(0xFFB23A32) : Color(0xFFE87C74)))),
            Row(children: [
              Text(hold ? 'seconds, best hold' : '$unit, likely best for 1 rep', style: TextStyle(fontSize: 14, color: dim)),
              if (!hold) InfoDot(data: data, term: '1rm'),
            ]),
          ]),
        ),
      ]),
      SizedBox(height: 14),
      if (all.length >= 2) _rangeRow(),
      Row(children: [
        Expanded(child: Text(page == 0 ? (hold ? 'Hold time' : 'Likely 1 rep max') : 'Weight and 1 rep max', style: TextStyle(fontSize: 14, color: dim))),
        if (last != null)
          PressFx(child: GestureDetector(
            onTap: () {
              if (!hold && all.length >= 2 && all.any((p) => p.top > 0)) {
                shareProgressCard(context,
                    name: name,
                    muscle: muscle,
                    pts: [for (final p in all) SharePt(p.when, p.e1rm, p.top)],
                    prCount: prs.length,
                    fmt: d,
                    unit: unit);
                return;
              }
              final dtxt = prev == null ? '' : ' (${last.e1rm >= prev.e1rm ? '+' : '-'}${d((last.e1rm - prev.e1rm).abs())} $unit vs last time)';
              Share.share(hold
                  ? 'My $name progress: latest hold ${d(last.top)} s, best ${d(bestE)} s$dtxt. Tracked with SaviorFit Logger.'
                  : 'My $name progress: top set ${d(last.top)} $unit, est. 1RM ${d(bestE)} $unit$dtxt. Tracked with SaviorFit Logger.');
            },
            child: Container(
              margin: EdgeInsets.only(right: 10),
              width: 40,
              height: 40,
              decoration: raisedDeco(20),
              child: Icon(Icons.ios_share, size: 17, color: txt),
            ),
          )),
        PressFx(child: GestureDetector(
          onTap: () {
            if (!_pro) {
              widget.onPro?.call();
              return;
            }
            setState(() => view = (view + 1) % 3);
          },
          child: Container(
            height: 40,
            padding: EdgeInsets.symmetric(horizontal: 14),
            decoration: raisedDeco(20),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Svg(svgCalendar, size: 14, color: txt),
              SizedBox(width: 7),
              Text(_views[vw], style: TextStyle(fontSize: 14, color: txt, fontWeight: FontWeight.w600)),
            ]),
          ),
        )),
      ]),
      SizedBox(height: 8),
      Container(
        height: 220,
        padding: EdgeInsets.fromLTRB(0, 8, 0, 4),
        child: pts.length < 2
            ? Center(child: Text(view == 0 ? 'Log this exercise once more to see a chart' : 'Not enough history for a ${view == 1 ? 'weekly' : 'monthly'} view yet', textAlign: TextAlign.center, style: TextStyle(color: faint, fontSize: 13)))
            : PageView(
                controller: pc,
                onPageChanged: (i) => setState(() => page = i),
                children: [
                  CustomPaint(size: Size.infinite, painter: _ChartPainter(pts, fac, bars: false, col: trendCol, weight: showWeight)),
                  CustomPaint(size: Size.infinite, painter: _ChartPainter(pts, fac, bars: true, col: trendCol, weight: showWeight, hold: hold)),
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
      if (!_pro && _freeCut(_points(name)) )
        Padding(padding: EdgeInsets.only(top: 8), child: Center(child: Text('Showing your last 3 months · Pro shows your full history', style: TextStyle(fontSize: 12.5, color: faint)))),
      SizedBox(height: 14),
      if (last != null)
        Container(
          padding: EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: line.withOpacity(.65)))),
          child: Row(children: [
            Text(hold ? 'Latest best hold' : 'Latest top set', style: TextStyle(fontSize: 15, color: txt)),
            if (!hold) InfoDot(data: data, term: 'topset'),
            Spacer(),
            Text('${d(last.top)} $unit', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: txt)),
            if (prev != null) delta(last.top, prev.top),
          ]),
        ),
      ..._tipBlock(name),
      ..._prSection(name, prs, hold),
    ]);
  }

  bool _freeCut(List<_Pt> all) => all.length > 2 && _applyWin(all).length < all.length;

  Widget _rangeRow() {
    final cur = _winKey;
    Widget b(String k, String t) {
      final locked = !_pro && (k == '6m' || k == 'all');
      final on = cur == k;
      return Expanded(
        child: PressFx(child: GestureDetector(
          onTap: () {
            if (locked) {
              widget.onPro?.call();
              return;
            }
            setState(() => win = k);
          },
          child: Container(
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: on ? panel : Colors.transparent, borderRadius: BorderRadius.circular(11)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (locked) Padding(padding: EdgeInsets.only(right: 4), child: Icon(Icons.lock_outline, size: 13, color: dim)),
              Text(t, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: on ? txt : dim)),
            ]),
          ),
        )),
      );
    }

    return Container(margin: EdgeInsets.only(bottom: 14), padding: EdgeInsets.all(3), decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(14)), child: Row(children: [b('1m', '1M'), b('3m', '3M'), b('6m', '6M'), b('all', 'All')]));
  }

  List<Widget> _tipBlock(String name) {
    if (!_pro) {
      return [
        Container(
          margin: EdgeInsets.only(bottom: 6),
          padding: EdgeInsets.all(16),
          decoration: cardDeco(),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(width: 36, height: 36, decoration: BoxDecoration(color: gold.withOpacity(.14), shape: BoxShape.circle), child: Icon(Icons.lock_outline, size: 18, color: gold)),
              SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text((data.trialStart != null && !data.isPro) ? 'Your trial has ended' : 'Unlock the full picture', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  Text(data.trialAvailable ? 'Free for 30 days · no card needed' : 'Get Pro to bring it all back', style: TextStyle(fontSize: 13, color: faint)),
                ]),
              ),
            ]),
            SizedBox(height: 12),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final t in ['Tips & Target', 'All-time charts', 'Weekly & monthly', 'Weight trend'])
                Container(padding: EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(12)), child: Text(t, style: TextStyle(fontSize: 12.5, color: dim))),
            ]),
            SizedBox(height: 12),
            PressFx(child: GestureDetector(
              onTap: widget.onPro,
              child: Container(
                height: 50,
                alignment: Alignment.center,
                decoration: goldDeco(25),
                child: Text(data.trialAvailable ? 'Try Pro free' : 'Go Pro', style: TextStyle(fontFamily: 'Figtree', fontSize: 16, fontWeight: FontWeight.w700, color: ink)),
              ),
            )),
          ]),
        ),
      ];
    }
    final entry = mostRecentEntry(data, name);
    final tip = entry == null ? null : overloadTip(data, entry);
    if (tip == null) return [];
    var detail = tip.detail;
    if (tip.target.isNotEmpty) {
      final m = RegExp(r'\.\s+[A-Z]').firstMatch(detail);
      if (m != null) detail = detail.substring(0, m.start + 1);
    }
    return [
      Container(
        margin: EdgeInsets.only(bottom: 6),
        padding: EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: cardDeco(22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Next time', style: disp(19)),
          SizedBox(height: 8),
          Text.rich(TextSpan(children: [
            TextSpan(text: '${tip.headline}: ', style: TextStyle(fontWeight: FontWeight.w700)),
            TextSpan(text: detail, style: TextStyle(color: dim)),
          ]), style: TextStyle(fontSize: 13.5, height: 1.45)),
          if (tip.target.isNotEmpty)
            Container(
              margin: EdgeInsets.only(top: 10),
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: raisedDeco(14),
              child: Text(tip.target, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Pal.light ? Color(0xFF8A5C00) : gold)),
            ),
        ]),
      ),
    ];
  }

  List<Widget> _prSection(String name, List<_Pr> newestFirst, bool hold) {
    final asc = newestFirst.reversed.toList();
    final can = asc.length > 1;
    final open = can && prOpen;
    final u = hold ? 's' : data.unit;
    final rows = <({_Pr p, String chip})>[];
    for (int i = 0; i < asc.length; i++) {
      final p = asc[i];
      var chip = '';
      if (i > 0) {
        final pr = asc[i - 1];
        final dw = ((p.kg - pr.kg) * data.factor * 10).round() / 10;
        if (!hold && dw > 0) {
          chip = '+${dw == dw.roundToDouble() ? dw.round() : dw} $u';
        } else if (p.reps > pr.reps) {
          final dr = p.reps - pr.reps;
          chip = hold ? '+${dr}s' : '+$dr rep${dr > 1 ? 's' : ''}';
        }
      }
      rows.add((p: p, chip: chip));
    }
    var shown = rows.reversed.toList();
    final total = shown.length;
    if (can && !open) shown = shown.take(1).toList();
    return [
      PressFx(child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: can ? () => setState(() => prOpen = !prOpen) : null,
        child: Padding(
          padding: EdgeInsets.only(top: 14, bottom: 8),
          child: Row(children: [
            Text('Personal records', style: disp(19)),
            InfoDot(data: data, term: 'records'),
            Spacer(),
            if (can) ...[
              Text('$total in total', style: TextStyle(fontSize: 14, color: dim)),
              Icon(open ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded, color: gold, size: 20),
            ],
          ]),
        ),
      )),
      if (asc.isEmpty)
        Text('No PRs yet. Your next heavier or stronger set will be your first.', style: TextStyle(color: faint, fontSize: 13))
      else
        Container(
          padding: EdgeInsets.fromLTRB(16, 6, 16, 6),
          decoration: cardDeco(22),
          child: Column(children: [
            for (int i = 0; i < shown.length; i++)
              Container(
                padding: EdgeInsets.symmetric(vertical: 11),
                decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: line))),
                child: Row(children: [
                  Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: i == 0 ? gold : faint)),
                  SizedBox(width: 12),
                  SizedBox(width: 70, child: Text(_fmtShort(shown[i].p.when), style: TextStyle(fontSize: 13, color: faint))),
                  Expanded(
                    child: Text.rich(TextSpan(children: [
                      TextSpan(text: '${hold ? shown[i].p.reps.toString() : data.w(shown[i].p.kg)}${hold ? ' s' : ' ${data.unit} × ${shown[i].p.reps}'}', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                      if (i == 0 && asc.length > 1) TextSpan(text: '  Latest', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: goldTxt)),
                    ])),
                  ),
                  if (shown[i].chip.isNotEmpty) Text(shown[i].chip, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: okTxt)),
                ]),
              ),
          ]),
        ),
      if (can && !open)
        PressFx(child: GestureDetector(
          onTap: () => setState(() => prOpen = true),
          child: Padding(padding: EdgeInsets.only(top: 10), child: Center(child: Text('Show all $total ⌄', style: TextStyle(fontSize: 13, color: goldTxt, fontWeight: FontWeight.w700)))),
        )),
    ];
  }

  String _fmtShort(DateTime d) => '${d.day} ${_mon[d.month - 1]}';

  /// Web app empty state: "Your progress starts here" with steps toward the first 3 sessions.
  Widget _empty(int n) {
    final shown = n.clamp(0, 3);
    return ListView(padding: EdgeInsets.fromLTRB(16, 40, 16, 130), children: [
      Container(
        padding: EdgeInsets.all(22),
        decoration: cardDeco(22),
        child: Column(children: [
          Text('Your progress starts here', textAlign: TextAlign.center, style: TextStyle(fontFamily: 'Figtree', fontSize: 22, fontWeight: FontWeight.w600)),
          SizedBox(height: 8),
          Text('Log a few sessions and your charts and records appear.', textAlign: TextAlign.center, style: TextStyle(color: faint, fontSize: 13, height: 1.4)),
          SizedBox(height: 18),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(value: shown / 3, minHeight: 6, backgroundColor: panel2, color: gold),
          ),
          SizedBox(height: 8),
          Text('$shown of 3 sessions', style: TextStyle(fontSize: 13, color: dim)),
          SizedBox(height: 18),
          if (widget.onStart != null)
            PressFx(child: GestureDetector(
              onTap: widget.onStart,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 26, vertical: 12),
                decoration: goldDeco(14),
                child: Text('Start session ${shown + 1}', style: TextStyle(fontFamily: 'Figtree', fontSize: 15, fontWeight: FontWeight.w600, color: ink)),
              ),
            )),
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
                leading: l[i].startsWith('cardio:') ? Icon(Icons.favorite, color: Color(0xFF4FC3D9), size: 22) : ExPic(name: l[i], size: 38),
                title: Text(l[i].startsWith('cardio:') ? l[i].substring(7) : l[i]),
                subtitle: l[i].startsWith('cardio:') ? Text('Cardio', style: TextStyle(fontSize: 12.5, color: faint)) : null,
                onTap: () => Navigator.pop(ctx, l[i]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// The gap between two chart lines: 1, 2, 5, 10, 20, 50... with at most 5 gaps.
double chartStep(double range) {
  var s = 1.0;
  for (var i = 0; s * 5 < range; i++) {
    s *= i % 3 == 1 ? 2.5 : 2;
  }
  return s;
}

class _ChartPainter extends CustomPainter {
  _ChartPainter(this.pts, this.f, {required this.bars, this.col = const Color(0xFFF2B134), this.weight = false, this.hold = false});
  final bool hold; // one bar: the seconds
  final List<_Pt> pts;
  final double f;
  final bool bars;
  final Color col;
  final bool weight;

  void _text(Canvas c, String t, Offset o, {Color? col, double sz = 12, bool center = false, bool right = false, bool bold = false}) {
    final tp = TextPainter(text: TextSpan(text: t, style: TextStyle(fontFamily: 'Figtree', color: col ?? dim, fontSize: sz, fontWeight: bold ? FontWeight.w600 : FontWeight.w400)), textDirection: TextDirection.ltr)..layout();
    var dx = o.dx;
    if (center) dx -= tp.width / 2;
    if (right) dx -= tp.width;
    tp.paint(c, Offset(dx, o.dy - tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    const left = 34.0, bottom = 22.0, top = 8.0;
    final ends = !bars; // the line says its own name at the end
    final w = size.width - left - (ends ? 50 : 0);
    final h = size.height - bottom - top;
    double maxV = 0;
    for (final p in pts) {
      final a = ((bars || weight) && !hold ? p.top : p.e1rm) * f;
      final b = p.e1rm * f;
      if (a > maxV) maxV = a;
      if (b > maxV) maxV = b;
    }
    double minV = 0;
    if (!bars) {
      minV = pts.map((p) => (weight && p.top > 0 ? (p.top < p.e1rm ? p.top : p.e1rm) : p.e1rm) * f).reduce((a, b) => a < b ? a : b);
      final pad = (maxV - minV) * .15 + 1;
      minV = (minV - pad).clamp(0, maxV);
      maxV += pad;
    } else {
      maxV *= 1.1;
    }
    if (maxV - minV < 1) maxV = minV + 1;
    double y(double v) => top + h - (v - minV) / (maxV - minV) * h;

    // lines on whole numbers (60, 62, 64), so a point always sits where its number says
    final grid = Paint()..color = line.withValues(alpha: .6)..strokeWidth = 1;
    final st = chartStep(maxV - minV);
    for (var v = (minV / st).ceil() * st; v <= maxV + .001; v += st) {
      canvas.drawLine(Offset(left, y(v)), Offset(left + w, y(v)), grid);
      _text(canvas, v.round().toString(), Offset(left - 6, y(v)), right: true);
    }
    final n = pts.length;
    double x(int i) => ends && n > 1 ? left + 6 + (w - 12) * i / (n - 1) : left + (n == 1 ? w / 2 : w * (i + .5) / n);

    if (bars) {
      final bw = (w / n * .32).clamp(3.0, 14.0);
      for (int i = 0; i < n; i++) {
        final cx = x(i);
        final r1 = Rect.fromLTRB(cx - bw - 1, y(pts[i].top * f), cx - 1, y(minV));
        final r2 = Rect.fromLTRB(hold ? cx - bw / 2 : cx + 1, y(pts[i].e1rm * f), hold ? cx + bw / 2 : cx + bw + 1, y(minV));
        if (!hold) canvas.drawRRect(RRect.fromRectAndCorners(r1, topLeft: Radius.circular(3), topRight: Radius.circular(3)), Paint()..color = txt.withValues(alpha: .85));
        canvas.drawRRect(RRect.fromRectAndCorners(r2, topLeft: Radius.circular(3), topRight: Radius.circular(3)), Paint()..color = gold);
      }
    } else {
      if (weight) {
        final wp = Path();
        for (int i = 0; i < n; i++) {
          final o = Offset(x(i), y(pts[i].top * f));
          i == 0 ? wp.moveTo(o.dx, o.dy) : wp.lineTo(o.dx, o.dy);
        }
        canvas.drawPath(wp, Paint()..color = dim..style = PaintingStyle.stroke..strokeWidth = 2.2..strokeJoin = StrokeJoin.round);
        for (int i = 0; i < n; i++) {
          canvas.drawCircle(Offset(x(i), y(pts[i].top * f)), i == n - 1 ? 4.5 : 2.6, Paint()..color = dim);
        }
      }
      final path = Path();
      for (int i = 0; i < n; i++) {
        final o = Offset(x(i), y(pts[i].e1rm * f));
        i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
      }
      final fill = Path.from(path)..lineTo(x(n - 1), top + h)..lineTo(x(0), top + h)..close();
      canvas.drawPath(
        fill,
        Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [col.withValues(alpha: .28), col.withValues(alpha: 0)]).createShader(Rect.fromLTWH(left, top, w, h)),
      );
      canvas.drawPath(path, Paint()..color = col..style = PaintingStyle.stroke..strokeWidth = 3.2..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round);
      for (int i = 0; i < n; i++) {
        final o = Offset(x(i), y(pts[i].e1rm * f));
        canvas.drawCircle(o, i == n - 1 ? 5.5 : 2.8, Paint()..color = col);
      }
      final a = y(pts[n - 1].e1rm * f);
      var b = weight ? y(pts[n - 1].top * f) : a;
      if (weight && (b - a).abs() < 16) b = a + 16;
      _text(canvas, hold ? 'Time' : 'Max', Offset(left + w + 4, a), col: Pal.light ? txt : col, sz: 13, bold: true);
      if (weight) _text(canvas, 'Top set', Offset(left + w + 4, b), col: dim, sz: 13, bold: true);
    }
    // x labels: first, middle, last (never crowded)
    final idx = <int>{0, n ~/ 2, n - 1};
    for (final i in idx) {
      _text(canvas, pts[i].label, Offset(x(i).clamp(left + 14, size.width - 16), size.height - 8), center: true);
    }
  }

  @override
  bool shouldRepaint(covariant _ChartPainter old) => old.pts != pts || old.bars != bars || old.f != f || old.col != col || old.weight != weight;
}
