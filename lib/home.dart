import 'dart:async';
import 'widget_sync.dart';
import 'steps.dart';
import 'steps_ui.dart';
import 'season.dart';
import 'package:flutter/material.dart';

import 'today.dart';
import 'extras.dart';
import 'rest_day.dart';
import 'models.dart';
import 'repo.dart';
import 'templates_screen.dart';
import 'theme.dart';
import 'tour.dart';
import 'widgets.dart';

const _bucketOf = {
  'Chest': 'Chest',
  'Shoulders': 'Shoulders',
  'Traps': 'Shoulders',
  'Biceps': 'Arms',
  'Triceps': 'Arms',
  'Forearms': 'Arms',
  'Back': 'Back',
  'Quads': 'Legs',
  'Hamstrings': 'Legs',
  'Glutes': 'Legs',
  'Calves': 'Legs',
  'Abs': 'Core',
};
const _bucketImg = {'Chest': 'chest', 'Shoulders': 'shoulders', 'Arms': 'biceps', 'Back': 'back', 'Legs': 'quads', 'Core': 'abs'};
const _bucketDay = {'Chest': 'Chest day', 'Shoulders': 'Shoulder day', 'Arms': 'Arm day', 'Back': 'Back day', 'Legs': 'Leg day', 'Core': 'Core day'};
const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

class _Info {
  _Info(this.label, this.n, this.est, this.img, this.focus);
  final String label;
  final int n;
  final int est;
  final String img;
  final List<String> focus;
}

_Info _info(List<String> muscles) {
  final counts = <String, int>{};
  var total = 0;
  for (final m in muscles) {
    final b = _bucketOf[m];
    if (b == null) continue;
    counts[b] = (counts[b] ?? 0) + 1;
    total++;
  }
  final keys = counts.keys.toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!));
  final legs = counts['Legs'] ?? 0;
  String label;
  if (keys.isEmpty) {
    label = 'Workout';
  } else if (legs > 0 && legs / total >= .5) {
    label = 'Leg day';
  } else if (legs == 0 && keys.length >= 3) {
    label = 'Upper body';
  } else if (legs > 0 && keys.length >= 4) {
    label = 'Full body';
  } else {
    label = _bucketDay[keys.first] ?? 'Workout';
  }
  final n = muscles.length;
  final est = ((((n * 9) + 5) / 5).round() * 5).clamp(15, 999).toInt();
  return _Info(label, n, est, _bucketImg[keys.isEmpty ? '' : keys.first] ?? 'chest', [for (final k in keys.take(2)) k == 'Core' ? 'core' : k.toLowerCase()]);
}

enum _Kind { rest, repeat, day, routine, tpl, picker }

class _Cand {
  _Cand(this.kind, {this.routine, this.session, this.dayKey, this.dayName, this.gap = 0, this.buckets = const [], this.rest = const {}, this.tpl, this.fresh = false, this.info, this.weekday = '', this.stretch = '', this.tomorrow = ''});
  final _Kind kind;
  final Routine? routine;
  final WorkoutSession? session;
  final String? dayKey;
  final String? dayName;
  final int gap;
  final List<String> buckets;
  final Map<String, int> rest;
  final Tpl? tpl;
  final bool fresh;
  final _Info? info;
  final String weekday;
  final String stretch;
  final String tomorrow;
}

class LogHome extends StatefulWidget {
  LogHome({
    super.key,
    required this.data,
    required this.uid,
    required this.onData,
    required this.busy,
    required this.onStartRoutine,
    required this.onStartTemplate,
    required this.onStartRepeat,
    required this.onStartBlank,
    required this.onOpenRoutines,
    required this.onOpenTemplates,
    required this.onOpenAssistant,
    required this.onCoach,
    required this.onToggleUnit,
  });
  final UserData data;
  final String uid;
  final void Function(UserData) onData;
  final bool busy;
  final void Function(Routine) onStartRoutine;
  final void Function(Tpl) onStartTemplate;
  final void Function(WorkoutSession) onStartRepeat;
  final VoidCallback onStartBlank;
  final VoidCallback onOpenRoutines;
  final VoidCallback onOpenTemplates;
  final VoidCallback onOpenAssistant;
  final VoidCallback onCoach;
  final VoidCallback onToggleUnit;
  @override
  State<LogHome> createState() => _LogHomeState();
}

