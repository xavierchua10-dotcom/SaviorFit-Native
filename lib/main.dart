import 'package:flutter/material.dart';

void main() => runApp(const SaviorFitApp());

const bg = Color(0xFF1F232B);
const panel = Color(0xFF282D36);
const panel2 = Color(0xFF303641);
const line = Color(0xFF434A57);
const gold = Color(0xFFF2B134);
const ok = Color(0xFF5FB86A);
const dim = Color(0xFFAAB0B9);

class SetEntry {
  SetEntry(this.kg, this.reps);
  double kg;
  int reps;
}

class Exercise {
  Exercise(this.name, this.muscle, this.target, [List<SetEntry>? s]) : sets = s ?? [];
  String name;
  String muscle;
  int target;
  List<SetEntry> sets;
  bool get done => sets.length >= target;
}

class SaviorFitApp extends StatelessWidget {
  const SaviorFitApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'SaviorFit',
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: bg,
          colorScheme: const ColorScheme.dark(primary: gold),
        ),
        home: const LogScreen(),
      );
}

class LogScreen extends StatefulWidget {
  const LogScreen({super.key});
  @override
  State<LogScreen> createState() => _LogScreenState();
}

class _LogScreenState extends State<LogScreen> {
  final List<Exercise> items = [
    Exercise('Barbell Bench Press', 'Chest', 4,
        [SetEntry(60, 10), SetEntry(60, 9), SetEntry(60, 8), SetEntry(60, 8)]),
    Exercise('Incline DB Press', 'Chest', 4, [SetEntry(24, 10), SetEntry(24, 9)]),
    Exercise('Shoulder Press', 'Shoulders', 3),
    Exercise('Lateral Raise', 'Shoulders', 3),
    Exercise('Overhead Extension', 'Triceps', 3),
  ];
  int? openIndex; // all closed at start; only one open at a time

  int get totalDone => items.fold(0, (a, e) => a + e.sets.length);
  int get totalAll => items.fold(0, (a, e) => a + e.target);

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
    if (name == null || name.isEmpty) return;
    setState(() {
      items.add(Exercise(name, 'Other', 3));
      openIndex = items.length - 1; // new one opens, the old one closes
    });
  }

  @override
  Widget build(BuildContext context) {
    final pct = totalAll == 0 ? 0.0 : totalDone / totalAll;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 40),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: const [
                Text('PUSH DAY', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: 1)),
              ]),
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: LinearProgressIndicator(value: pct, minHeight: 5, backgroundColor: panel2, color: gold),
            ),
            const SizedBox(height: 6),
            Text('$totalDone / $totalAll SETS', style: const TextStyle(color: dim, fontSize: 11, letterSpacing: 1)),
            const SizedBox(height: 14),
            for (int i = 0; i < items.length; i++)
              ExerciseCard(
                key: ObjectKey(items[i]),
                ex: items[i],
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
      ),
    );
  }
}

class ExerciseCard extends StatefulWidget {
  const ExerciseCard({super.key, required this.ex, required this.open, required this.onToggle, required this.onChanged});
  final Exercise ex;
  final bool open;
  final VoidCallback onToggle;
  final VoidCallback onChanged;
  @override
  State<ExerciseCard> createState() => _ExerciseCardState();
}

class _ExerciseCardState extends State<ExerciseCard> {
  final kg = TextEditingController();
  final reps = TextEditingController();

  void addSet() {
    final w = double.tryParse(kg.text.trim());
    final r = int.tryParse(reps.text.trim());
    if (w == null || r == null || r <= 0) return;
    widget.ex.sets.add(SetEntry(w, r));
    reps.clear(); // keep the weight for the next set; card stays open
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final ex = widget.ex;
    final open = widget.open;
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
                    Text(ex.name.toUpperCase(),
                        style: TextStyle(
                            fontSize: open ? 17 : 15,
                            fontWeight: FontWeight.w700,
                            letterSpacing: .3,
                            color: open ? Colors.white : dim)),
                    const SizedBox(height: 3),
                    Text(ex.muscle.toUpperCase(), style: const TextStyle(fontSize: 10, color: dim, letterSpacing: 1)),
                  ]),
                ),
                Text('${ex.sets.length}/${ex.target}',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: ex.done ? ok : (ex.sets.isEmpty ? dim : gold))),
                const SizedBox(width: 6),
                // closes the card only; it does NOT mark the exercise done
                Icon(open ? Icons.keyboard_arrow_up : Icons.chevron_right, color: dim),
              ]),
            ),
          ),
          if (open)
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
                      Text('${_fmt(ex.sets[i].kg)} KG  ×  ${ex.sets[i].reps} reps', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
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
                  Expanded(child: _field(kg, 'kg', decimal: true)),
                  const SizedBox(width: 8),
                  Expanded(child: _field(reps, 'reps')),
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

  String _fmt(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
}
