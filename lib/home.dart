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
import 'gyms.dart';
import 'theme.dart';
import 'tell_bar.dart';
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

/// Lets the chat ask the Log screen what is up next and start it.
class LogHomeCtl {
  static String nextTitle = '';
  static VoidCallback? startTop;
  static void Function(WorkoutSession)? repeat;
  static Object? _owner;
  static void set(Object owner, String title, VoidCallback? start) {
    _owner = owner;
    nextTitle = title;
    startTop = start;
  }

  static void clear(Object owner) {
    if (_owner == owner) {
      _owner = null;
      nextTitle = '';
      startTop = null;
    }
  }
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
    required this.onTell,
    required this.onOpenRoutines,
    required this.onOpenTemplates,
  });
  final UserData data;
  final String uid;
  final void Function(UserData) onData;
  final bool busy;
  final void Function(Routine) onStartRoutine;
  final void Function(Tpl) onStartTemplate;
  final void Function(WorkoutSession) onStartRepeat;
  final VoidCallback onStartBlank;
  final void Function(bool mic) onTell;
  final VoidCallback onOpenRoutines;
  final VoidCallback onOpenTemplates;
  @override
  State<LogHome> createState() => _LogHomeState();
}

class _LogHomeState extends State<LogHome> with WidgetsBindingObserver {
  int pick = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _widgetStart();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    LogHomeCtl.clear(this);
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
      if (now.difference(s.when!).inDays < 7) prs += s.exercises.fold(0, (a, e) => a + e.sets.where((x) => x.isPR).length);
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
        decoration: cardDeco(22),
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

  bool chOpen = false;

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final cands = _cands();
    final idx = ((pick % cands.length) + cands.length) % cands.length;
    final c = cands[idx];
    final canStart = c.kind != _Kind.rest && c.kind != _Kind.picker;
    LogHomeCtl.set(
        this,
        !canStart
            ? ''
            : switch (c.kind) {
                _Kind.day => '${c.dayName} day',
                _Kind.routine => c.routine!.name,
                _Kind.repeat => 'Last ${c.weekday}',
                _Kind.tpl => c.tpl!.label,
                _ => '',
              },
        canStart ? () => _start(c) : null);
    final st = _stats();
    WidgetsBinding.instance.addPostFrameCallback((_) => WidgetSync.pushWeek(st.week, data.weekGoal ?? 0));
    final hr = DateTime.now().hour;
    final fresh = data.routines.isEmpty && data.done.isEmpty;
    final hi = SeasonCtl.greeting ?? (fresh ? 'Welcome to SaviorFit' : '${hr < 12 ? 'Good morning' : hr < 18 ? 'Good afternoon' : 'Good evening'}');

