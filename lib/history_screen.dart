import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'ex_pic.dart';
import 'export.dart';
import 'history_extra.dart';
import 'ex_lib.dart';
import 'models.dart';
import 'insights_tab.dart';
import 'theme.dart';
import 'widgets.dart';

const _oswald = 'Figtree';

class HistoryScreen extends StatefulWidget {
  HistoryScreen({super.key, required this.data, required this.uid, required this.onReload, required this.onGoLog});
  final UserData data;
  final String uid;
  final Future<void> Function() onReload;
  final VoidCallback onGoLog;
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  bool cal = false;
  DateTimeRange? range;
  String query = '';
  final Map<String, bool> open = {};
  late DateTime month = DateTime(DateTime.now().year, DateTime.now().month, 1);
  late String selDay = _key(DateTime.now());

  static String _key(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Map<String, List<WorkoutSession>> get byDay {
    final m = <String, List<WorkoutSession>>{};
    for (final s in widget.data.done) {
      if (s.when == null) continue;
      m.putIfAbsent(_key(s.when!), () => []).add(s);
    }
    return m;
  }

  static const _mon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  static String _short(DateTime d) => '${d.day} ${_mon[d.month - 1]}';
  static DateTime _monday(DateTime d) {
    final x = DateTime(d.year, d.month, d.day);
    return x.subtract(Duration(days: x.weekday - 1));
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Set<String>>(valueListenable: hiddenSessions, builder: (context, hidden, _) => _page(context, hidden));

  Widget _page(BuildContext context, Set<String> hidden) {
    final data = widget.data;
    final q = query.trim().toLowerCase();
    final all = data.done.where((s) => !hidden.contains(s.id)).toList();
    bool inRange(WorkoutSession s) {
      final r = range;
      if (r == null || s.when == null) return true;
      final day = DateTime(s.when!.year, s.when!.month, s.when!.day);
      return !day.isBefore(r.start) && !day.isAfter(r.end);
    }

    final list = all.where((s) => inRange(s) && (q.isEmpty || s.title.toLowerCase().contains(q) || s.exercises.any((e) => e.name.toLowerCase().contains(q)))).toList();

    final searchRow = Row(children: [
      Expanded(
        child: Container(
          height: 50,
          padding: EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          decoration: wellDeco(25),
          child: Row(children: [
            Icon(Icons.search_rounded, size: 21, color: dim),
            SizedBox(width: 10),
            Expanded(
              child: TextField(
                onChanged: (v) => setState(() => query = v),
                style: TextStyle(fontSize: 16),
                decoration: InputDecoration(hintText: 'Search workouts', hintStyle: TextStyle(color: dim), isCollapsed: true, border: InputBorder.none),
              ),
            ),
          ]),
        ),
      ),
      SizedBox(width: 12),
      PressFx(child: GestureDetector(
        onTap: () => setState(() => cal = !cal),
        child: Container(
          width: 50,
          height: 50,
          alignment: Alignment.center,
          decoration: cal ? goldDeco(25) : wellDeco(25),
          child: Svg(svgCalendar, size: 21, color: cal ? inkOnGold : txt),
        ),
      )),
    ]);
    if (all.isEmpty) {
      return ListView(padding: EdgeInsets.only(bottom: 100), children: [EmptyPage(icon: Icons.notes_rounded, title: 'No workouts yet', text: 'Finish your first one and it shows up here, with every set.', button: 'Browse templates', onTap: InsightsCtl.browse ?? widget.onGoLog)]);
    }
    final children = <Widget>[searchRow, SizedBox(height: 16)];
    if (range != null && !cal) {
      String f(DateTime d) => '${d.day} ${_mon[d.month - 1]} ${d.year}';
      children.add(Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: Row(children: [
          Expanded(child: Text('Showing ${f(range!.start)} – ${f(range!.end)}', style: TextStyle(color: dim, fontSize: 13, fontWeight: FontWeight.w600))),
          PressFx(child: TextButton(onPressed: () => setState(() => range = null), child: Text('Clear filter', style: TextStyle(color: goldTxt, fontWeight: FontWeight.w700)))),
        ]),
      ));
    }
    if (cal) {
      children.addAll(_calendar());
    } else if (list.isEmpty) {
      children.add(Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Center(child: Text('No workouts match your search.', style: TextStyle(color: dim)))));
    } else {
      // Monday to Sunday weeks, newest first. This week is open, older ones start closed.
      final order = <String>[];
      final weeks = <String, List<WorkoutSession>>{};
      final mondays = <String, DateTime>{};
      for (final s in list) {
        final m = _monday(s.when ?? DateTime.now());
        final k = _key(m);
        if (!weeks.containsKey(k)) {
          order.add(k);
          mondays[k] = m;
        }
        weeks.putIfAbsent(k, () => []).add(s);
      }
      final thisK = _key(_monday(DateTime.now()));
      final lastK = _key(_monday(DateTime.now()).subtract(Duration(days: 7)));
      var lastYear = mondays[order.first]!.year;
      for (int i = 0; i < order.length; i++) {
        final k = order[i];
        final mon = mondays[k]!;
        final sun = mon.add(Duration(days: 6));
        // one quiet title for everything before this week, and the year when it changes
        final head = i == 1 ? 'Earlier' : (i > 1 && mon.year != lastYear ? '${mon.year}' : null);
        if (head != null) children.add(Padding(padding: EdgeInsets.only(top: 24, bottom: 10), child: Text(head, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: txt))));
        lastYear = mon.year;
        final isOpen = q.isNotEmpty || i == 0 || (open[k] ?? false);
        final ws = weeks[k]!;
        final total = ws.fold(0.0, (a, s) => a + s.volumeKg);
        final name = k == thisK ? 'This week' : (k == lastK ? 'Last week' : null);
        final dates = '${_short(mon)} to ${_short(sun)}';
        final count = '${ws.length} workout${ws.length == 1 ? '' : 's'}';
        SessionRow row(int n) => SessionRow(data: data, s: ws[n], uid: widget.uid, onReload: widget.onReload, onGoLog: widget.onGoLog, top: n > 0 || i > 0);
        if (i == 0) {
          children.add(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${name ?? dates}, $count', style: TextStyle(fontSize: 15, color: dim)),
                FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text('${data.vol(total)} ${data.unit}', style: disp(48, h: 1.2).copyWith(color: goldTxt))),
              ]),
            ),
            for (int n = 0; n < ws.length; n++) row(n),
          ]));
        } else {
          children.add(_WeekCard(
            key: ValueKey(k),
            title: name ?? dates,
            count: count,
            total: '${data.vol(total)} ${data.unit}',
            open: isOpen,
            onTap: q.isNotEmpty ? null : () => setState(() => open[k] = !isOpen),
            length: ws.length,
            row: row,
          ));
        }
      }
    }
    return ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, 100), children: rising(children));
  }

  List<Widget> _calendar() {
    final data = widget.data;
    final map = byDay;
    final daysIn = DateTime(month.year, month.month + 1, 0).day;
    final offset = (month.weekday + 6) % 7; // Monday first
    final todayK = _key(DateTime.now());
    int sessionsN = 0, daysN = 0;
    double vol = 0;
    for (int d = 1; d <= daysIn; d++) {
      final l = map[_key(DateTime(month.year, month.month, d))];
      if (l != null) {
        daysN++;
        sessionsN += l.length;
        for (final s in l) {
          vol += s.volumeKg;
        }
      }
    }
    final cells = <Widget>[];
    for (int i = 0; i < offset; i++) {
      cells.add(SizedBox.shrink());
    }
    for (int d = 1; d <= daysIn; d++) {
      final dt = DateTime(month.year, month.month, d);
      final k = _key(dt);
      final has = map.containsKey(k);
      final sel = k == selDay;
      final today = k == todayK;
      cells.add(PressFx(child: GestureDetector(
        onTap: () => setState(() => selDay = k),
        child: Container(
          margin: EdgeInsets.all(2.5),
          decoration: BoxDecoration(
            color: has ? gold : null,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: sel ? txt : (today ? gold : Colors.transparent), width: sel || today ? 1.5 : 0),
          ),
          alignment: Alignment.center,
          child: Text('$d', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: has ? inkOnGold : (dt.isAfter(DateTime.now()) ? dim.withOpacity(.45) : dim))),
        ),
      )));
    }
    final shown = map[selDay] ?? [];
    return [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        PressFx(child: IconButton(onPressed: () => setState(() => month = DateTime(month.year, month.month - 1, 1)), icon: Icon(Icons.chevron_left, color: dim))),
        Text(monthLabel(month), style: disp(21)),
        PressFx(child: IconButton(onPressed: () => setState(() => month = DateTime(month.year, month.month + 1, 1)), icon: Icon(Icons.chevron_right, color: dim))),
      ]),
      Row(children: [
        for (final d in ['M', 'T', 'W', 'T', 'F', 'S', 'S']) Expanded(child: Center(child: Text(d, style: TextStyle(color: dim, fontSize: 12.5, fontWeight: FontWeight.w700)))),
      ]),
      SizedBox(height: 4),
      GridView.count(crossAxisCount: 7, shrinkWrap: true, physics: NeverScrollableScrollPhysics(), children: cells),
      SizedBox(height: 8),
      Container(
        padding: EdgeInsets.symmetric(vertical: 10),
        decoration: cardDeco(22),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          _mini('$sessionsN', 'workouts'),
          _mini('$daysN', 'days'),
          _mini(data.vol(vol), data.unit),
        ]),
      ),
      SizedBox(height: 14),
      for (final s in shown) SessionRow(data: data, s: s, uid: widget.uid, onReload: widget.onReload, onGoLog: widget.onGoLog),
      if (shown.isEmpty) Padding(padding: EdgeInsets.all(12), child: Center(child: Text('No workout on this day.', style: TextStyle(color: dim)))),
    ];
  }

  Widget _mini(String a, String b) => Column(children: [
        Text(a, style: disp(23)),
        Text(b, style: TextStyle(color: dim, fontSize: 13)),
      ]);
}

