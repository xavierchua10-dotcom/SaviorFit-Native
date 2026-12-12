import 'package:flutter/material.dart';

import 'ex_pic.dart';
import 'export.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets.dart';

const _oswald = 'Oswald';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, required this.data});
  final UserData data;
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  bool cal = false;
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
  Widget build(BuildContext context) {
    final data = widget.data;
    final q = query.trim().toLowerCase();
    final all = data.done;
    final list = q.isEmpty ? all : all.where((s) => s.title.toLowerCase().contains(q) || s.exercises.any((e) => e.name.toLowerCase().contains(q))).toList();

    final searchRow = Row(children: [
      Expanded(
        child: TextField(
          onChanged: (v) => setState(() => query = v),
          style: const TextStyle(fontSize: 16),
          decoration: InputDecoration(
            hintText: 'Search workouts',
            hintStyle: const TextStyle(color: faint),
            filled: true,
            fillColor: panel,
            isDense: true,
            contentPadding: const EdgeInsets.all(12),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: line)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: gold)),
          ),
        ),
      ),
      const SizedBox(width: 8),
      GestureDetector(
        onTap: () => setState(() => cal = !cal),
        child: Container(
          width: 46,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: cal ? gold : line)),
          child: Svg(svgCalendar, size: 19, color: cal ? gold : dim),
        ),
      ),
    ]);
    final children = <Widget>[searchRow, const SizedBox(height: 14)];
    if (cal) {
      children.addAll(_calendar());
    } else if (all.isEmpty) {
      children.add(const Padding(padding: EdgeInsets.symmetric(vertical: 30), child: Center(child: Text('Finish a workout in the Log tab and it is saved here.', style: TextStyle(color: dim), textAlign: TextAlign.center))));
    } else if (list.isEmpty) {
      children.add(const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Center(child: Text('No sessions match your search.', style: TextStyle(color: dim)))));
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
      final lastK = _key(_monday(DateTime.now()).subtract(const Duration(days: 7)));
      int lastMonth = -1;
      for (int i = 0; i < order.length; i++) {
        final k = order[i];
        final mon = mondays[k]!;
        final sun = mon.add(const Duration(days: 6));
        final tag = mon.year * 12 + mon.month;
        if (tag != lastMonth) {
          lastMonth = tag;
          children.add(SectionTitle(monthLabel(mon), top: i == 0 ? 4 : 20));
        }
        final named = k == thisK || k == lastK;
        final range = '${_short(mon)} – ${_short(sun)}';
        final isOpen = q.isNotEmpty || (open[k] ?? i == 0);
        children.add(Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: isOpen ? gold.withOpacity(.40) : line)),
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            InkWell(
              onTap: q.isNotEmpty ? null : () => setState(() => open[k] = !isOpen),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(gradient: isOpen ? LinearGradient(stops: const [0, .7], colors: [gold.withOpacity(.14), gold.withOpacity(0)]) : null),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text((k == thisK ? 'This week' : (k == lastK ? 'Last week' : range)).toUpperCase(), style: const TextStyle(fontFamily: _oswald, fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: 1.1, color: Color(0xFFF4F1EA), height: 1)),
                      if (named) ...[const SizedBox(height: 5), Text(range, style: const TextStyle(fontFamily: 'JBMono', fontSize: 11, letterSpacing: .4, color: Color(0xFF8B9098), height: 1))],
                    ]),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: Colors.white.withOpacity(.07), borderRadius: BorderRadius.circular(99), border: Border.all(color: Colors.white.withOpacity(.10))),
                    child: Text('${weeks[k]!.length} session${weeks[k]!.length == 1 ? '' : 's'}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: .4, color: Color(0xFFC7CCD3), height: 1)),
                  ),
                  const SizedBox(width: 10),
                  AnimatedRotation(turns: isOpen ? .5 : 0, duration: const Duration(milliseconds: 200), child: Svg(svgCaret, size: 20, color: gold)),
                ]),
              ),
            ),
            if (isOpen)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: line))),
                child: Column(children: [
                  for (final s in weeks[k]!) Padding(padding: const EdgeInsets.only(top: 10), child: SessionTile(data: data, s: s, flat: true)),
                ]),
              ),
          ]),
        ));
      }
    }
    return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 130), children: children);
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
      cells.add(const SizedBox.shrink());
    }
    for (int d = 1; d <= daysIn; d++) {
      final dt = DateTime(month.year, month.month, d);
      final k = _key(dt);
      final has = map.containsKey(k);
      final sel = k == selDay;
      final today = k == todayK;
      cells.add(GestureDetector(
        onTap: () => setState(() => selDay = k),
        child: Container(
          margin: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: has ? gold.withOpacity(.9) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: sel ? Colors.white : (today ? gold : Colors.transparent), width: sel || today ? 1.5 : 0),
          ),
          alignment: Alignment.center,
          child: Text('$d', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: has ? Colors.black : (dt.isAfter(DateTime.now()) ? line : dim))),
        ),
      ));
    }
    final shown = map[selDay] ?? [];
    return [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        IconButton(onPressed: () => setState(() => month = DateTime(month.year, month.month - 1, 1)), icon: const Icon(Icons.chevron_left, color: dim)),
        Text(monthLabel(month).toUpperCase(), style: const TextStyle(fontFamily: _oswald, fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: .8)),
        IconButton(onPressed: () => setState(() => month = DateTime(month.year, month.month + 1, 1)), icon: const Icon(Icons.chevron_right, color: dim)),
      ]),
      Row(children: [
        for (final d in ['M', 'T', 'W', 'T', 'F', 'S', 'S']) Expanded(child: Center(child: Text(d, style: const TextStyle(color: dim, fontSize: 11, fontWeight: FontWeight.w700)))),
      ]),
      const SizedBox(height: 4),
      GridView.count(crossAxisCount: 7, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), children: cells),
      const SizedBox(height: 8),
      Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(14), border: Border.all(color: line)),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          _mini('$sessionsN', 'WORKOUTS'),
          _mini('$daysN', 'DAYS'),
          _mini(data.vol(vol), data.unit.toUpperCase()),
        ]),
      ),
      const SizedBox(height: 14),
      for (final s in shown) SessionTile(data: data, s: s),
      if (shown.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Center(child: Text('No workout on this day.', style: TextStyle(color: dim)))),
    ];
  }

  Widget _mini(String a, String b) => Column(children: [
        Text(a, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: gold)),
        Text(b, style: const TextStyle(color: dim, fontSize: 10, letterSpacing: 1)),
      ]);
}

