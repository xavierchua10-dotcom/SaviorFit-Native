import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'cardio_progress.dart';
import 'ex_lib.dart';
import 'ex_pic.dart';
import 'celebrate.dart';
import 'models.dart';
import 'pro.dart';
import 'steps.dart';
import 'tap_chart.dart';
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
  bool topSet = false; // the chart shows the top set instead of the 1 rep max
  bool asBars = false;
  bool whyOpen = false; // the whole tip
  int? sel; // the point you tapped (null = the newest)

  UserData get data => widget.data;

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
    final all = [...names, if (cn.length > 1) 'cardio:__all', for (final c in cn) 'cardio:$c'];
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
        sel = null;
        whyOpen = false;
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
          onPick: () => _choose(widget.kind != null ? const [] : names),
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
    final canTop = !hold && all.any((p) => p.top > 0);
    final showTop = topSet && canTop && _pro;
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

    final unit = hold ? 'sec' : data.unit;
    final at = pts.isEmpty ? 0 : (sel ?? pts.length - 1).clamp(0, pts.length - 1);
    double val(_Pt p) => showTop ? p.top : p.e1rm;
    final now = pts.isEmpty ? 0.0 : val(pts[at]);
    final diff = at > 0 ? now - val(pts[at - 1]) : 0.0;
    final bestV = all.isEmpty ? 0.0 : all.map(val).reduce((a, b) => a > b ? a : b);
    String when(int i) => vw == 0 ? _fmtShort(pts[i].when) : (vw == 1 ? 'Week of ${pts[i].label}' : pts[i].label);
    void share() {
      if (last == null) return;
      if (!hold && all.length >= 2 && all.any((p) => p.top > 0)) {
        shareProgressCard(context, name: name, muscle: muscle, pts: [for (final p in all) SharePt(p.when, p.e1rm, p.top)], prCount: prs.length, fmt: d, unit: unit);
        return;
      }
      final dtxt = prev == null ? '' : ' (${last.e1rm >= prev.e1rm ? '+' : '-'}${d((last.e1rm - prev.e1rm).abs())} $unit vs last time)';
      Share.share(hold
          ? 'My $name progress: latest hold ${d(last.top)} s, best ${d(bestE)} s$dtxt. Tracked with SaviorFit Logger.'
          : 'My $name progress: top set ${d(last.top)} $unit, est. 1RM ${d(bestE)} $unit$dtxt. Tracked with SaviorFit Logger.');
    }

    final red = Pal.light ? Color(0xFFB23A32) : Color(0xFFE87C74);
    return ListView(padding: EdgeInsets.fromLTRB(16, 14, 16, 100), children: [
      kindSwitch(),
      Container(
        padding: EdgeInsets.fromLTRB(16, 14, 16, 12),
        decoration: cardDeco(),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: PressFx(child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _choose(names),
                child: Row(children: [
                  if (ExPic.has(name)) ...[ExPic(name: name, size: 46), SizedBox(width: 12)],
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 18.5, height: 1.15, fontWeight: FontWeight.w700, color: txt)),
                      if (muscle.isNotEmpty) Text(muscle, style: TextStyle(fontSize: 14, color: dim)),
                    ]),
                  ),
                  SizedBox(width: 6),
                  Icon(Icons.keyboard_arrow_down_rounded, size: 25, color: dim),
                ]),
              )),
            ),
            ChartMenuBtn(onTap: () => _chartMenu(hold: hold, onShare: last == null ? null : share)),
          ]),
          if (canTop) ...[
            SizedBox(height: 13),
            ChartTabs(options: const ['1 rep max', 'Top set'], locked: _pro ? const {} : const {1}, selected: showTop ? 1 : 0, onChanged: (i) {
              if (i == 1 && !_pro) {
                widget.onPro?.call();
                return;
              }
              setState(() => topSet = i == 1);
            }),
          ],
          SizedBox(height: 14),
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text.rich(TextSpan(children: [TextSpan(text: d(now), style: disp(49, h: 1.1)), TextSpan(text: ' $unit', style: disp(25))]), maxLines: 1),
              ),
            ),
            if (diff.abs() >= .05) ...[
              SizedBox(width: 10),
              Text('${diff > 0 ? '▲' : '▼'} ${d(diff.abs())}', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, color: diff > 0 ? okTxt : red)),
            ],
            SizedBox(width: 10),
            Text(pts.isEmpty ? '' : when(at), style: TextStyle(fontSize: 14, color: dim)),
          ]),
          if (now < bestV - .05) Text('Best so far ${d(bestV)} $unit', style: TextStyle(fontSize: 14, color: dim)),
          SizedBox(height: 6),
          if (pts.length < 2)
            SizedBox(height: 110, child: Center(child: Text(vw == 0 ? 'Log this exercise once more to see a chart' : 'Not enough history for a ${vw == 1 ? 'weekly' : 'monthly'} view yet', textAlign: TextAlign.center, style: TextStyle(color: dim, fontSize: 14))))
          else
            TapChart(
              values: [for (final p in pts) val(p) * fac],
              labels: [for (int i = 0; i < pts.length; i++) vw == 0 ? _fmtShort(pts[i].when) : pts[i].label],
              color: gold,
              bars: asBars,
              selected: at,
              picked: sel != null,
              semantics: '$name over time',
              onSelect: (i) => setState(() => sel = sel == i ? null : i),
            ),
          if (all.length >= 2) ...[SizedBox(height: 8), _rangeRow()],
          if (!_pro && _freeCut(all))
            Padding(padding: EdgeInsets.only(top: 8), child: Center(child: Text('Showing your last 3 months. Pro shows your full history.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: dim)))),
          if (!_pro && canTop && last != null)
            Container(
              margin: EdgeInsets.only(top: 10),
              padding: EdgeInsets.only(top: 11, bottom: 3),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: line))),
              child: Row(children: [
                Text('Latest top set', style: TextStyle(fontSize: 14.5, color: dim)),
                Spacer(),
                Text('${d(last.top)} $unit', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, color: txt)),
                if (prev != null && (last.top - prev.top).abs() >= .05) Text('  ${last.top > prev.top ? '▲' : '▼'} ${d((last.top - prev.top).abs())}', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: last.top > prev.top ? okTxt : red)),
              ]),
            ),
        ]),
      ),
      ..._tipBlock(name),
      ..._prSection(name, prs, hold),
    ]);
  }

  /// Everything that used to sit around the chart: how points are grouped, line or bars, share, and what the words mean.
  void _chartMenu({required bool hold, VoidCallback? onShare}) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 22, 20, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Chart', style: disp(25)),
            SizedBox(height: 12),
            Text('One point for each', style: TextStyle(fontSize: 14.5, color: dim)),
            SizedBox(height: 8),
            ChartTabs(options: _views, locked: _pro ? const {} : const {1, 2}, selected: _pro ? view : 0, onChanged: (i) {
              Navigator.pop(ctx);
              if (i > 0 && !_pro) {
                widget.onPro?.call();
                return;
              }
              setState(() {
                view = i;
                sel = null;
              });
            }),
            SizedBox(height: 6),
            SheetRow(icon: asBars ? Icons.show_chart_rounded : Icons.bar_chart_rounded, title: asBars ? 'Show as a line' : 'Show as bars', onTap: () {
              Navigator.pop(ctx);
              setState(() => asBars = !asBars);
            }),
            if (onShare != null)
              SheetRow(icon: Icons.ios_share, title: 'Share this progress', last: hold, onTap: () {
                Navigator.pop(ctx);
                onShare();
              }),
            if (!hold) ...[
              SheetRow(icon: Icons.info_outline_rounded, title: 'What is 1 rep max?', onTap: () {
                Navigator.pop(ctx);
                Celebrate.showInfo(context, data, '1rm');
              }),
              SheetRow(icon: Icons.info_outline_rounded, title: 'What is a top set?', last: true, onTap: () {
                Navigator.pop(ctx);
                Celebrate.showInfo(context, data, 'topset');
              }),
            ],
          ]),
        ),
      ),
    );
  }

  bool _freeCut(List<_Pt> all) => all.length > 2 && _applyWin(all).length < all.length;

  Widget _rangeRow() {
    const keys = ['1m', '3m', '6m', 'all'];
    return ChartTabs(
      plain: true,
      options: const ['1M', '3M', '6M', 'All'],
      locked: _pro ? const {} : const {2, 3},
      selected: keys.indexOf(_winKey),
      onChanged: (i) {
        if (!_pro && i > 1) {
          widget.onPro?.call();
          return;
        }
        setState(() {
          win = keys[i];
          sel = null;
        });
      },
    );
  }

  List<Widget> _tipBlock(String name) {
    if (!_pro) {
      return [
        Container(
          margin: EdgeInsets.only(top: 10),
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
    // the first sentence says why; a tap shows the rest
    final cutAt = RegExp(r'\.\s+[A-Z]').firstMatch(tip.detail);
    var short = cutAt == null ? tip.detail : tip.detail.substring(0, cutAt.start + 1);
    final rest = cutAt == null ? '' : tip.detail.substring(cutAt.start + 1);
    final did = RegExp(r'^Top set: (.+)\.$').firstMatch(short);
    if (did != null) short = 'You did ${did.group(1)} last time.';
    var target = tip.target.replaceFirst(RegExp(r'^(Target:|Maintain)\s*'), '').replaceFirst(' next session', '');
    final exact = RegExp(r'^([\d.]+ (?:kg|lb)), aim for (\d+) reps$').firstMatch(target);
    if (exact != null) target = '${exact.group(1)} \u00d7 ${exact.group(2)}';
    return [
      PressFx(child: GestureDetector(
        onTap: cutAt == null ? null : () => setState(() => whyOpen = !whyOpen),
        child: Container(
          margin: EdgeInsets.only(top: 10),
          padding: EdgeInsets.fromLTRB(16, 14, 16, 16),
          decoration: cardDeco(),
          child: AnimatedSize(
            duration: Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Icon(Icons.lightbulb_outline_rounded, size: 21, color: goldTxt),
                SizedBox(width: 8),
                Expanded(child: Text('Tip for next time', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: goldTxt))),
                if (cutAt != null) Icon(whyOpen ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded, size: 23, color: dim),
              ]),
              SizedBox(height: 9),
              Text(tip.headline, style: TextStyle(fontSize: 20, height: 1.2, fontWeight: FontWeight.w700, color: txt)),
              if (target.isNotEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    margin: EdgeInsets.only(top: 10),
                    padding: EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                    decoration: raisedDeco(13),
                    child: Text(target, style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: txt)),
                  ),
                ),
              SizedBox(height: 10),
              Text(whyOpen ? short + rest : short, style: TextStyle(fontSize: 14.5, height: 1.45, color: dim)),
            ]),
          ),
        ),
      )),
    ];
  }

  List<Widget> _prSection(String name, List<_Pr> newestFirst, bool hold) {
    final asc = newestFirst.reversed.toList();
    final can = asc.length > 3;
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
    if (can && !open) shown = shown.take(3).toList();
    return [
      Container(
        margin: EdgeInsets.only(top: 10),
        padding: EdgeInsets.fromLTRB(16, 8, 16, asc.isEmpty ? 16 : 6),
        decoration: cardDeco(),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            height: 38,
            child: Row(children: [
              Text('Records', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: txt)),
              InfoDot(data: data, term: 'records'),
              Spacer(),
              if (can)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => prOpen = !prOpen),
                  child: Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text(open ? 'Show less' : 'See all $total', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: goldTxt))),
                ),
            ]),
          ),
          if (asc.isEmpty) Text('No records yet. Your next heavier or stronger set will be your first.', style: TextStyle(color: dim, fontSize: 14.5, height: 1.4)),
          for (int i = 0; i < shown.length; i++)
            Container(
              constraints: BoxConstraints(minHeight: 46),
              decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: line))),
              child: Row(children: [
                SizedBox(width: 62, child: Text(_fmtShort(shown[i].p.when), style: TextStyle(fontSize: 14, color: dim))),
                Expanded(child: Text('${hold ? shown[i].p.reps.toString() : data.w(shown[i].p.kg)}${hold ? ' s' : ' ${data.unit} \u00d7 ${shown[i].p.reps}'}', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15.5, color: txt))),
                if (shown[i].chip.isNotEmpty) Text(shown[i].chip, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: okTxt)),
              ]),
            ),
        ]),
      ),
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
                title: Text(l[i] == 'cardio:__all' ? 'All cardio' : (l[i].startsWith('cardio:') ? l[i].substring(7) : l[i])),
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
