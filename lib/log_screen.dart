import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'assistant_screen.dart';
import 'home.dart';
import 'ex_lib.dart';
import 'ex_pic.dart';
import 'history_screen.dart';
import 'models.dart';
import 'repo.dart';
import 'rest_timer.dart';
import 'routines_screen.dart';
import 'templates_screen.dart';
import 'theme.dart';
import 'widgets.dart';

class LogScreen extends StatefulWidget {
  const LogScreen({super.key, required this.data, required this.uid, required this.onData, required this.onReload, required this.timer});
  final RestTimer timer;
  final UserData data;
  final String uid;
  final void Function(UserData) onData;
  final Future<void> Function() onReload;
  @override
  State<LogScreen> createState() => _LogScreenState();
}

class _LogScreenState extends State<LogScreen> {
  String? openId; // all closed at start; only one open at a time
  bool busy = false;

  Repo get repo => Repo(widget.uid);

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  /// Runs one save. The screen only changes after the cloud confirms it.
  Future<bool> run(Future<Map<String, dynamic>> Function() op) async {
    if (busy) return false;
    setState(() => busy = true);
    var ok = false;
    try {
      final m = await op();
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
    final ok = await run(() => repo.startWith(r.name, [for (final e in r.exercises) {'name': e.name, 'muscle': e.muscle, 'kind': e.cardio ? 'cardio' : null}]));
    if (ok) _toast('Started ${r.name}');
  }

  Future<void> startRepeat(WorkoutSession src) async {
    final ok = await run(() => repo.startWith(src.title, [for (final e in src.exercises) {'name': e.name, 'muscle': e.muscle, 'kind': e.cardio ? 'cardio' : null}]));
    if (ok) _toast('Started ${src.title}');
  }

  Future<void> resetLog(WorkoutSession s) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: const Text('Reset log?'),
        content: const Text('This clears every exercise, set and the title from today’s workout. The workout stays, just empty. Your History is not touched.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Reset log', style: TextStyle(color: Color(0xFFE5686B)))),
        ],
      ),
    );
    if (yes != true) return;
    final ok = await run(() => repo.resetSession(s.id));
    if (ok && mounted) setState(() => openId = null);
  }

  Future<void> startTemplate(Tpl t) async {
    final ok = await run(() => repo.startWith(t.label, [for (final e in t.exercises) {'name': e.name, 'muscle': e.muscle, 'targetSets': e.sets}]));
    if (ok) _toast('Started ${t.label}');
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
    final t = await Navigator.of(context).push<Tpl>(MaterialPageRoute(builder: (_) => const TemplatesScreen()));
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
        title: const Text('Save as routine'),
        content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(hintText: 'Routine name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    setState(() => busy = true);
    try {
      final l = await repo.saveRoutine(name, [for (final e in exs) {'name': e.name, 'muscle': e.muscle, 'kind': e.cardio ? 'cardio' : null}]);
      widget.onData(widget.data.copyWith(routines: parseRoutines(l)));
      _toast('Routine saved');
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

  Future<bool> addSetAndRest(WorkoutSession s, Exercise ex, double kg, int reps, bool warm) async {
    final pr = warm ? null : widget.data.prKind(ex.name, kg, reps);
    final ok = await run(() => repo.addSet(s.id, ex.id, newId(), kg, reps, prType: pr, warm: warm));
    if (ok && pr != null) {
      if (widget.data.haptic) HapticFeedback.mediumImpact();
      _toast('New PR on ${ex.name}!');
    }
    if (ok && widget.data.restAuto && !ex.cardio) widget.timer.start(widget.data.restSeconds);
    return ok;
  }

  Future<void> addExercise(WorkoutSession s) async {
    final pick = await pickExercise(context);
    if (pick == null) return;
    final id = newId();
    final ok = await run(() => repo.addExercise(s.id, id, pick.name, pick.muscle, cardio: pick.cardio));
    if (ok && mounted) setState(() => openId = id); // the new one opens, the old one closes
  }

  Future<void> rename(WorkoutSession s) async {
    final c = TextEditingController(text: s.name);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: const Text('Workout name'),
        content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(hintText: 'e.g. Push Day')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (name == null) return;
    await run(() => repo.renameSession(s.id, name));
  }

  Future<void> finish(WorkoutSession s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: const Text('Finish workout?'),
        content: Text('${s.setCount} sets across ${s.exerciseCount} exercises. Exercises with no sets are left out.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not yet')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Finish')),
        ],
      ),
    );
    if (ok != true) return;
    final done = await run(() => repo.finishSession(s.id));
    if (done && mounted) setState(() => openId = null);
  }

  Widget _tile(IconData icon, String title, String sub, VoidCallback onTap) => InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: busy ? null : onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: gold, size: 22),
            const SizedBox(height: 8),
            Text(title, style: const TextStyle(fontFamily: 'Oswald', fontWeight: FontWeight.w600, fontSize: 15, letterSpacing: .4)),
            const SizedBox(height: 2),
            Text(sub, style: const TextStyle(color: dim, fontSize: 12)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final s = data.active;
    final children = <Widget>[];
    if (s == null) {
      children.add(LogHome(
        data: data,
        uid: widget.uid,
        onData: widget.onData,
        busy: busy,
        onStartRoutine: startRoutine,
        onStartTemplate: startTemplate,
        onStartRepeat: startRepeat,
        onStartBlank: () => run(() => repo.startSession()),
        onOpenRoutines: openRoutines,
        onOpenTemplates: openTemplates,
        onOpenAssistant: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AssistantScreen(data: widget.data))),
        onToggleUnit: _toggleUnit,
      ));
    } else {
      children.addAll([
        _NameField(key: ValueKey('name-${s.id}'), name: s.name, onCommit: (v) => run(() => repo.renameSession(s.id, v))),
        const SizedBox(height: 8),
        DefaultTextStyle(
          style: const TextStyle(fontFamily: 'JBMono', fontSize: 12, color: Color(0xFFC7CCD3)),
          child: Row(children: [
            Text(fmtDate(s.when)),
            const SizedBox(width: 14),
            Text.rich(TextSpan(children: [TextSpan(text: '${s.exercises.length}', style: const TextStyle(color: gold, fontWeight: FontWeight.w600)), const TextSpan(text: ' exercises')])),
            const SizedBox(width: 14),
            Text.rich(TextSpan(children: [TextSpan(text: '${s.setCount}', style: const TextStyle(color: gold, fontWeight: FontWeight.w600)), const TextSpan(text: ' sets')])),
            const Spacer(),
            GestureDetector(
              onTap: busy ? null : _toggleUnit,
              child: Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: line)),
                child: Text(data.unit.toUpperCase(), style: const TextStyle(fontFamily: 'JBMono', fontSize: 11, fontWeight: FontWeight.w700, color: dim)),
              ),
            ),
            if (s.exercises.isNotEmpty) ...[
              const SizedBox(width: 8),
              GestureDetector(
                onTap: busy ? null : () => resetLog(s),
                child: Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: line)),
                  child: const Text('↻', style: TextStyle(fontSize: 16, color: dim, height: 1)),
                ),
              ),
            ],
          ]),
        ),
        const SectionTitle('Exercises', top: 16),
      ]);
      for (final ex in s.exercises) {
        children.add(ExerciseCard(
          key: ValueKey(ex.id),
          ex: ex,
          factor: data.factor,
          unit: data.unit,
          open: openId == ex.id,
          busy: busy,
          prefill: data.lastSetFor(ex.name),
          onToggle: () => setState(() => openId = openId == ex.id ? null : ex.id),
          distUnit: data.unit == 'lb' ? 'mi' : 'km',
          onAddSet: (kg, reps, warm) => addSetAndRest(s, ex, kg, reps, warm),
          onAddCardio: (sec, km, inc) => run(() => repo.addCardio(s.id, ex.id, sec, km, inc)),
          onDeleteCardio: (c) => run(() => repo.deleteCardio(s.id, ex.id, c.id)),
          onEditSet: (set, kg, reps, note) => run(() => repo.editSet(s.id, ex.id, set.id, kg, reps, note: note)),
          onDeleteSet: (set) => run(() => repo.deleteSet(s.id, ex.id, set.id)),
          onDeleteExercise: () async {
            final ok = await run(() => repo.deleteExercise(s.id, ex.id));
            if (ok && mounted) setState(() => openId = null);
          },
        ));
      }
      final canFinish = !busy && s.exerciseCount > 0;
      children.addAll([
        const SizedBox(height: 6),
        GestureDetector(
          onTap: busy ? null : () => addExercise(s),
          child: Container(
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: goldDim, width: 1.5)),
            child: const Text('+  ADD EXERCISE', style: TextStyle(fontFamily: 'Oswald', fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: .7, color: gold)),
          ),
        ),
        const SizedBox(height: 12),
        GestureDetector(
          onTap: busy ? null : () => saveAsRoutine(s),
          child: CustomPaint(
            painter: DashedBorderPainter(color: line, radius: 16),
            child: Container(
              height: 46,
              alignment: Alignment.center,
              child: const Text('SAVE AS ROUTINE', style: TextStyle(fontFamily: 'Oswald', fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: .8, color: dim)),
            ),
          ),
        ),
        const SizedBox(height: 22),
        GestureDetector(
          onTap: canFinish ? () => finish(s) : null,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 17),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: canFinish ? gold : const Color(0xFF383F4B), borderRadius: BorderRadius.circular(18)),
            child: Text('FINISH SESSION', style: TextStyle(fontFamily: 'Oswald', fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: 2.1, color: canFinish ? ink : faint)),
          ),
        ),
      ]);
    }
    return Stack(children: [
      RefreshIndicator(
        color: gold,
        onRefresh: widget.onReload,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 130),
          children: children,
        ),
      ),
      if (busy) const Positioned(top: 0, left: 0, right: 0, child: LinearProgressIndicator(minHeight: 2, color: gold, backgroundColor: Colors.transparent)),
    ]);
  }
}

