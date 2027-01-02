import 'package:flutter/material.dart';

import 'login_screen.dart';
import 'models.dart';
import 'pro.dart';
import 'theme.dart';
import 'widgets.dart';

/// Free plan: this many saved routines. Pro has no limit. Only SAVING a new one is stopped: routines that are
/// already there always stay and can always be started, whatever the plan.
const freeRoutines = 5;

/// The newest data the app has (kept by the shell). Pages that were opened earlier can hold an old copy.
UserData? latestData;

bool routinesFull(UserData d) => !d.isPro && d.routines.length >= freeRoutines;

/// The message when a free user saves one too many. Returns 'pro', 'manage' or null.
Future<String?> showRoutinesFull(BuildContext context, int count) => showModalBottomSheet<String>(
      context: context,
      backgroundColor: panel,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 14),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('You have $count saved routines', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, height: 1.2, color: txt)),
            const SizedBox(height: 8),
            Text(count > freeRoutines ? 'The free plan saves up to $freeRoutines. Yours all stay. Pro gives you as many as you want.' : 'That’s the most on the free plan. Pro gives you as many as you want.', style: TextStyle(fontSize: 16, height: 1.45, color: dim)),
            const SizedBox(height: 18),
            TileBtn('Get unlimited routines', onTap: () => Navigator.pop(ctx, 'pro')),
            const SizedBox(height: 9),
            TileBtn('Delete an old one', card: true, onTap: () => Navigator.pop(ctx, 'manage')),
          ]),
        ),
      ),
    );

/// Opens the Pro page, and the sign-up page after it when a guest asks for that.
Future<void> openProPage(BuildContext context, UserData data, String uid, void Function(UserData) onData, Future<void> Function() onReload) async {
  final r = await openPricing(context, data, uid, onData, onReload);
  if (r == 'signup' && context.mounted) {
    await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => LoginScreen(linking: true)));
    await onReload();
  }
}
