import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'achievements.dart';
import 'brief.dart';
import 'celebrate.dart';
import 'push.dart';
import 'session_summary.dart';
import 'coach.dart';
import 'coach_ui.dart';
import 'content.dart';
import 'pro.dart';
import 'home.dart';
import 'login_screen.dart';
import 'ex_lib.dart';
import 'hold_timer.dart';
import 'ex_pic.dart';
import 'extras.dart';
import 'gyms.dart';
import 'models.dart';
import 'name_workout.dart';
import 'repo.dart';
import 'rest_timer.dart';
import 'routines_screen.dart';
import 'templates_screen.dart';
import 'theme.dart';
import 'tour.dart';
import 'today.dart';
import 'tips.dart';
import 'widgets.dart';

class LogScreen extends StatefulWidget {
  LogScreen({super.key, required this.data, required this.uid, required this.onData, required this.onReload, required this.timer, required this.onTell});
  final RestTimer timer;
  final void Function(bool mic) onTell;
  final UserData data;
  final String uid;
  final void Function(UserData) onData;
  final Future<void> Function() onReload;
  @override
  State<LogScreen> createState() => LogScreenState();
}

class LogScreenState extends State<LogScreen> {
  @override
  void initState() {
    super.initState();
    GymPlaces.locate().then((_) {
      if (mounted) setState(() {});
    });
  }

  String? openId; // '' = all closed. null = pick the default one.
  final Set<String> closedIds = {}; // used when the workout has fewer than 3 exercises
  bool busy = false;
  bool _building = false;
  String? get _emptyId => (widget.data.active != null && widget.data.active!.exercises.isEmpty) ? widget.data.active!.id : null;

  /// Same rule as the web app: under 3 exercises all stay open, otherwise one open at a time.
  String? _defaultOpen(WorkoutSession s) {
    if (s.exercises.isEmpty) return null;
    for (final e in s.exercises) {
      // the coach's set count wins, so a card never closes while the coach still wants another set
      final planned = e.coach?['sets'];
      final need = planned is num ? planned.toInt() : (e.target ?? 3);
      if (!e.cardio && e.coach?['skipped'] != true && e.sets.length < need) return e.id;
    }
    return s.exercises.last.id;
  }

  bool _isOpen(WorkoutSession s, Exercise e) {
    if (s.exercises.length < 3) return !closedIds.contains(e.id);
    return (openId ?? _defaultOpen(s)) == e.id;
  }

  void _toggleCard(WorkoutSession s, Exercise e) {
    setState(() {
      if (s.exercises.length < 3) {
        if (!closedIds.remove(e.id)) closedIds.add(e.id);
      } else {
        openId = _isOpen(s, e) ? '' : e.id;
      }
    });
  }

  UserData get data => widget.data;
  Repo get repo => Repo(widget.uid);

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  /// Runs one save. The screen only changes after the cloud confirms it.
  Map<String, dynamic>? _lastMap;
  Future<bool> run(Future<Map<String, dynamic>> Function() op) async {
    if (busy) return false;
    // Show the change right away on this phone; the real save runs behind it (same as logging a set).
    final tape = <String>[];
    final pre = await Repo.preview(op, tape);
    if (pre != null && mounted) {
      widget.onData(widget.data.withSession(WorkoutSession.fromMap(pre)));
      _bg(() => Repo.replay(tape, op), track: false);
      return true;
    }
    setState(() => busy = true);
    var ok = false;
    try {
      final m = await op();
      _lastMap = m;
      widget.onData(widget.data.withSession(WorkoutSession.fromMap(m)));
      ok = true;
    } on SaveException catch (e) {
      _toast(e.message);
    } catch (e) {
      _toast('Could not save. Check your internet and try again.');
    }
    if (mounted) setState(() => busy = false);
    return ok;
  }

  Future<void> startRoutine(Routine r) async {
    final ok = await run(() => repo.startWith(r.name, [for (final e in r.exercises) {'name': e.name, 'muscle': e.muscle, 'kind': e.cardio ? 'cardio' : null}], reuseId: _emptyId));
    if (ok) {
      _toast('Started ${r.name}');
      Brief.log('Started routine "${r.name}"');
    }
  }

  Future<void> startRepeat(WorkoutSession src) async {
    final ok = await run(() => repo.startWith(src.title, [for (final e in src.exercises) {'name': e.name, 'muscle': e.muscle, 'kind': e.cardio ? 'cardio' : null}], reuseId: _emptyId));
    if (ok) {
      _toast('Started ${src.title}');
      Brief.log('Started new session repeating "${src.title}"', 'History');
    }
  }

