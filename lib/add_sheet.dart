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
          width: 52,
          height: 52,
          decoration: raisedDeco(18),
          child: Icon(Icons.add_rounded, size: 29, color: txt),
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
        padding: EdgeInsets.symmetric(horizontal: 6, vertical: 11),
        color: Colors.transparent,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.local_fire_department, size: 20, color: weeks > 0 ? gold : faint),
          SizedBox(width: 6),
          Text(compact ? '$weeks' : '$weeks ${weeks == 1 ? 'week' : 'weeks'}', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: txt)),
        ]),
      ),
    ));
  }
}

/// What the + opens: an empty workout, your routines, templates, cardio and your gyms.
Future<void> showAddSheet(
  BuildContext context, {
  required UserData data,
  required VoidCallback onBuild,
  required VoidCallback onRoutines,
  required VoidCallback onTemplates,
  required VoidCallback onCardio,
  VoidCallback? onGyms,
}) {
  final open = data.active?.exercises.isNotEmpty ?? false;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: panel,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (ctx) {
      Widget row(IconData icon, String title, VoidCallback act, {bool last = false}) => SheetRow(icon: icon, title: title, last: last, onTap: () {
            Navigator.of(ctx).pop();
            act();
          });
      return SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 22, 20, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Add a workout', style: disp(25)),
            SizedBox(height: 4),
            row(open ? Icons.fitness_center_rounded : Icons.add_rounded, open ? 'Back to your workout' : 'Empty workout', onBuild),
            if (!open) row(Icons.format_list_bulleted_rounded, 'My routines', onRoutines),
            if (!open) row(Icons.event_note_outlined, 'Templates', onTemplates),
            row(Icons.directions_run_rounded, 'Cardio', onCardio, last: onGyms == null),
            if (onGyms != null) row(Icons.place_outlined, 'My gyms', onGyms, last: true),
          ]),
        ),
      );
    },
  );
}
