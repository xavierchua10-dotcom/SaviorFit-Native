import 'package:flutter/material.dart';

import 'cardio_view.dart';
import 'models.dart';
import 'repo.dart';
import 'tap_chart.dart';
import 'pro.dart';
import 'theme.dart';
import 'widgets.dart';

Color get _cpColor => Pal.light ? const Color(0xFF1B7F98) : blue;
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
  CardioProgress({super.key, required this.data, required this.act, required this.onPick, required this.onPro, required this.onAct, this.uid, this.onData, this.onAdd});
  final VoidCallback? onAdd;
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
  int? sel; // the bar you tapped (null = the newest)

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
      return EmptyPage(icon: Icons.directions_run_rounded, title: 'No cardio yet', text: 'Log a run, a walk or a ride. The goal is 150 minutes a week.', button: widget.onAdd == null ? null : 'Add cardio', onTap: widget.onAdd);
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
    items = items.where((p) => mt == 'time' || (_val(p, mt) ?? 0) > 0).toList(); // only the days that have this number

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

    String big(double v) => mt == 'time' ? _clock(v * 60) : (mt == 'dist' ? '${(v * 100).round() / 100}' : _clock(v));
    final small = mt == 'time' ? 'min' : (mt == 'dist' ? u : '/$u');
    final at = items.isEmpty ? 0 : (sel ?? items.length - 1).clamp(0, items.length - 1);
    final pbs = <(String, String, String, String)>[
      if (longest != null) (_clock(longest.sec), longest.sec >= 3600 ? 'h' : 'min', 'longest', dshort(longest.t)),
      if (furthest != null) ('${(kmD(furthest.km) * 100).round() / 100}', u, 'furthest', dshort(furthest.t)),
      if (fastPace != null) (_clock(fastPace), '/$u', 'fastest', dshort(fastDate)),
    ];

    void menu() {
      showModalBottomSheet<void>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 22, 20, 12),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Chart', style: disp(25)),
              SizedBox(height: 12),
              Text('One bar for each', style: TextStyle(fontSize: 14.5, color: dim)),
              SizedBox(height: 8),
              ChartTabs(options: const ['Session', 'Week', 'Month'], locked: pro ? const {} : const {1, 2}, selected: const ['session', 'week', 'month'].indexOf(rg), onChanged: (i) {
                Navigator.pop(ctx);
                if (i > 0 && !pro) {
                  widget.onPro();
                  return;
                }
                setState(() {
                  range = const ['session', 'week', 'month'][i];
                  sel = null;
                });
              }),
              SizedBox(height: 6),
              SheetRow(icon: Icons.flag_outlined, title: 'Change weekly goal', last: true, onTap: () {
                Navigator.pop(ctx);
                cardioGoalSheet(context, d, widget.uid, widget.onData);
              }),
            ]),
          ),
        ),
      );
    }

    final tabs = [('time', 'Time'), if (anyDist) ('dist', 'Distance'), if (canPace) ('pace', 'Pace')];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _CpWeek(data: widget.data, uid: widget.uid, onData: widget.onData),
      SizedBox(height: 10),
      Container(
        padding: EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: cardDeco(),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: PressFx(child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: acts.length > 1 ? widget.onPick : null,
                child: Row(children: [
                  Container(width: 46, height: 46, decoration: BoxDecoration(color: _cpColor.withOpacity(.16), borderRadius: BorderRadius.circular(14)), child: Icon(Icons.directions_run_rounded, color: _cpColor, size: 25)),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(actName ?? 'All cardio', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 18.5, height: 1.15, fontWeight: FontWeight.w700, color: txt)),
                      Text('${all.length} session${all.length == 1 ? '' : 's'}', style: TextStyle(fontSize: 14, color: dim)),
                    ]),
                  ),
                  if (acts.length > 1) ...[SizedBox(width: 6), Icon(Icons.keyboard_arrow_down_rounded, size: 25, color: dim)],
                ]),
              )),
            ),
            ChartMenuBtn(onTap: menu),
          ]),
          if (tabs.length > 1) ...[
            SizedBox(height: 13),
            ChartTabs(options: [for (final t in tabs) t.$2], selected: tabs.indexWhere((t) => t.$1 == mt), onChanged: (i) => setState(() {
                  metric = tabs[i].$1;
                  sel = null;
                })),
          ],
          SizedBox(height: 14),
          if (items.isEmpty)
            SizedBox(height: 120, child: Center(child: Text('Nothing logged here in this time yet.', textAlign: TextAlign.center, style: TextStyle(color: dim, fontSize: 14))))
          else ...[
            Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text.rich(TextSpan(children: [TextSpan(text: big(_val(items[at], mt)!), style: disp(49, h: 1.1)), TextSpan(text: ' $small', style: disp(25))]), maxLines: 1),
                ),
              ),
              SizedBox(width: 10),
              Text(rg == 'week' ? 'Week of ${items[at].label}' : items[at].label, style: TextStyle(fontSize: 14, color: dim)),
            ]),
            SizedBox(height: 6),
            TapChart(
              values: [for (final p in items) _val(p, mt)!],
              labels: [for (final p in items) p.label],
              color: _cpColor,
              bars: mt != 'pace',
              time: mt == 'pace',
              selected: at,
              picked: sel != null,
              semantics: '${actName ?? 'Cardio'} over time',
              onSelect: (i) => setState(() => sel = sel == i ? null : i),
            ),
          ],
          if (!pro && win.length < all.length) Padding(padding: EdgeInsets.only(top: 10), child: Text('Showing your last 3 months. Pro shows your full history.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: dim))),
        ]),
      ),
      SizedBox(height: 10),
      Container(
        padding: EdgeInsets.fromLTRB(16, 15, 16, 14),
        decoration: cardDeco(),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Your bests', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: txt)),
          SizedBox(height: 11),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (int i = 0; i < pbs.length; i++) ...[
              if (i > 0) SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text.rich(TextSpan(children: [TextSpan(text: pbs[i].$1, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: txt)), TextSpan(text: ' ${pbs[i].$2}', style: TextStyle(fontSize: 13, color: dim))]), maxLines: 1),
                  ),
                  Text(pbs[i].$3, style: TextStyle(fontSize: 13.5, color: dim)),
                  Text(pbs[i].$4, style: TextStyle(fontSize: 13.5, color: dim)),
                ]),
              ),
            ],
          ]),
          Container(height: 1, margin: EdgeInsets.symmetric(vertical: 12), color: line),
          Text('${tMin >= 120 ? '${(tMin / 6).round() / 10} h' : '$tMin min'}${tKm > 0 ? ' and ${(kmD(tKm) * 100).round() / 100} $u' : ''} in total', style: TextStyle(fontSize: 14, color: dim)),
        ]),
      ),
    ]);
  }
}