  Future<void> resetLog(WorkoutSession s) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: Text('Reset log?'),
        content: Text('This clears every exercise, set and the title from today’s workout. The workout stays, just empty. Your History is not touched.'),
        actions: [
          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Cancel'))),
          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Reset log', style: TextStyle(color: Color(0xFFE5686B))))),
        ],
      ),
    );
    if (yes != true) return;
    final ok = await run(() => repo.resetSession(s.id));
    if (ok) Brief.log('Reset today\u2019s log');
    if (ok && mounted) setState(() {
      openId = null;
      closedIds.clear();
    });
  }

  Future<void> startTemplate(Tpl t) async {
    final ok = await run(() => repo.startWith(t.label, [for (final e in t.exercises) {'name': e.name, 'muscle': e.muscle, 'targetSets': e.sets}], reuseId: _emptyId));
    if (ok) {
      _toast('Started ${t.label}');
      Brief.log('Started ${t.label}');
    }
  }

  Future<void> openRoutines() async {
    final r = await Navigator.of(context).push<Routine>(MaterialPageRoute(
      builder: (_) => RoutinesScreen(
        routines: widget.data.routines,
        onDelete: (r) async {
          try {
            final l = await repo.deleteRoutine(r.id);
            widget.onData(widget.data.copyWith(routines: parseRoutines(l)));
            return true;
          } on SaveException catch (e) {
            _toast(e.message);
          } catch (_) {
            _toast('Could not delete. Check your internet.');
          }
          return false;
        },
      ),
    ));
    if (r != null) await startRoutine(r);
  }

  Future<void> openTemplates() async {
    final t = await Navigator.of(context).push<Tpl>(MaterialPageRoute(builder: (_) => TemplatesScreen()));
    if (t != null) await startTemplate(t);
  }

  Future<void> saveAsRoutine(WorkoutSession s) async {
    final exs = s.exercises;
    if (exs.isEmpty) {
      _toast('Add an exercise first.');
      return;
    }
    final c = TextEditingController(text: s.name);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: Text('Save as routine'),
        content: TextField(controller: c, autofocus: true, decoration: InputDecoration(hintText: 'Routine name')),
        actions: [
          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Cancel'))),
          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: Text('Save'))),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    setState(() => busy = true);
    try {
      final l = await repo.saveRoutine(name, [for (final e in exs) {'name': e.name, 'muscle': e.muscle, 'kind': e.cardio ? 'cardio' : null}]);
      widget.onData(widget.data.copyWith(routines: parseRoutines(l)));
      _toast('Routine saved');
      Brief.log('Saved routine "$name" \u00b7 ${exs.length} exercise${exs.length == 1 ? '' : 's'}');
    } on SaveException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('Could not save. Check your internet.');
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _toggleUnit() async {
    final next = widget.data.unit == 'kg' ? 'lb' : 'kg';
    try {
      await repo.setSetting('unit', next);
      widget.onData(widget.data.copyWith(unit: next));
    } catch (_) {
      _toast('Could not save. Check your internet.');
    }
  }

  int _pending = 0;
  bool _flash = false;

  /// Saves in the background so the screen never waits (like the web app).
  Future<void> _bg(Future<Map<String, dynamic>> Function() op, {bool track = true}) async {
    if (track) Repo.preview(op, <String>[]);
    _pending++;
    try {
      final m = await op();
      _pending--;
      if (mounted && _pending == 0) widget.onData(widget.data.withSession(WorkoutSession.fromMap(m)));
    } on SaveException catch (e) {
      _pending--;
      _toast(e.message);
      widget.onReload();
    } catch (_) {
      _pending--;
      _toast('Could not save. Check your internet and try again.');
      widget.onReload();
    }
  }

  Exercise _copyEx(Exercise e, {List<SetEntry>? sets, List<SetEntry>? warmups}) => Exercise(
        id: e.id,
        name: e.name,
        muscle: e.muscle,
        target: e.target,
        sets: sets ?? e.sets,
        cardio: e.cardio,
        cardioCount: e.cardioCount,
        warmups: warmups ?? e.warmups,
        cardioList: e.cardioList,
        coach: e.coach,
        supersetWith: e.supersetWith,
      );

  final Set<String> _trophySeen = {};

  static const _ratio = {'Glutes': 2.0, 'Back': 1.5, 'Quads': 1.5, 'Traps': 1.5, 'Calves': 1.5, 'Chest': 1.25, 'Hamstrings': 1.25, 'Shoulders': 0.75, 'Shoulder/Trap': 1.0, 'Triceps': 0.6, 'Biceps': 0.5};

  /// One-time "that's strong" message when a muscle first passes its bodyweight ratio (needs your bodyweight in Profile).
  void _checkStrength(Exercise ex, double kg) {
    final bwRaw = widget.data.rawSettings['bodyweightKg'];
    final bw = bwRaw is num ? bwRaw.toDouble() : 0.0;
    if (bw <= 0) return;
    final r = _ratio[ex.muscle];
    if (r == null) return;
    final seen = widget.data.rawSettings['strengthBadges'];
    final map = <String, dynamic>{if (seen is Map) for (final e in seen.entries) '${e.key}': e.value};
    if (map[ex.muscle] == true) return;
    if (Eff.load(ex.name, kg) / bw < r) return;
    map[ex.muscle] = true;
    widget.onData(widget.data.copyWith(settingsPatch: {'strengthBadges': map}));
    () async {
      try {
        await Repo(widget.uid).setSetting('strengthBadges', map);
      } catch (_) {}
    }();
    Future.delayed(Duration(milliseconds: 1800), () {
      if (mounted) _toast('That\u2019s strong AF \u2014 ${ex.muscle} just crossed ${r}\u00d7 your bodyweight on ${ex.name} \u{1F4AA}');
    });
  }

  Future<bool> addSetAndRest(WorkoutSession s, Exercise ex, double kg, int reps, bool warm) async {
    final pr = warm ? null : widget.data.prKind(ex.name, kg, reps);
    final prevBest = warm ? 0.0 : Celebrate.prevBestE1rm(widget.data, ex.name);
    final id = newId();
    final entry = SetEntry(roundNice(kg), reps, id, pr != null, pr, null, DateTime.now());
    final next = WorkoutSession(
      id: s.id,
      name: s.name,
      when: s.when,
      started: s.started,
      active: s.active,
      coach: s.coach,
      exercises: [for (final e in s.exercises) e.id == ex.id ? (warm ? _copyEx(e, warmups: [...e.warmups, entry]) : _copyEx(e, sets: [...e.sets, entry])) : e],
    );
    widget.onData(widget.data.withSession(next));
    if (pr != null) {
      Celebrate.markFresh(id);
      if (widget.data.haptic) HapticFeedback.mediumImpact();
      final joke = Eff.isHold(ex.name) ? null : Celebrate.susJoke(widget.data, ex.name, kg, prevBest);
      _toast(joke ?? Celebrate.prWording(pr, ex.name));
      if (joke == null && prevBest > 0 && kg > 0 && !Eff.isHold(ex.name) && widget.data.rawSettings['setFlashEffect'] != false) {
        final key = '${s.id}:${ex.name}';
        if (_trophySeen.add(key)) {
          final dlt = e1rm(Eff.load(ex.name, kg), reps) - prevBest;
          Future.delayed(Duration(milliseconds: 350), () {
            if (!mounted) return;
            Celebrate.showTrophy(context,
                kick: 'NEW PR',
                title: ex.name,
                sub: kg > 0 ? '${widget.data.w(kg)} ${widget.data.unit} \u00d7 $reps' : '$reps reps',
                chip: dlt > 0.05 ? '+${widget.data.w(dlt)} ${widget.data.unit} EST. 1RM' : 'PERSONAL BEST');
          });
        }
      }
    }
    if (!warm) _checkStrength(ex, kg);
    if (widget.data.rawSettings['setFlashEffect'] != false && !warm) {
      setState(() => _flash = true);
      Future.delayed(Duration(milliseconds: 450), () {
        if (mounted) setState(() => _flash = false);
      });
    }
    Push.ex = ex.name;
    Push.setNo = ex.sets.length + (warm ? 0 : 1);
    bool restNow = widget.data.restAuto && !ex.cardio;
    if (restNow && !warm && ex.supersetWith != null) {
      // Superset: no rest between the pair. The timer starts once both have done the same number of sets.
      final partner = s.exercises.where((e) => e.id == ex.supersetWith).toList();
      if (partner.isNotEmpty && partner.first.supersetWith == ex.id) restNow = ex.sets.length + 1 == partner.first.sets.length;
    }
    if (restNow) widget.timer.start(widget.data.restSeconds);
    Brief.log('Added ${warm ? 'warm-up ' : 'set '}${Eff.isHold(ex.name) ? holdSet(kg, reps, widget.data.unit) : '${widget.data.w(kg)} ${widget.data.unit} \u00d7 $reps'} to "${ex.name}"${pr != null ? ' \u2014 new PR' : ''}');
    _bg(() => repo.addSet(s.id, ex.id, id, kg, reps, prType: pr, warm: warm));
    return true;
  }

  /// A, B, C... for each linked pair, in list order. role 1 = first of the pair.
  Map<String, ({String letter, int role, Exercise partner})> _ssMap(WorkoutSession s) {
    final m = <String, ({String letter, int role, Exercise partner})>{};
    int n = 0;
    for (final e in s.exercises) {
      if (e.supersetWith == null || m.containsKey(e.id)) continue;
      final ps = s.exercises.where((x) => x.id == e.supersetWith).toList();
      if (ps.isEmpty || ps.first.supersetWith != e.id) continue;
      final letter = String.fromCharCode(65 + (n++ % 26));
      m[e.id] = (letter: letter, role: 1, partner: ps.first);
      m[ps.first.id] = (letter: letter, role: 2, partner: e);
    }
    return m;
  }

  Future<void> _linkSuperset(WorkoutSession s, Exercise ex) async {
    // a pair whose other half was deleted counts as free
    final linked = _ssMap(s);
    final cands = [for (final e in s.exercises) if (e.id != ex.id && !e.cardio && !linked.containsKey(e.id)) e];
    if (cands.isEmpty) {
      _toast('Add another exercise first, then link the two.');
      return;
    }
    final pick = await showModalBottomSheet<Exercise>(
      context: context,
      isScrollControlled: true,
      backgroundColor: panel,
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(18, 18, 18, 10),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('SUPERSET WITH', style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w600)),
            SizedBox(height: 4),
            Text('${ex.name} + one more. No rest between the two.', style: TextStyle(color: dim, fontSize: 12.5)),
            SizedBox(height: 8),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                children: [
                  for (final c in cands)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: ExPic.has(c.name) ? ExPic(name: c.name, size: 40) : null,
                      title: Text(c.name, style: TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: c.muscle.isEmpty ? null : Text(c.muscle, style: TextStyle(color: dim, fontSize: 12)),
                      onTap: () => Navigator.pop(ctx, c),
                    ),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
    if (pick == null || !mounted) return;
    final ok = await run(() => repo.linkSuperset(s.id, ex.id, pick.id));
    if (ok) {
      Brief.log('Linked superset: ${ex.name} + ${pick.name}');
      _toast('Linked ${ex.name} + ${pick.name}');
    }
  }

  Future<void> addExercise(WorkoutSession s) async {
    final picks = await pickExercises(context);
    if (picks.isEmpty || !mounted) return;
    final ids = [for (final _ in picks) newId()];
    // Show them right away (like the web app); the saves run in the background, one after the other.
    final local = WorkoutSession(
      id: s.id,
      name: s.name,
      when: s.when,
      started: s.started,
      active: s.active,
      coach: s.coach,
      exercises: [...s.exercises, for (int i = 0; i < picks.length; i++) Exercise(id: ids[i], name: picks[i].name, muscle: picks[i].muscle, target: null, sets: [], cardio: picks[i].cardio)],
    );
    widget.onData(widget.data.withSession(local));
    setState(() {
      openId = ids.first; // the first new one opens, the old one closes
      closedIds.remove(ids.first);
    });
    for (int i = 0; i < picks.length; i++) {
      final pick = picks[i], id = ids[i];
      Brief.log('Added exercise "${pick.name}"');
      _bg(() => repo.addExercise(s.id, id, pick.name, pick.muscle, cardio: pick.cardio));
    }
  }

  Future<void> rename(WorkoutSession s) async {
    final c = TextEditingController(text: s.name);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: Text('Workout name'),
        content: TextField(controller: c, autofocus: true, decoration: InputDecoration(hintText: 'e.g. Push Day')),
        actions: [
          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Cancel'))),
          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: Text('Save'))),
        ],
      ),
    );
    if (name == null) return;
    Brief.log('Renamed the workout to "$name"');
    await run(() => repo.renameSession(s.id, name));
  }

  Future<void> finish(WorkoutSession s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: Text('Finish workout?'),
        content: Text('${s.setCount} sets across ${s.exerciseCount} exercises. Exercises with no sets are left out.'),
        actions: [
          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Not yet'))),
          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Finish'))),
        ],
      ),
    );
    if (ok != true) return;
    widget.timer.stop();
    // Finish instantly (like the web app): show the summary now, save in the background.
    final kept = s.exercises.where((e) => e.sets.isNotEmpty || e.cardioCount > 0).toList();
    if (kept.isEmpty) {
      _toast('Log at least one set before finishing.');
      return;
    }
    final fin = WorkoutSession(id: s.id, name: s.name, when: DateTime.now(), started: s.started ?? s.when, active: false, coach: s.coach, exercises: kept);
    final tiersBefore = Celebrate.tiers(widget.data);
    final snapshot = widget.data.withSession(fin);
    final won = Celebrate.unlocks(snapshot, tiersBefore);
    widget.onData(snapshot);
    Brief.log('Finished session "${s.title}" \u00b7 ${s.exerciseCount} exercise${s.exerciseCount == 1 ? '' : 's'} \u00b7 ${s.setCount} sets');
    setState(() {
      openId = null;
      closedIds.clear();
    });
    _bg(() => repo.finishSession(s.id));
    unawaited(GymPlaces.record(fin.id));
    if (!mounted) return;
    if (widget.data.rawSettings['sessionSummary'] != false) {
      await showSessionSummary(context, snapshot, fin);
    }
    if (won.isNotEmpty && mounted) {
      Future.delayed(Duration(milliseconds: 500), () {
        if (mounted) Celebrate.showAchBanner(context, won, onView: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AchievementsScreen(data: snapshot))));
      });
    }
  }

  Widget _tile(IconData icon, String title, String sub, VoidCallback onTap) => PressFx(child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: busy ? null : onTap,
        child: Container(
          padding: EdgeInsets.all(14),
          decoration: cardDeco(22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: gold, size: 22),
            SizedBox(height: 8),
            Text(title, style: TextStyle(fontFamily: 'Oswald', fontWeight: FontWeight.w600, fontSize: 15, letterSpacing: .4)),
            SizedBox(height: 2),
            Text(sub, style: TextStyle(color: dim, fontSize: 12)),
          ]),
        ),
      ));

  Future<bool> _needPro() async {
    if (data.isPro) return false;
    final r = await openPricing(context, data, widget.uid, widget.onData, widget.onReload);
    if (r == 'signup' && mounted) {
      await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => LoginScreen(linking: true)));
      if (mounted) await widget.onReload();
    }
    return true;
  }

  // ---------- what the + button calls ----------

  bool get _workoutOpen => data.active != null && data.active!.exercises.isNotEmpty;

  /// Only one workout can be open at a time.
  bool _blocked() {
    if (!_workoutOpen) return false;
    _toast('A workout is already open. Finish or reset it first.');
    return true;
  }

  Future<void> menuBuild() async {
    if (_workoutOpen) return;
    // Always name it first (full screen), then go straight into the logging area.
    final name = await askWorkoutName(context);
    if (name == null || !mounted) return;
    final nm = name.isEmpty ? 'Workout' : name;
    final cur = data.active;
    final ok = cur == null
        ? await run(() => repo.startWith(nm, const <Map<String, dynamic>>[]))
        : await run(() => repo.renameSession(cur.id, nm)); // an empty workout was left open: just name it
    if (!ok) return;
    if (mounted) setState(() => _building = true);
  }

  Future<void> _renameDialog(WorkoutSession s) async {
    final ctl = TextEditingController(text: s.name);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: Text('Workout name'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          maxLength: 40,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(hintText: 'Name your workout', counterText: ''),
          onSubmitted: (x) => Navigator.pop(ctx, x),
        ),
        actions: [
          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Cancel'))),
          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, ctl.text), child: Text('Save'))),
        ],
      ),
    );
    if (v == null || !mounted) return;
    final nm = v.trim().isEmpty ? 'Workout' : v.trim();
    if (nm == s.name.trim()) return;
    Brief.log('Renamed the workout to "$nm"');
    run(() => repo.renameSession(s.id, nm));
  }

  /// The small tools that used to crowd the header: plates, unit, today's goal, reset.
  Future<void> _toolsSheet(WorkoutSession s) async {
    var unit = data.unit;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (ctx) => StatefulBuilder(builder: (ctx, setSt) {
        Widget row(Widget icon, String label, Widget trailing, VoidCallback? onTap, {Color? color}) => InkWell(
              onTap: onTap,
              child: Container(
                height: 58,
                padding: EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: line))),
                child: Row(children: [
                  SizedBox(width: 40, child: Center(child: icon)),
                  SizedBox(width: 8),
                  Expanded(child: Text(label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: color ?? txt))),
                  trailing,
                ]),
              ),
            );
        Widget seg(String u) => GestureDetector(
              onTap: () {
                if (unit == u) return;
                setSt(() => unit = u);
                _toggleUnit();
              },
              child: Container(
                height: 32,
                padding: EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: unit == u ? gold : Colors.transparent, borderRadius: BorderRadius.circular(9)),
                child: Text(u.toUpperCase(), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: unit == u ? Color(0xFF1C1500) : dim)),
              ),
            );
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: line, borderRadius: BorderRadius.circular(2)))),
              SizedBox(height: 12),
              Text('Workout tools', style: TextStyle(fontFamily: 'Oswald', fontSize: 20, fontWeight: FontWeight.w700)),
              SizedBox(height: 6),
              row(CustomPaint(size: Size(22, 16), painter: _SheetBarbell(gold)), 'Plate calculator', Icon(Icons.chevron_right, color: faint), () {
                Navigator.pop(ctx);
                showPlateCalc(context, unit: data.unit, startWeight: null, canUse: true);
              }),
              row(Text('KG', style: TextStyle(fontFamily: 'JBMono', fontSize: 13, fontWeight: FontWeight.w700, color: gold)), 'Weight unit',
                  Container(padding: EdgeInsets.all(3), decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)), child: Row(children: [seg('kg'), seg('lb')])), null),
              row(Icon(Icons.emoji_events_outlined, color: gold, size: 21), 'Today\u2019s goal', Text('${todayStatus(data).n}/3', style: TextStyle(fontFamily: 'JBMono', fontSize: 14, color: dim)), () {
                Navigator.pop(ctx);
                showToday(context, data: data, uid: widget.uid, onData: widget.onData, onStartRoutine: (r) async => startRoutine(r), onGoLog: () {});
              }),
              row(Text('\u21bb', style: TextStyle(fontSize: 20, color: Color(0xFFFFB347), height: 1)), 'Reset this workout', SizedBox.shrink(), () {
                Navigator.pop(ctx);
                resetLog(s);
              }, color: Color(0xFFFFB347)),
            ]),
          ),
        );
      }),
    );
  }

  Future<void> menuStartRoutine(Routine r) async {
    if (!_blocked()) await startRoutine(r);
  }

  Future<void> menuCoach() async {
    if (!_blocked()) await _openCoach();
  }

  Future<void> menuRoutines() async {
    if (!_blocked()) await openRoutines();
  }

  Future<void> menuTemplates() async {
    if (!_blocked()) await openTemplates();
  }

  /// Cardio joins the open workout, or starts one.
  Future<void> menuCardio() async {
    final pick = await pickExercise(context, type: 'cardio');
    if (pick == null || !mounted) return;
    final s = data.active;
    final bool ok;
    if (s == null || s.exercises.isEmpty) {
      ok = await run(() => repo.startWith(pick.name, [{'name': pick.name, 'muscle': pick.muscle, 'kind': pick.cardio ? 'cardio' : null}], reuseId: _emptyId));
    } else {
      final id = newId();
      ok = await run(() => repo.addExercise(s.id, id, pick.name, pick.muscle, cardio: pick.cardio));
    }
    if (ok) Brief.log('Added "${pick.name}"');
  }

  Future<void> _openCoach() async {
    if (await _needPro() || !mounted) return;
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => CoachPlanScreen(data: data, uid: widget.uid, onData: widget.onData, timer: widget.timer)));
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final s = data.active;
    final children = <Widget>[];
    if (s != null && s.exercises.isNotEmpty && _building) _building = false;
    if (s == null || (s.exercises.isEmpty && !_building)) {
      children.add(LogHome(
        data: data,
        uid: widget.uid,
        onData: widget.onData,
        busy: busy,
        onStartRoutine: startRoutine,
        onStartTemplate: startTemplate,
        onStartRepeat: startRepeat,
        onStartBlank: menuBuild,
        onTell: widget.onTell,
        onOpenRoutines: openRoutines,
        onOpenTemplates: openTemplates,
      ));
    } else {
      final started = s.started ?? s.when ?? DateTime.now(); // an open workout keeps its start time in 'when'
      final hasEx = s.exercises.isNotEmpty;
      final canFin = hasEx && !busy;
      children.addAll([
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: busy ? null : () => _renameDialog(s),
              child: Text(
                s.name.trim().isEmpty ? 'Workout' : s.name.trim(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: disp(32),
              ),
            ),
          ),
          SizedBox(width: 10),
          if (hasEx) ...[
            PressFx(child: GestureDetector(
              onTap: () => _toolsSheet(s),
              child: Container(
                width: 46,
                height: 46,
                alignment: Alignment.center,
                decoration: raisedDeco(23),
                child: Icon(Icons.more_horiz, color: txt, size: 24),
              ),
            )),
            SizedBox(width: 10),
          ],
          PressFx(child: GestureDetector(
            onTap: canFin ? () => finish(s) : () => _toast(hasEx ? 'Saving\u2026 one moment' : 'Add an exercise first'),
            child: Container(
              height: 46,
              padding: EdgeInsets.symmetric(horizontal: 20),
              alignment: Alignment.center,
              decoration: raisedDeco(23),
              child: Text('Finish', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: canFin ? txt : txt.withOpacity(.4))),
            ),
          )),
        ]),
        SizedBox(height: 4),
        DefaultTextStyle(
          style: TextStyle(fontFamily: 'Inter', fontSize: 14, color: dim),
          child: Row(children: [
            _ElapsedText(start: started),
            Text(' \u00b7 ${fmtDay(s.when)} \u00b7 ${s.exercises.length} exercise${s.exercises.length == 1 ? '' : 's'} \u00b7 '),
            AnimatedScale(scale: _flash ? 1.28 : 1, duration: Duration(milliseconds: 180), curve: Curves.easeOut, child: Text(s.setCount == 1 ? '1 set' : '${s.setCount} sets')),
          ]),
        ),
        SizedBox(height: hasEx ? 4 : 18),
      ]);
      for (final ex in s.exercises) {
        children.add(ExerciseCard(
          key: ValueKey(ex.id),
          ex: ex,
          factor: data.factor,
          unit: data.unit,
          open: _isOpen(s, ex),
          busy: busy,
          cardColor: cardColorOf(data),
          ss: _ssMap(s)[ex.id],
          onJump: () {
            final p = _ssMap(s)[ex.id]?.partner;
            if (p == null) return;
            setState(() {
              openId = p.id;
              closedIds.remove(p.id);
            });
          },
          onChange: () async {
            final pick = await pickExercise(context);
            if (pick == null || !mounted) return;
            // sets cannot become cardio (or the other way round)
            if (pick.cardio && !ex.cardio && (ex.sets.isNotEmpty || ex.warmups.isNotEmpty)) return _toast('This exercise already has sets. Add the cardio as a new exercise.');
            if (!pick.cardio && ex.cardio && ex.cardioCount > 0) return _toast('This exercise already has cardio logged. Add the other one as a new exercise.');
            final ok = await run(() => repo.renameExercise(s.id, ex.id, pick.name, pick.muscle, cardio: pick.cardio));
            if (ok) Brief.log('Changed exercise "${ex.name}" to "${pick.name}"');
          },
          onLink: () => _linkSuperset(s, ex),
          onUnlink: () async {
            final ok = await run(() => repo.unlinkSuperset(s.id, ex.id));
            if (ok) Brief.log('Unlinked superset: "${ex.name}"');
          },
          tryText: tryLine(data, ex, data.lastBestFor(ex.name)),
          lastCardio: ex.cardio ? _lastCardio(data, ex) : null,
          firstTime: ex.sets.isEmpty && data.rawSettings['experienceLevel'] != 'intermediate' && data.rawSettings['experienceLevel'] != 'advanced' && data.prevSetsFor(ex.name).isEmpty,
          onToggleWarm: (set) async {
            final ok = await run(() => repo.toggleWarm(s.id, ex.id, set.id));
            if (ok) Brief.log('Moved set ${Eff.isHold(ex.name) ? holdSet(set.kg, set.reps, data.unit) : '${data.w(set.kg)} \u00d7 ${set.reps}'} on "${ex.name}" between warm-up and working');
            return ok;
          },
          // Pro: set 1 starts at your last best, like the web app. Later sets repeat the one you just logged.
          prefill: data.rawSettings['prefillSets'] == false ? null : (data.isPro && ex.sets.isEmpty ? data.lastBestFor(ex.name) : null) ?? data.lastSetFor(ex.name),
          prevSets: data.prevSetsFor(ex.name),
          lastBest: data.lastBestFor(ex.name),
          here: data.isFromHere(ex.name),
          holdBest: Eff.isHold(ex.name) ? (kg) => data.holdBest(ex.name, kg) : null,
          range: data.goal == 'strength' && coachIsIso(ex.name) ? (8, 12) : data.repRange,
          onToggle: () => _toggleCard(s, ex),
          distUnit: data.unit == 'lb' ? 'mi' : 'km',
          onAddSet: (kg, reps, warm) => addSetAndRest(s, ex, kg, reps, warm),
          onAddCardio: (sec, km, inc) {
            Brief.log('Added cardio ${fmtMMSS(sec)} to "${ex.name}"');
            return run(() => repo.addCardio(s.id, ex.id, sec, km, inc));
          },
          onDeleteCardio: (c) {
            Brief.log('Deleted a cardio entry from "${ex.name}"');
            return run(() => repo.deleteCardio(s.id, ex.id, c.id));
          },
          onEditSet: (set, kg, reps, note) {
            Brief.log('Edited set on "${ex.name}": ${Eff.isHold(ex.name) ? '${holdSet(set.kg, set.reps, data.unit)} \u2192 ${holdSet(kg, reps, data.unit)}' : '${data.w(set.kg)} \u00d7 ${set.reps} \u2192 ${data.w(kg)} \u00d7 $reps'}');
            return run(() => repo.editSet(s.id, ex.id, set.id, kg, reps, note: note));
          },
          onDeleteSet: (set) {
            Brief.log('Deleted set ${Eff.isHold(ex.name) ? holdSet(set.kg, set.reps, data.unit) : '${data.w(set.kg)} \u00d7 ${set.reps}'} from "${ex.name}"');
            return run(() => repo.deleteSet(s.id, ex.id, set.id));
          },
          onDeleteExercise: () async {
            final ok = await run(() => repo.deleteExercise(s.id, ex.id));
            if (ok) Brief.log('Deleted exercise "${ex.name}"');
            if (ok && mounted) setState(() {
      openId = null;
      closedIds.clear();
    });
          },
        ));
      }
      children.addAll([
        SizedBox(height: 6),
        if (s.exercises.isEmpty)
          KeyedSubtree(key: TourCtl.key('addEx'), child: PressFx(child: GestureDetector(
            onTap: busy ? null : () => addExercise(s),
            child: Container(
                width: double.infinity,
                padding: EdgeInsets.symmetric(vertical: 30, horizontal: 20),
                decoration: heroDeco(26),
                child: Column(children: [
                  Icon(Icons.add_rounded, size: 52, color: inkOnGold),
                  SizedBox(height: 6),
                  Text('Add your first exercise', style: disp(25, color: inkOnGold, w: FontWeight.w700)),
                  SizedBox(height: 4),
                  Text('Then tap Log set after each set', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: inkOnGold)),
                ]),
            ),
          ))),
        if (s.exercises.isNotEmpty)
        KeyedSubtree(key: TourCtl.key('addEx'), child: PressFx(child: GestureDetector(
          onTap: busy ? null : () => addExercise(s),
          child: Container(
            height: 52,
            margin: EdgeInsets.only(top: 12),
            alignment: Alignment.center,
            decoration: raisedDeco(16),
            child: Text('Add exercise', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: txt)),
          ),
        ))),
        if (s.exercises.isEmpty) Center(child: PressFx(child: TextButton(onPressed: () => setState(() => _building = false), child: Text('Cancel', style: TextStyle(color: dim))))),
        if (s.exercises.isNotEmpty) Center(child: PressFx(child: TextButton(
          onPressed: busy ? null : () => saveAsRoutine(s),
          child: Text('Save as routine', style: TextStyle(color: dim, fontSize: 13)),
        ))),
      ]);
    }
    return Stack(children: [
      RefreshIndicator(
        color: gold,
        onRefresh: widget.onReload,
        child: ListView(
          physics: AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(20, 12, 20, (s != null && s.exercises.isNotEmpty) ? 190 : 112),
          children: children,
        ),
      ),
      if (busy) Positioned(top: 0, left: 0, right: 0, child: LinearProgressIndicator(minHeight: 2, color: gold, backgroundColor: Colors.transparent)),
    ]);
  }
}

