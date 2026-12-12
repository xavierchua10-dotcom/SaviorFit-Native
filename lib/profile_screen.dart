import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'export.dart';
import 'achievements.dart';
import 'login_screen.dart';
import 'package:url_launcher/url_launcher.dart';
import 'models.dart';
import 'pro.dart';
import 'tour.dart';
import 'repo.dart';
import 'rest_timer.dart';
import 'push.dart';
import 'routines_screen.dart';
import 'settings_extra.dart';
import 'theme.dart';
import 'widgets.dart';

/// Profile tab = the web app's Settings page, in the same order and wording.
class ProfileScreen extends StatefulWidget {
  ProfileScreen({super.key, required this.data, required this.uid, required this.onData, required this.onReload});
  final UserData data;
  final String uid;
  final void Function(UserData) onData;
  final VoidCallback onReload;
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool busy = false;
  UserData get data => widget.data;

  Future<void> _openPlans() async {
    final r = await openPricing(context, data, widget.uid, widget.onData, () async => widget.onReload());
    if (r == 'signup' && mounted) _linkGuest();
  }

  Future<void> _linkGuest() async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => LoginScreen(linking: true)));
    if (ok == true) {
      await FirebaseAuth.instance.currentUser?.reload();
      widget.onReload();
    }
  }

  Future<void> _changePassword() async {
    final cur = TextEditingController(), nw = TextEditingController();
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: Text('Change password'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: cur, obscureText: true, decoration: InputDecoration(hintText: 'Current password')),
          SizedBox(height: 8),
          TextField(controller: nw, obscureText: true, decoration: InputDecoration(hintText: 'New password (6+ characters)')),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Cancel')), TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Change'))],
      ),
    );
    if (go != true) return;
    try {
      final u = FirebaseAuth.instance.currentUser!;
      await u.reauthenticateWithCredential(EmailAuthProvider.credential(email: u.email!, password: cur.text));
      await u.updatePassword(nw.text);
      _toast('Password changed.');
    } catch (e) {
      _toast(authMsg(e));
    }
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _save(String key, dynamic value, UserData next) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await Repo(widget.uid).setSetting(key, value);
      widget.onData(next);
    } catch (_) {
      _toast('Could not save. Check your internet.');
    }
    if (mounted) setState(() => busy = false);
  }

  bool _on(String k, {bool def = true}) {
    final v = data.rawSettings[k];
    return v is bool ? v : def;
  }

  Widget _onOff(String key, {bool def = true}) => Seg(options: ['ON', 'OFF'], selected: _on(key, def: def) ? 0 : 1, onChanged: (i) => _save(key, i == 0, data.copyWith(settingsPatch: {key: i == 0})));

  bool _dangerOpen = false;
  bool _pushBusy = false;

  Future<void> _togglePush(bool on) async {
    if (_pushBusy) return;
    if (data.isGuest) {
      _toast('Create an account first. Notifications need somewhere to save this phone.');
      return;
    }
    setState(() => _pushBusy = true);
    final err = on ? await Push.enable(widget.uid) : await Push.disable(widget.uid);
    if (err != null) {
      _toast(err);
    } else {
      widget.onData(data.copyWith(docPatch: {'fcmToken': on ? 'on' : null, 'fcmTokenUpdatedAt': on ? DateTime.now().millisecondsSinceEpoch : 0}));
      _toast(on ? 'Notifications enabled' : 'Notifications off');
    }
    if (mounted) setState(() => _pushBusy = false);
  }

  Future<void> _pickRest() async {
    final v = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.all(18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('REST TIMER DURATION', style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w600)),
            SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final s in [30, 45, 60, 75, 90, 120, 150, 180, 240, 300])
                ActionChip(
                  backgroundColor: panel2,
                  side: BorderSide(color: s == data.restSeconds ? gold : line),
                  label: Text(fmtMMSS(s), style: TextStyle(fontFamily: 'JBMono', fontWeight: FontWeight.w700)),
                  onPressed: () => Navigator.pop(ctx, s),
                ),
            ]),
          ]),
        ),
      ),
    );
    if (v != null) await _save('restTimerDefaultSeconds', v, data.copyWith(restSeconds: v));
  }

  Future<void> _deleteRoutine(Routine r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: Text('Delete routine?'),
        content: Text('"${r.name}" will be removed. Your past workouts stay.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Keep')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final l = await Repo(widget.uid).deleteRoutine(r.id);
      widget.onData(data.copyWith(routines: parseRoutines(l)));
    } catch (_) {
      _toast('Could not delete. Check your internet.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isPro = data.isPro;
    final done = data.done.length;
    return ListView(padding: EdgeInsets.fromLTRB(16, 16, 16, 130), children: [
      SectionTitle('Account', top: 0),
      SettingsGroup(rows: [
        if (data.isGuest)
          SettingsRow(label: 'Guest mode', sub: 'Sign up free to sync and keep your workouts', trailing: SrAction('Sign up', onTap: _linkGuest))
        else
          SettingsRow(label: data.email.isEmpty ? 'Signed in' : data.email, sub: 'Synced to your account', trailing: SrAction('Log out', onTap: () => FirebaseAuth.instance.signOut())),
        if (data.isGuest) SettingsRow(label: 'Leave guest mode', sub: 'Log out of this guest session', trailing: SrAction('Log out', onTap: () => FirebaseAuth.instance.signOut())),
        if (!data.isGuest && (FirebaseAuth.instance.currentUser?.providerData.any((p) => p.providerId == 'password') ?? false))
          SettingsRow(label: 'Change password', sub: 'Needs your current password', trailing: SrAction('Change', onTap: _changePassword)),
      ]),
      SectionTitle('Plan', top: 4),
      SettingsGroup(rows: [
        SettingsRow(
          label: isPro ? 'Pro' : 'Basic',
          sub: data.planLabel == 'Basic' ? 'Free trial, monthly and yearly plans' : data.planLabel,
          trailing: SrAction(isPro ? (data.paidActive ? 'Manage' : 'Details') : 'Upgrade', onTap: _openPlans),
        ),
      ]),
      SectionTitle('Preferences', top: 4),
      SettingsGroup(rows: [
        SettingsRow(
          label: 'Units',
          sub: 'Applies to new and existing entries',
          trailing: Seg(options: ['KG', 'LB'], selected: data.unit == 'lb' ? 1 : 0, onChanged: (i) => _save('unit', i == 1 ? 'lb' : 'kg', data.copyWith(unit: i == 1 ? 'lb' : 'kg'))),
        ),
        SettingsRow(
          label: 'Rest timer start',
          sub: 'Auto starts the moment you log a set',
          trailing: Seg(options: ['Manual', 'Auto'], selected: data.restAuto ? 1 : 0, onChanged: (i) => _save('restTimerAutoStart', i == 1, data.copyWith(restAuto: i == 1))),
        ),
        SettingsRow(label: 'Rest timer duration', sub: 'Starting time each time you open the rest timer', trailing: SrAction(fmtMMSS(data.restSeconds), onTap: _pickRest)),
        SettingsRow(
          label: 'Rest timer sound',
          sub: 'Chime when rest ends',
          trailing: Seg(options: ['ON', 'OFF'], selected: data.restSound ? 0 : 1, onChanged: (i) => _save('restTimerSound', i == 0, data.copyWith(restSound: i == 0))),
        ),
        SettingsRow(
          label: 'Rest timer vibrate',
          sub: 'Vibration pulse when rest ends',
          trailing: Seg(options: ['ON', 'OFF'], selected: data.restVibrate ? 0 : 1, onChanged: (i) => _save('restTimerVibrate', i == 0, data.copyWith(restVibrate: i == 0))),
        ),
        SettingsRow(
          label: 'Haptic feedback',
          sub: 'Short vibration when you log a set, hit a PR, finish a session',
          trailing: Seg(options: ['ON', 'OFF'], selected: data.haptic ? 0 : 1, onChanged: (i) => _save('hapticFeedback', i == 0, data.copyWith(haptic: i == 0))),
        ),
        SettingsRow(label: 'Set flash effect', sub: 'Pulses the sets counter when you log a set', trailing: _onOff('setFlashEffect')),
        SettingsRow(label: 'Quick add', sub: 'Skip the “Add exercise?” and “Add a set?” pop-ups. Deleting and finishing still ask first.', trailing: _onOff('quickAdd', def: false)),
        SettingsRow(
          label: 'Assistant tone',
          sub: 'Roast: the Log Assistant teases you (never your body). Friendly: plain and polite.',
          trailing: Seg(options: ['ROAST', 'FRIENDLY'], selected: data.rawSettings['assistantTone'] == 'friendly' ? 1 : 0, onChanged: (i) => _save('assistantTone', i == 1 ? 'friendly' : 'roast', data.copyWith(settingsPatch: {'assistantTone': i == 1 ? 'friendly' : 'roast'}))),
        ),
        SettingsRow(label: 'Pre-fill sets', sub: 'Weight and reps boxes start with last time’s numbers. Tap to change.', trailing: _onOff('prefillSets')),
        SettingsRow(label: 'Session summary', sub: 'When you finish a session, see how each exercise did compared with last time.', trailing: _onOff('sessionSummary')),
      ]),
      SectionTitle('Notifications', top: 4),
      SettingsGroup(rows: [
        SettingsRow(
          label: 'Notifications',
          sub: data.isGuest ? 'Create an account to turn this on' : 'A ping when your rest timer ends, even with the app closed',
          trailing: Seg(options: ['ON', 'OFF'], selected: (data.rawDoc['fcmToken'] is String && '${data.rawDoc['fcmToken']}'.isNotEmpty) ? 0 : 1, onChanged: (i) => _togglePush(i == 0)),
        ),
        if (!data.isGuest) ...[
          SettingsRow(label: 'Weekly summary', sub: 'Sunday evening: your sessions, volume and PRs for the week', trailing: _onOff('notifWeekly')),
          SettingsRow(label: 'Plan & trial reminders', sub: 'A heads-up shortly before your trial or plan ends', trailing: _onOff('notifPlan')),
        ],
      ]),
      SectionTitle('Appearance', top: 4),
      SettingsGroup(rows: [
        SettingsRow(
          label: 'Dark / Light mode',
          sub: 'Dark is the default · this phone only',
          trailing: ValueListenableBuilder<String>(
            valueListenable: ThemeCtl.mode,
            builder: (context, m, _) => Seg(options: ['Dark', 'Light', 'Auto'], selected: m == 'light' ? 1 : (m == 'auto' ? 2 : 0), onChanged: (i) => ThemeCtl.set(i == 1 ? 'light' : (i == 2 ? 'auto' : 'dark'))),
          ),
        ),
      ]),
      SectionTitle('Routines', top: 4),
      SettingsGroup(rows: [
        if (data.routines.isEmpty) SettingsRow(label: 'No saved routines yet', sub: 'Start a workout, then tap "Save as Routine".'),
        for (final r in data.routines)
          SettingsRow(label: r.name, sub: '${r.exercises.length} exercise${r.exercises.length == 1 ? '' : 's'}', trailing: SrAction('Delete', danger: true, onTap: () => _deleteRoutine(r))),
      ]),
      SectionTitle('Your data', top: 4),
      SettingsGroup(rows: [
        SettingsRow(label: 'Badges and trophies', sub: 'Workouts, streaks, records and more', trailing: SrAction('View', onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AchievementsScreen(data: data))))),
        SettingsRow(label: '$done finished session${done == 1 ? '' : 's'}', sub: 'Everything is stored in your account', trailing: SrAction('Refresh', onTap: widget.onReload)),
        SettingsRow(label: 'Backup & restore', sub: 'Export a backup file, or add back workouts from one', trailing: SrAction('Open', onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => BackupScreen(data: data, uid: widget.uid, onReload: widget.onReload))))),
        SettingsRow(
          label: 'Export workouts',
          sub: 'A spreadsheet (CSV) of every finished workout',
          trailing: SrAction('Export', onTap: () async {
            final ok = await exportCsv(data);
            if (!ok) _toast('No finished workouts to export yet.');
          }),
        ),
      ]),
      SectionTitle('Support', top: 4),
      SettingsGroup(rows: [
        SettingsRow(label: 'Guided tour', sub: 'A quick walkthrough of the app’s main features', trailing: SrAction('Start', onTap: () => showTour(context))),
        SettingsRow(label: 'Setup wizard', sub: 'Bodyweight, goal, experience and days per week', trailing: SrAction('Replay', onTap: () => Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => SetupWizard(data: data, uid: widget.uid, onData: widget.onData, onReload: widget.onReload))))),
        SettingsRow(label: 'Help & FAQ', sub: 'Exercise how-tos and app answers', trailing: SrAction('Open', onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => HelpScreen())))),
        SettingsRow(label: 'Rate SaviorFit Logger', sub: data.rawSettings['appRating'] is num ? 'You rated ${(data.rawSettings['appRating'] as num).toInt()} star${data.rawSettings['appRating'] == 1 ? '' : 's'}. Tap to update.' : 'Tap the stars to rate us', trailing: SrAction('Rate', onTap: () => showRatingSheet(context, data, widget.uid, widget.onData))),
        SettingsRow(label: 'Share App', sub: 'Know someone who’d like this? Send them the link', trailing: SrAction('Share', onTap: shareApp)),
        SettingsRow(label: 'Instagram', sub: '@saviorfitlogger.app', trailing: SrAction('Open', onTap: () => launchUrl(Uri.parse('https://instagram.com/saviorfitlogger.app'), mode: LaunchMode.externalApplication))),
        SettingsRow(label: 'Email', sub: 'saviorfitlogger1234@gmail.com', trailing: SrAction('Email', onTap: () => launchUrl(Uri.parse('mailto:saviorfitlogger1234@gmail.com'), mode: LaunchMode.externalApplication))),
        SettingsRow(label: 'Terms of Service', trailing: SrAction('View', onTap: () => launchUrl(Uri.parse('https://saviorfitlogger.com/terms.html'), mode: LaunchMode.externalApplication))),
        SettingsRow(label: 'Privacy Policy', trailing: SrAction('View', onTap: () => launchUrl(Uri.parse('https://saviorfitlogger.com/privacy.html'), mode: LaunchMode.externalApplication))),
      ]),
      GestureDetector(
        onTap: () => setState(() => _dangerOpen = !_dangerOpen),
        child: Padding(
          padding: EdgeInsets.only(top: 4, bottom: 10),
          child: Row(children: [
            Text('DANGER ZONE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.4, color: Color(0xFFC1443C))),
            SizedBox(width: 6),
            Icon(_dangerOpen ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down, size: 18, color: Color(0xFFC1443C)),
          ]),
        ),
      ),
      if (_dangerOpen) SettingsGroup(rows: [
        SettingsRow(label: 'Erase all data', sub: 'Erases every workout and routine in this account', trailing: SrAction('Erase', danger: true, onTap: () => eraseAllData(context, widget.uid, widget.onReload))),
        if (!data.isGuest) SettingsRow(label: 'Delete account', sub: 'Permanently erases this account and its log', trailing: SrAction('Delete', danger: true, onTap: () => deleteAccountFlow(context, widget.uid))),
      ]),
      Padding(padding: EdgeInsets.only(top: 18), child: Center(child: Text('SaviorFit Logger · Native test\nMade by Savior · beatboxer & indie developer from Malaysia', textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: faint, height: 1.5)))),
    ]);
  }
}