class ExerciseCard extends StatefulWidget {
  const ExerciseCard({
    super.key,
    required this.ex,
    required this.factor,
    required this.unit,
    required this.open,
    required this.busy,
    required this.prefill,
    required this.onToggle,
    required this.distUnit,
    required this.onAddSet,
    required this.onAddCardio,
    required this.onDeleteCardio,
    required this.onEditSet,
    required this.onDeleteSet,
    required this.onDeleteExercise,
  });
  final Exercise ex;
  final double factor;
  final String unit;
  final bool open;
  final bool busy;
  final SetEntry? prefill;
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
  final cMin = TextEditingController();
  final cSec = TextEditingController();
  final cDist = TextEditingController();
  final cInc = TextEditingController();

  @override
  void didUpdateWidget(covariant ExerciseCard old) {
    super.didUpdateWidget(old);
    if (widget.prefill != null && wCtl.text.isEmpty && rCtl.text.isEmpty) {
      wCtl.text = _fmt(widget.prefill!.kg);
      rCtl.text = '${widget.prefill!.reps}';
    }
  }

  @override
  void dispose() {
    wCtl.dispose();
    rCtl.dispose();
    cMin.dispose();
    cSec.dispose();
    cDist.dispose();
    cInc.dispose();
    super.dispose();
  }