/// An older week. A tap slides it open and its workouts drop in one by one.
class _WeekCard extends StatefulWidget {
  const _WeekCard({super.key, required this.title, required this.count, required this.total, required this.open, required this.onTap, required this.length, required this.row});
  final String title, count, total;
  final bool open;
  final VoidCallback? onTap;
  final int length;
  final Widget Function(int) row;
  @override
  State<_WeekCard> createState() => _WeekCardState();
}

class _WeekCardState extends State<_WeekCard> with SingleTickerProviderStateMixin {
  static const _ms = 420;
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: _ms), value: widget.open ? 1 : 0);

  @override
  void didUpdateWidget(_WeekCard old) {
    super.didUpdateWidget(old);
    if (widget.open == old.open) return;
    if (MediaQuery.of(context).disableAnimations) {
      _c.value = widget.open ? 1 : 0;
    } else {
      widget.open ? _c.forward() : _c.reverse();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _drop(int i) {
    final t = Curves.easeOutCubic.transform(((_c.value * _ms - 45 * (i > 4 ? 4 : i)) / 240).clamp(0.0, 1.0));
    return Opacity(opacity: t, child: Transform.translate(offset: Offset(0, -14 * (1 - t)), child: widget.row(i)));
  }

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 9),
        decoration: cardDeco(20),
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) {
            final v = const Cubic(.3, .7, .2, 1).transform(_c.value);
            final hot = Color.lerp(txt, goldTxt, v)!;
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Semantics(
                button: true,
                expanded: widget.open,
                child: PressFx(child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onTap,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(widget.title, style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600, color: hot)),
                          Text(widget.count, style: TextStyle(fontSize: 14, color: dim)),
                        ]),
                      ),
                      const SizedBox(width: 10),
                      Text(widget.total, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: goldTxt)),
                      const SizedBox(width: 6),
                      Transform.rotate(angle: math.pi * v, child: Icon(Icons.keyboard_arrow_down_rounded, size: 23, color: Color.lerp(dim, goldTxt, v))),
                    ]),
                  ),
                )),
              ),
              if (_c.value > 0)
                ClipRect(
                  child: Align(
                    alignment: Alignment.topCenter,
                    heightFactor: v,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 12, 2),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (int i = 0; i < widget.length; i++) _drop(i)]),
                    ),
                  ),
                ),
            ]);
          },
        ),
      );
}