/// "This week" card on the cardio Progress page: minutes vs the weekly goal plus a box per day.
class _CpWeek extends StatelessWidget {
  _CpWeek({required this.data, this.uid, this.onData});
  final UserData data;
  final String? uid;
  final void Function(UserData)? onData;

  @override
  Widget build(BuildContext context) {
    final w = computeWeeklyCardio(data), goal = cardioGoalMin(data);
    final mins = (w.totalSec / 60).round(), left = goal - mins;
    return PressFx(child: GestureDetector(
      onTap: () => cardioGoalSheet(context, data, uid, onData),
      child: Container(
        padding: EdgeInsets.fromLTRB(16, 15, 16, 16),
        decoration: cardDeco(),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text('This week', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: txt)))),
            SizedBox(width: 8),
            for (var i = 0; i < 7; i++)
              Container(
                width: 22,
                height: 22,
                margin: EdgeInsets.only(left: 3),
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: w.days[i] > 0 ? blue : panel2),
                child: Text('MTWTFSS'[i], style: TextStyle(fontSize: 12.5, height: 1, fontWeight: FontWeight.w600, color: w.days[i] > 0 ? Color(0xFF06232B) : dim)),
              ),
          ]),
          SizedBox(height: 10),
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Text('$mins', style: disp(38, h: 1.15, color: _cpColor)),
            SizedBox(width: 7),
            Expanded(child: Text('of $goal min', style: TextStyle(fontSize: 15.5, color: txt))),
            Text(left > 0 ? '$left to go' : 'Goal hit', style: TextStyle(fontSize: 14, color: left > 0 ? dim : okTxt)),
          ]),
          SizedBox(height: 9),
          ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: goal <= 0 ? 0 : (mins / goal).clamp(0.0, 1.0).toDouble(), minHeight: 8, color: _cpColor, backgroundColor: panel2)),
        ]),
      ),
    ));
  }
}

/// Pick how many cardio minutes you want each week.
Future<void> cardioGoalSheet(BuildContext context, UserData data, String? uid, void Function(UserData)? onData) async {
  final now = cardioGoalMin(data);
  final g = await showModalBottomSheet<int>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 22, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Weekly cardio goal', style: disp(25)),
          SizedBox(height: 4),
          Text('Minutes each week. 150 is the usual advice.', style: TextStyle(fontSize: 15, color: dim)),
          SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final v in const [90, 120, 150, 200, 300])
              PressFx(child: GestureDetector(
                onTap: () => Navigator.pop(ctx, v),
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  decoration: v == now ? goldDeco(15) : raisedDeco(15),
                  child: Text('$v min', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: v == now ? inkOnGold : txt)),
                ),
              )),
          ]),
        ]),
      ),
    ),
  );
  if (g == null || g == now) return;
  onData?.call(data.copyWith(settingsPatch: {'cardioGoalMin': g}));
  if (uid == null) return;
  try {
    await Repo(uid).setSetting('cardioGoalMin', g);
  } catch (_) {}
}