class ExerciseCard extends StatefulWidget {
  ExerciseCard({
    super.key,
    required this.ex,
    required this.factor,
    required this.unit,
    required this.open,
    required this.busy,
    required this.prefill,
    required this.prevSets,
    required this.lastBest,
    this.here = false,
    required this.range,
    required this.onToggle,
    required this.distUnit,
    required this.onAddSet,
    required this.onAddCardio,
    required this.onDeleteCardio,
    required this.onEditSet,
    required this.onDeleteSet,
    required this.onDeleteExercise,
    this.cardColor,
    this.ss,
    this.onJump,
    this.onChange,
    this.onLink,
    this.onUnlink,
    this.onToggleWarm,
    this.tryText,
    this.lastCardio,
    this.firstTime = false,
    this.holdBest,
  });
  final int Function(double kg)? holdBest; // the longest hold so far at a weight (planks and other holds)
  final String? tryText;
  final CardioEntry? lastCardio;
  final bool firstTime;
  final ({String letter, int role, Exercise partner})? ss;
  final VoidCallback? onJump, onChange, onLink, onUnlink;
  final Future<bool> Function(SetEntry set)? onToggleWarm;
  final Color? cardColor;
  final Exercise ex;
  final double factor;
  final String unit;
  final bool open;
  final bool busy;
  final SetEntry? prefill;
  final List<SetEntry> prevSets;
  final SetEntry? lastBest;
  final bool here; // the last numbers are from the gym you are at
  final (int, int) range;
  final VoidCallback onToggle;
  final String distUnit; // km or mi
  final Future<bool> Function(double kg, int reps, bool warm) onAddSet;
  final Future<bool> Function(int sec, double? km, double? incline) onAddCardio;
  final Future<bool> Function(CardioEntry c) onDeleteCardio;
  final Future<bool> Function(SetEntry set, double kg, int reps, String? note) onEditSet;
  final Future<bool> Function(SetEntry set) onDeleteSet;
  final Future<void> Function() onDeleteExercise;
  @override
  State<ExerciseCard> createState() => _ExerciseCardState();
}

