import 'package:flutter/material.dart';

import 'ex_lib.dart';
import 'ex_pic.dart';
import 'history_screen.dart';
import 'models.dart';
import 'repo.dart';
import 'theme.dart';

class LogScreen extends StatefulWidget {
  const LogScreen({super.key, required this.data, required this.uid, required this.onData, required this.onReload});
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

  Future<void> addExercise(WorkoutSession s) async {
    final pick = await pickExercise(context);
    if (pick == null) return;
    final id = newId();
    final ok = await run(() => repo.addExercise(s.id, id, pick.name, pick.muscle));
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

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final s = data.active;
    final children = <Widget>[];
    if (s == null) {
      children.addAll([
        const Text('LOG', style: TextStyle(fontFamily: 'Oswald', fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: 1)),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(18), border: Border.all(color: gold.withOpacity(.45))),
          child: Column(children: [
            const Text('No workout in progress', style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 14),
            SizedBox(
              height: 50,
              width: double.infinity,
              child: FilledButton(
                onPressed: busy ? null : () => run(() => repo.startSession()),
                style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Colors.black, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                child: const Text('Start workout', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              ),
            ),
          ]),
        ),
      ]);
      final last = data.lastDone;
      if (last != null) {
        children.addAll([
          const SizedBox(height: 20),
          const Text('LAST WORKOUT', style: TextStyle(color: dim, fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          SessionTile(data: data, s: last),
        ]);
      }
    } else {
      final title = s.name.trim().isEmpty ? "TODAY'S WORKOUT" : s.name.trim().toUpperCase();
      children.addAll([
        Row(children: [
          Expanded(child: Text(title, style: const TextStyle(fontFamily: 'Oswald', fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: 1))),
          IconButton(onPressed: busy ? null : () => rename(s), icon: const Icon(Icons.edit_outlined, color: dim, size: 20), tooltip: 'Rename'),
        ]),
        Text('${s.setCount} sets · ${s.exerciseCount} exercises', style: const TextStyle(color: dim, fontSize: 12)),
        const SizedBox(height: 14),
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
          onAddSet: (kg, reps) => run(() => repo.addSet(s.id, ex.id, newId(), kg, reps)),
          onEditSet: (set, kg, reps) => run(() => repo.editSet(s.id, ex.id, set.id, kg, reps)),
          onDeleteSet: (set) => run(() => repo.deleteSet(s.id, ex.id, set.id)),
          onDeleteExercise: () async {
            final ok = await run(() => repo.deleteExercise(s.id, ex.id));
            if (ok && mounted) setState(() => openId = null);
          },
        ));
      }
      children.addAll([
        const SizedBox(height: 4),
        OutlinedButton(
          onPressed: busy ? null : () => addExercise(s),
          style: OutlinedButton.styleFrom(
            foregroundColor: gold,
            side: BorderSide(color: gold.withOpacity(.5)),
            minimumSize: const Size.fromHeight(46),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          child: const Text('+ Add exercise', style: TextStyle(fontWeight: FontWeight.w600)),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 50,
          child: FilledButton(
            onPressed: (busy || s.setCount == 0) ? null : () => finish(s),
            style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Colors.black, disabledBackgroundColor: panel2, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
            child: const Text('Finish workout', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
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
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 130),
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
    required this.onAddSet,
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
  final Future<bool> Function(double kg, int reps) onAddSet;
  final Future<bool> Function(SetEntry set, double kg, int reps) onEditSet;
  final Future<bool> Function(SetEntry set) onDeleteSet;
  final Future<void> Function() onDeleteExercise;
  @override
  State<ExerciseCard> createState() => _ExerciseCardState();
}

class _ExerciseCardState extends State<ExerciseCard> {
  late final TextEditingController wCtl = TextEditingController(text: widget.prefill == null ? '' : _fmt(widget.prefill!.kg));
  late final TextEditingController rCtl = TextEditingController(text: widget.prefill == null ? '' : '${widget.prefill!.reps}');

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
    await widget.onAddSet(p.$1, p.$2); // keeps the numbers so the next set is one tap
  }

  Future<void> _edit(SetEntry s) async {
    final w = TextEditingController(text: _fmt(s.kg));
    final r = TextEditingController(text: '${s.reps}');
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: const Text('Edit set'),
        content: Row(children: [
          Expanded(child: TextField(controller: w, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: widget.unit))),
          const SizedBox(width: 12),
          Expanded(child: TextField(controller: r, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'reps'))),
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
      if (p != null) await widget.onEditSet(s, p.$1, p.$2);
    }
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
          if (open && ex.cardio)
            const Padding(padding: EdgeInsets.fromLTRB(14, 0, 14, 14), child: Align(alignment: Alignment.centerLeft, child: Text('Cardio logging comes later.', style: TextStyle(color: dim)))),
          if (open && !ex.cardio)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Column(children: [
                for (int i = 0; i < ex.sets.length; i++)
                  InkWell(
                    onTap: widget.busy ? null : () => _edit(ex.sets[i]),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0x0FFFFFFF)))),
                      child: Row(children: [
                        CircleAvatar(radius: 12, backgroundColor: panel2, child: Text('${i + 1}', style: const TextStyle(fontSize: 11, color: dim, fontWeight: FontWeight.w700))),
                        const SizedBox(width: 12),
                        Text('${_fmt(ex.sets[i].kg)} ${widget.unit.toUpperCase()}  ×  ${ex.sets[i].reps} reps', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                        const Spacer(),
                        const Icon(Icons.edit_outlined, size: 16, color: dim),
                      ]),
                    ),
                  ),
                const SizedBox(height: 8),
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
