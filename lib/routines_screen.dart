import 'package:flutter/material.dart';
import 'widgets.dart';

import 'models.dart';
import 'theme.dart';

/// Lists saved routines. Tap one to start it (pops with the routine). Trash deletes it after a confirm.
class RoutinesScreen extends StatefulWidget {
  RoutinesScreen({super.key, required this.routines, required this.onDelete});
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
        title: Text('Delete routine?'),
        content: Text('"${r.name}" will be removed. Your past workouts stay.'),
        actions: [
          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Keep'))),
          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Delete'))),
        ],
      ),
    );
    if (ok != true) return;
    if (await widget.onDelete(r) && mounted) setState(() => list.removeWhere((x) => x.id == r.id));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(backgroundColor: bg, elevation: 0, title: Text('MY ROUTINES', style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: .5))),
      body: list.isEmpty
          ? Center(child: Padding(padding: EdgeInsets.all(30), child: Text('No routines yet.\nStart a workout, add exercises, then tap ⋮ and "Save as routine".', textAlign: TextAlign.center, style: TextStyle(color: dim, height: 1.4))))
          : ListView(padding: EdgeInsets.fromLTRB(14, 4, 14, 40), children: [
              for (final r in list)
                Container(
                  margin: EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(22)),
                  child: PressFx(child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => Navigator.of(context).pop(r),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(14, 10, 4, 12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text(r.name.toUpperCase(), style: TextStyle(fontFamily: 'Oswald', fontWeight: FontWeight.w600, fontSize: 16))),
                          Text('${r.exercises.length} ex', style: TextStyle(color: gold, fontFamily: 'JBMono', fontSize: 12, fontWeight: FontWeight.w700)),
                          PressFx(child: IconButton(onPressed: () => _delete(r), icon: Icon(Icons.delete_outline, color: dim, size: 20))),
                        ]),
                        for (final e in r.exercises) Padding(padding: EdgeInsets.only(top: 2, right: 10), child: Text(e.name, style: TextStyle(color: dim, fontSize: 12))),
                      ]),
                    ),
                  )),
                ),
            ]),
    );
  }
}