/// One workout in the History list: name, day, sets and weight. A tap opens the whole workout.
class SessionRow extends StatelessWidget {
  SessionRow({super.key, required this.data, required this.s, required this.uid, required this.onReload, required this.onGoLog, this.top = false});
  final UserData data;
  final WorkoutSession s;
  final String uid;
  final Future<void> Function() onReload;
  final VoidCallback onGoLog;
  final bool top; // a line above it

  @override
  Widget build(BuildContext context) => PressFx(child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SessionDetail(data: data, s: s, uid: uid, onReload: onReload, onGoLog: onGoLog))),
        child: Container(
          padding: EdgeInsets.symmetric(vertical: 12),
          decoration: top ? BoxDecoration(border: Border(top: BorderSide(color: line))) : null,
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(calm(s.title), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16.5, height: 1.3, fontWeight: FontWeight.w600, color: txt)),
                Text('${fmtDay(s.when)} \u00b7 ${s.setCount > 0 || s.duration == null ? '${s.setCount} set${s.setCount == 1 ? '' : 's'}' : fmtDur(s.duration!)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: dim)),
              ]),
            ),
            SizedBox(width: 10),
            if (s.volumeKg > 0) Text('${data.vol(s.volumeKg)} ${data.unit}', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: goldTxt)),
            SizedBox(width: 6),
            Icon(Icons.chevron_right_rounded, size: 21, color: dim),
          ]),
        ),
      ));
}

