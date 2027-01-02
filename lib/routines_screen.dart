import 'package:flutter/material.dart';
import 'widgets.dart';
import 'body_stage.dart';
import 'hero_tile.dart';

import 'free_limit.dart';
import 'models.dart';
import 'pro.dart';
import 'theme.dart';

/// Lists saved routines. Tap one to start it (pops with the routine). Trash deletes it after a confirm.
class RoutinesScreen extends StatefulWidget {
  RoutinesScreen({super.key, required this.routines, required this.onDelete, this.canStart = true, this.onPro});
  final List<Routine> routines;
  final Future<bool> Function(Routine r) onDelete;
  final bool canStart;
  final Future<void> Function()? onPro;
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
      appBar: AppBar(title: Text('My routines')),
      body: list.isEmpty
          ? SingleChildScrollView(child: EmptyPage(icon: Icons.format_list_bulleted_rounded, title: 'No routines yet', text: 'Start a workout, add exercises, then tap \u201cSave as routine\u201d.'))
          : ListView(padding: EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
              for (final r in list)
                ListRow(
                  pic: r.exercises.isEmpty ? null : r.exercises.first.name,
                  title: calm(r.name),
                  sub: '${r.exercises.length} exercise${r.exercises.length == 1 ? '' : 's'}${muscleWords([for (final e in r.exercises) e.muscle]).isEmpty ? '' : ', ${muscleWords([for (final e in r.exercises) e.muscle]).toLowerCase()}'}',
                  onTap: () => _open(r),
                  trailing: IconButton(onPressed: () => _delete(r), tooltip: 'Delete routine', icon: Icon(Icons.delete_outline_rounded, color: dim, size: 23)),
                ),
              if (widget.onPro != null && latestData?.isPro != true)
                Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Row(children: [
                    Expanded(child: Text(list.length > freeRoutines ? '${list.length} saved, free plan has $freeRoutines' : '${list.length} of $freeRoutines free routines', style: TextStyle(fontSize: 15, color: dim))),
                    PressFx(child: TextButton(
                      onPressed: () async {
                        await widget.onPro!();
                        if (mounted) setState(() {});
                      },
                      child: Text('Get unlimited', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: goldTxt)),
                    )),
                  ]),
                ),
            ]),
    );
  }

  Future<void> _open(Routine r) async {
    final go = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (ctx) => Scaffold(
        appBar: AppBar(title: Text(calm(r.name))),
        body: Column(children: [
          Expanded(
            child: ListView(padding: EdgeInsets.fromLTRB(16, 0, 16, 20), children: [
              SizedBox(height: 250, child: BodyStage(id: r.id, look: lookOf([for (final e in r.exercises) if (!e.cardio) (e.muscle, 3)]), fill: .92)),
              SizedBox(height: 12),
              for (final e in r.exercises) ListRow(pic: e.name, title: e.name, sub: e.cardio ? 'Cardio' : e.muscle),
            ]),
          ),
          if (widget.canStart) SafeArea(top: false, child: Padding(padding: EdgeInsets.fromLTRB(16, 10, 16, 14), child: SizedBox(width: double.infinity, child: TileBtn('Start ${calm(r.name)}', onTap: () => Navigator.pop(ctx, true))))),
        ]),
      ),
    ));
    if (go == true && mounted) Navigator.of(context).pop(r);
  }
}