class _ExerciseCardState extends State<ExerciseCard> {
  late final TextEditingController wCtl = TextEditingController(text: widget.prefill == null ? '' : _fmt(widget.prefill!.kg));
  late final TextEditingController rCtl = TextEditingController(text: widget.prefill == null ? '' : '${widget.prefill!.reps}');
  bool warm = false;
  bool get _hold => !widget.ex.cardio && Eff.isHold(widget.ex.name);
  late bool _holdKg = (widget.prefill?.kg ?? 0) > 0; // the weight box of a hold: only when it is used
  // "set added" feedback: green check, a +1 SET that floats up, and a flash on the new row
  int _pop = 0;
  int _freshN = 0;
  bool _popOn = false;
  Timer? _popTimer;
  final _logKey = GlobalKey();

  /// The gold button must never hide behind the chat or rest bar: slide the page up just enough when it does.
  void _showLogButton() => WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = _logKey.currentContext;
        if (!mounted || c == null || !widget.open) return;
        final box = c.findRenderObject();
        final view = Scrollable.maybeOf(c)?.context.findRenderObject();
        if (box is! RenderBox || view is! RenderBox || !box.attached || !view.attached) return;
        final bottom = box.localToGlobal(Offset(0, box.size.height), ancestor: view).dy;
        if (bottom <= view.size.height - 176 || bottom > view.size.height * 2) return;
        Scrollable.of(c).position.animateTo(
              (Scrollable.of(c).position.pixels + bottom - (view.size.height - 176)).clamp(0.0, Scrollable.of(c).position.maxScrollExtent).toDouble(),
              duration: Duration(milliseconds: 260),
              curve: Curves.easeOut,
            );
      });

  void _firePop(int setNo) {
    _showLogButton();
    setState(() {
      _pop++;
      _freshN = setNo;
      _popOn = true;
    });
    _popTimer?.cancel();
    _popTimer = Timer(Duration(milliseconds: 1000), () {
      if (mounted) setState(() => _popOn = false);
    });
  }
  final cMin = TextEditingController();
  final cSec = TextEditingController();
  final cDist = TextEditingController();
  final cInc = TextEditingController();

  @override
  void didUpdateWidget(covariant ExerciseCard old) {
    super.didUpdateWidget(old);
    final was = old.prefill;
    final untouched = (wCtl.text.isEmpty && rCtl.text.isEmpty) || (was != null && wCtl.text == _fmt(was.kg) && rCtl.text == '${was.reps}');
    if (widget.prefill != null && untouched) {
      wCtl.text = _fmt(widget.prefill!.kg);
      rCtl.text = '${widget.prefill!.reps}';
      if (widget.prefill!.kg > 0) _holdKg = true; // never a weight that is not on screen
    }
  }

  @override
  void dispose() {
    _popTimer?.cancel();
    _tick?.cancel();
    PlateBus.pick.removeListener(_plate);
    HoldStore.rev.removeListener(_holdChanged);
    wCtl.dispose();
    rCtl.dispose();
    cMin.dispose();
    cSec.dispose();
    cDist.dispose();
    cInc.dispose();
    super.dispose();
  }

  String _fmt(double kg) => fmtW(kg, widget.unit);

  /// Returns kg and reps, or null (with a message) when the numbers are not sensible.
  /// [was] is the weight the box was filled with: if its text was not changed, that exact weight is kept.
  (double, int)? _parse(String w, String r, {double? was}) {
    final wv = _hold && w.trim().isEmpty ? 0.0 : double.tryParse(w.trim().replaceAll(',', '.'));
    final rv = int.tryParse(r.trim());
    if (wv == null || wv < 0) {
      _msg('Enter a weight.');
      return null;
    }
    if (_hold && (rv == null || rv < 1 || rv > 3600)) {
      _msg('Enter seconds between 1 and 3600.');
      return null;
    }
    if (rv == null || rv < 1 || (!_hold && rv > 500)) {
      _msg('Enter reps between 1 and 500.');
      return null;
    }
    final kg = was != null && w.trim() == _fmt(was) ? was : roundNice(wv / widget.factor);
    if (kg > 1000) {
      _msg('That weight looks too high.');
      return null;
    }
    return (kg, rv);
  }

  void _msg(String m) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _add() async {
    final p = _parse(wCtl.text, rCtl.text, was: widget.prefill?.kg);
    if (p == null) return;
    await widget.onAddSet(p.$1, p.$2, warm); // keeps the numbers so the next set is one tap
  }

  Future<void> _edit(SetEntry s) async {
    final w = TextEditingController(text: _fmt(s.kg));
    final r = TextEditingController(text: '${s.reps}');
    final n = TextEditingController(text: s.note ?? '');
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: Text('Edit set'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Expanded(child: TextField(controller: w, keyboardType: TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: widget.unit))),
            SizedBox(width: 12),
            Expanded(child: TextField(controller: r, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: _hold ? 'seconds' : 'reps'))),
          ]),
          SizedBox(height: 10),
          TextField(controller: n, maxLength: 240, decoration: InputDecoration(labelText: 'Note (optional)')),
        ]),
        actions: [
          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, 'del'), child: Text('Delete', style: TextStyle(color: Color(0xFFE5686B))))),
          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Cancel'))),
          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, 'save'), child: Text('Save'))),
        ],
      ),
    );
    if (res == 'del') {
      await widget.onDeleteSet(s);
    } else if (res == 'save') {
      final p = _parse(w.text, r.text, was: s.kg);
      if (p != null) await widget.onEditSet(s, p.$1, p.$2, n.text);
    }
  }

  Future<void> _addCardio() async {
    final m = double.tryParse(cMin.text.trim()) ?? 0;
    final sc = double.tryParse(cSec.text.trim()) ?? 0;
    if (sc >= 60) {
      _msg('Seconds should be under 60.');
      return;
    }
    final sec = (m * 60 + sc).round();
    if (sec <= 0) {
      _msg('Enter a time first.');
      return;
    }
    if (sec > 86400) {
      _msg('That is over 24 hours. Check the time.');
      return;
    }
    double? km;
    final dv = cDist.text.trim().replaceAll(',', '.');
    if (dv.isNotEmpty) {
      final d = double.tryParse(dv);
      if (d == null || d < 0) {
        _msg('Check the distance.');
        return;
      }
      km = widget.distUnit == 'mi' ? d / 0.621371 : d;
      if (km > 1000) {
        _msg('That distance looks too long.');
        return;
      }
      if (km > 0 && km / (sec / 3600) > 100) {
        _msg('That is over 100 km/h. Check the time or distance.');
        return;
      }
      if (km == 0) km = null;
    }
    double? inc;
    final iv = cInc.text.trim();
    if (iv.isNotEmpty) {
      inc = double.tryParse(iv);
      if (inc == null || inc < 0 || inc > 40) {
        _msg('Incline should be 0 to 40%.');
        return;
      }
    }
    final ok = await widget.onAddCardio(sec, km, inc);
    if (ok) {
      cMin.clear();
      cSec.clear();
      cDist.clear();
      cInc.clear();
    }
  }

  String _clock(int sec) {
    final h = sec ~/ 3600, m = (sec % 3600) ~/ 60, s = sec % 60;
    final mm = m.toString().padLeft(h > 0 ? 2 : 1, '0'), ss = s.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
  }

  String _cardioText(CardioEntry c) {
    final bits = ['${_clock(c.sec)} ${c.sec >= 3600 ? 'hr' : 'min'}'];
    if (c.km != null && c.km! > 0) {
      final d = widget.distUnit == 'mi' ? c.km! * 0.621371 : c.km!;
      bits.add('${(d * 100).round() / 100} ${widget.distUnit}');
    }
    if (c.incline != null && c.incline! > 0) bits.add('${c.incline!.toStringAsFixed(c.incline! == c.incline!.roundToDouble() ? 0 : 1)}% incline');
    return bits.join(' · ');
  }

  double? _pace(int sec, double? km) {
    if (km == null || km <= 0 || sec <= 0) return null;
    return sec / (widget.distUnit == 'mi' ? km * 0.621371 : km);
  }

  Widget _derived(Exercise ex, CardioInfo? info) {
    final sec = (int.tryParse(cMin.text.trim()) ?? 0) * 60 + (int.tryParse(cSec.text.trim()) ?? 0);
    final dv = double.tryParse(cDist.text.trim().replaceAll(',', '.'));
    final bits = <InlineSpan>[];
    TextSpan b(String t) => TextSpan(text: t, style: TextStyle(fontWeight: FontWeight.w700, color: txt));
    if (sec > 0 && dv != null && dv > 0) bits.add(TextSpan(children: [TextSpan(text: 'Pace '), b('${_clock((sec / dv).round())} /${widget.distUnit}'), TextSpan(text: '    ')]));
    final bw = Eff.bw;
    if (sec > 0 && info != null && bw > 0) bits.add(TextSpan(children: [TextSpan(text: '~'), b('${(info.met * bw * sec / 3600).round()}'), TextSpan(text: ' kcal    ')]));
    final last = widget.lastCardio;
    if (dv != null && dv > 0 && last != null && (last.km ?? 0) > 0) {
      final lastD = widget.distUnit == 'mi' ? last.km! * 0.621371 : last.km!;
      final diff = dv - lastD;
      if (diff.abs() >= .005) bits.add(TextSpan(text: '${diff > 0 ? '▲ +' : '▼ −'}${(diff.abs() * 100).round() / 100} ${widget.distUnit} vs last', style: TextStyle(color: diff > 0 ? ok : Color(0xFFE0645C), fontWeight: FontWeight.w700)));
    }
    return Padding(
      padding: EdgeInsets.only(top: 8, bottom: 2),
      child: SizedBox(width: double.infinity, child: Text.rich(TextSpan(children: bits.isEmpty ? [TextSpan(text: ' ')] : bits), style: TextStyle(fontSize: 12, color: faint))),
    );
  }

  Widget _cxTile(String label, Widget child, {int flex = 1}) => Expanded(
        flex: flex,
        child: Container(
          padding: EdgeInsets.fromLTRB(10, 8, 10, 8),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(fontFamily: 'JBMono', fontSize: 9.5, letterSpacing: 1.2, fontWeight: FontWeight.w700, color: faint)),
            SizedBox(height: 4),
            child,
          ]),
        ),
      );

  Widget _cardioPanel(Exercise ex) {
    final info = cardioInfoFor(ex.name);
    final showDist = info?.dist ?? true;
    final showInc = info?.incline ?? false;
    return Padding(
      padding: EdgeInsets.fromLTRB(14, 0, 14, 14),
      child: Column(children: [
        if (widget.lastCardio != null)
          Container(
            width: double.infinity,
            margin: EdgeInsets.only(bottom: 8),
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              Text('LAST', style: TextStyle(fontFamily: 'JBMono', fontSize: 9.5, letterSpacing: 1.2, fontWeight: FontWeight.w700, color: faint)),
              SizedBox(width: 10),
              Expanded(child: Text(_cardioText(widget.lastCardio!), style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700))),
            ]),
          ),
        for (int i = 0; i < ex.cardioList.length; i++)
          Container(
            padding: EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: txt.withValues(alpha: .06)))),
            child: Row(children: [
              Container(width: 24, height: 24, alignment: Alignment.center, decoration: BoxDecoration(color: panel2, shape: BoxShape.circle), child: Text('${i + 1}', style: TextStyle(fontFamily: 'JBMono', fontSize: 11, fontWeight: FontWeight.w700, color: dim))),
              SizedBox(width: 10),
              Expanded(
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: _cardioText(ex.cardioList[i]), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  if (_pace(ex.cardioList[i].sec, ex.cardioList[i].km) != null) TextSpan(text: '   ${_clock(_pace(ex.cardioList[i].sec, ex.cardioList[i].km)!.round())} /${widget.distUnit}', style: TextStyle(fontSize: 12, color: faint, fontStyle: FontStyle.italic)),
                ])),
              ),
              PressFx(child: IconButton(onPressed: widget.busy ? null : () => widget.onDeleteCardio(ex.cardioList[i]), icon: Icon(Icons.close, size: 18, color: dim))),
            ]),
          ),
        SizedBox(height: 8),
        if (CardioTimerStore.exId == ex.id) ...[
          Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(color: gold.withOpacity(.10), borderRadius: BorderRadius.circular(14), border: Border.all(color: gold.withOpacity(.4))),
            child: Column(children: [
              Text('TIMER RUNNING', style: TextStyle(fontFamily: 'JBMono', fontSize: 10, letterSpacing: 1.4, color: dim, fontWeight: FontWeight.w700)),
              SizedBox(height: 4),
              Text(fmtMMSS(CardioTimerStore.elapsed), style: TextStyle(fontFamily: 'Oswald', fontSize: 34, fontWeight: FontWeight.w700, color: gold, height: 1.1)),
            ]),
          ),
          SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: PressFx(child: OutlinedButton(
                onPressed: () async {
                  await CardioTimerStore.clear();
                  if (mounted) setState(() {});
                },
                style: OutlinedButton.styleFrom(minimumSize: Size.fromHeight(44), side: BorderSide(color: line), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                child: Text('Cancel', style: TextStyle(color: dim, fontWeight: FontWeight.w700)),
              )),
            ),
            SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: PressFx(child: FilledButton(
                onPressed: () async {
                  final e = CardioTimerStore.elapsed;
                  await CardioTimerStore.clear();
                  if (!mounted) return;
                  setState(() {
                    cMin.text = '${e ~/ 60}';
                    cSec.text = '${e % 60}';
                  });
                },
                style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Colors.black, minimumSize: Size.fromHeight(44), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                child: Text('\u25A0 Stop & use', style: TextStyle(fontWeight: FontWeight.w800)),
              )),
            ),
          ]),
        ] else ...[
        Row(children: [
          _cxTile('TIME', Row(children: [Expanded(child: _field(cMin, 'min', decimal: true)), Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Text(':', style: TextStyle(fontSize: 18, color: dim))), Expanded(child: _field(cSec, 'sec'))]), flex: 3),
          if (showDist && !showInc) ...[SizedBox(width: 8), _cxTile('DISTANCE', _field(cDist, widget.distUnit, decimal: true), flex: 2)],
        ]),
        if (showDist && showInc) ...[
          SizedBox(height: 8),
          Row(children: [
            _cxTile('DISTANCE', _field(cDist, widget.distUnit, decimal: true)),
            SizedBox(width: 8),
            _cxTile('INCLINE', _field(cInc, '%', decimal: true)),
          ]),
        ] else if (showInc) ...[
          SizedBox(height: 8),
          Row(children: [_cxTile('INCLINE', _field(cInc, '%', decimal: true))]),
        ],
        _derived(ex, info),
        SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: PressFx(child: FilledButton(
              onPressed: widget.busy ? null : _addCardio,
              style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Colors.black, minimumSize: Size.fromHeight(44), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text('Add entry', maxLines: 1, softWrap: false, style: TextStyle(fontWeight: FontWeight.w800))),
            )),
          ),
          SizedBox(width: 8),
          Expanded(
            child: PressFx(child: OutlinedButton(
              onPressed: widget.busy
                  ? null
                  : () async {
                      await CardioTimerStore.start(ex.id);
                      if (mounted) setState(() {});
                    },
              style: OutlinedButton.styleFrom(minimumSize: Size.fromHeight(44), side: BorderSide(color: gold.withOpacity(.6)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              child: FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.play_arrow_rounded, size: 20, color: gold), SizedBox(width: 2), Text('Start timer', maxLines: 1, softWrap: false, style: TextStyle(color: gold, fontWeight: FontWeight.w800))])),
            )),
          ),
        ]),
        ],
      ]),
    );
  }

  List<PopupMenuEntry<String>> _menuItems() => [
        if (widget.onChange != null) PopupMenuItem(value: 'change', child: Text('Change exercise')),
        if (!widget.ex.cardio && widget.ss != null && widget.onUnlink != null) PopupMenuItem(value: 'unlink', child: Text('Unlink Superset')),
        if (!widget.ex.cardio && widget.ss == null && widget.onLink != null) PopupMenuItem(value: 'link', child: Text('Link as Superset')),
        PopupMenuItem(value: 'remove', child: Text('Delete', style: TextStyle(color: Color(0xFFE5686B)))),
      ];

  Future<void> _menu(String v) async {
    if (v == 'change') return widget.onChange?.call();
    if (v == 'link') return widget.onLink?.call();
    if (v == 'unlink') return widget.onUnlink?.call();
    if (v != 'remove') return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: Text('Remove exercise?'),
        content: Text(widget.ex.sets.isEmpty ? widget.ex.name : '${widget.ex.name} and its ${widget.ex.sets.length} sets will be removed from this workout.'),
        actions: [
          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Cancel'))),
          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Remove', style: TextStyle(color: Color(0xFFE5686B))))),
        ],
      ),
    );
    if (ok == true) await widget.onDeleteExercise();
  }

  late bool adding = !_hold; // the number boxes are open (a hold shows its clock first)

  Timer? _tick;

  @override
  void initState() {
    super.initState();
    if (widget.open && widget.ex.sets.isNotEmpty) _showLogButton();
    PlateBus.pick.addListener(_plate);
    HoldStore.rev.addListener(_holdChanged);
    if (_hold) HoldStore.load();
    if (widget.ex.cardio) {
      CardioTimerStore.load().then((_) {
        if (mounted) setState(() {});
      });
      _tick = Timer.periodic(Duration(seconds: 1), (_) {
        if (mounted && CardioTimerStore.exId == widget.ex.id) setState(() {});
      });
    }
  }

  void _holdChanged() {
    if (mounted && _hold) setState(() {});
  }

  void _plate() {
    final v = PlateBus.pick.value;
    if (v == null || !widget.open || widget.ex.cardio) return;
    PlateBus.pick.value = null;
    setState(() {
      wCtl.text = v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
      _holdKg = true;
      adding = true;
    });
  }

  String _volText(Exercise ex) {
    final v = ex.sets.fold(0.0, (a, x) => a + x.kg * x.reps) * widget.factor;
    final r = v.round().toString();
    final b = StringBuffer();
    for (int i = 0; i < r.length; i++) {
      if (i > 0 && (r.length - i) % 3 == 0) b.write(',');
      b.write(r[i]);
    }
    return b.toString();
  }

  String _time(DateTime? t) => t == null ? '' : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Widget _badge(String m) => Container(
        padding: EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(color: panel3, borderRadius: BorderRadius.circular(16)),
        child: Text(m.toUpperCase(), style: TextStyle(fontFamily: 'JBMono', fontSize: 10, fontWeight: FontWeight.w700, color: dim, letterSpacing: .5)),
      );

  Widget _tile(String label, Widget value, {VoidCallback? onTap}) => Expanded(
        child: PressFx(child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(12)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: TextStyle(fontFamily: 'JBMono', fontSize: 9.5, fontWeight: FontWeight.w700, letterSpacing: 1.2, color: faint)),
              SizedBox(height: 4),
              value,
            ]),
          ),
        )),
      );

  void _info(String title, String msg, {String? how}) => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: panel,
          title: Text(title),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(msg, style: TextStyle(color: dim, height: 1.4)),
            if (how != null) ...[SizedBox(height: 10), Text(how, style: TextStyle(fontFamily: 'JBMono', fontSize: 12, color: gold))],
          ]),
          actions: [PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Got it')))],
        ),
      );

  void _prInfo(SetEntry st) {
    final t = st.prType;
    if (_hold) return _info('Longest hold', 'Your longest hold at this weight so far.');
    if (t == 'weight') return _info('Weight PR', 'The heaviest weight you\u2019ve lifted on this exercise. Moving up in weight counts as progress even if your reps dip.');
    if (t == 'reps') return _info('Rep PR', 'More reps than you\u2019ve ever done at this weight (or a heavier one). Adding reps is how you earn the next weight jump.');
    if (t == 'e1rm') return _info('Strength PR', 'Your highest estimated 1RM yet. The weight and reps together add up to a new best, even if neither one is a record on its own.');
    _info('PR = Personal Record', 'You earn a PR badge when you beat your own best on an exercise: a heavier weight, more reps at a weight, or a higher estimated 1RM.');
  }

  void _upInfo(int idx, SetEntry cur, SetEntry prev) => _info(
        'Up from last time',
        _hold
            ? 'Set ${idx + 1} last time: ${holdSet(prev.kg, prev.reps, widget.unit)}. Today: ${holdSet(cur.kg, cur.reps, widget.unit)}. A green arrow means you held longer, or held more weight for as long.'
            : 'Set ${idx + 1} last time: ${_fmt(prev.kg)} ${widget.unit.toUpperCase()} \u00d7 ${prev.reps}. Today: ${_fmt(cur.kg)} ${widget.unit.toUpperCase()} \u00d7 ${cur.reps}. A green arrow means you did more than the same set last time \u2014 more reps, more weight, or both. It isn\u2019t an all-time record; that\u2019s the PR badge.',
        how: _hold ? null : 'Total work: ${_fmt(prev.kg * prev.reps)} \u2192 ${_fmt(cur.kg * cur.reps)} ${widget.unit.toUpperCase()}',
      );

  Future<void> _lastTime() async {
    final sets = widget.prevSets;
    final best = widget.lastBest;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(18, 18, 18, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.ex.name.toUpperCase(), style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w600)),
            SizedBox(height: 2),
            Text(widget.here ? 'LAST TIME HERE' : 'LAST TIME', style: TextStyle(fontFamily: 'JBMono', fontSize: 10.5, letterSpacing: 1.4, color: faint, fontWeight: FontWeight.w700)),
            SizedBox(height: 10),
            if (sets.isEmpty) Text('No sets logged for this exercise last time.', style: TextStyle(color: dim)),
            for (int i = 0; i < sets.length; i++)
              Container(
                margin: EdgeInsets.only(bottom: 6),
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(12), border: Border.all(color: best != null && sets[i].kg == best.kg && sets[i].reps == best.reps ? gold : Colors.transparent)),
                child: Row(children: [
                  CircleAvatar(radius: 11, backgroundColor: panel3, child: Text('${i + 1}', style: TextStyle(fontSize: 10.5, color: dim, fontWeight: FontWeight.w700))),
                  SizedBox(width: 12),
                  Text(_hold ? holdSet(sets[i].kg, sets[i].reps, widget.unit) : sets[i].kg > 0 ? '${_fmt(sets[i].kg)} ${widget.unit.toUpperCase()}  \u00d7  ${sets[i].reps}' : '${sets[i].reps} reps', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                  if (sets[i].isPR) ...[
                    SizedBox(width: 8),
                    Container(padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(6)), child: Text('PR', style: TextStyle(color: Color(0xFF1A1300), fontSize: 10, fontWeight: FontWeight.w800))),
                  ],
                ]),
              ),
            if (sets.isNotEmpty && best != null) Text('Gold = the set shown as your Last best', style: TextStyle(color: faint, fontSize: 11.5)),
          ]),
        ),
      ),
    );
  }

  Widget _ssStrip(Exercise ex) {
    final ss = widget.ss!;
    final p = ss.partner;
    final done = ex.sets.length < p.sets.length ? ex.sets.length : p.sets.length;
    final left = ss.role == 1 ? 'NEXT \u2193 ${ss.letter}2 \u00b7 ${p.name}' : 'THEN REST \u2191 back to ${ss.letter}1';
    return PressFx(child: GestureDetector(
      onTap: widget.onJump,
      child: Container(
        margin: EdgeInsets.fromLTRB(12, 0, 12, 8),
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(color: gold.withOpacity(.12), borderRadius: BorderRadius.circular(12), border: Border.all(color: gold.withOpacity(.4))),
        child: Row(children: [
          Container(
            padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(6)),
            child: Text('${ss.letter}${ss.role}', style: TextStyle(color: Color(0xFF1C1500), fontSize: 11, fontWeight: FontWeight.w800)),
          ),
          SizedBox(width: 8),
          Expanded(child: Text(left, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'JBMono', fontSize: 11, fontWeight: FontWeight.w600, color: gold))),
          Text('ROUNDS $done', style: TextStyle(fontFamily: 'JBMono', fontSize: 11, color: dim)),
        ]),
      ),
    ));
  }

  /// "Do 4 x 8-12" and "Last best 80 kg x 8" next to the picture. Tap the last best to see all sets from last time.
  List<Widget> _facts(Exercise ex) {
    final lb = widget.lastBest;
    final st = TextStyle(fontSize: 14, height: 1.4, color: dim);
    return [
      Text([if (ex.muscle.isNotEmpty) ex.muscle, if (ex.target != null) (_hold ? '${ex.target} sets' : '${ex.target} \u00d7 ${widget.range.$1}\u2013${widget.range.$2}')].join(', '), style: st),
      if (lb != null)
        PressFx(child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _lastTime,
          child: Padding(
            padding: EdgeInsets.only(bottom: 4),
            child: Text('${widget.here ? 'Best here' : 'Last best'} ${_hold ? holdSet(lb.kg, lb.reps, widget.unit) : (lb.kg > 0 ? '${_fmt(lb.kg)} ${widget.unit} \u00d7 ${lb.reps}' : '${lb.reps}')}', style: st.copyWith(color: txt, decoration: TextDecoration.underline, decorationColor: dim, decorationStyle: TextDecorationStyle.dotted)),
          ),
        )),
    ];
  }

  Widget _tiles(Exercise ex) {
    final lines = <Widget>[
      if (widget.lastBest != null && widget.tryText != null)
        Row(children: [
          Icon(Icons.arrow_upward_rounded, size: 16, color: Pal.light ? Color(0xFF2E7D3A) : ok),
          SizedBox(width: 6),
          Expanded(child: Text(widget.tryText!, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Pal.light ? Color(0xFF2E7D3A) : ok, height: 1.3))),
        ]),
      if (widget.firstTime) Text('First time: start light, focus on form', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: txt)),
    ];
    if (lines.isEmpty) return SizedBox(height: 2);
    return Padding(padding: EdgeInsets.fromLTRB(16, 4, 16, 4), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: lines));
  }

  Widget _strengthBody(Exercise ex) {
    final nextN = ex.sets.length + 1;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(children: [
        for (final w in ex.warmups) _setRow(w, 'W', true, null),
        for (int i = 0; i < ex.sets.length; i++) FreshFlash(fresh: _popOn && i + 1 == _freshN, child: _setRow(ex.sets[i], '${i + 1}', false, i < widget.prevSets.length ? widget.prevSets[i] : null)),
        SizedBox(height: 10),
        if (_hold && HoldStore.exId == ex.id) _holdClock() else ...[
        if (!adding)
          PressFx(child: GestureDetector(
            onTap: widget.busy ? null : () => _hold ? _startHold(false) : setState(() {
              adding = true;
              warm = false;
            }),
            child: Container(
              height: 60,
              alignment: Alignment.center,
              decoration: goldDeco(18),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (_hold) ...[Icon(Icons.play_arrow_rounded, size: 26, color: inkOnGold), SizedBox(width: 4)],
                Text(_hold ? 'Start set $nextN' : 'Add set $nextN', style: disp(22, color: inkOnGold, w: FontWeight.w700)),
              ]),
            ),
          ))
        else
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (!_hold)
                Row(children: [
                  Expanded(child: _bigNum(wCtl, widget.unit, decimal: true, step: widget.unit == 'lb' ? 5 : 2.5)),
                  SizedBox(width: 10),
                  Expanded(child: _bigNum(rCtl, 'reps', step: 1)),
                ])
              else
              Row(children: [
                  HoldStep(ctl: rCtl, by: -1, onChanged: () => setState(() {})),
                  SizedBox(width: 6),
                  Expanded(child: _field(rCtl, 'sec')),
                  SizedBox(width: 6),
                  HoldStep(ctl: rCtl, by: 1, onChanged: () => setState(() {})),
                SizedBox(width: 6),
                PressFx(child: GestureDetector(
                  onTap: () => setState(() => adding = false),
                  child: Container(
                    width: 40,
                    height: 46,
                    alignment: Alignment.center,
                    color: Colors.transparent,
                    child: Icon(Icons.close, color: dim, size: 20),
                  ),
                )),
              ]),
              if (_hold) ...[
                Padding(padding: EdgeInsets.only(top: 6), child: Center(child: Text('seconds', style: TextStyle(fontSize: 11.5, color: dim)))),
                if (_holdKg)
                  Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Row(children: [
                      Expanded(child: _field(wCtl, 'weight', decimal: true)),
                      SizedBox(width: 10),
                      Text(widget.unit, style: TextStyle(color: dim)),
                    ]),
                  )
                else
                  Center(
                    child: PressFx(child: TextButton(
                      onPressed: () => setState(() {
                        _holdKg = true;
                        wCtl.clear();
                      }),
                      child: Text('+ Add weight (vest or plate)', style: TextStyle(fontSize: 12.5, color: dim)),
                    )),
                  ),
              ],
              SizedBox(height: 10),
              SizedBox(
                  key: _logKey,
                  width: double.infinity,
                  height: 62,
                  child: Stack(clipBehavior: Clip.none, children: [
                    PressFx(child: GestureDetector(
                      onTap: widget.busy ? null : () async {
                        final w = warm;
                        final p = _parse(wCtl.text, rCtl.text, was: widget.prefill?.kg);
                        if (p == null) return;
                        final setNo = ex.sets.length + 1;
                        final added = await widget.onAddSet(p.$1, p.$2, w);
                        if (added && mounted && _hold) setState(() => adding = false);
                        if (added && mounted && w && !_hold) setState(() => warm = false); // back to working sets
                        if (added && mounted && !w) _firePop(setNo);
                      },
                      child: AnimatedContainer(
                        duration: Duration(milliseconds: 160),
                        width: double.infinity,
                        height: 59,
                        alignment: Alignment.center,
                        decoration: _popOn ? goldDeco(18).copyWith(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF86D890), Color(0xFF55AE60)])) : goldDeco(18),
                        child: TweenAnimationBuilder<double>(
                          key: ValueKey('tick$_pop'),
                          tween: Tween(begin: _pop == 0 ? 1.0 : 1.35, end: 1.0),
                          duration: Duration(milliseconds: 380),
                          curve: Curves.easeOut,
                          builder: (_, v, c) => Transform.scale(scale: v, child: c),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            if (_popOn) ...[Icon(Icons.check_rounded, color: inkOnGold, size: 24), SizedBox(width: 8)],
                            Text(warm ? 'Log warm-up' : 'Log set ${ex.sets.length + 1}', style: disp(23, color: inkOnGold, w: FontWeight.w700)),
                          ]),
                        ),
                      ),
                    )),
                    if (_popOn && !MediaQuery.of(context).disableAnimations)
                      Positioned(
                        left: -30,
                        right: -30,
                        top: -6,
                        child: IgnorePointer(
                          child: TweenAnimationBuilder<double>(
                            key: ValueKey('pop$_pop'),
                            tween: Tween(begin: 0.0, end: 1.0),
                            duration: Duration(milliseconds: 950),
                            curve: Curves.easeOut,
                            builder: (_, t, __) => Opacity(
                              opacity: (1 - t).clamp(0.0, 1.0),
                              child: Transform.translate(
                                offset: Offset(0, -58 * t),
                                child: Transform.scale(
                                  scale: .85 + .35 * t,
                                  child: Text('+1 SET', textAlign: TextAlign.center, softWrap: false, style: TextStyle(fontFamily: 'Oswald', fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: .5, color: gold, shadows: [Shadow(color: Colors.black54, blurRadius: 8, offset: Offset(0, 2))])),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ]),
                ),
              if (warm) Padding(padding: EdgeInsets.only(top: 8, left: 2), child: Text('Warm-up set, not counted in volume or records', style: TextStyle(fontSize: 13, color: dim))),
            ]),
        if (_hold && !adding)
          PressFx(child: TextButton(
            onPressed: widget.busy ? null : () => setState(() {
              adding = true;
              warm = false;
            }),
            child: Text('Type the time instead', style: TextStyle(fontSize: 14, color: dim)),
          )),
        Row(children: [
          PressFx(child: TextButton(
            style: TextButton.styleFrom(padding: EdgeInsets.symmetric(horizontal: 4)),
            onPressed: widget.busy
                ? null
                : () => _hold
                    ? _startHold(true)
                    : setState(() {
                        warm = !(adding && warm);
                        adding = true;
                      }),
            child: Text(adding && warm && !_hold ? 'Back to working set' : 'Add warm-up', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: dim)),
          )),
          Spacer(),
          if (_howto(ex.name) != null)
            PressFx(child: TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.symmetric(horizontal: 4)),
              onPressed: () => _showHowto(ex),
              child: Text('How to do it', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: dim)),
            )),
        ]),
        ],
      ]),
    );
  }

  void _startHold(bool warmUp) {
    FocusManager.instance.primaryFocus?.unfocus();
    HoldStore.start(widget.ex.id, warmUp: warmUp);
  }

  /// The running clock of a plank or other hold. STOP fills in the seconds, then you save.
  Widget _holdClock() {
    final kg = _holdKg ? (double.tryParse(wCtl.text.trim().replaceAll(',', '.')) ?? 0) / widget.factor : 0.0;
    final best = HoldStore.warm ? 0 : (widget.holdBest?.call(kg) ?? 0);
    final isWarm = HoldStore.warm;
    return HoldClock(
      target: best > 0 ? best : null,
      onStop: (sec) => setState(() {
        rCtl.text = '$sec';
        warm = isWarm;
        adding = true;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ex = widget.ex;
    final open = widget.open;
    final hasPic = ExPic.has(ex.name);
    if (!open) {
      final trained = ex.cardio ? ex.cardioCount > 0 : ex.sets.isNotEmpty;
      return PressFx(child: GestureDetector(
        onTap: widget.onToggle,
        child: Container(
          margin: EdgeInsets.only(bottom: widget.cardColor == null ? 0 : 8),
          padding: widget.cardColor == null ? EdgeInsets.fromLTRB(0, 10, 0, 10) : EdgeInsets.fromLTRB(12, 10, 10, 10),
          decoration: widget.cardColor == null
              ? BoxDecoration(color: Colors.transparent, border: Border(bottom: BorderSide(color: line.withOpacity(.65))))
              : BoxDecoration(
                  gradient: LinearGradient(colors: [Color.alphaBlend(widget.cardColor!.withOpacity(.30), panel), panel], stops: [0, .92]),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: widget.cardColor!.withOpacity(.3)),
                ),
          child: Row(children: [
            if (hasPic) ...[ExPic(name: ex.name, size: 52), SizedBox(width: 14)],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(ex.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: txt, height: 1.25)),
                SizedBox(height: 2),
                Text(
                trained
                    ? (ex.cardio ? '\u2713 ${ex.cardioCount} entr${ex.cardioCount == 1 ? 'y' : 'ies'}' : '\u2713 ${ex.sets.length} set${ex.sets.length == 1 ? '' : 's'} \u00b7 ${_hold ? holdTxt(ex.sets.map((x) => x.reps).reduce((a, b) => a > b ? a : b)) : '${_volText(ex)} ${widget.unit}'}')
                    : [if (ex.target != null) (_hold ? '${ex.target} sets' : '${ex.target} \u00d7 ${widget.range.$1}\u2013${widget.range.$2}') else 'No sets yet', if (ex.muscle.isNotEmpty) ex.muscle].join(' \u00b7 '),
                  style: TextStyle(fontSize: 14, fontWeight: trained ? FontWeight.w600 : FontWeight.w400, color: trained ? ok : dim),
                ),
              ]),
            ),
            SizedBox(width: 2),
            Icon(trained ? Icons.keyboard_arrow_down : Icons.chevron_right, color: dim),
          ]),
        ),
      ));
    }
    final cc = widget.cardColor;
    return Container(
      margin: EdgeInsets.only(top: 10, bottom: 14),
      clipBehavior: Clip.antiAlias,
      decoration: cardDeco(26),
      child: Stack(children: [
        if (cc != null)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 96,
            child: IgnorePointer(
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (r) => LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white, Colors.white.withOpacity(0)], stops: [.55, 1]).createShader(r),
                child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [cc.withOpacity(.32), cc.withOpacity(0)], stops: [0, .92]))),
              ),
            ),
          ),
        Column(children: [
        Padding(
          padding: EdgeInsets.fromLTRB(14, 14, 8, 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (hasPic) ...[
              if (ExPic.isPhoto(ex.name))
                PressFx(child: GestureDetector(
                  onTap: _zoomPic,
                  child: Stack(children: [
                    ExPic(name: ex.name, size: 82),
                    Positioned(
                      right: 4,
                      bottom: 4,
                      child: Container(width: 16, height: 16, decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(5)), child: Icon(Icons.open_in_full, size: 9, color: Colors.white)),
                    ),
                  ]),
                ))
              else
                ExPic(name: ex.name, size: 82),
              SizedBox(width: 14),
            ],
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: 2),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  PressFx(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: widget.onToggle, child: Text(ex.name, style: disp(22, h: 1.18)))),
                  SizedBox(height: 4),
                  if (ex.cardio && ex.muscle.isNotEmpty) Text(ex.muscle, style: TextStyle(fontSize: 14, color: dim)),
                  if (!ex.cardio) ..._facts(ex),
                ]),
              ),
            ),
            SizedBox(
              width: 32,
              height: 36,
              child: PressFx(child: IconButton(padding: EdgeInsets.zero, onPressed: widget.onToggle, icon: Icon(Icons.keyboard_arrow_up, color: dim, size: 24))),
            ),
            SizedBox(
              width: 32,
              height: 36,
              child: PopupMenuButton<String>(
                padding: EdgeInsets.zero,
                color: panel2,
                onSelected: _menu,
                icon: Icon(Icons.more_vert, color: dim, size: 20),
                itemBuilder: (_) => _menuItems(),
              ),
            ),
          ]),
        ),
        if (widget.ss != null) _ssStrip(ex),
        if (!ex.cardio) _tiles(ex),
        if (ex.cardio) _cardioPanel(ex) else _strengthBody(ex),
        ]),
      ]),
    );
  }

  void _zoomPic() {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: EdgeInsets.all(20),
        child: PressFx(child: GestureDetector(
          onTap: () => Navigator.pop(ctx),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ClipRRect(borderRadius: BorderRadius.circular(18), child: ExPic(name: widget.ex.name, size: MediaQuery.of(ctx).size.width - 40)),
            SizedBox(height: 10),
            Text(widget.ex.name.toUpperCase(), style: TextStyle(fontFamily: 'Oswald', fontSize: 16, fontWeight: FontWeight.w600, color: Colors.white)),
          ]),
        )),
      ),
    );
  }

  Map<String, dynamic>? _howto(String name) {
    final a = Content.map('HOWTO'), b = Content.map('HOWTO_CARDIO');
    final v = a[name] ?? b[name];
    return v is Map ? Map<String, dynamic>.from(v) : null;
  }

  void _showHowto(Exercise ex) {
    final h = _howto(ex.name);
    if (h == null) return;
    final steps = [for (final x in (h['steps'] as List? ?? const [])) '$x'];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * .85),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(18, 18, 18, 22),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (ExPic.has(ex.name)) ...[ExPic(name: ex.name, size: 58), SizedBox(width: 12)],
                Expanded(child: Text(ex.name.toUpperCase(), style: TextStyle(fontFamily: 'Oswald', fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: .4))),
              ]),
              SizedBox(height: 14),
              Text('HOW TO', style: TextStyle(fontFamily: 'JBMono', fontSize: 10.5, letterSpacing: 1.5, color: gold, fontWeight: FontWeight.w700)),
              SizedBox(height: 8),
              for (int i = 0; i < steps.length; i++)
                Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    CircleAvatar(radius: 11, backgroundColor: gold.withOpacity(.18), child: Text('${i + 1}', style: TextStyle(fontSize: 11, color: gold, fontWeight: FontWeight.w800))),
                    SizedBox(width: 10),
                    Expanded(child: Text(steps[i], style: TextStyle(fontSize: 14, height: 1.4))),
                  ]),
                ),
              if (h['start'] != null) ...[
                SizedBox(height: 4),
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(12),
                  decoration: BoxDecoration(color: ok.withOpacity(.10), borderRadius: BorderRadius.circular(12), border: Border.all(color: ok.withOpacity(.4))),
                  child: Text.rich(TextSpan(children: [TextSpan(text: 'Starting out: ', style: TextStyle(fontWeight: FontWeight.w800)), TextSpan(text: '${h['start']}')]), style: TextStyle(fontSize: 13.5, height: 1.4)),
                ),
              ],
              if (h['avoid'] != null) ...[
                SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Color(0xFFE5686B).withOpacity(.10), borderRadius: BorderRadius.circular(12), border: Border.all(color: Color(0xFFE5686B).withOpacity(.4))),
                  child: Text.rich(TextSpan(children: [TextSpan(text: 'Avoid: ', style: TextStyle(fontWeight: FontWeight.w800)), TextSpan(text: '${h['avoid']}')]), style: TextStyle(fontSize: 13.5, height: 1.4)),
                ),
              ],
            ]),
          ),
        ),
      ),
    );
  }

  Future<void> _setMenu(SetEntry st, bool isWarm) async {
    final act = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(height: 8),
          if (!widget.ex.cardio && widget.onToggleWarm != null) ListTile(leading: Icon(Icons.local_fire_department_outlined, color: dim), title: Text(isWarm ? 'Make working set' : 'Mark as warm-up', style: TextStyle(fontWeight: FontWeight.w600)), onTap: () => Navigator.pop(ctx, 'warm')),
          ListTile(leading: Icon(Icons.sticky_note_2_outlined, color: dim), title: Text(st.note != null && st.note!.isNotEmpty ? 'Edit note' : 'Add note', style: TextStyle(fontWeight: FontWeight.w600)), onTap: () => Navigator.pop(ctx, 'note')),
          ListTile(leading: Icon(Icons.edit_outlined, color: dim), title: Text('Edit set', style: TextStyle(fontWeight: FontWeight.w600)), onTap: () => Navigator.pop(ctx, 'edit')),
          ListTile(leading: Icon(Icons.delete_outline, color: Color(0xFFE5686B)), title: Text('Delete set', style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFFE5686B))), onTap: () => Navigator.pop(ctx, 'del')),
          SizedBox(height: 6),
        ]),
      ),
    );
    if (act == null || !mounted) return;
    if (act == 'warm') {
      await widget.onToggleWarm!(st);
    } else if (act == 'del') {
      await widget.onDeleteSet(st);
    } else if (act == 'edit') {
      await _edit(st);
    } else if (act == 'note') {
      final c = TextEditingController(text: st.note ?? '');
      final res = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: panel,
          title: Text('Set note'),
          content: TextField(controller: c, autofocus: true, maxLength: 240, maxLines: 3, decoration: InputDecoration(hintText: 'e.g. felt easy, belt on')),
          actions: [
            if (st.note != null && st.note!.isNotEmpty) PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, ''), child: Text('Remove', style: TextStyle(color: Color(0xFFE5686B))))),
            PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Cancel'))),
            PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: Text('Save'))),
          ],
        ),
      );
      if (res != null) await widget.onEditSet(st, st.kg, st.reps, res);
    }
  }

  Widget _setRow(SetEntry st, String label, bool isWarm, SetEntry? prev) {
    final up = !isWarm && prev != null && (_hold ? st.kg >= prev.kg - .001 && st.reps >= prev.reps && (st.reps > prev.reps || st.kg > prev.kg + .001) : st.kg * st.reps > prev.kg * prev.reps + .001);
    return Dismissible(
      key: ValueKey('set-${st.id}-$label'),
      direction: widget.busy ? DismissDirection.none : DismissDirection.endToStart,
      confirmDismiss: (_) async {
        await widget.onDeleteSet(st);
        return false;
      },
      background: Container(alignment: Alignment.centerRight, padding: EdgeInsets.only(right: 16), color: Color(0xFFE5686B).withOpacity(.25), child: Icon(Icons.delete_outline, color: Color(0xFFE5686B))),
      child: PressFx(child: InkWell(
        onTap: widget.busy ? null : () => _setMenu(st, isWarm),
        child: Container(
          padding: EdgeInsets.symmetric(vertical: 7),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(isWarm ? Icons.local_fire_department_outlined : Icons.check_rounded, size: 21, color: isWarm ? dim : (Pal.light ? Color(0xFF2E7D3A) : ok)),
              SizedBox(width: 8),
              SizedBox(width: 64, child: Text(isWarm ? 'Warm-up' : 'Set $label', maxLines: 1, style: TextStyle(fontSize: isWarm ? 13.5 : 15, color: dim))),
              Text(_hold ? holdSet(st.kg, st.reps, widget.unit) : '${_fmt(st.kg)} ${widget.unit} × ${st.reps}', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600, color: isWarm ? dim : txt)),
              if (up) ...[SizedBox(width: 6), PressFx(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => _upInfo(int.tryParse(label) == null ? 0 : int.parse(label) - 1, st, prev), child: Padding(padding: EdgeInsets.all(4), child: Icon(Icons.arrow_upward, size: 14, color: ok))))],
              if (st.isPR) ...[
                SizedBox(width: 8),
                PrTag(setId: st.id, onTap: () => _prInfo(st)),
              ],
              Spacer(),
              Text(_time(st.ts), style: TextStyle(fontSize: 13, color: dim)),
              SizedBox(width: 6),
              Icon(Icons.more_vert, size: 18, color: dim),
            ]),
            if (st.note != null)
              Padding(
                padding: EdgeInsets.only(left: 29, top: 4),
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(8)),
                  child: Text(st.note!, style: TextStyle(color: dim, fontSize: 12)),
                ),
              ),
          ]),
        ),
      )),
    );
  }

  /// A big number you can type in, with - and + under it.
  Widget _bigNum(TextEditingController c, String label, {bool decimal = false, required double step}) {
    void by(double d) {
      final v = (double.tryParse(c.text.trim().replaceAll(',', '.')) ?? 0) + d;
      final low = decimal ? 0.0 : 1.0;
      final r = ((v < low ? low : v) * 100).round() / 100;
      setState(() => c.text = r == r.roundToDouble() ? r.toStringAsFixed(0) : '$r');
    }

    Widget btn(IconData i, String say, double d) => PressFx(child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => by(d),
          child: SizedBox(width: 50, height: 46, child: Icon(i, size: 26, color: txt, semanticLabel: say)),
        ));
    return Container(
      padding: EdgeInsets.only(top: 6, bottom: 2),
      decoration: wellDeco(18),
      child: Column(children: [
        TextField(
          controller: c,
          onChanged: (_) => setState(() {}),
          onTap: () => c.selection = TextSelection(baseOffset: 0, extentOffset: c.text.length),
          keyboardType: TextInputType.numberWithOptions(decimal: decimal),
          textAlign: TextAlign.center,
          maxLines: 1,
          style: disp(42, h: 1.2),
          decoration: InputDecoration(hintText: '0', hintStyle: disp(42, h: 1.2, color: dim.withOpacity(.45)), isCollapsed: true, contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 2), border: InputBorder.none),
        ),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          btn(Icons.remove_rounded, 'Less $label', -step),
          Text(label, style: TextStyle(fontSize: 14, color: dim)),
          btn(Icons.add_rounded, 'More $label', step),
        ]),
      ]),
    );
  }

  Widget _field(TextEditingController c, String hint, {bool decimal = false}) => SizedBox(
        height: 46,
        child: TextField(
          controller: c,
          onChanged: (_) => setState(() {}),
          keyboardType: TextInputType.numberWithOptions(decimal: decimal),
          textAlign: TextAlign.center,
          decoration: InputDecoration(
            hintText: hint,
            filled: true,
            fillColor: panel2,
            contentPadding: EdgeInsets.zero,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          ),
        ),
      );
}