class SessionTile extends StatelessWidget {
  SessionTile({super.key, required this.data, required this.s, required this.uid, required this.onReload, required this.onGoLog, this.flat = false});
  final String uid;
  final Future<void> Function() onReload;
  final VoidCallback onGoLog;
  final UserData data;
  final WorkoutSession s;
  final bool flat; // inside a week panel: no bottom margin
  static String _time(DateTime? d) {
    if (d == null) return '';
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
  }

  @override
  Widget build(BuildContext context) {
    final muscles = <String>[];
    for (final e in s.exercises) {
      if (e.muscle.isNotEmpty && !muscles.contains(e.muscle)) muscles.add(e.muscle);
    }
    return Container(
      margin: EdgeInsets.only(bottom: flat ? 0 : 10),
      decoration: cardDeco(20),
      child: PressFx(child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SessionDetail(data: data, s: s, uid: uid, onReload: onReload, onGoLog: onGoLog))),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(calm(s.title), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: _oswald, fontSize: 15, fontWeight: FontWeight.w600)),
                SizedBox(height: 2),
                Text('${fmtDate(s.when)} · ${_time(s.when)}', style: TextStyle(fontFamily: 'Figtree', fontSize: 12.5, color: dim)),
                if (muscles.isNotEmpty || s.duration != null) ...[
                  SizedBox(height: 8),
                  Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    if (s.duration != null)
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(color: gold.withOpacity(.14), borderRadius: BorderRadius.circular(99)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.schedule, size: 13, color: gold),
                          SizedBox(width: 4),
                          Text(fmtDur(s.duration!), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: goldTxt, height: 1)),
                        ]),
                      ),
                    for (final m in muscles.take(3))
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(color: gold.withOpacity(.12), borderRadius: BorderRadius.circular(99)),
                        child: Text(m, style: TextStyle(fontFamily: 'Figtree', fontSize: 12, fontWeight: FontWeight.w600, color: goldTxt, height: 1)),
                      ),
                  ]),
                ],
              ]),
            ),
            SizedBox(width: 10),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text.rich(TextSpan(children: [
                TextSpan(text: data.vol(s.volumeKg), style: TextStyle(fontFamily: _oswald, fontSize: 18, fontWeight: FontWeight.w700, color: txt)),
                TextSpan(text: ' ${data.unit}', style: TextStyle(fontFamily: 'Figtree', fontSize: 12.5, color: faint)),
              ])),
              SizedBox(height: 4),
              Text('${s.exercises.length} ex · ${s.setCount} set${s.setCount == 1 ? '' : 's'}', style: TextStyle(fontSize: 12.5, color: faint)),
            ]),
            PressFx(child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => showSessionMenu(context, data: data, s: s, uid: uid, onReload: onReload, onGoLog: onGoLog),
              child: Padding(padding: EdgeInsets.fromLTRB(8, 6, 0, 6), child: Icon(Icons.more_vert, size: 20, color: dim)),
            )),
          ]),
        ),
      )),
    );
  }
}