    final bigStyle = disp(31, h: 1.15);
    TextSpan b(String t) => TextSpan(text: t);
    late TextSpan big;
    switch (c.kind) {
      case _Kind.rest:
        big = TextSpan(children: [TextSpan(text: 'Nice work '), TextSpan(text: 'today')]);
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
    IconData? orb;
    var chipsR = <Widget>[];
    switch (c.kind) {
      case _Kind.rest:
        small = 'Done for today';
        title = 'Time to recharge';
        body = 'You trained ${c.buckets.map((x) => x.toLowerCase()).join(' and ')} today. Rest up, or play a quick round while it recovers.';
        chipsR = [_tag('${c.buckets.first} ready in 2 days', true), if (c.tomorrow.isNotEmpty) _tag('Tomorrow: ${c.tomorrow}', true), PressFx(child: GestureDetector(onTap: () => _openRest(false), child: _tag('Stretch  ›', true)))];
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
        orb = Icons.fitness_center_rounded;
      case _Kind.picker:
        small = c.fresh ? 'Start here' : small;
        title = 'Pick a template';
        body = 'Beginner, splits, calisthenics and more. Ready to go, just log your sets.';
        orb = Icons.assignment_outlined;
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
    final rested = c.kind == _Kind.rest;
    final deco = heroDeco(28);
    final hero = Container(
      clipBehavior: Clip.antiAlias,
      decoration: rested ? deco.copyWith(gradient: RadialGradient(center: Alignment(.48, -.36), radius: 1.05, colors: [Color(0xFFB4FAEE), Color(0xFF63DBC8), Color(0xFF33B7A2)], stops: [0, .5, 1])) : deco,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth;
          return ConstrainedBox(
            constraints: BoxConstraints(minHeight: 284, minWidth: w),
            child: Stack(children: [
              if (img != null)
                Positioned(right: 0, bottom: 0, width: w * .5, child: Image.asset('assets/hero/$img.webp', fit: BoxFit.fitWidth, alignment: Alignment.bottomCenter, errorBuilder: (_, __, ___) => SizedBox.shrink())),
              if (rested) Positioned(right: 10, top: 26, child: _stretchPic(c.stretch, w * .4)),
              if (orb != null) Positioned(right: 20, top: 40, child: Icon(orb, size: w * .32, color: inkOnGold.withOpacity(.82))),
              ConstrainedBox(
                constraints: BoxConstraints(minHeight: 284, minWidth: w),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(22, 18, 16, 16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(small, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: inkOnGold)),
                      SizedBox(height: 4),
                      SizedBox(width: w * .53, child: _FitTitle(title, width: w * .53)),
                    ]),
                    Padding(
                      padding: EdgeInsets.only(top: 14),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        if (chipsR.isNotEmpty) ...[SizedBox(width: w * .5, child: Wrap(spacing: 6, runSpacing: 6, children: chipsR)), SizedBox(height: 8)],
                        SizedBox(width: w * (img != null ? .44 : .52), child: Text(body, style: TextStyle(fontSize: 14, height: 1.35, fontWeight: FontWeight.w500, color: inkOnGold))),
                      ]),
                    ),
                  ]),
                ),
              ),
            ]),
          );
        }),
        Row(children: [
          Expanded(
            child: _heroBtn(
              c.kind == _Kind.picker ? 'Choose' : (c.kind == _Kind.repeat ? 'Repeat' : (rested ? 'Play a round' : 'Start')),
              widget.busy ? null : () => _start(c),
              main: true,
            ),
          ),
          if (cands.length > 1) SizedBox(width: 134, child: _heroBtn('Not feeling it?\nShow next', () => setState(() => pick = idx + 1), teal: rested)),
        ]),
      ]),
    );

    Widget stat(String v, String l, VoidCallback? onTap, {Key? key}) => Expanded(
          key: key,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: PressFx(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(v, maxLines: 1, style: disp(23, h: 1.25))),
              Text(l, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: dim)),
            ])),
          ),
        );
    Widget flat(String t, VoidCallback? onTap) => Expanded(
          child: PressFx(child: GestureDetector(
            onTap: onTap,
            child: Container(height: 52, alignment: Alignment.center, decoration: raisedDeco(16), child: Text(t, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: txt))),
          )),
        );
    final trophies = todayStatus(data).n;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Rise(0, child: Padding(
        padding: EdgeInsets.only(top: 2, bottom: 16, left: 2),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(hi, style: TextStyle(fontSize: 15, color: dim)),
          SizedBox(height: 2),
          ValueListenableBuilder<bool>(valueListenable: GymHere.suggesting, builder: (_, on, __) => Text.rich(TextSpan(style: bigStyle, children: [on ? TextSpan(text: 'Ready to train?') : big]))),
        ]),
      )),
      if (_deloadN() > 0) ...[_deloadCard(_deloadN()), SizedBox(height: 14)],
      Builder(builder: (_) {
        LogHomeCtl.repeat = widget.onStartRepeat;
        return SizedBox.shrink();
      }),
      Rise(1, child: GymHere(busy: widget.busy, active: widget.data.active?.exercises.isNotEmpty ?? false, onStart: widget.onStartBlank, data: data, onRepeat: widget.onStartRepeat)),
      Rise(2, child: ValueListenableBuilder<bool>(valueListenable: GymHere.suggesting, builder: (_, on, child) => on ? SizedBox.shrink() : Padding(padding: EdgeInsets.only(bottom: 16), child: child!), child: hero)),
      Rise(3, child: Row(children: [
        flat('Build workout', widget.busy ? null : widget.onStartBlank),
        SizedBox(width: 12),
        flat('My gyms', () => GymHere.openGyms?.call()),
      ])),
      Rise(4, child: Padding(
        padding: EdgeInsets.fromLTRB(3, 20, 0, 16),
        child: ListenableBuilder(
          listenable: StepsCtl.I,
          builder: (context, _) {
            final sc = StepsCtl.I;
            return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (!fresh) stat(data.weekGoal != null ? '${st.week} of ${data.weekGoal}' : '${st.week}', 'this week', null),
              if (!fresh && st.prs > 0) stat('${st.prs}', st.prs == 1 ? 'record' : 'records', null),
              if (sc.supported) stat(sc.enabled && sc.granted ? fmtSteps(sc.today) : 'Count', 'steps', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StepsScreen()))),
              stat('$trophies of 3', 'trophies', () => showToday(context, data: data, uid: widget.uid, onData: widget.onData, onStartRoutine: (r) async => widget.onStartRoutine(r), onGoLog: () {}), key: TourCtl.key('challenge')),
            ]);
          },
        ),
      )),
      Rise(5, child: KeyedSubtree(key: TourCtl.key('tellBar'), child: TellBar(text: 'Tell me what you did, or ask me', onTap: () => widget.onTell(false), onMic: () => widget.onTell(true)))),
    ]);
  }

  Widget _heroBtn(String t, VoidCallback? onTap, {bool main = false, bool teal = false}) => Material(
        type: MaterialType.transparency,
        child: Ink(
          height: 72,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: main ? [Color(0xFFFFFCF3), Color(0xFFF6E3B8)] : (teal ? [Color(0xFF2CA390), Color(0xFF23897A)] : [Color(0xFFD9951B), Color(0xFFC28111)]),
            ),
          ),
          child: InkWell(
            onTap: onTap,
            child: Center(
              child: Text(t, textAlign: TextAlign.center, style: main ? disp(25, color: inkOnGold, w: FontWeight.w700) : TextStyle(fontSize: 14, height: 1.3, fontWeight: FontWeight.w600, color: inkOnGold)),
            ),
          ),
        ),
      );

  /// The stretch drawing in dark ink on the coloured card.
  Widget _stretchPic(String name, double size) {
    const m = <double>[0, 0, 0, 0, 28, 0, 0, 0, 0, 24, 0, 0, 0, 0, 16, -.2126, -.7152, -.0722, 0, 255];
    // the clip keeps the filter inside the picture (without it the whole card turned black)
    return ClipRect(child: SizedBox(width: size, height: size, child: ColorFiltered(colorFilter: ColorFilter.matrix(m), child: Image.asset('assets/stretch/$name.webp', fit: BoxFit.contain, errorBuilder: (_, __, ___) => SizedBox.shrink()))));
  }

  Widget _tag(String t, bool good) => Container(
        padding: EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(color: inkOnGold.withOpacity(.13), borderRadius: BorderRadius.circular(99)),
        child: Text(t, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: inkOnGold)),
      );
}

/// The workout name as big as it fits: "Leg day" fills the card, a long routine name gets smaller. Never breaks a word.
class _FitTitle extends StatelessWidget {
  _FitTitle(this.text, {required this.width});
  final String text;
  final double width;
  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final words = text.trim().split(RegExp(r'\s+'));
    TextStyle st(double s) => TextStyle(fontFamily: 'Oswald', fontSize: s, fontWeight: FontWeight.w700, height: s > 50 ? 1.06 : 1.14, letterSpacing: s > 50 ? -.8 : 0, color: inkOnGold);
    var size = 76.0;
    for (; size > 24; size -= 4) {
      final t = TextPainter(text: TextSpan(text: text, style: st(size)), textDirection: TextDirection.ltr, textScaler: scaler, maxLines: 4)..layout(maxWidth: width);
      final longest = words.map((w) => (TextPainter(text: TextSpan(text: w, style: st(size)), textDirection: TextDirection.ltr, textScaler: scaler)..layout()).width).fold(0.0, (a, b) => a > b ? a : b);
      if (longest <= width && t.height <= 172 * scaler.scale(10) / 10 && !t.didExceedMaxLines) break;
    }
    return Text(text, maxLines: 4, overflow: TextOverflow.ellipsis, style: st(size));
  }
}