/// Workout name, typed straight into the page like the web app. Saves when you leave the box.
class _NameField extends StatefulWidget {
  _NameField({super.key, required this.name, required this.onCommit});
  final String name;
  final void Function(String) onCommit;
  @override
  State<_NameField> createState() => _NameFieldState();
}

class _NameFieldState extends State<_NameField> {
  late final TextEditingController ctl = TextEditingController(text: widget.name);
  final focus = FocusNode();

  @override
  void initState() {
    super.initState();
    focus.addListener(() {
      if (!focus.hasFocus) _commit();
    });
  }

  void _commit() {
    final t = ctl.text.trim();
    if (t != widget.name.trim()) widget.onCommit(t);
  }

  @override
  void dispose() {
    ctl.dispose();
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Stack(alignment: Alignment.topRight, children: [
      TextField(
        controller: ctl,
        focusNode: focus,
        textCapitalization: TextCapitalization.characters,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _commit(),
        maxLength: 60,
        style: TextStyle(fontFamily: 'Oswald', fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: .78, color: txt),
        decoration: InputDecoration(
          counterText: '',
          hintText: 'NAME YOUR WORKOUT',
          hintStyle: TextStyle(fontFamily: 'Oswald', fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: .66, color: faint),
          border: InputBorder.none,
          isDense: true,
          contentPadding: EdgeInsets.fromLTRB(0, 4, 30, 9),
        ),
      ),
      Positioned(right: 0, top: 11, child: IgnorePointer(child: Icon(Icons.edit_outlined, size: 16, color: gold))),
      ]),
      Container(height: 1, decoration: BoxDecoration(gradient: LinearGradient(colors: [gold, gold.withOpacity(0)]))),
    ]);
  }
}