  String _fmt(double kg) {
    final v = kg * widget.factor;
    final r = (v * 10).round() / 10;
    return r == r.roundToDouble() ? r.toStringAsFixed(0) : r.toString();
  }

  /// Returns kg and reps, or null (with a message) when the numbers are not sensible.
  (double, int)? _parse(String w, String r) {
    final wv = double.tryParse(w.trim().replaceAll(',', '.'));
    final rv = int.tryParse(r.trim());
    if (wv == null || wv < 0) {
      _msg('Enter a weight.');
      return null;
    }
    if (rv == null || rv < 1 || rv > 500) {
      _msg('Enter reps between 1 and 500.');
      return null;
    }
    final kg = wv / widget.factor;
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
    final p = _parse(wCtl.text, rCtl.text);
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
        title: const Text('Edit set'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Expanded(child: TextField(controller: w, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: widget.unit))),
            const SizedBox(width: 12),
            Expanded(child: TextField(controller: r, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'reps'))),
          ]),
          const SizedBox(height: 10),
          TextField(controller: n, maxLength: 240, decoration: const InputDecoration(labelText: 'Note (optional)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 'del'), child: const Text('Delete', style: TextStyle(color: Color(0xFFE5686B)))),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, 'save'), child: const Text('Save')),
        ],
      ),
    );
    if (res == 'del') {
      await widget.onDeleteSet(s);
    } else if (res == 'save') {
      final p = _parse(w.text, r.text);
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

  Widget _cardioPanel(Exercise ex) {
    final info = cardioInfoFor(ex.name);
    final showDist = info?.dist ?? true;
    final showInc = info?.incline ?? false;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      child: Column(children: [
        for (final c in ex.cardioList)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 4),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0x0FFFFFFF)))),
            child: Row(children: [
              Expanded(child: Text(_cardioText(c), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
              IconButton(onPressed: widget.busy ? null : () => widget.onDeleteCardio(c), icon: const Icon(Icons.close, size: 18, color: dim)),
            ]),
          ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: _field(cMin, 'min', decimal: true)),
          const SizedBox(width: 8),
          Expanded(child: _field(cSec, 'sec')),
          if (showDist) ...[const SizedBox(width: 8), Expanded(child: _field(cDist, widget.distUnit, decimal: true))],
          if (showInc) ...[const SizedBox(width: 8), Expanded(child: _field(cInc, '% inc', decimal: true))],
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: FilledButton(
              onPressed: widget.busy ? null : _addCardio,
              style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Colors.black, minimumSize: const Size.fromHeight(44), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              child: const Text('Add entry', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ),
          PopupMenuButton<String>(
            color: panel2,
            onSelected: _menu,
            icon: const Icon(Icons.more_horiz, color: dim),
            itemBuilder: (_) => const [PopupMenuItem(value: 'remove', child: Text('Remove exercise'))],
          ),
        ]),
      ]),
    );
  }

  Future<void> _menu(String v) async {
    if (v != 'remove') return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: const Text('Remove exercise?'),
        content: Text(widget.ex.sets.isEmpty ? widget.ex.name : '${widget.ex.name} and its ${widget.ex.sets.length} sets will be removed from this workout.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remove', style: TextStyle(color: Color(0xFFE5686B)))),
        ],
      ),
    );
    if (ok == true) await widget.onDeleteExercise();
  }

  @override
  Widget build(BuildContext context) {
    final ex = widget.ex;
    final open = widget.open;
    final countText = ex.cardio ? '${ex.cardioCount}' : (ex.target != null ? '${ex.sets.length}/${ex.target}' : '${ex.sets.length}');
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: open ? gold.withOpacity(.55) : line),
      ),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        alignment: Alignment.topCenter,
        child: Column(children: [
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: widget.onToggle,
            child: Padding(
              padding: EdgeInsets.fromLTRB(14, open ? 14 : 12, 10, open ? 8 : 12),
              child: Row(children: [
                if (ex.done && !open) ...[
                  const CircleAvatar(radius: 10, backgroundColor: ok, child: Icon(Icons.check, size: 13, color: Colors.black)),
                  const SizedBox(width: 10),
                ],
                if (ExPic.has(ex.name)) ...[
                  ExPic(name: ex.name, size: open ? 72 : 40),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(ex.name.toUpperCase(), style: TextStyle(fontFamily: 'Oswald', fontSize: open ? 17 : 15, fontWeight: FontWeight.w700, letterSpacing: .3, color: open ? Colors.white : dim)),
                    if (ex.muscle.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(ex.muscle.toUpperCase(), style: const TextStyle(fontSize: 10, color: dim, letterSpacing: 1)),
                    ],
                  ]),
                ),
                Text(countText, style: TextStyle(fontFamily: 'JBMono', fontWeight: FontWeight.w700, fontSize: 13, color: ex.done ? ok : (ex.sets.isEmpty && !ex.cardio ? dim : gold))),
                const SizedBox(width: 6),
                // This only closes the card. It does not mark the exercise done.
                Icon(open ? Icons.keyboard_arrow_up : Icons.chevron_right, color: dim),
              ]),
            ),
          ),
          if (open && ex.cardio) _cardioPanel(ex),
          if (open && !ex.cardio)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Column(children: [
                for (final w in ex.warmups) _setRow(w, 'W', true),
                for (int i = 0; i < ex.sets.length; i++) _setRow(ex.sets[i], '${i + 1}', false),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilterChip(
                    label: const Text('Warm-up'),
                    selected: warm,
                    showCheckmark: false,
                    selectedColor: gold.withOpacity(.25),
                    backgroundColor: panel2,
                    side: BorderSide(color: warm ? gold : line),
                    onSelected: (v) => setState(() => warm = v),
                  ),
                ),
                Row(children: [
                  Expanded(child: _field(wCtl, widget.unit, decimal: true)),
                  const SizedBox(width: 8),
                  Expanded(child: _field(rCtl, 'reps')),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 46,
                    width: 56,
                    child: FilledButton(
                      onPressed: widget.busy ? null : _add,
                      style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Colors.black, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                      child: const Icon(Icons.check),
                    ),
                  ),
                ]),
                Align(
                  alignment: Alignment.centerRight,
                  child: PopupMenuButton<String>(
                    color: panel2,
                    onSelected: _menu,
                    icon: const Icon(Icons.more_horiz, color: dim),
                    itemBuilder: (_) => const [PopupMenuItem(value: 'remove', child: Text('Remove exercise'))],
                  ),
                ),
              ]),
            ),
        ]),
      ),
    );
  }

  Widget _setRow(SetEntry st, String label, bool isWarm) => InkWell(
        onTap: widget.busy ? null : () => _edit(st),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0x0FFFFFFF)))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              CircleAvatar(radius: 12, backgroundColor: panel2, child: Text(label, style: TextStyle(fontSize: 11, color: isWarm ? gold : dim, fontWeight: FontWeight.w700))),
              const SizedBox(width: 12),
              Text('${_fmt(st.kg)} ${widget.unit.toUpperCase()}  ×  ${st.reps} reps', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: isWarm ? dim : Colors.white)),
              if (st.isPR) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(6)),
                  child: const Text('PR', style: TextStyle(color: Colors.black, fontSize: 10, fontWeight: FontWeight.w800)),
                ),
              ],
              const Spacer(),
              const Icon(Icons.edit_outlined, size: 16, color: dim),
            ]),
            if (st.note != null) Padding(padding: const EdgeInsets.only(left: 36, top: 3), child: Text(st.note!, style: const TextStyle(color: dim, fontSize: 12))),
          ]),
        ),
      );

  Widget _field(TextEditingController c, String hint, {bool decimal = false}) => SizedBox(
        height: 46,
        child: TextField(
          controller: c,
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
  const _NameField({super.key, required this.name, required this.onCommit});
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
      TextField(
        controller: ctl,
        focusNode: focus,
        textCapitalization: TextCapitalization.characters,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _commit(),
        maxLength: 60,
        style: const TextStyle(fontFamily: 'Oswald', fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: .78, color: Color(0xFFE9E6DF)),
        decoration: const InputDecoration(
          counterText: '',
          hintText: 'NAME YOUR WORKOUT',
          hintStyle: TextStyle(fontFamily: 'Oswald', fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: .66, color: Color(0xFF5D636E)),
          border: InputBorder.none,
          isDense: true,
          contentPadding: EdgeInsets.fromLTRB(0, 4, 30, 9),
        ),
      ),
      Container(height: 1, decoration: BoxDecoration(gradient: LinearGradient(colors: [gold, gold.withOpacity(0)]))),
    ]);
  }
}