class SessionTile extends StatelessWidget {
  const SessionTile({super.key, required this.data, required this.s, this.flat = false});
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
      decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SessionDetail(data: data, s: s))),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.title.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: _oswald, fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: .3)),
                const SizedBox(height: 2),
                Text('${fmtDate(s.when)} · ${_time(s.when)}', style: const TextStyle(fontFamily: 'JBMono', fontSize: 11, color: Color(0xFFA9AEB5))),
                if (muscles.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(spacing: 6, runSpacing: 4, children: [
                    for (final m in muscles.take(3))
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(color: gold.withOpacity(.12), borderRadius: BorderRadius.circular(99)),
                        child: Text(m.toUpperCase(), style: const TextStyle(fontFamily: 'JBMono', fontSize: 10, fontWeight: FontWeight.w600, letterSpacing: .8, color: gold, height: 1)),
                      ),
                  ]),
                ],
              ]),
            ),
            const SizedBox(width: 10),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text.rich(TextSpan(children: [
                TextSpan(text: data.vol(s.volumeKg), style: const TextStyle(fontFamily: _oswald, fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: .7, color: Color(0xFFF4F1EA))),
                TextSpan(text: ' ${data.unit}', style: const TextStyle(fontFamily: 'JBMono', fontSize: 11, color: Color(0xFF8B9098))),
              ])),
              const SizedBox(height: 4),
              Text('${s.exercises.length} ex · ${s.setCount} sets', style: const TextStyle(fontSize: 11, color: Color(0xFF8B9098))),
            ]),
          ]),
        ),
      ),
    );
  }
}

class SessionDetail extends StatelessWidget {
  const SessionDetail({super.key, required this.data, required this.s});
  final UserData data;
  final WorkoutSession s;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        title: Text(s.title.toUpperCase(), style: const TextStyle(fontFamily: _oswald, fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: .5)),
        actions: [IconButton(onPressed: () => shareWorkout(data, s), icon: const Icon(Icons.ios_share, size: 20), tooltip: 'Share')],
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(14, 4, 14, 40), children: [
        Text('${fmtDate(s.when)} · ${s.setCount} sets · ${data.vol(s.volumeKg)} ${data.unit.toUpperCase()}', style: const TextStyle(color: dim, fontSize: 12)),
        const SizedBox(height: 12),
        for (final e in s.exercises)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (ExPic.has(e.name)) ...[ExPic(name: e.name, size: 44), const SizedBox(width: 12)],
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(e.name.toUpperCase(), style: const TextStyle(fontFamily: _oswald, fontSize: 15, fontWeight: FontWeight.w600)),
                    if (e.muscle.isNotEmpty) Text(e.muscle.toUpperCase(), style: const TextStyle(fontSize: 10, color: dim, letterSpacing: 1)),
                  ]),
                ),
              ]),
              const SizedBox(height: 6),
              for (final c in e.cardioList)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Text(
                    [
                      '${c.sec ~/ 60}:${(c.sec % 60).toString().padLeft(2, '0')} min',
                      if (c.km != null && c.km! > 0) '${((c.km! * (data.unit == 'lb' ? 0.621371 : 1)) * 100).round() / 100} ${data.unit == 'lb' ? 'mi' : 'km'}',
                      if (c.incline != null && c.incline! > 0) '${c.incline!.toStringAsFixed(c.incline! == c.incline!.roundToDouble() ? 0 : 1)}% incline',
                    ].join(' · '),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                ),
              for (int i = 0; i < e.sets.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    CircleAvatar(radius: 11, backgroundColor: panel2, child: Text('${i + 1}', style: const TextStyle(fontSize: 10, color: dim, fontWeight: FontWeight.w700))),
                    const SizedBox(width: 12),
                    Text('${data.w(e.sets[i].kg)} ${data.unit.toUpperCase()}  ×  ${e.sets[i].reps} reps', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    if (e.sets[i].isPR) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(6)),
                        child: const Text('PR', style: TextStyle(color: Colors.black, fontSize: 10, fontWeight: FontWeight.w800)),
                      ),
                    ],
                  ]),
                ),
            ]),
          ),
      ]),
    );
  }
}