const cardColorOptions = <String, int?>{
  'teal': 0xFF3FC1C9,
  'sky': 0xFF5AA9FF,
  'violet': 0xFF9B7BFF,
  'pink': 0xFFFF7BB0,
  'coral': 0xFFFF7A6B,
  'green': 0xFF4CD08A,
  'gold': 0xFFE9B949,
  'off': null,
};

Color? cardColorOf(UserData d) {
  final k = (d.rawSettings['cardColor'] ?? 'off').toString();
  final v = cardColorOptions[k];
  return v == null ? null : Color(v);
}

/// The cardio stopwatch: one at a time, kept on this phone so it survives closing the app.
class CardioTimerStore {
  static String? exId;
  static int startMs = 0;
  static bool loaded = false;

  static Future<void> load() async {
    if (loaded) return;
    loaded = true;
    try {
      final p = await SharedPreferences.getInstance();
      exId = p.getString('cardio_timer_ex');
      startMs = p.getInt('cardio_timer_start') ?? 0;
      if (exId == null || startMs == 0) {
        exId = null;
        startMs = 0;
      }
    } catch (_) {}
  }

  static Future<void> start(String id) async {
    exId = id;
    startMs = DateTime.now().millisecondsSinceEpoch;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('cardio_timer_ex', id);
      await p.setInt('cardio_timer_start', startMs);
    } catch (_) {}
  }

  static Future<void> clear() async {
    exId = null;
    startMs = 0;
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove('cardio_timer_ex');
      await p.remove('cardio_timer_start');
    } catch (_) {}
  }

  static int get elapsed => startMs == 0 ? 0 : ((DateTime.now().millisecondsSinceEpoch - startMs) ~/ 1000).clamp(0, 86400 * 2);
}


