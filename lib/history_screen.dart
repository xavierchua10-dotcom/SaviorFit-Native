import 'package:flutter/material.dart';

import 'ex_pic.dart';
import 'export.dart';
import 'models.dart';
import 'theme.dart';

const _oswald = 'Oswald';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, required this.data});
  final UserData data;
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  bool cal = false;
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

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final list = data.done;
    final header = Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('HISTORY', style: TextStyle(fontFamily: _oswald, fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: 1)),
          Text('${list.length} workouts', style: const TextStyle(color: dim, fontSize: 12)),
        ]),
      ),
      IconButton(
        tooltip: cal ? 'List' : 'Calendar',
        onPressed: () => setState(() => cal = !cal),
        icon: Icon(cal ? Icons.view_list_rounded : Icons.calendar_month_rounded, color: gold),
      ),
    ]);
    final children = <Widget>[header, const SizedBox(height: 14)];
    if (cal) {
      children.addAll(_calendar());
    } else {
      String? lastMonth;
      for (final s in list) {
        final m = s.when == null ? '' : monthLabel(s.when!);
        if (m != lastMonth) {
          lastMonth = m;
          children.add(Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 8, left: 2),
            child: Text(m.toUpperCase(), style: const TextStyle(color: dim, fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w700)),
          ));
        }
        children.add(SessionTile(data: data, s: s));
      }
      if (list.isEmpty) {
        children.add(const Padding(padding: EdgeInsets.symmetric(vertical: 30), child: Center(child: Text('No finished workouts yet.', style: TextStyle(color: dim)))));
      }
    }
    return ListView(padding: const EdgeInsets.fromLTRB(14, 16, 14, 130), children: children);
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
  const SessionTile({super.key, required this.data, required this.s});
  final UserData data;
  final WorkoutSession s;
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SessionDetail(data: data, s: s))),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.title.toUpperCase(), style: const TextStyle(fontFamily: _oswald, fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: .3)),
                const SizedBox(height: 3),
                Text('${fmtDate(s.when)} · ${s.exerciseCount} ex · ${s.setCount} sets', style: const TextStyle(color: dim, fontSize: 12)),
              ]),
            ),
            Text('${data.vol(s.volumeKg)} ${data.unit.toUpperCase()}', style: const TextStyle(fontFamily: 'JBMono', color: gold, fontWeight: FontWeight.w700, fontSize: 12)),
            const Icon(Icons.chevron_right, color: dim),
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
