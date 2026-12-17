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
  StreakPill({super.key, required this.weeks, required this.onTap});
  final int weeks;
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
          Text('$weeks ${weeks == 1 ? 'week' : 'weeks'}', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: txt)),
        ]),
      ),
    ));
  }
}

/// What the + opens: every way to start something.
Future<void> showAddSheet(
  BuildContext context, {
  required UserData data,
  required VoidCallback onBuild,
  required VoidCallback onCoach,
  required VoidCallback onRoutines,
  required VoidCallback onTemplates,
  required VoidCallback onCardio,
  required VoidCallback onAssistant,
  required VoidCallback onRest,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: bg,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
    builder: (ctx) => AddSheet(
      data: data,
      onBuild: onBuild,
      onCoach: onCoach,
      onRoutines: onRoutines,
      onTemplates: onTemplates,
      onCardio: onCardio,
      onAssistant: onAssistant,
      onRest: onRest,
    ),
  );
}

class AddSheet extends StatelessWidget {
  AddSheet({super.key, required this.data, required this.onBuild, required this.onCoach, required this.onRoutines, required this.onTemplates, required this.onCardio, required this.onAssistant, required this.onRest});
  final UserData data;
  final VoidCallback onBuild, onCoach, onRoutines, onTemplates, onCardio, onAssistant, onRest;

  @override
  Widget build(BuildContext context) {
    final open = data.active != null && data.active!.exercises.isNotEmpty;
    final n = data.routines.length;
    final rest = data.restSeconds;
    void pick(VoidCallback act) {
      Navigator.of(context).pop();
      act();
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
    Widget pair(Widget a, Widget b) => Padding(padding: EdgeInsets.only(top: 10), child: Row(children: [a, SizedBox(width: 10), b]));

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
          pair(tile(Icons.auto_awesome, 'Coach plan', 'Tell it how you feel', onCoach), tile(Icons.grid_view_rounded, 'My routines', '$n saved', onRoutines)),
          pair(tile(Icons.event_note_outlined, 'Templates', 'Ready-made splits', onTemplates), tile(Icons.directions_run_rounded, 'Cardio', 'Run, walk, cycle', onCardio)),
          pair(tile(Icons.chat_bubble_outline_rounded, 'Assistant', 'Ask or tell it your sets', onAssistant), tile(Icons.timer_outlined, 'Rest timer', '${rest ~/ 60}:${(rest % 60).toString().padLeft(2, '0')}', onRest)),
        ]),
      ),
    );
  }
}