class SessionDetail extends StatelessWidget {
  SessionDetail({super.key, required this.data, required this.s, required this.uid, required this.onReload, required this.onGoLog});
  final String uid;
  final Future<void> Function() onReload;
  final VoidCallback onGoLog;
  final UserData data;
  final WorkoutSession s;
  @override
  Widget build(BuildContext context) {
    Widget st(String v, String l) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(v, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: txt))),
            Text(l, style: TextStyle(fontSize: 14, color: dim)),
          ]),
        );
    return Scaffold(
      appBar: AppBar(
        title: Text(calm(s.title)),
        actions: [
          IconButton(onPressed: () => shareWorkout(data, s), icon: Icon(Icons.ios_share_rounded, size: 22), tooltip: 'Share'),
          IconButton(onPressed: () => showSessionMenu(context, data: data, s: s, uid: uid, onReload: onReload, onGoLog: onGoLog, popAfter: true), icon: Icon(Icons.more_vert_rounded, size: 24), tooltip: 'Workout options'),
        ],
      ),
      body: ListView(padding: EdgeInsets.fromLTRB(16, 0, 16, 40), children: [
        Padding(
          padding: EdgeInsets.only(left: 4),
          child: Text(s.duration == null ? fmtDate(s.when) : '${fmtDate(s.when)}, ${SessionTile._time(s.spanStart)} to ${SessionTile._time(s.spanEnd)}', style: TextStyle(fontSize: 15, color: dim)),
        ),
        SizedBox(height: 12),
        Container(
          padding: EdgeInsets.fromLTRB(18, 16, 18, 16),
          decoration: cardDeco(),
          child: Row(children: [
            st(data.vol(s.volumeKg), data.unit),
            if (s.duration != null) st(fmtDur(s.duration!), 'time'),
            st('${s.setCount}', s.setCount == 1 ? 'set' : 'sets'),
          ]),
        ),
        SizedBox(height: 12),
        for (final e in s.exercises)
          Container(
            margin: EdgeInsets.only(bottom: 12),
            padding: EdgeInsets.fromLTRB(18, 16, 18, 12),
            decoration: cardDeco(),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (ExPic.has(e.name)) ...[ExPic(name: e.name, size: 44), SizedBox(width: 12)],
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(e.name, style: TextStyle(fontSize: 17, height: 1.25, fontWeight: FontWeight.w700, color: txt)),
                    if (e.muscle.isNotEmpty) Text(e.muscle, style: TextStyle(fontSize: 14, color: dim)),
                  ]),
                ),
              ]),
              SizedBox(height: 6),
              for (final c in e.cardioList)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 3),
                  child: Text(
                    [
                      '${c.sec ~/ 60}:${(c.sec % 60).toString().padLeft(2, '0')} min',
                      if (c.km != null && c.km! > 0) '${((c.km! * (data.unit == 'lb' ? 0.621371 : 1)) * 100).round() / 100} ${data.unit == 'lb' ? 'mi' : 'km'}',
                      if (c.incline != null && c.incline! > 0) '${c.incline!.toStringAsFixed(c.incline! == c.incline!.roundToDouble() ? 0 : 1)}% incline',
                    ].join(' · '),
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                ),
              for (int i = 0; i < e.sets.length; i++) ...[
                if (i > 0 && _restText(e.sets[i - 1].ts, e.sets[i].ts) != null)
                  Padding(
                    padding: EdgeInsets.only(left: 10, top: 2),
                    child: Row(children: [
                      Container(width: 2, height: 16, margin: EdgeInsets.only(left: 1), color: line),
                      SizedBox(width: 14),
                      Text(_restText(e.sets[i - 1].ts, e.sets[i].ts)!, style: TextStyle(fontSize: 12.5, color: faint)),
                    ]),
                  ),
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Row(children: [
                    SizedBox(width: 54, child: Text('Set ${i + 1}', style: TextStyle(fontSize: 15, color: dim))),
                    Expanded(child: Row(children: [
                    Flexible(child: Text(Eff.isHold(e.name) ? holdSet(e.sets[i].kg, e.sets[i].reps, data.unit) : '${data.w(e.sets[i].kg)} ${data.unit} \u00d7 ${e.sets[i].reps}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: txt))),
                    if (e.sets[i].isPR) Padding(padding: EdgeInsets.only(left: 10), child: Text('Record', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: goldTxt))),
                    ])),
                    if (e.sets[i].ts != null) ...[
                      Text(SessionTile._time(e.sets[i].ts), style: TextStyle(fontFamily: 'Figtree', fontSize: 14, color: dim)),
                    ],
                  ]),
                ),
              ],
            ]),
          ),
      ]),
    );
  }

  /// "4 min rest" between two sets, or null when a time is missing or the gap is under a minute.
  String? _restText(DateTime? a, DateTime? b) {
    if (a == null || b == null) return null;
    final m = (b.difference(a).inSeconds / 60).round();
    if (m < 1) return null;
    if (m >= 60) return '${m ~/ 60} h ${m % 60} min rest';
    return '$m min rest';
  }
}
