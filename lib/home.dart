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
import 'challenge.dart';
import 'theme.dart';
import 'tour.dart';
import 'widgets.dart';
import 'body_stage.dart';
import 'ex_pic.dart';
import 'hero_tile.dart';
import 'insights_tab.dart';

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

/// The quiet line beside the logo.
String homeGreeting(UserData d) {
  if (d.done.isEmpty) return 'Welcome to SaviorFit';
  final hr = DateTime.now().hour;
  return SeasonCtl.greeting ?? (hr < 12 ? 'Good morning' : (hr < 18 ? 'Good afternoon' : 'Good evening'));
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
    GymHere.note.addListener(_again);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _widgetStart();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    LogHomeCtl.clear(this);
    GymHere.note.removeListener(_again);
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

  void _again() {
    if (mounted) setState(() {});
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
            SizedBox(width: 64, child: Text(big, style: TextStyle(fontFamily: 'Figtree', fontSize: 22, fontWeight: FontWeight.w700, color: goldTxt))),
            Expanded(child: Text(t, style: TextStyle(fontSize: 14, color: txt))),
          ]),
        );
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 14, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Rest smarter', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: goldTxt)),
            SizedBox(height: 4),
            Text('Deload week', style: TextStyle(fontFamily: 'Figtree', fontSize: 24, fontWeight: FontWeight.w600, color: txt)),
            SizedBox(height: 8),
            Text('One easier week every so often gives your muscles and joints time to catch up. Here is a simple way to do it.', style: TextStyle(fontSize: 13.5, color: dim, height: 1.4)),
            SizedBox(height: 16),
            row('60%', 'Use about 60% of your usual weights'),
            row('Half', 'Do about half your usual sets'),
            row('Same', 'Keep the same exercises and routine'),
            Text('A simple guide, not medical advice. Your normal workouts and history are not changed.', style: TextStyle(fontSize: 12.5, color: faint)),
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
        padding: EdgeInsets.fromLTRB(18, 6, 6, 6),
        constraints: BoxConstraints(minHeight: 60),
        decoration: cardDeco(),
        child: Row(children: [
          Expanded(child: Text.rich(TextSpan(style: TextStyle(fontSize: 13, color: dim), children: [TextSpan(text: '$n weeks in a row. ', style: TextStyle(fontWeight: FontWeight.w700, color: txt)), TextSpan(text: 'A lighter week helps you recover.')]))),
          PressFx(child: TextButton(onPressed: _deloadSheet, child: Text('How', style: TextStyle(color: goldTxt, fontWeight: FontWeight.w700)))),
          PressFx(child: IconButton(visualDensity: VisualDensity.compact, onPressed: () => _snoozeDeload(21), icon: Icon(Icons.close, size: 18, color: dim))),
        ]),
      );

  void _openRest(bool games) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => RestDayScreen(data: widget.data, uid: widget.uid, onData: widget.onData, startOnGames: games)));

  void _start(_Cand c) {
    switch (c.kind) {
      case _Kind.rest:
        _openRest(false);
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
    final fresh = data.routines.isEmpty && data.done.isEmpty;

    String tag = idx == 0 ? 'Picked for you' : 'Another option', title = '', body = '', more = '';
    var look = BodyLook({});
    String size(List<String> muscles) {
      final i = _info(muscles);
      return '${i.n} exercise${i.n == 1 ? '' : 's'}, ${i.est} min';
    }

    void fromSession(WorkoutSession x) {
      look = lookOf([for (final e in x.exercises) if (!e.cardio) (e.muscle, e.sets.length)]);
    }

    void fromTpl(Tpl t) {
      look = lookOf([for (final e in t.exercises) (e.muscle, e.sets ?? 3)]);
      more = size([for (final e in t.exercises) e.muscle]);
    }

    switch (c.kind) {
      case _Kind.rest:
        tag = 'Done for today';
        title = 'Time to recharge';
        final now = _day(DateTime.now());
        final ms = [for (final x in data.done) if (x.when != null && _day(x.when!) == now) for (final e in x.exercises) if (e.sets.isNotEmpty) (e.muscle, e.sets.length)];
        final w = muscleWords([for (final m in ms) m.$1]).toLowerCase();
        body = 'You trained $w. Rest up, or play a round.';
        look = lookOf(ms);
      case _Kind.repeat:
        tag = 'Same as last ${c.weekday}';
        title = calm(c.session!.title);
        body = muscleWords([for (final e in c.session!.exercises) e.muscle]);
        more = size([for (final e in c.session!.exercises) e.muscle]);
        fromSession(c.session!);
      case _Kind.day:
        title = c.dayKey == 'legs' ? 'Leg day' : '${c.dayName} day';
        final dn = c.buckets.map((x) => x.toLowerCase()).join(', ');
        body = c.gap >= 999 ? 'You haven’t logged $dn yet' : 'Rested ${c.gap} day${c.gap == 1 ? '' : 's'}${c.gap < 2 ? ', go a bit lighter' : ''}';
        final t = _dayTemplate(c.dayKey!);
        if (t != null) fromTpl(t);
      case _Kind.routine:
        tag = 'Your routine';
        title = calm(c.routine!.name);
        body = c.gap >= 999 ? 'Not done yet' : (c.fresh ? 'Done today' : 'Last done ${c.gap} day${c.gap == 1 ? '' : 's'} ago');
        more = size([for (final e in c.routine!.exercises) e.muscle]);
        look = lookOf([for (final e in c.routine!.exercises) (e.muscle, 3)]);
      case _Kind.tpl:
        title = c.tpl!.label;
        body = muscleWords([for (final e in c.tpl!.exercises) e.muscle]);
        fromTpl(c.tpl!);
      case _Kind.picker:
        tag = 'Not sure what to train?';
        title = 'Pick a template';
        body = '${Templates.all.length} ready-made workouts';
        look = BodyLook({}, yaw: .35);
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

    // the big tile takes the room that is left, so everything fits on one screen
    final mq = MediaQuery.of(context);
    final deload = _deloadN();
    final left = mq.size.height - mq.padding.top - 60 - (68 + mq.padding.bottom) - 6 - 12 - 20 - 54 - (fresh ? 142 : 112) - (deload > 0 ? 70 : 0) - (GymHere.note.value ? 58 : 0);
    final heroH = left.clamp(fresh ? 318.0 : 250.0, 480.0).toDouble();
    GymHere.height = heroH;

    final hero = fresh
        ? HeroTile(
            id: 'new',
            height: heroH,
            tag: 'Start here',
            title: 'Pick your first workout',
            text: 'Ready-made, or make your own.',
            look: BodyLook(everyMuscle, yaw: -.3, turn: true),
            two: true,
            buttons: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TileBtn('Browse templates', onTap: widget.busy ? null : widget.onOpenTemplates),
              SizedBox(height: 10),
              TileBtn('Build your own workout', soft: true, onTap: widget.busy ? null : widget.onStartBlank),
            ]),
          )
        : HeroTile(
            id: '$idx$title',
            height: heroH,
            tag: tag,
            title: title,
            text: body,
            more: c.kind == _Kind.rest || c.kind == _Kind.picker ? '' : more,
            look: look,
            lit: c.kind == _Kind.rest ? bodyTeal : bodyAmber,
            buttons: Row(children: [
              Expanded(child: TileBtn(c.kind == _Kind.picker ? 'Choose' : (c.kind == _Kind.rest ? 'Rest day' : 'Start'), onTap: widget.busy ? null : () => _start(c))),
              if (cands.length > 1) ...[
                SizedBox(width: 10),
                Semantics(label: 'Show next workout', child: TileBtn('Next', soft: true, onTap: () => setState(() => pick = idx + 1))),
              ],
            ]),
          );

    Widget stat(String v, String l, VoidCallback? onTap, {Key? key, Color? color, int flex = 10}) => Expanded(
          key: key,
          flex: flex,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: PressFx(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(v, maxLines: 1, style: TextStyle(fontSize: 19, height: 1.25, fontWeight: FontWeight.w700, color: color ?? txt))),
              FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(l, maxLines: 1, style: TextStyle(fontSize: 13.5, color: dim))),
            ])),
          ),
        );
    final ch = challengeToday(data);
    final ws = _monday(DateTime.now());
    final trained = {
      for (final x in data.done)
        if (x.when != null && !x.when!.isBefore(ws)) x.when!.weekday
    };
    final info = Container(
      padding: EdgeInsets.fromLTRB(18, 14, 18, 14),
      decoration: cardDeco(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text.rich(TextSpan(text: 'Week ', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: txt), children: [TextSpan(text: data.weekGoal != null ? '${st.week} of ${data.weekGoal}' : '${st.week}', style: TextStyle(fontWeight: FontWeight.w400, color: dim))])),
            ),
          ),
          SizedBox(width: 8),
          for (int i = 1; i <= 7; i++)
            Container(
              width: 22,
              height: 22,
              margin: EdgeInsets.only(left: 3),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: trained.contains(i) ? gold : panel2, shape: BoxShape.circle),
              child: Text('MTWTFSS'[i - 1], style: TextStyle(fontSize: 12.5, height: 1, fontWeight: FontWeight.w600, color: trained.contains(i) ? inkOnGold : dim)),
            ),
        ]),
        SizedBox(height: 12),
        ListenableBuilder(
          listenable: StepsCtl.I,
          builder: (context, _) {
            final sc = StepsCtl.I;
            return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (sc.supported) stat(sc.enabled && sc.granted ? fmtSteps(sc.today) : 'Turn on', 'steps', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => StepsScreen())), color: blueTxt),
              stat(ch.short, 'daily challenge', () => showToday(context, data: data, uid: widget.uid, onData: widget.onData, onStartRoutine: (r) async => widget.onStartRoutine(r), onGoLog: () {}), key: TourCtl.key('challenge'), flex: 13, color: ch.done ? okTxt : null),
              stat('${st.prs}', st.prs == 1 ? 'record' : 'records', () {
                InsightsCtl.seg.value = 'Strength';
                TourCtl.goTab?.call(2);
              }, flex: 8),
            ]);
          },
        ),
      ]),
    );

    final firsts = [for (final k in const [('beginnerFullBody', 'New to the gym'), ('fullBodyA', 'Trained before')]) for (final t in Templates.all.where((x) => x.key == k.$1)) (t, k.$2)];
    final easy = Container(
      padding: EdgeInsets.symmetric(horizontal: 18, vertical: 6),
      decoration: cardDeco(),
      child: Column(children: [
        for (int i = 0; i < firsts.length; i++)
          PressFx(child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.busy ? null : () => showTemplate(context, firsts[i].$1, () => widget.onStartTemplate(firsts[i].$1)),
            child: Container(
              height: 65,
              decoration: BoxDecoration(border: i == firsts.length - 1 ? null : Border(bottom: BorderSide(color: line))),
              child: Row(children: [
                ExPic(name: firsts[i].$1.exercises.first.name, size: 46),
                SizedBox(width: 14),
                Expanded(
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(firsts[i].$1.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: txt)),
                    Text('${firsts[i].$2}, ${firsts[i].$1.exercises.length} exercises', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: dim)),
                  ]),
                ),
                Icon(Icons.chevron_right_rounded, color: dim, size: 24),
              ]),
            ),
          )),
      ]),
    );

    final ask = KeyedSubtree(key: TourCtl.key('tellBar'), child: TileBtn(fresh ? 'Ask your coach' : 'Ask', card: true, icon: Icons.mic_none_rounded, onTap: () => widget.onTell(false)));
    LogHomeCtl.repeat = widget.onStartRepeat;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (deload > 0) ...[_deloadCard(deload), SizedBox(height: 10)],
      Rise(0, child: GymHere(busy: widget.busy, active: widget.data.active?.exercises.isNotEmpty ?? false, onStart: widget.onStartBlank, data: data, onRepeat: widget.onStartRepeat)),
      Rise(0, child: ValueListenableBuilder<bool>(valueListenable: GymHere.suggesting, builder: (_, on, child) => on ? SizedBox.shrink() : Padding(padding: EdgeInsets.only(bottom: 10), child: child!), child: hero)),
      Rise(1, child: fresh ? easy : info),
      SizedBox(height: 10),
      Rise(2, child: fresh ? ask : Row(children: [ask, SizedBox(width: 10), Expanded(child: TileBtn('Build workout', card: true, onTap: widget.busy ? null : widget.onStartBlank))])),
    ]);
  }
}