/// The most recent cardio entry logged for this activity in an earlier (or other) exercise card.
CardioEntry? _lastCardio(UserData d, Exercise ex) {
  final key = ex.name.trim().toLowerCase();
  CardioEntry? best;
  DateTime? bestT;
  for (final s in d.done) {
    final t = s.when ?? DateTime(2000);
    for (final e in s.exercises) {
      if (e.id == ex.id || e.cardioList.isEmpty || e.name.trim().toLowerCase() != key) continue;
      if (bestT == null || !t.isBefore(bestT)) {
        bestT = t;
        best = e.cardioList.last;
      }
    }
  }
  return best;
}


/// A just-logged set slides down into place with a short gold flash. Other rows are untouched.
class FreshFlash extends StatefulWidget {
  const FreshFlash({super.key, required this.fresh, required this.child});
  final bool fresh;
  final Widget child;
  @override
  State<FreshFlash> createState() => _FreshFlashState();
}

class _FreshFlashState extends State<FreshFlash> with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: Duration(milliseconds: 700), value: widget.fresh ? 0.0 : 1.0);
    if (widget.fresh) _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (_, child) {
        final t = Curves.easeOut.transform(_c.value);
        return Transform.translate(
          offset: Offset(0, -14 * (1 - t)),
          child: DecoratedBox(decoration: BoxDecoration(color: gold.withValues(alpha: .35 * (1 - t)), borderRadius: BorderRadius.circular(8)), child: child),
        );
      },
    );
  }
}


