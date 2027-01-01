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
import 'say_set.dart';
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
                kick: 'New record',
                title: ex.name,
                sub: kg > 0 ? '${widget.data.w(kg)} ${widget.data.unit} \u00d7 $reps' : '$reps reps',
                chip: dlt > 0.05 ? '+${widget.data.w(dlt)} ${widget.data.unit} on your likely max' : 'Personal best');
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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(18, 18, 18, 10),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Superset with', style: TextStyle(fontFamily: 'Figtree', fontSize: 18, fontWeight: FontWeight.w600)),
            SizedBox(height: 4),
            Text('${ex.name} + one more. No rest between the two.', style: TextStyle(color: dim, fontSize: 13)),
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
                      subtitle: c.muscle.isEmpty ? null : Text(c.muscle, style: TextStyle(color: dim, fontSize: 13)),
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
    s = data.active ?? s; // the newest copy, in case something saved while the list was open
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
    if (!s.exercises.any((e) => e.sets.isNotEmpty || e.cardioCount > 0)) {
      final close = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('No sets yet'),
          content: Text('Close this workout? Nothing is saved.'),
          actions: [
            PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Keep going'))),
            PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Close it'))),
          ],
        ),
      );
      if (close != true || !mounted) return;
      widget.timer.stop();
      if (await run(() => repo.resetSession(s.id)) && mounted) {
        setState(() {
          openId = null;
          closedIds.clear();
        });
      }
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: Text('Finish workout?'),
        content: Text('${s.setCount} set${s.setCount == 1 ? '' : 's'}, ${s.exercises.where((e) => e.sets.isNotEmpty || e.cardioCount > 0).length} of ${s.exercises.length} exercises done. Exercises with no sets are left out.'),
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
            Text(title, style: TextStyle(fontFamily: 'Figtree', fontWeight: FontWeight.w600, fontSize: 15)),
            SizedBox(height: 2),
            Text(sub, style: TextStyle(color: dim, fontSize: 13)),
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
    if (!mounted) return;
    setState(() => _building = true);
    final now = data.active;
    if (now != null && now.exercises.isEmpty) await addExercise(now);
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
          textCapitalization: TextCapitalization.sentences,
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
      isScrollControlled: true,
      backgroundColor: panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => StatefulBuilder(builder: (ctx, setSt) {
        void go(VoidCallback act) {
          Navigator.pop(ctx);
          act();
        }

        return SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20, 22, 20, 12),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Workout tools', style: disp(25)),
              SizedBox(height: 4),
              SheetRow(icon: Icons.mic_none_rounded, title: 'Ask your coach', onTap: () => go(() => widget.onTell(false))),
              SheetRow(icon: Icons.fitness_center_rounded, title: 'Plate calculator', onTap: () => go(() => showPlateCalc(context, unit: data.unit, startWeight: null, canUse: true))),
              SheetRow(icon: Icons.timer_outlined, title: 'Rest timer', onTap: () => go(() => showRestPicker(context, data.restSeconds, widget.timer))),
              SheetRow(icon: Icons.emoji_events_outlined, title: 'Today\u2019s trophies', trailing: Text('${todayStatus(data).n} of 3', style: TextStyle(fontSize: 15, color: dim)), onTap: () => go(() => showToday(context, data: data, uid: widget.uid, onData: widget.onData, onStartRoutine: (r) async => startRoutine(r), onGoLog: () {}))),
              SheetRow(
                icon: Icons.scale_outlined,
                title: 'Weight unit',
                trailing: Seg(
                  options: ['kg', 'lb'],
                  selected: unit == 'kg' ? 0 : 1,
                  onChanged: (i) {
                    final u = i == 0 ? 'kg' : 'lb';
                    if (u == unit) return;
                    setSt(() => unit = u);
                    _toggleUnit();
                  },
                ),
                onTap: null,
              ),
              SheetRow(icon: Icons.edit_outlined, title: 'Rename workout', onTap: busy ? null : () => go(() => _renameDialog(s))),
              SheetRow(icon: Icons.delete_outline_rounded, title: 'Reset this workout', danger: true, last: true, onTap: () => go(() => resetLog(s))),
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
        Row(children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: busy ? null : () => _renameDialog(s),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.name.trim().isEmpty ? 'Workout' : calm(s.name.trim()), maxLines: 1, overflow: TextOverflow.ellipsis, style: disp(28, h: 1.2)),
                if (hasEx)
                  DefaultTextStyle(
                    style: TextStyle(fontFamily: 'Figtree', fontSize: 15, color: dim),
                    child: Row(children: [
                      _ElapsedText(start: started),
                      Text(', '),
                      AnimatedScale(scale: _flash ? 1.2 : 1, duration: Duration(milliseconds: 180), curve: Curves.easeOut, child: Text(s.setCount == 1 ? '1 set done' : '${s.setCount} sets done')),
                    ]),
                  ),
              ]),
            ),
          ),
          if (hasEx) ...[
            PressFx(child: GestureDetector(
              key: TourCtl.key('logTools'),
              behavior: HitTestBehavior.opaque,
              onTap: () => _toolsSheet(s),
              child: SizedBox(width: 46, height: 46, child: Icon(Icons.more_vert_rounded, color: txt, size: 25, semanticLabel: 'Workout tools')),
            )),
            SizedBox(width: 4),
            TileBtn('Finish', card: true, height: 46, padding: 20, onTap: canFin ? () => finish(s) : () => _toast('Saving\u2026 one moment')),
          ] else
            TileBtn('Cancel', card: true, height: 46, padding: 18, onTap: () => setState(() => _building = false)),
        ]),
        SizedBox(height: hasEx ? 10 : 14),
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
          onAddSet: (kg, reps, warm) {
            // the card you log on stays open until you fold it
            if (openId == null && s.exercises.length >= 3 && ex.supersetWith == null) openId = ex.id;
            return addSetAndRest(s, ex, kg, reps, warm);
          },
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
                padding: EdgeInsets.symmetric(vertical: 44, horizontal: 20),
                decoration: cardDeco(),
                child: Column(children: [
                  Icon(Icons.add_rounded, size: 46, color: goldTxt),
                  SizedBox(height: 8),
                  Text('Add your first exercise', style: disp(23)),
                  SizedBox(height: 4),
                  Text('Then log each set as you go', style: TextStyle(fontSize: 15, color: dim)),
                ]),
            ),
          ))),
        if (s.exercises.isNotEmpty)
        KeyedSubtree(key: TourCtl.key('addEx'), child: PressFx(child: GestureDetector(
          onTap: busy ? null : () => addExercise(s),
          child: Padding(padding: EdgeInsets.only(top: 14), child: TileBtn('Add exercise', card: true, onTap: busy ? null : () => addExercise(s))),
        ))),
        if (s.exercises.isNotEmpty) Center(child: PressFx(child: TextButton(
          onPressed: busy ? null : () => saveAsRoutine(s),
          child: Text('Save as routine', style: TextStyle(color: dim, fontSize: 15)),
        ))),
      ]);
    }
    return Stack(children: [
      RefreshIndicator(
        color: gold,
        onRefresh: widget.onReload,
        child: ListView(
          physics: AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, (s != null && s.exercises.isNotEmpty) ? 10 : 6, 16, MediaQuery.of(context).padding.bottom + ((s != null && s.exercises.isNotEmpty) ? 170 : 84)),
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
  final _wFocus = FocusNode(), _rFocus = FocusNode();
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

  void _seeLogButton() => Future.delayed(Duration(milliseconds: 260), () {
        if (mounted) _showLogButton(); // after the card has grown
      });

  /// A card that opens under one that folds can slide off the top: bring its top back.
  void _seeTop() => Future.delayed(Duration(milliseconds: 280), () {
        if (!mounted || !widget.open) return;
        final box = context.findRenderObject();
        final sc = Scrollable.maybeOf(context);
        final view = sc?.context.findRenderObject();
        if (sc == null || box is! RenderBox || view is! RenderBox || !box.attached || !view.attached) return;
        final top = box.localToGlobal(Offset.zero, ancestor: view).dy;
        if (top >= 0) return;
        sc.position.animateTo((sc.position.pixels + top - 8).clamp(0.0, sc.position.maxScrollExtent).toDouble(), duration: Duration(milliseconds: 240), curve: Curves.easeOut);
      });

  void _firePop(int setNo) {
    _seeLogButton();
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
    if (widget.open && !old.open) _seeTop();
    if (!widget.open && old.open) adding = warm = false;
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
    _wFocus.dispose();
    _rFocus.dispose();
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
      child: SizedBox(width: double.infinity, child: Text.rich(TextSpan(children: bits.isEmpty ? [TextSpan(text: ' ')] : bits), style: TextStyle(fontSize: 13, color: faint))),
    );
  }

  Widget _cxTile(String label, Widget child, {int flex = 1}) => Expanded(
        flex: flex,
        child: Container(
          padding: EdgeInsets.fromLTRB(10, 8, 10, 8),
          decoration: raisedDeco(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(fontFamily: 'Figtree', fontSize: 12, fontWeight: FontWeight.w700, color: faint)),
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
            decoration: raisedDeco(18),
            child: Row(children: [
              Text('Last', style: TextStyle(fontFamily: 'Figtree', fontSize: 12, fontWeight: FontWeight.w700, color: faint)),
              SizedBox(width: 10),
              Expanded(child: Text(_cardioText(widget.lastCardio!), style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700))),
            ]),
          ),
        for (int i = 0; i < ex.cardioList.length; i++)
          Container(
            padding: EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: txt.withValues(alpha: .06)))),
            child: Row(children: [
              Container(width: 24, height: 24, alignment: Alignment.center, decoration: BoxDecoration(color: panel2, shape: BoxShape.circle), child: Text('${i + 1}', style: TextStyle(fontFamily: 'Figtree', fontSize: 12.5, fontWeight: FontWeight.w700, color: dim))),
              SizedBox(width: 10),
              Expanded(
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: _cardioText(ex.cardioList[i]), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  if (_pace(ex.cardioList[i].sec, ex.cardioList[i].km) != null) TextSpan(text: '   ${_clock(_pace(ex.cardioList[i].sec, ex.cardioList[i].km)!.round())} /${widget.distUnit}', style: TextStyle(fontSize: 13, color: faint, fontStyle: FontStyle.italic)),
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
            decoration: raisedDeco(18),
            child: Column(children: [
              Text('Timer running', style: TextStyle(fontFamily: 'Figtree', fontSize: 12, color: dim, fontWeight: FontWeight.w700)),
              SizedBox(height: 4),
              Text(fmtMMSS(CardioTimerStore.elapsed), style: TextStyle(fontFamily: 'Figtree', fontSize: 34, fontWeight: FontWeight.w700, color: goldTxt, height: 1.1)),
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
                style: OutlinedButton.styleFrom(minimumSize: Size.fromHeight(52), side: BorderSide.none, shape: StadiumBorder()),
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
                style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: inkOnGold, minimumSize: Size.fromHeight(52), shape: StadiumBorder()),
                child: Text('\u25A0 Stop & use', style: TextStyle(fontWeight: FontWeight.w800)),
              )),
            ),
          ]),
        ] else ...[
        Row(children: [
          _cxTile('Time', Row(children: [Expanded(child: _field(cMin, 'min', decimal: true)), Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Text(':', style: TextStyle(fontSize: 18, color: dim))), Expanded(child: _field(cSec, 'sec'))]), flex: 3),
          if (showDist && !showInc) ...[SizedBox(width: 8), _cxTile('Distance', _field(cDist, widget.distUnit, decimal: true), flex: 2)],
        ]),
        if (showDist && showInc) ...[
          SizedBox(height: 8),
          Row(children: [
            _cxTile('Distance', _field(cDist, widget.distUnit, decimal: true)),
            SizedBox(width: 8),
            _cxTile('Incline', _field(cInc, '%', decimal: true)),
          ]),
        ] else if (showInc) ...[
          SizedBox(height: 8),
          Row(children: [_cxTile('Incline', _field(cInc, '%', decimal: true))]),
        ],
        _derived(ex, info),
        SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: PressFx(child: FilledButton(
              onPressed: widget.busy ? null : _addCardio,
              style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: inkOnGold, minimumSize: Size.fromHeight(52), shape: StadiumBorder()),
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
              style: OutlinedButton.styleFrom(minimumSize: Size.fromHeight(52), side: BorderSide.none, shape: StadiumBorder()),
              child: FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.play_arrow_rounded, size: 20, color: gold), SizedBox(width: 2), Text('Start timer', maxLines: 1, softWrap: false, style: TextStyle(color: goldTxt, fontWeight: FontWeight.w800))])),
            )),
          ),
        ]),
        ],
      ]),
    );
  }

  Future<void> _exMenu() async {
    final ex = widget.ex;
    final v = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 22, 20, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(ex.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: disp(25)),
            SizedBox(height: 4),
            if (!ex.cardio) SheetRow(icon: Icons.history_rounded, title: 'See last time', onTap: () => Navigator.pop(ctx, 'last')),
            if (widget.onChange != null) SheetRow(icon: Icons.swap_horiz_rounded, title: 'Change exercise', onTap: () => Navigator.pop(ctx, 'change')),
            if (!ex.cardio && widget.ss != null && widget.onUnlink != null) SheetRow(icon: Icons.link_off_rounded, title: 'Unlink superset', onTap: () => Navigator.pop(ctx, 'unlink')),
            if (!ex.cardio && widget.ss == null && widget.onLink != null) SheetRow(icon: Icons.link_rounded, title: 'Link as superset', onTap: () => Navigator.pop(ctx, 'link')),
            SheetRow(icon: Icons.delete_outline_rounded, title: 'Remove exercise', danger: true, last: true, onTap: () => Navigator.pop(ctx, 'remove')),
          ]),
        ),
      ),
    );
    if (v == null || !mounted) return;
    if (v == 'last') return _lastTime();
    await _menu(v);
  }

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

  bool adding = false; // the kg and reps boxes are open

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
    final r = (ex.sets.fold(0.0, (a, x) => a + x.kg * x.reps) * widget.factor).round().toString();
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
        child: Text(m, style: TextStyle(fontFamily: 'Figtree', fontSize: 12, fontWeight: FontWeight.w700, color: dim)),
      );

  Widget _tile(String label, Widget value, {VoidCallback? onTap}) => Expanded(
        child: PressFx(child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(12)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: TextStyle(fontFamily: 'Figtree', fontSize: 12, fontWeight: FontWeight.w700, color: faint)),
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
            if (how != null) ...[SizedBox(height: 10), Text(how, style: TextStyle(fontFamily: 'Figtree', fontSize: 13, color: goldTxt))],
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
            : 'Set ${idx + 1} last time: ${_fmt(prev.kg)} ${widget.unit} \u00d7 ${prev.reps}. Today: ${_fmt(cur.kg)} ${widget.unit} \u00d7 ${cur.reps}. A green arrow means you did more than the same set last time \u2014 more reps, more weight, or both. It isn\u2019t an all-time record; that\u2019s the PR badge.',
        how: _hold ? null : 'Total work: ${_fmt(prev.kg * prev.reps)} \u2192 ${_fmt(cur.kg * cur.reps)} ${widget.unit}',
      );

  Future<void> _lastTime() async {
    final sets = widget.prevSets;
    final best = widget.lastBest;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(18, 18, 18, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(calm(widget.ex.name), style: TextStyle(fontFamily: 'Figtree', fontSize: 18, fontWeight: FontWeight.w600)),
            SizedBox(height: 2),
            Text(widget.here ? 'Last time here' : 'Last time', style: TextStyle(fontFamily: 'Figtree', fontSize: 12, color: faint, fontWeight: FontWeight.w700)),
            SizedBox(height: 10),
            if (sets.isEmpty) Text('No sets logged for this exercise last time.', style: TextStyle(color: dim)),
            for (int i = 0; i < sets.length; i++)
              Container(
                margin: EdgeInsets.only(bottom: 6),
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(12), border: Border.all(color: best != null && sets[i].kg == best.kg && sets[i].reps == best.reps ? gold : Colors.transparent)),
                child: Row(children: [
                  CircleAvatar(radius: 11, backgroundColor: panel3, child: Text('${i + 1}', style: TextStyle(fontSize: 12, color: dim, fontWeight: FontWeight.w700))),
                  SizedBox(width: 12),
                  Text(_hold ? holdSet(sets[i].kg, sets[i].reps, widget.unit) : sets[i].kg > 0 ? '${_fmt(sets[i].kg)} ${widget.unit}  \u00d7  ${sets[i].reps}' : '${sets[i].reps} reps', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                  if (sets[i].isPR) ...[
                    SizedBox(width: 8),
                    Container(padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(6)), child: Text('PR', style: TextStyle(color: Color(0xFF1A1300), fontSize: 12, fontWeight: FontWeight.w800))),
                  ],
                ]),
              ),
            if (sets.isNotEmpty && best != null) Text('Gold = the set shown as your Last best', style: TextStyle(color: faint, fontSize: 12.5)),
          ]),
        ),
      ),
    );
  }

  Widget _ssStrip(Exercise ex) {
    final ss = widget.ss!;
    final p = ss.partner;
    final done = ex.sets.length < p.sets.length ? ex.sets.length : p.sets.length;
    final left = ss.role == 1 ? 'Next: ${p.name}' : 'Then rest, back to ${p.name}';
    return PressFx(child: GestureDetector(
      onTap: widget.onJump,
      child: Container(
        margin: EdgeInsets.fromLTRB(12, 0, 12, 8),
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: raisedDeco(16),
        child: Row(children: [
          Container(
            padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(6)),
            child: Text('${ss.letter}${ss.role}', style: TextStyle(color: Color(0xFF1C1500), fontSize: 12.5, fontWeight: FontWeight.w800)),
          ),
          SizedBox(width: 8),
          Expanded(child: Text(left, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Figtree', fontSize: 12.5, fontWeight: FontWeight.w600, color: goldTxt))),
          Text('$done round${done == 1 ? '' : 's'}', style: TextStyle(fontFamily: 'Figtree', fontSize: 12.5, color: dim)),
        ]),
      ),
    ));
  }

  String _best(SetEntry b) => _hold ? holdSet(b.kg, b.reps, widget.unit) : (b.kg > 0 ? '${_fmt(b.kg)} ${widget.unit} \u00d7 ${b.reps}' : '${b.reps} reps');

  /// Saves one set with the numbers on screen.
  Future<void> _log() async {
    final w = warm;
    final p = _parse(wCtl.text, rCtl.text, was: widget.prefill?.kg);
    if (p == null) return;
    final setNo = widget.ex.sets.length + 1;
    final added = await widget.onAddSet(p.$1, p.$2, w);
    if (added && mounted && (w || _hold)) setState(() => adding = warm = false);
    if (added && mounted && !w) _firePop(setNo);
  }

  /// The mic: say "80 for 8", check the numbers, log it. Runs on the phone, free for everyone.
  Future<void> _say() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final w = wCtl.text.trim().isEmpty ? '60' : wCtl.text.trim(), r = rCtl.text.trim().isEmpty ? (_hold ? '45' : '8') : rCtl.text.trim();
    String shown(SaidSet s) {
      if (_hold) return s.weight == null ? '${s.reps} seconds' : '${_num(s.weight!)} ${widget.unit}, ${s.reps} sec';
      final kg = s.weight == null ? w : _num(s.weight!);
      return '$kg ${widget.unit} \u00d7 ${s.reps}';
    }

    final got = await sayASet(context, exercise: widget.ex.name, unit: widget.unit, hold: _hold, setName: warm ? 'warm-up' : 'set ${widget.ex.sets.length + 1}', example: _hold ? '$r seconds' : '$w for $r', show: shown);
    if (got == null || !mounted) return;
    setState(() {
      if (got.weight != null) {
        wCtl.text = _num(got.weight!);
        if (_hold && got.weight! > 0) _holdKg = true;
      } else if (!_hold && wCtl.text.trim().isEmpty) {
        wCtl.text = w;
      }
      rCtl.text = '${got.reps}';
      adding = true;
    });
    await _log();
  }

  String _num(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';

  Widget _strip(Exercise ex) {
    final lb = widget.lastBest;
    Widget stat(String a, String b) => Text.rich(TextSpan(text: '$a ', style: TextStyle(fontSize: 13.5, color: dim), children: [TextSpan(text: b, style: TextStyle(fontWeight: FontWeight.w600, color: txt))]));
    final items = <Widget>[
      if (ex.target != null) stat('Suggested', _hold ? '${ex.target} sets' : '${ex.target} \u00d7 ${widget.range.$1}\u2013${widget.range.$2}'),
      if (lb != null) stat(widget.here ? 'Best here' : 'Last best', _best(lb)) else if (widget.firstTime) stat('First time', 'start light'),
    ];
    if (items.isEmpty) return SizedBox(height: 2);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: lb == null ? null : _lastTime,
      child: Container(
        margin: EdgeInsets.only(bottom: 4),
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 12, runSpacing: 3, children: items),
          if (lb != null && widget.tryText != null)
            Padding(
              padding: EdgeInsets.only(top: 5),
              child: Row(children: [
                Icon(Icons.arrow_upward_rounded, size: 15, color: okTxt),
                SizedBox(width: 4),
                Expanded(child: Text(widget.tryText!, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: okTxt, height: 1.25))),
              ]),
            ),
        ]),
      ),
    );
  }

  void _openBoxes(bool w) {
    setState(() {
      adding = true;
      warm = w;
    });
    _seeLogButton();
  }

  Widget _strengthBody(Exercise ex) {
    final nextN = ex.sets.length + 1;
    final clock = _hold && HoldStore.exId == ex.id;
    final off = widget.busy;
    final say = Semantics(
      label: 'Say your set',
      button: true,
      child: PressFx(child: GestureDetector(
        onTap: off ? null : _say,
        child: Container(width: 46, height: 46, decoration: raisedDeco(14), child: Icon(Icons.mic_none_rounded, size: 22, color: txt)),
      )),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _strip(ex),
        for (int i = 0; i < ex.warmups.length; i++) _setRow(ex.warmups[i], 'W', true, null, first: i == 0),
        for (int i = 0; i < ex.sets.length; i++) FreshFlash(key: ValueKey('fl-${ex.sets[i].id}'), fresh: _popOn && i + 1 == _freshN, child: _setRow(ex.sets[i], '${i + 1}', false, i < widget.prevSets.length ? widget.prevSets[i] : null, first: i == 0 && ex.warmups.isEmpty)),
        if (clock)
          _holdClock()
        else if (!adding) ...[
          SizedBox(height: 8),
          Row(children: [
            PressFx(child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: off ? null : () => _hold ? _startHold(true) : _openBoxes(true),
              child: Container(height: 46, alignment: Alignment.center, padding: EdgeInsets.fromLTRB(4, 0, 10, 0), child: Text('+ Warm-up', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: dim))),
            )),
            say,
            SizedBox(width: 8),
            Expanded(
              child: PressFx(child: GestureDetector(
                onTap: off ? null : () => _hold ? _startHold(false) : _openBoxes(false),
                child: Container(
                  height: 46,
                  alignment: Alignment.center,
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: gold, width: 1.5)),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (_hold) ...[Icon(Icons.play_arrow_rounded, size: 21, color: goldTxt), SizedBox(width: 4)],
                      Text(_hold ? 'Start set $nextN' : '+ Add set $nextN', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: goldTxt)),
                    ]),
                  ),
                ),
              )),
            ),
          ]),
          if (_hold) Align(alignment: Alignment.centerLeft, child: _link('Type the time', () => _openBoxes(false))),
        ] else ...[
          Container(
            margin: EdgeInsets.only(top: 4),
            padding: EdgeInsets.only(top: 8),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: line))),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              if (!_hold || _holdKg) ...[
                Expanded(child: _numBox(wCtl, widget.unit, decimal: true, step: widget.unit == 'lb' ? 5 : 2.5)),
                SizedBox(width: 8),
              ],
              Expanded(child: _numBox(rCtl, _hold ? 'sec' : 'reps', step: 1)),
              PressFx(child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  FocusManager.instance.primaryFocus?.unfocus();
                  setState(() => adding = warm = false);
                },
                child: SizedBox(width: 42, height: 46, child: Icon(Icons.close_rounded, size: 20, color: dim, semanticLabel: 'Close')),
              )),
            ]),
          ),
          SizedBox(height: 8),
          SizedBox(
            key: _logKey,
            height: 48,
            child: Stack(clipBehavior: Clip.none, children: [
              Positioned.fill(
                child: Row(children: [
                  say,
                  SizedBox(width: 8),
                  Expanded(
                    child: PressFx(child: GestureDetector(
                      onTap: off ? null : _log,
                      child: AnimatedContainer(
                        duration: Duration(milliseconds: 160),
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: _popOn ? Color(0xFF5FB86A) : gold, borderRadius: BorderRadius.circular(15)),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            TweenAnimationBuilder<double>(
                              key: ValueKey('tick$_pop'),
                              tween: Tween(begin: _pop == 0 ? 1.0 : 1.7, end: 1.0),
                              duration: Duration(milliseconds: 380),
                              curve: Curves.easeOut,
                              builder: (_, v, c) => Transform.scale(scale: v, child: c),
                              child: Icon(Icons.check_rounded, color: inkOnGold, size: 21),
                            ),
                            SizedBox(width: 7),
                            Text(_popOn ? 'Saved' : (warm ? 'Save warm-up' : 'Save set $nextN'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: inkOnGold)),
                          ]),
                        ),
                      ),
                    )),
                  ),
                ]),
              ),
              if (_popOn && !MediaQuery.of(context).disableAnimations)
                Positioned(
                  left: 54,
                  right: 0,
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
                          child: Transform.scale(scale: .85 + .35 * t, child: Text('+1 set', textAlign: TextAlign.center, softWrap: false, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: goldTxt))),
                        ),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
          if (warm) Padding(padding: EdgeInsets.fromLTRB(2, 8, 2, 0), child: Text('Warm-up set, not counted in totals or PRs', style: TextStyle(fontSize: 13, color: dim))),
          if (_hold)
            Wrap(spacing: 16, children: [
              _link('Use the clock', () => setState(() => adding = warm = false)),
              if (!_holdKg)
                _link('Add weight', () => setState(() {
                      _holdKg = true;
                      wCtl.clear();
                    })),
            ]),
        ],
      ]),
    );
  }

  Widget _link(String t, VoidCallback onTap) => PressFx(child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.busy ? null : onTap,
        child: Padding(padding: EdgeInsets.fromLTRB(4, 13, 6, 13), child: Text(t, style: TextStyle(fontSize: 15, color: dim))),
      ));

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
    final quick = MediaQuery.of(context).disableAnimations;
    return AnimatedSize(
      duration: Duration(milliseconds: quick ? 1 : 240),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: widget.open ? _openCard(widget.ex) : _foldedCard(widget.ex),
    );
  }

  /// A soft shade of the chosen card colour that fades to the right.
  Gradient? get _shade => widget.cardColor == null ? null : LinearGradient(colors: [Color.alphaBlend(widget.cardColor!.withOpacity(Pal.light ? .2 : .15), panel), panel], stops: [0, .66]);

  Widget _foldedCard(Exercise ex) {
    final trained = ex.cardio ? ex.cardioCount > 0 : ex.sets.isNotEmpty;
    final vol = trained && !ex.cardio && !_hold && ex.sets.any((x) => x.kg > 0) ? '${_volText(ex)} ${widget.unit}' : '';
    return PressFx(child: GestureDetector(
      onTap: widget.onToggle,
      child: Container(
        margin: EdgeInsets.only(bottom: 9),
        constraints: BoxConstraints(minHeight: 62),
        padding: EdgeInsets.fromLTRB(12, 9, 8, 9),
        decoration: BoxDecoration(color: panel, gradient: _shade, borderRadius: BorderRadius.circular(20)),
        child: Row(children: [
          if (ExPic.has(ex.name)) ...[ExPic(name: ex.name, size: 42), SizedBox(width: 12)],
          Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(ex.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, color: txt, height: 1.2)),
              if (ex.muscle.isNotEmpty || vol.isNotEmpty) Text([if (ex.muscle.isNotEmpty) ex.muscle, if (vol.isNotEmpty) vol].join(' \u00b7 '), style: TextStyle(fontSize: 13.5, color: dim)),
            ]),
          ),
          SizedBox(width: 8),
          Text(
            trained
                ? (ex.cardio ? '\u2713 ${ex.cardioCount} entr${ex.cardioCount == 1 ? 'y' : 'ies'}' : '\u2713 ${ex.sets.length} set${ex.sets.length == 1 ? '' : 's'}')
                : (ex.target != null ? (_hold ? '${ex.target} sets' : '${ex.target} \u00d7 ${widget.range.$1}\u2013${widget.range.$2}') : (ex.cardio ? '' : 'No sets yet')),
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: trained ? goldTxt : dim),
          ),
          SizedBox(width: 4),
          Icon(trained ? Icons.keyboard_arrow_down_rounded : Icons.chevron_right_rounded, color: dim, size: 22),
        ]),
      ),
    ));
  }

  Widget _openCard(Exercise ex) {
    return Container(
      margin: EdgeInsets.only(bottom: 9),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(20)),
      child: Stack(children: [
        if (_shade != null)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 96,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(gradient: _shade),
                child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [panel.withOpacity(0), panel], stops: [.2, 1]))),
              ),
            ),
          ),
        Column(children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onToggle,
            child: Padding(
              padding: EdgeInsets.fromLTRB(12, 12, 4, 10),
              child: Row(children: [
                if (ExPic.has(ex.name)) ...[
                  PressFx(child: GestureDetector(onTap: ExPic.isPhoto(ex.name) ? _zoomPic : null, child: ExPic(name: ex.name, size: 54))),
                  SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(ex.name, style: TextStyle(fontSize: 17, height: 1.2, fontWeight: FontWeight.w700, color: txt)),
                    Row(children: [
                      if (ex.muscle.isNotEmpty) Flexible(child: Text(ex.muscle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: dim))),
                      if (_howto(ex.name) != null)
                        PressFx(child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _showHowto(ex),
                          child: Padding(padding: EdgeInsets.fromLTRB(ex.muscle.isEmpty ? 0 : 12, 5, 12, 5), child: Text('How to', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: goldTxt))),
                        )),
                    ]),
                  ]),
                ),
                SizedBox(width: 34, height: 44, child: Icon(Icons.keyboard_arrow_up_rounded, color: dim, size: 24, semanticLabel: 'Fold')),
                PressFx(child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _exMenu,
                  child: SizedBox(width: 38, height: 44, child: Icon(Icons.more_vert_rounded, color: dim, size: 21, semanticLabel: 'Exercise options')),
                )),
              ]),
            ),
          ),
          if (widget.ss != null) _ssStrip(ex),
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
            Text(calm(widget.ex.name), style: TextStyle(fontFamily: 'Figtree', fontSize: 16, fontWeight: FontWeight.w600, color: Colors.white)),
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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * .85),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20, 22, 20, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (ExPic.has(ex.name)) ...[ExPic(name: ex.name, size: 84), SizedBox(width: 14)],
                Expanded(child: Text(ex.name, style: disp(25))),
              ]),
              SizedBox(height: 14),
              for (int i = 0; i < steps.length; i++)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 7),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(width: 28, child: Text('${i + 1}', style: TextStyle(fontSize: 16, height: 1.4, fontWeight: FontWeight.w700, color: goldTxt))),
                    Expanded(child: Text(steps[i], style: TextStyle(fontSize: 16, height: 1.4, color: txt))),
                  ]),
                ),
              for (final b in [('Starting out', h['start'], okTxt), ('Avoid', h['avoid'], Pal.light ? Color(0xFFB93A30) : Color(0xFFF0776E))])
                if (b.$2 != null)
                  Container(
                    width: double.infinity,
                    margin: EdgeInsets.only(top: 12),
                    padding: EdgeInsets.fromLTRB(16, 13, 16, 14),
                    decoration: raisedDeco(20),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(b.$1, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: b.$3)),
                      SizedBox(height: 2),
                      Text('${b.$2}', style: TextStyle(fontSize: 15.5, height: 1.4, color: txt)),
                    ]),
                  ),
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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 22, 20, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_best(st), style: disp(25)),
            if (_time(st.ts).isNotEmpty) Text('${isWarm ? 'Warm-up' : 'Logged'} at ${_time(st.ts)}', style: TextStyle(fontSize: 15, color: dim)),
            SizedBox(height: 4),
            SheetRow(icon: Icons.edit_outlined, title: 'Edit set', onTap: () => Navigator.pop(ctx, 'edit')),
            SheetRow(icon: Icons.sticky_note_2_outlined, title: st.note != null && st.note!.isNotEmpty ? 'Edit note' : 'Add note', onTap: () => Navigator.pop(ctx, 'note')),
            if (!widget.ex.cardio && widget.onToggleWarm != null) SheetRow(icon: Icons.local_fire_department_outlined, title: isWarm ? 'Make working set' : 'Mark as warm-up', onTap: () => Navigator.pop(ctx, 'warm')),
            SheetRow(icon: Icons.delete_outline_rounded, title: 'Delete set', danger: true, last: true, onTap: () => Navigator.pop(ctx, 'del')),
          ]),
        ),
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

  Widget _setRow(SetEntry st, String label, bool isWarm, SetEntry? prev, {bool first = false}) {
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
          constraints: BoxConstraints(minHeight: 44),
          decoration: first ? null : BoxDecoration(border: Border(top: BorderSide(color: line))),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              height: 44,
              child: Row(children: [
                Container(width: 24, height: 24, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: panel2), child: Text(label, style: TextStyle(fontSize: 12.5, height: 1, fontWeight: FontWeight.w600, color: isWarm ? goldTxt : dim))),
                SizedBox(width: 11),
                Expanded(
                  child: Row(children: [
                    Flexible(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(_hold ? holdSet(st.kg, st.reps, widget.unit) : '${_fmt(st.kg)} ${widget.unit} \u00d7 ${st.reps}', maxLines: 1, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, color: isWarm ? dim : txt)))),
                    if (up) PressFx(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => _upInfo(int.tryParse(label) == null ? 0 : int.parse(label) - 1, st, prev), child: Padding(padding: EdgeInsets.all(7), child: Icon(Icons.arrow_upward_rounded, size: 16, color: okTxt)))),
                    if (st.isPR) Padding(padding: EdgeInsets.only(left: up ? 1 : 9), child: PrTag(setId: st.id, onTap: () => _prInfo(st))),
                  ]),
                ),
                SizedBox(width: 8),
                Text(_time(st.ts), style: TextStyle(fontSize: 13, color: dim)),
                SizedBox(width: 3),
                Icon(Icons.more_vert_rounded, size: 18, color: dim),
              ]),
            ),
            if (st.note != null)
              Padding(
                padding: EdgeInsets.only(bottom: 9),
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(8)),
                  child: Text(st.note!, style: TextStyle(color: dim, fontSize: 13)),
                ),
              ),
          ]),
        ),
      )),
    );
  }

  /// Kg or reps: a small box you can type in, with - and + inside.
  Widget _numBox(TextEditingController c, String label, {bool decimal = false, required double step}) {
    final f = identical(c, wCtl) ? _wFocus : _rFocus;
    void by(double d) {
      final v = (double.tryParse(c.text.trim().replaceAll(',', '.')) ?? 0) + d;
      final low = decimal ? 0.0 : 1.0;
      final r = ((v < low ? low : v) * 100).round() / 100;
      setState(() => c.text = r == r.roundToDouble() ? r.toStringAsFixed(0) : '$r');
    }

    Widget btn(IconData i, String say, double d) => PressFx(child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => by(d),
          child: SizedBox(width: 33, height: 46, child: Icon(i, size: 19, color: dim, semanticLabel: say)),
        ));
    final st = TextStyle(fontFamily: 'Figtree', fontSize: 17, fontWeight: FontWeight.w700, height: 1.2, color: txt);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Text(label, style: TextStyle(fontSize: 13, color: dim)),
      SizedBox(height: 3),
      ListenableBuilder(
        listenable: f,
        builder: (context, child) => Container(
          height: 46,
          decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(14)),
          foregroundDecoration: f.hasFocus ? BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: gold, width: 1.5)) : null,
          child: child,
        ),
        child: Row(children: [
          btn(Icons.remove_rounded, 'Less $label', -step),
          Expanded(
            child: TextField(
              controller: c,
              focusNode: f,
              onChanged: (_) => setState(() {}),
              onTap: () => c.selection = TextSelection(baseOffset: 0, extentOffset: c.text.length),
              keyboardType: TextInputType.numberWithOptions(decimal: decimal),
              textAlign: TextAlign.center,
              maxLines: 1,
              style: st,
              decoration: InputDecoration(hintText: '0', hintStyle: st.copyWith(color: dim.withOpacity(.5)), isCollapsed: true, contentPadding: EdgeInsets.symmetric(vertical: 12), border: InputBorder.none),
            ),
          ),
          btn(Icons.add_rounded, 'More $label', step),
        ]),
      ),
    ]);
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
            fillColor: panel3,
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
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _commit(),
        maxLength: 60,
        style: TextStyle(fontFamily: 'Figtree', fontSize: 26, fontWeight: FontWeight.w700, color: txt),
        decoration: InputDecoration(
          counterText: '',
          hintText: 'Name your workout',
          hintStyle: TextStyle(fontFamily: 'Figtree', fontSize: 22, fontWeight: FontWeight.w700, color: faint),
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
  final k = (d.rawSettings['cardColor'] ?? 'gold').toString();
  final v = cardColorOptions.containsKey(k) ? cardColorOptions[k] : cardColorOptions['gold'];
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
    _c = AnimationController(vsync: this, duration: Duration(milliseconds: 900), value: widget.fresh ? 0.0 : 1.0);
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
          child: DecoratedBox(decoration: BoxDecoration(color: gold.withValues(alpha: .6 * (1 - t)), borderRadius: BorderRadius.circular(8)), child: child),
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
    return Text(txtv, style: TextStyle(fontFeatures: [FontFeature.tabularFigures()]));
  }
}
