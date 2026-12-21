import 'package:flutter/material.dart';

import 'models.dart';
import 'theme.dart';
import 'widgets.dart';

/// The big round + in the middle of the tab bar.
class AddButton extends StatelessWidget {
  AddButton({super.key, required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Add',
      child: PressFx(child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(shape: BoxShape.circle, color: gold),
          child: Icon(Icons.add, size: 32, color: ink),
        ),
      )),
    );
  }
}

/// Weeks in a row with a workout, top right.
class StreakPill extends StatelessWidget {
  StreakPill({super.key, required this.weeks, required this.onTap, this.compact = false});
  final int weeks;
  final bool compact;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return PressFx(child: GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(99), border: Border.all(color: line)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.local_fire_department, size: 17, color: weeks > 0 ? gold : faint),
          SizedBox(width: 6),
          Text(compact ? '$weeks' : '$weeks ${weeks == 1 ? 'week' : 'weeks'}', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: txt)),
        ]),
      ),
    ));
  }
}

/// What the + opens: an empty workout, your routines, templates and cardio.
Future<void> showAddSheet(
  BuildContext context, {
  required UserData data,
  required VoidCallback onBuild,
  required void Function(Routine) onRoutine,
  required VoidCallback onRoutines,
  required VoidCallback onTemplates,
  required VoidCallback onCardio,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: bg,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
    builder: (ctx) => AddSheet(data: data, onBuild: onBuild, onRoutine: onRoutine, onRoutines: onRoutines, onTemplates: onTemplates, onCardio: onCardio),
  );
}

class AddSheet extends StatelessWidget {
  AddSheet({super.key, required this.data, required this.onBuild, required this.onRoutine, required this.onRoutines, required this.onTemplates, required this.onCardio});
  final UserData data;
  final VoidCallback onBuild, onRoutines, onTemplates, onCardio;
  final void Function(Routine) onRoutine;

  @override
  Widget build(BuildContext context) {
    final open = data.active != null && data.active!.exercises.isNotEmpty;
    void pick(VoidCallback act) {
      Navigator.of(context).pop();
      act();
    }

    // Routines you have not done today first, then the longest break first (same order as before on Log).
    DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);
    final today = day(DateTime.now());
    final last = <String, DateTime>{};
    for (final s in data.done) {
      final k = s.title.toLowerCase().trim();
      if (s.when != null && (last[k] == null || s.when!.isAfter(last[k]!))) last[k] = s.when!;
    }
    int gapOf(Routine r) {
      final t = last[r.name.toLowerCase().trim()];
      return t == null ? 999 : today.difference(day(t)).inDays;
    }

    final routines = [...data.routines]..sort((a, b) {
        final fa = gapOf(a) == 0, fb = gapOf(b) == 0;
        if (fa != fb) return fa ? 1 : -1;
        return gapOf(b).compareTo(gapOf(a));
      });

    Widget routineTile(Routine r, bool first) {
      final g = gapOf(r);
      final n = r.exercises.length;
      return Expanded(
        child: PressFx(child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: open ? null : () => pick(() => onRoutine(r)),
          child: Container(
            padding: EdgeInsets.all(14),
            decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(20), border: Border.all(color: first ? gold : line)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: txt)),
              SizedBox(height: 3),
              Text('$n exercise${n == 1 ? '' : 's'} · ${g >= 999 ? 'new' : (g == 0 ? 'today' : '${g}d ago')}', style: TextStyle(fontSize: 12, color: dim)),
            ]),
          ),
        )),
      );
    }

    Widget tile(IconData icon, String title, String sub, VoidCallback act) => Expanded(
          child: PressFx(child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => pick(act),
            child: Container(
              padding: EdgeInsets.all(14),
              decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(22), border: Border.all(color: line)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(width: 40, height: 40, decoration: BoxDecoration(color: gold.withOpacity(.14), borderRadius: BorderRadius.circular(14)), child: Icon(icon, size: 20, color: gold)),
                SizedBox(height: 8),
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Oswald', fontSize: 16, fontWeight: FontWeight.w600, color: txt)),
                SizedBox(height: 2),
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: dim)),
              ]),
            ),
          )),
        );

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: line, borderRadius: BorderRadius.circular(2)))),
          Row(children: [
            Expanded(child: Text('ADD', style: TextStyle(fontFamily: 'Oswald', fontSize: 20, fontWeight: FontWeight.w700, color: txt))),
            IconButton(onPressed: () => Navigator.of(context).pop(), tooltip: 'Close', icon: Icon(Icons.close, color: dim)),
          ]),
          PressFx(child: GestureDetector(
            onTap: () => pick(onBuild),
            child: Container(
              height: 54,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(18)),
              child: Text(open ? 'BACK TO YOUR WORKOUT' : '+  EMPTY WORKOUT', style: TextStyle(fontFamily: 'Oswald', fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 1.5, color: ink)),
            ),
          )),
          if (routines.isNotEmpty) ...[
            Padding(
              padding: EdgeInsets.fromLTRB(2, 18, 2, 10),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                Text('YOUR ROUTINES', style: TextStyle(fontFamily: 'Oswald', fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: 1.8, color: txt)),
                if (routines.length > 2) PressFx(child: GestureDetector(onTap: () => pick(onRoutines), child: Text('See all (${routines.length})', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: gold)))),
              ]),
            ),
            Row(children: [
              for (int i = 0; i < routines.take(2).length; i++) ...[
                if (i > 0) SizedBox(width: 10),
                routineTile(routines[i], i == 0),
              ],
              if (routines.length == 1) ...[SizedBox(width: 10), Expanded(child: SizedBox())],
            ]),
          ],
          Padding(
            padding: EdgeInsets.only(top: 14),
            child: Row(children: [
              tile(Icons.event_note_outlined, 'Templates', 'Ready-made splits', onTemplates),
              SizedBox(width: 10),
              tile(Icons.directions_run_rounded, 'Cardio', 'Run, walk, cycle', onCardio),
            ]),
          ),
        ]),
      ),
    );
  }
}