/// Ticking "0:00" since the workout was opened.
class _ElapsedText extends StatefulWidget {
  _ElapsedText({required this.start});
  final DateTime start;
  @override
  State<_ElapsedText> createState() => _ElapsedTextState();
}

class _ElapsedTextState extends State<_ElapsedText> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final secs = DateTime.now().difference(widget.start).inSeconds.clamp(0, 86400 * 2);
    final h = secs ~/ 3600;
    final txtv = h > 0 ? '$h:${((secs % 3600) ~/ 60).toString().padLeft(2, '0')}:${(secs % 60).toString().padLeft(2, '0')}' : fmtMMSS(secs);
    return Text(txtv, style: TextStyle(color: txt, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()]));
  }
}


class _SheetBarbell extends CustomPainter {
  _SheetBarbell(this.c);
  final Color c;
  @override
  void paint(Canvas cv, Size s) {
    final p = Paint()..color = c;
    final w = s.width, h = s.height;
    RRect r(double x, double y, double ww, double hh) => RRect.fromRectAndRadius(Rect.fromLTWH(x, y, ww, hh), Radius.circular(1.5));
    cv.drawRRect(r(0, h * .2, w * .14, h * .6), p);
    cv.drawRRect(r(w * .18, 0, w * .14, h), p);
    cv.drawRRect(r(w * .32, h * .42, w * .36, h * .16), p);
    cv.drawRRect(r(w * .68, 0, w * .14, h), p);
    cv.drawRRect(r(w * .86, h * .2, w * .14, h * .6), p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
