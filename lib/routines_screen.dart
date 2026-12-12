import 'package:flutter/material.dart';

import 'models.dart';
import 'theme.dart';

/// Lists saved routines. Tap one to start it (pops with the routine). Trash deletes it after a confirm.
class RoutinesScreen extends StatefulWidget {
  const RoutinesScreen({super.key, required this.routines, required this.onDelete});
  final List<Routine> routines;
  final Future<bool> Function(Routine r) onDelete;
  @override
  State<RoutinesScreen> createState() => _RoutinesScreenState();
}

class _RoutinesScreenState extends State<RoutinesScreen> {
  late List<Routine> list = List.of(widget.routines);

  Future<void> _delete(Routine r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: const Text('Delete routine?'),
        content: Text('"${r.name}" will be removed. Your past workouts stay.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    if (await widget.onDelete(r) && mounted) setState(() => list.removeWhere((x) => x.id == r.id));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(backgroundColor: bg, elevation: 0, title: const Text('MY ROUTINES', style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: .5))),
      body: list.isEmpty
          ? const Center(child: Padding(padding: EdgeInsets.all(30), child: Text('No routines yet.\nStart a workout, add exercises, then tap ⋮ and "Save as routine".', textAlign: TextAlign.center, style: TextStyle(color: dim, height: 1.4))))
          : ListView(padding: const EdgeInsets.fromLTRB(14, 4, 14, 40), children: [
              for (final r in list)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => Navigator.of(context).pop(r),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 4, 12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text(r.name.toUpperCase(), style: const TextStyle(fontFamily: 'Oswald', fontWeight: FontWeight.w600, fontSize: 16))),
                          Text('${r.exercises.length} ex', style: const TextStyle(color: gold, fontFamily: 'JBMono', fontSize: 12, fontWeight: FontWeight.w700)),
                          IconButton(onPressed: () => _delete(r), icon: const Icon(Icons.delete_outline, color: dim, size: 20)),
                        ]),
                        for (final e in r.exercises) Padding(padding: const EdgeInsets.only(top: 2, right: 10), child: Text(e.name, style: const TextStyle(color: dim, fontSize: 12))),
                      ]),
                    ),
                  ),
                ),
            ]),
    );
  }
}
