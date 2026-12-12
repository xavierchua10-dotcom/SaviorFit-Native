import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'models.dart';
import 'theme.dart';

class LogScreen extends StatefulWidget {
  const LogScreen({super.key, required this.user});
  final User user;
  @override
  State<LogScreen> createState() => _LogScreenState();
}

class _LogScreenState extends State<LogScreen> {
  late Future<UserData> future = loadUserData(widget.user.uid);
  int? openIndex; // all closed at start; only one open at a time
  List<Exercise>? items;

  void reload() => setState(() {
        items = null;
        openIndex = null;
        future = loadUserData(widget.user.uid);
      });

  void toggle(int i) => setState(() => openIndex = openIndex == i ? null : i);

  Future<void> addExercise() async {
    final c = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: const Text('Add exercise'),
        content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(hintText: 'Exercise name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Add')),
        ],
      ),
    );
    if (name == null || name.isEmpty || items == null) return;
    setState(() {
      items!.add(Exercise(id: 'new${items!.length}', name: name, muscle: '', target: 3, sets: []));
      openIndex = items!.length - 1; // the new one opens, the old one closes
    });
  }

  String _title(WorkoutSession? s) {
    if (s == null) return 'LOG';
    final n = s.name.trim().isEmpty ? (s.active ? "Today's workout" : 'Last workout') : s.name.trim();
    return n.toUpperCase();
  }

  String _sub(WorkoutSession? s) {
    if (s == null) return '';
    if (s.active) return 'In progress';
    final d = s.when;
    return d == null ? 'Last workout (view only)' : 'Last workout · ${d.day}/${d.month}/${d.year} (view only)';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: FutureBuilder<UserData>(
          future: future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator(color: gold));
            }
            if (snap.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text('Could not load your data.', style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Text('${snap.error}', style: const TextStyle(color: dim, fontSize: 12), textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: reload, child: const Text('Try again')),
                    TextButton(onPressed: () => FirebaseAuth.instance.signOut(), child: const Text('Sign out')),
                  ]),
                ),
              );
            }
            final data = snap.data!;
            items ??= data.session?.exercises ?? [];
            final list = items!;
            final totalDone = list.fold<int>(0, (a, e) => a + e.sets.length);
            final totalAll = list.fold<int>(0, (a, e) => a + (e.target ?? e.sets.length));
            final pct = totalAll == 0 ? 0.0 : (totalDone / totalAll).clamp(0.0, 1.0);
            return RefreshIndicator(
              color: gold,
              onRefresh: () async => reload(),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(14, 16, 14, 40),
                children: [
                  Row(children: [
                    Expanded(child: Text(_title(data.session), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: 1))),
                    IconButton(onPressed: () => FirebaseAuth.instance.signOut(), icon: const Icon(Icons.logout, color: dim, size: 20), tooltip: 'Sign out'),
                  ]),
                  if (_sub(data.session).isNotEmpty) Text(_sub(data.session), style: const TextStyle(color: dim, fontSize: 12)),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: LinearProgressIndicator(value: pct, minHeight: 5, backgroundColor: panel2, color: gold),
                  ),
                  const SizedBox(height: 6),
                  Text('$totalDone / $totalAll SETS', style: const TextStyle(color: dim, fontSize: 11, letterSpacing: 1)),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(color: gold.withOpacity(.08), borderRadius: BorderRadius.circular(10), border: Border.all(color: gold.withOpacity(.3))),
                    child: const Text('Preview: this shows your real workout, but changes here are not saved yet.', style: TextStyle(fontSize: 12, color: dim)),
                  ),
                  const SizedBox(height: 14),
                  if (data.session == null)
                    const Padding(padding: EdgeInsets.symmetric(vertical: 30), child: Center(child: Text('No workouts found on this account.', style: TextStyle(color: dim)))),
                  for (int i = 0; i < list.length; i++)
                    ExerciseCard(
                      key: ObjectKey(list[i]),
                      ex: list[i],
                      unit: data.unit,
                      open: openIndex == i,
                      onToggle: () => toggle(i),
                      onChanged: () => setState(() {}),
                    ),
                  const SizedBox(height: 4),
                  OutlinedButton(
                    onPressed: addExercise,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: gold,
                      side: BorderSide(color: gold.withOpacity(.5)),
                      minimumSize: const Size.fromHeight(46),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text('+ Add exercise', style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class ExerciseCard extends StatefulWidget {
  const ExerciseCard({super.key, required this.ex, required this.unit, required this.open, required this.onToggle, required this.onChanged});
  final Exercise ex;
  final String unit;
  final bool open;
  final VoidCallback onToggle;
  final VoidCallback onChanged;
  @override
  State<ExerciseCard> createState() => _ExerciseCardState();
}

class _ExerciseCardState extends State<ExerciseCard> {
  final wCtl = TextEditingController();
  final rCtl = TextEditingController();

  double get factor => widget.unit == 'lb' ? 2.2046226 : 1.0;

  String _fmt(double kg) {
    final v = kg * factor;
    final r = (v * 10).round() / 10;
    return r == r.roundToDouble() ? r.toStringAsFixed(0) : r.toString();
  }

  void addSet() {
    final w = double.tryParse(wCtl.text.trim());
    final r = int.tryParse(rCtl.text.trim());
    if (w == null || r == null || r <= 0) return;
    widget.ex.sets.add(SetEntry(w / factor, r));
    rCtl.clear(); // keeps the weight for the next set; the card stays open
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final ex = widget.ex;
    final open = widget.open;
    final countText = ex.cardio
        ? '${ex.cardioCount}'
        : (ex.target != null ? '${ex.sets.length}/${ex.target}' : '${ex.sets.length}');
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
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(ex.name.toUpperCase(), style: TextStyle(fontSize: open ? 17 : 15, fontWeight: FontWeight.w700, letterSpacing: .3, color: open ? Colors.white : dim)),
                    if (ex.muscle.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(ex.muscle.toUpperCase(), style: const TextStyle(fontSize: 10, color: dim, letterSpacing: 1)),
                    ],
                  ]),
                ),
                Text(countText, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: ex.done ? ok : (ex.sets.isEmpty && !ex.cardio ? dim : gold))),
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
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0x0FFFFFFF)))),
                    child: Row(children: [
                      CircleAvatar(radius: 12, backgroundColor: panel2, child: Text('${i + 1}', style: const TextStyle(fontSize: 11, color: dim, fontWeight: FontWeight.w700))),
                      const SizedBox(width: 12),
                      Text('${_fmt(ex.sets[i].kg)} ${widget.unit.toUpperCase()}  ×  ${ex.sets[i].reps} reps', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                      const Spacer(),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.close, size: 18, color: dim),
                        onPressed: () {
                          ex.sets.removeAt(i);
                          widget.onChanged();
                        },
                      ),
                    ]),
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
                      onPressed: addSet,
                      style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Colors.black, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                      child: const Icon(Icons.check),
                    ),
                  ),
                ]),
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