class _LogHomeState extends State<LogHome> with WidgetsBindingObserver {
  int pick = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _widgetStart());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _widgetStart();
      StepsCtl.I.refresh();
    }
  }

  // The widget's Start button opens the app here and starts the top pick.
  Future<void> _widgetStart() async {
    if (!await WidgetSync.consumeStart() || !mounted || widget.data.active != null) return;
    final cs = _cands();
    if (cs.isEmpty || cs.first.kind == _Kind.rest || cs.first.kind == _Kind.picker) return;
    _start(cs.first);
  }

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  Map<String, int> _restDays() {
    final rest = {for (final b in ['Chest', 'Shoulders', 'Back', 'Legs', 'Arms', 'Core']) b: 999};
    final today = _day(DateTime.now());
    for (final s in widget.data.done) {
      if (s.when == null) continue;
      final d = today.difference(_day(s.when!)).inDays;
      for (final e in s.exercises) {
        if (e.sets.isEmpty) continue;
        final b = _bucketOf[e.muscle];
        if (b != null && d < rest[b]!) rest[b] = d;
      }
    }
    return rest;
  }

  List<_Cand> _cands() {
    final data = widget.data;
    final done = data.done;
    final now = DateTime.now();
    final today = _day(now);
    final out = <_Cand>[];
    final rest = _restDays();

    // Repeat what you did on this weekday before, when those muscles have rested.
    for (final s in done) {
      if (s.when == null) continue;
      final w = _day(s.when!);
      if (today.difference(w).inDays < 6 || today.difference(w).inDays > 42 || w.weekday != now.weekday) continue;
      final cnt = <String, int>{};
      for (final e in s.exercises) {
        final b = _bucketOf[e.muscle];
        if (b != null && e.sets.isNotEmpty) cnt[b] = (cnt[b] ?? 0) + 1;
      }
      if (cnt.isEmpty) continue;
      final nEx = s.exercises.length;
      final main = cnt.keys.where((b) => cnt[b]! >= (nEx * .3 > 2 ? nEx * .3 : 2)).toList();
      final mains = main.isEmpty ? [cnt.keys.first] : main;
      if (!mains.every((b) => rest[b]! >= 2)) continue;
      out.add(_Cand(_Kind.repeat, session: s, weekday: _weekdays[now.weekday - 1], info: _info([for (final e in s.exercises) e.muscle])));
      break;
    }

    // Push / pull / legs that have rested.
    if (done.isNotEmpty) {
      final days = [
        ['push', 'Push', ['Chest', 'Shoulders'], 0],
        ['pull', 'Pull', ['Back'], 1],
        ['legs', 'Legs', ['Legs'], 2],
      ];
      final good = <_Cand>[], easy = <_Cand>[];
      for (final d in days) {
        final bs = d[2] as List<String>;
        final gap = bs.map((b) => rest[b]!).reduce((a, b) => a < b ? a : b);
        if (gap < 1) continue;
        final c = _Cand(_Kind.day, dayKey: d[0] as String, dayName: d[1] as String, gap: gap, buckets: bs, rest: rest);
        (gap >= 2 ? good : easy).add(c);
      }
      int cmp(_Cand a, _Cand b) => b.gap.compareTo(a.gap);
      good.sort(cmp);
      easy.sort(cmp);
      out.addAll((good.isNotEmpty ? good : easy).take(3));
    }

    // Routines: not done today first, then longest break first.
    final last = <String, DateTime>{};
    for (final s in done) {
      final k = s.title.toLowerCase().trim();
      if (s.when != null && (last[k] == null || s.when!.isAfter(last[k]!))) last[k] = s.when!;
    }
    final rs = [
      for (final r in data.routines)
        () {
          final t = last[r.name.toLowerCase().trim()];
          final gap = t == null ? 999 : today.difference(_day(t)).inDays;
          return _Cand(_Kind.routine, routine: r, gap: gap, info: _info([for (final e in r.exercises) e.muscle]), fresh: t != null && gap == 0);
        }()
    ];
    rs.sort((a, b) => (a.fresh == b.fresh ? 0 : (a.fresh ? 1 : -1)) != 0 ? (a.fresh ? 1 : -1) : b.gap.compareTo(a.gap));
    out.addAll(rs);

    final fresh = data.routines.isEmpty && done.isEmpty;
    out.add(_Cand(_Kind.picker, fresh: fresh));
    if (out.length == 1) {
      for (final k in ['beginnerFullBody', 'fullBodyA', 'calBeginner']) {
        final t = Templates.all.where((x) => x.key == k);
        if (t.isNotEmpty) out.add(_Cand(_Kind.tpl, tpl: t.first, info: _info([for (final e in t.first.exercises) e.muscle])));
      }
    }
    // Trained today: show a recharge card first.
    final tc = <String, int>{};
    for (final x in done) {
      if (x.when == null || _day(x.when!) != today) continue;
      for (final e in x.exercises) {
        if (e.sets.isEmpty) continue;
        final b = _bucketOf[e.muscle];
        if (b != null) tc[b] = (tc[b] ?? 0) + 1;
      }
    }
    if (tc.isNotEmpty) {
      final keys = tc.keys.toList()..sort((a, b) => tc[b]!.compareTo(tc[a]!));
      final top = keys.take(2).toList();
      final nextDay = out.where((c) => c.kind == _Kind.day).toList();
      out.insert(0, _Cand(_Kind.rest, buckets: top, stretch: stretchFor[top.first] ?? 'child', tomorrow: nextDay.isEmpty ? '' : '${nextDay.first.dayName}'));
    }
    return out;
  }

  ({int streak, int week, int prs}) _stats() {
    final done = widget.data.done;
    final days = <DateTime>{};
    final now = DateTime.now();
    final ws = _day(now).subtract(Duration(days: now.weekday - 1));
    var week = 0, prs = 0;
    for (final s in done) {
      if (s.when == null) continue;
      days.add(_day(s.when!));
      if (!s.when!.isBefore(ws)) week++;
      if (now.difference(s.when!).inDays < 7 && s.exercises.any((e) => e.sets.any((x) => x.isPR))) prs++;
    }
    var d = _day(now);
    if (!days.contains(d)) d = d.subtract(Duration(days: 1));
    var streak = 0;
    while (days.contains(d)) {
      streak++;
      d = d.subtract(Duration(days: 1));
    }
    return (streak: streak, week: week, prs: prs);
  }

  Tpl? _dayTemplate(String key) {
    final pairs = {'push': ['push', 'pushB'], 'pull': ['pull', 'pullB'], 'legs': ['leg', 'legB']};
    final pair = pairs[key]!;
    final a = Templates.all.where((t) => t.key == pair[0]);
    final b = Templates.all.where((t) => t.key == pair[1]);
    if (a.isEmpty) return b.isEmpty ? null : b.first;
    final last = widget.data.done.isEmpty ? null : widget.data.done.first;
    if (last != null && b.isNotEmpty && last.title.toLowerCase() == a.first.label.toLowerCase()) return b.first;
    return a.first;
  }

  // ---- Deload nudge: 6+ weeks in a row with a finished session ----
  static DateTime _monday(DateTime d) => DateTime(d.year, d.month, d.day - (d.weekday - 1));

  int _deloadN() {
    final until = widget.data.rawSettings['deloadSnoozeUntil'];
    if (until is num && until > DateTime.now().millisecondsSinceEpoch) return 0;
    final weeks = <int>{};
    for (final s in widget.data.done) {
      if (s.when == null) continue;
      weeks.add(_monday(s.when!).millisecondsSinceEpoch);
    }
    var m = _monday(DateTime.now());
    if (!weeks.contains(m.millisecondsSinceEpoch)) m = DateTime(m.year, m.month, m.day - 7);
    var n = 0;
    while (weeks.contains(m.millisecondsSinceEpoch) && n < 104) {
      n++;
      m = DateTime(m.year, m.month, m.day - 7);
    }
    return n >= 6 ? n : 0;
  }

  Future<void> _snoozeDeload(int days) async {
    final v = DateTime.now().millisecondsSinceEpoch + days * 86400000;
    widget.onData(widget.data.copyWith(settingsPatch: {'deloadSnoozeUntil': v}));
    try {
      await Repo(widget.uid).setSetting('deloadSnoozeUntil', v);
    } catch (_) {}
  }

  void _deloadSheet() {
    Widget row(String big, String t) => Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: Row(children: [
            SizedBox(width: 64, child: Text(big, style: TextStyle(fontFamily: 'Oswald', fontSize: 22, fontWeight: FontWeight.w700, color: gold))),
            Expanded(child: Text(t, style: TextStyle(fontSize: 14, color: txt))),
          ]),
        );
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 14, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: line, borderRadius: BorderRadius.circular(4)))),
            SizedBox(height: 14),
            Text('REST SMARTER', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.6, color: gold)),
            SizedBox(height: 4),
            Text('Deload week', style: TextStyle(fontFamily: 'Oswald', fontSize: 24, fontWeight: FontWeight.w600, color: txt)),
            SizedBox(height: 8),
            Text('One easier week every so often gives your muscles and joints time to catch up. Here is a simple way to do it.', style: TextStyle(fontSize: 13.5, color: dim, height: 1.4)),
            SizedBox(height: 16),
            row('60%', 'Use about 60% of your usual weights'),
            row('Half', 'Do about half your usual sets'),
            row('Same', 'Keep the same exercises and routine'),
            Text('A simple guide, not medical advice. Your normal workouts and history are not changed.', style: TextStyle(fontSize: 11.5, color: faint)),
            SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: PressFx(child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Color(0xFF1A1300), padding: EdgeInsets.symmetric(vertical: 14)),
                onPressed: () {
                  Navigator.pop(ctx);
                  _snoozeDeload(28);
                },
                child: Text('Got it'),
              )),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _deloadCard(int n) => Container(
        padding: EdgeInsets.fromLTRB(14, 10, 6, 10),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(22)),
        child: Row(children: [
          Expanded(child: Text.rich(TextSpan(style: TextStyle(fontSize: 13, color: dim), children: [TextSpan(text: '$n weeks in a row. ', style: TextStyle(fontWeight: FontWeight.w700, color: txt)), TextSpan(text: 'A lighter week helps you recover.')]))),
          PressFx(child: TextButton(onPressed: _deloadSheet, child: Text('How', style: TextStyle(color: gold, fontWeight: FontWeight.w700)))),
          PressFx(child: IconButton(visualDensity: VisualDensity.compact, onPressed: () => _snoozeDeload(21), icon: Icon(Icons.close, size: 18, color: dim))),
        ]),
      );

  void _openRest(bool games) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => RestDayScreen(data: widget.data, uid: widget.uid, onData: widget.onData, startOnGames: games)));

  void _start(_Cand c) {
    switch (c.kind) {
      case _Kind.rest:
        _openRest(true);
      case _Kind.repeat:
        widget.onStartRepeat(c.session!);
      case _Kind.day:
        final t = _dayTemplate(c.dayKey!);
        if (t != null) widget.onStartTemplate(t);
      case _Kind.routine:
        widget.onStartRoutine(c.routine!);
      case _Kind.tpl:
        widget.onStartTemplate(c.tpl!);
      case _Kind.picker:
        widget.onOpenTemplates();
    }
  }

  Widget _chip(String t, {Color? fg, Color? bd, Color? bgc, VoidCallback? onTap}) => PressFx(child: GestureDetector(
        onTap: onTap,
        child: Container(
          margin: EdgeInsets.only(right: 8),
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(color: bgc ?? panel2, borderRadius: BorderRadius.circular(99), border: Border.all(color: bd ?? line)),
          child: Text(t, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg ?? txt)),
        ),
      ));

  bool chOpen = false;

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final cands = _cands();
    final idx = ((pick % cands.length) + cands.length) % cands.length;
    final c = cands[idx];
    final st = _stats();
    final hr = DateTime.now().hour;
    final fresh = data.routines.isEmpty && data.done.isEmpty;
    final hi = SeasonCtl.greeting ?? (fresh ? 'Welcome to SaviorFit 👋' : '${hr < 12 ? 'Good morning' : hr < 18 ? 'Good afternoon' : 'Good evening'} 👋');

    final bigStyle = TextStyle(fontFamily: 'Oswald', fontSize: 34, fontWeight: FontWeight.w700, height: 1.05, letterSpacing: .34, color: txt);
    TextSpan b(String t) => TextSpan(text: t, style: TextStyle(color: gold));
    late TextSpan big;
    switch (c.kind) {
      case _Kind.rest:
        big = TextSpan(children: [TextSpan(text: 'Nice work '), TextSpan(text: 'today', style: TextStyle(color: Color(0xFF4FC3B0)))]);
      case _Kind.repeat:
        big = TextSpan(children: [TextSpan(text: 'Repeat last '), b('${c.weekday}?')]);
      case _Kind.day:
        big = TextSpan(children: [TextSpan(text: '${c.dayName} ${c.dayKey == 'legs' ? 'are' : 'is'} '), b(c.gap >= 2 ? 'fresh today' : 'ready again')]);
      case _Kind.routine:
        big = TextSpan(children: [TextSpan(text: '${c.info!.label} '), b('today?')]);
      case _Kind.tpl:
      case _Kind.picker:
        big = c.fresh ? TextSpan(children: [TextSpan(text: 'Let’s get '), b('started')]) : TextSpan(children: [TextSpan(text: 'Not sure '), b('what to train?')]);
    }

    // hero content
    String small = idx == 0 ? 'Picked for you' : 'Another option';
    String title = '';
    String body = '';
    String? img;
    String? orb;
    var chipsR = <Widget>[];
    switch (c.kind) {
      case _Kind.rest:
        small = 'Done for today ✓';
        title = 'Time to recharge';
        body = 'You trained ${c.buckets.map((x) => x.toLowerCase()).join(' and ')} today. Rest up, or play a quick round while it recovers.';
        chipsR = [_tealTag('${c.buckets.first} · ready in 2d', true), if (c.tomorrow.isNotEmpty) _tealTag('Tomorrow: ${c.tomorrow}', false), PressFx(child: GestureDetector(onTap: () => _openRest(false), child: _tealTag('🧘 Stretch', true)))];
      case _Kind.repeat:
        title = c.session!.title;
        body = 'Same as last ${c.weekday}: ${c.info!.n} exercise${c.info!.n == 1 ? '' : 's'}, about ${c.info!.est} min.${c.info!.focus.isEmpty ? '' : ' Focus: ${c.info!.focus.join(', ')}.'}';
        img = c.info!.img;
      case _Kind.day:
        title = c.dayKey == 'legs' ? 'Leg day' : '${c.dayName} day';
        final dn = c.buckets.map((x) => x.toLowerCase()).join(', ');
        body = c.gap >= 999 ? 'You haven’t logged $dn yet.' : 'Your $dn have rested ${c.gap} day${c.gap == 1 ? '' : 's'}.${c.gap < 2 ? ' Go a bit lighter.' : ''}';
        img = c.dayKey == 'push' ? 'chest' : (c.dayKey == 'pull' ? 'back' : 'quads');
        chipsR = [for (final x in c.buckets) _tag('$x · ${c.rest[x]! >= 999 ? 'new' : '${c.rest[x]}d'}', true)];
      case _Kind.routine:
        title = c.routine!.name;
        final why = c.gap >= 999 ? 'You haven’t done this one yet.' : (c.fresh ? 'You already did this today.' : 'Last done ${c.gap} day${c.gap == 1 ? '' : 's'} ago${idx == 0 ? ', your longest break' : ''}.');
        body = '${c.info!.n} exercise${c.info!.n == 1 ? '' : 's'} · about ${c.info!.est} min. $why${c.info!.focus.isEmpty ? '' : ' Focus: ${c.info!.focus.join(', ')}.'}';
        img = c.info!.img;
      case _Kind.tpl:
        small = 'Another option';
        title = c.tpl!.label;
        body = '${c.info!.n} exercises, about ${c.info!.est} min. Ready to go, just log your sets.';
        orb = '🏋️';
      case _Kind.picker:
        small = c.fresh ? 'Start here' : small;
        title = 'Pick a template';
        body = 'Beginner, splits, calisthenics and more. Ready to go, just log your sets.';
        orb = '📋';
    }

    if (idx == 0) {
      final wsub = switch (c.kind) {
        _Kind.rest => 'Rest day',
        _Kind.picker => 'Pick a template',
        _Kind.day => '${c.buckets.map((x) => x.toLowerCase()).join(', ')} ready',
        _ => '${c.info!.n} exercise${c.info!.n == 1 ? '' : 's'} · about ${c.info!.est} min',
      };
      final wtitle = c.kind == _Kind.rest ? 'Rest day' : title;
      WidgetsBinding.instance.addPostFrameCallback((_) => WidgetSync.push(wtitle, wsub));
    }
    final routineCands = cands.where((x) => x.kind == _Kind.routine).toList();
    final hero = Container(
      padding: EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        color: Color.alphaBlend((c.kind == _Kind.rest ? Color(0xFF5EEAD4).withOpacity(Pal.light ? .30 : .18) : gold.withOpacity(Pal.light ? .34 : .17)), panel),
      ),
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth;
        return Stack(clipBehavior: Clip.none, children: [
          if (c.kind == _Kind.rest) Positioned(right: -6, top: -6, child: _stretchPic(c.stretch)),
          if (img != null) Positioned(right: -6, top: -6, child: Image.asset('assets/muscles/$img.png', width: 104, height: 104, fit: BoxFit.cover, errorBuilder: (_, __, ___) => SizedBox(width: 104, height: 104))),
          if (orb != null)
            Positioned(
              right: -6,
              top: -6,
              child: Container(
                width: 104,
                height: 104,
                alignment: Alignment.center,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), gradient: SweepGradient(startAngle: 3.49, colors: [Color(0xFFFFD45C), Color(0xFFF2B134), Color(0xFFFF9D2E), Color(0xFFFFD45C)])),
                child: Text(orb, style: TextStyle(fontSize: 44)),
              ),
            ),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(small.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 1.54, color: c.kind == _Kind.rest ? Color(0xFF2BBFA8) : gold)),
            SizedBox(height: 6),
            SizedBox(width: w * .58, child: Text(title, style: TextStyle(fontFamily: 'Oswald', fontSize: 28, fontWeight: FontWeight.w700, height: 1.1, color: txt))),
            SizedBox(height: 6),
            ConstrainedBox(constraints: BoxConstraints(minHeight: 60), child: SizedBox(width: w * .64, child: Text(body, style: TextStyle(fontSize: 14, height: 1.4, color: dim)))),
            if (chipsR.isNotEmpty) ...[SizedBox(height: 10), Wrap(spacing: 6, runSpacing: 6, children: chipsR)],
            SizedBox(height: 16),
            Wrap(spacing: 12, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
              PressFx(child: GestureDetector(
                onTap: widget.busy ? null : () => _start(c),
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                  decoration: c.kind == _Kind.rest
                      ? BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF8FF5E4), Color(0xFF2BBFA8)]), borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: Color(0xFF2BBFA8).withOpacity(.3), blurRadius: 20, offset: Offset(0, 8))])
                      : BoxDecoration(color: txt, borderRadius: BorderRadius.circular(20)),
                  child: Text(c.kind == _Kind.picker ? 'CHOOSE' : (c.kind == _Kind.repeat ? 'REPEAT' : (c.kind == _Kind.rest ? 'PLAY A ROUND' : 'START')), style: TextStyle(fontFamily: 'Oswald', fontSize: c.kind == _Kind.rest ? 15 : 16, fontWeight: FontWeight.w700, letterSpacing: 1.6, color: c.kind == _Kind.rest ? Color(0xFF06302B) : bg)),
                ),
              )),
              if (cands.length > 1)
                PressFx(child: GestureDetector(
                  onTap: () => setState(() => pick = idx + 1),
                  child: Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('Not feeling it? Next →', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: dim))),
                )),
            ]),
          ]),
        ]);
      }),
    );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: EdgeInsets.only(top: 18, bottom: 28),
        child: SizedBox(
          height: 44,
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Flexible(child: Text(hi, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: dim))),
            Row(children: [
              KeyedSubtree(key: TourCtl.key('plates'), child: PlateButton(unit: data.unit)),
              SizedBox(width: 8),
              PressFx(child: GestureDetector(
                onTap: widget.busy ? null : widget.onToggleUnit,
                child: Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: line)),
                  child: Text(data.unit.toUpperCase(), style: TextStyle(fontFamily: 'JBMono', fontSize: 11, fontWeight: FontWeight.w700, color: dim)),
                ),
              )),
            ]),
          ]),
        ),
      ),
      Text.rich(TextSpan(style: bigStyle, children: [big])),
      Padding(
        padding: EdgeInsets.only(top: 12, bottom: 16),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            if (!fresh && st.streak >= 2) _chip('🔥 ${st.streak} day streak'),
            if (!fresh) _chip('💪 ${st.week}${data.weekGoal != null ? '/${data.weekGoal}' : ''} this week'),
            StepsChip(onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StepsScreen()))),
            if (!fresh && st.prs > 0) _chip('🏆 ${st.prs} PR${st.prs == 1 ? '' : 's'}'),
            Padding(
              padding: EdgeInsets.only(right: 8),
              child: KeyedSubtree(key: TourCtl.key('challenge'), child: TodayFab(
                data: data,
                onTap: () => showToday(context, data: data, uid: widget.uid, onData: widget.onData, onStartRoutine: (r) async => widget.onStartRoutine(r), onGoLog: () {}),
              )),
            ),
          ]),
        ),
      ),
      if (_deloadN() > 0) ...[_deloadCard(_deloadN()), SizedBox(height: 12)],
      hero,
      SizedBox(height: 12),
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: PressFx(child: GestureDetector(
              onTap: widget.onCoach,
              child: CustomPaint(
                painter: DashedBorderPainter(color: gold.withOpacity(.5), radius: 20),
                child: Container(
                  constraints: BoxConstraints(minHeight: 96),
                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(20)),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(shape: BoxShape.circle, gradient: SweepGradient(startAngle: 3.49, colors: [Color(0xFFFFD45C), Color(0xFFF2B134), Color(0xFFFF9D2E), Color(0xFFFFD45C)])),
                      child: Text('✦', style: TextStyle(fontSize: 20, color: Color(0xFF1A1300))),
                    ),
                    SizedBox(height: 8),
                    Text('Coach plan', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    Text('Tell it how you feel', style: TextStyle(fontSize: 12, color: dim)),
                  ]),
                ),
              ),
            )),
          ),
          SizedBox(width: 10),
          Expanded(
            child: PressFx(child: GestureDetector(
              onTap: widget.busy ? null : widget.onStartBlank,
              child: CustomPaint(
               painter: DashedBorderPainter(color: gold.withOpacity(.8), radius: 20, width: 1.6),
               child: Container(
                constraints: BoxConstraints(minHeight: 96),
                padding: EdgeInsets.all(10),
                decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(20)),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text('+', style: TextStyle(fontSize: 22, color: gold, height: 1)),
                  SizedBox(height: 6),
                  Text('BUILD WORKOUT', textAlign: TextAlign.center, style: TextStyle(fontFamily: 'Oswald', fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: 1.5, height: 1.15)),
                ]),
              ),
              ),
            )),
          ),
        ]),
      ),
      if (routineCands.isNotEmpty) ...[
        Padding(
          padding: EdgeInsets.fromLTRB(2, 24, 2, 10),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            KeyedSubtree(key: TourCtl.key('routines'), child: Text('YOUR ROUTINES', style: TextStyle(fontFamily: 'Oswald', fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: 1.8))),
            if (routineCands.length > 2) PressFx(child: GestureDetector(onTap: widget.onOpenRoutines, child: Text('See all (${routineCands.length})', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: gold)))),
          ]),
        ),
        Row(children: [
          for (int i = 0; i < routineCands.take(2).length; i++) ...[
            if (i > 0) SizedBox(width: 10),
            Expanded(
              child: PressFx(child: GestureDetector(
                onTap: () => setState(() => pick = cands.indexOf(routineCands[i])),
                child: Container(
                  padding: EdgeInsets.all(14),
                  decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(20), border: Border.all(color: identical(routineCands[i], c) ? gold : line)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(routineCands[i].routine!.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                    SizedBox(height: 3),
                    Text('${routineCands[i].info!.n} exercise${routineCands[i].info!.n == 1 ? '' : 's'} · ${routineCands[i].gap >= 999 ? 'new' : (routineCands[i].gap == 0 ? 'today' : '${routineCands[i].gap}d ago')}', style: TextStyle(fontSize: 12, color: dim)),
                  ]),
                ),
              )),
            ),
          ],
          if (routineCands.length == 1) Expanded(child: SizedBox()),
        ]),
      ],
      PressFx(child: GestureDetector(
        onTap: widget.onOpenTemplates,
        child: Padding(
          padding: EdgeInsets.fromLTRB(0, 20, 0, 8),
          child: Center(child: Text.rich(TextSpan(children: [TextSpan(text: 'Browse templates', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: dim)), TextSpan(text: '  ›', style: TextStyle(color: gold, fontSize: 15))]))),
        ),
      )),
    ]);
  }

  Widget _tealTag(String t, bool good) => Container(
        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: good ? Color(0xFF5EEAD4).withOpacity(.2) : txt.withOpacity(.08), borderRadius: BorderRadius.circular(99)),
        child: Text(t, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: good ? Color(0xFF2BBFA8) : txt)),
      );

  /// Same look as the web app: the drawing sits on the card (no white box). Lines are light on dark, dark on light.
  Widget _stretchPic(String name) {
    final dark = bg.computeLuminance() < .5;
    final c = dark ? 255.0 : 40.0;
    final m = <double>[0, 0, 0, 0, c, 0, 0, 0, 0, c, 0, 0, 0, 0, c, -.2126, -.7152, -.0722, 0, 255];
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: SizedBox(width: 104, height: 104, child: ColorFiltered(colorFilter: ColorFilter.matrix(m), child: Image.asset('assets/stretch/$name.webp', fit: BoxFit.cover, errorBuilder: (_, __, ___) => SizedBox.shrink()))),
    );
  }

  Widget _tag(String t, bool good) => Container(
        padding: EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(color: good ? gold.withOpacity(.14) : txt.withOpacity(.07), borderRadius: BorderRadius.circular(99)),
        child: Text(t, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: good ? gold : dim)),
      );
}
