import 'local_notif.dart';
import 'reminder.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'export.dart';
import 'achievements.dart';
import 'login_screen.dart';
import 'package:url_launcher/url_launcher.dart';
import 'models.dart';
import 'pro.dart';
import 'rest_day.dart';
import 'tour.dart';
import 'repo.dart';
import 'rest_timer.dart';
import 'brief.dart';
import 'log_screen.dart';
import 'season.dart';
import 'profile_extra.dart';
import 'profile_hero.dart';
import 'push.dart';
import 'settings_extra.dart';
import 'theme.dart';
import 'widgets.dart';

/// Profile tab = the web app's Settings page, in the same order and wording.
class ProfileScreen extends StatefulWidget {
  ProfileScreen({super.key, required this.data, required this.uid, required this.onData, required this.onReload, this.onPro, this.onBell});
  final VoidCallback? onPro;
  final VoidCallback? onBell;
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
      if (mounted) widget.onReload();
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
        actions: [PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Cancel'))), PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Change')))],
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

  Widget _onOff(String key, {bool def = true}) => Seg(options: ['On', 'Off'], selected: _on(key, def: def) ? 0 : 1, onChanged: (i) => _save(key, i == 0, data.copyWith(settingsPatch: {key: i == 0})));

  Future<void> _pickReminder() async {
    final auto = await showDialog<bool>(
      context: context,
      builder: (ctx) => SimpleDialog(
        backgroundColor: panel,
        title: Text('Reminder time'),
        children: [
          SimpleDialogOption(onPressed: () => Navigator.pop(ctx, true), child: Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('Auto (from your gym times)'))),
          SimpleDialogOption(onPressed: () => Navigator.pop(ctx, false), child: Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('Pick a time'))),
        ],
      ),
    );
    if (auto == null || !mounted) return;
    int? at;
    if (!auto) {
      final m = Reminder.minutes(data);
      final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60));
      if (t == null || !mounted) return;
      at = t.hour * 60 + t.minute;
    }
    await _save('workoutReminderAt', at, data.copyWith(settingsPatch: {'workoutReminderAt': at}));
  }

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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.all(18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Rest timer duration', style: TextStyle(fontFamily: 'Figtree', fontSize: 18, fontWeight: FontWeight.w600)),
            SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final s in [30, 45, 60, 75, 90, 120, 150, 180, 240, 300])
                ActionChip(
                  backgroundColor: panel2,
                  side: BorderSide(color: s == data.restSeconds ? gold : line),
                  label: Text(fmtMMSS(s), style: TextStyle(fontFamily: 'Figtree', fontWeight: FontWeight.w700)),
                  onPressed: () => Navigator.pop(ctx, s),
                ),
            ]),
          ]),
        ),
      ),
    );
    if (v != null) await _save('restTimerDefaultSeconds', v, data.copyWith(restSeconds: v));
  }

  Future<void> _pickCardColor() async {
    final cur = (data.rawSettings['cardColor'] ?? 'gold').toString();
    final v = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.all(18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Card colour', style: TextStyle(fontFamily: 'Figtree', fontSize: 18, fontWeight: FontWeight.w600)),
            SizedBox(height: 4),
            Text('The colour at the top of each exercise card', style: TextStyle(color: dim, fontSize: 13)),
            SizedBox(height: 14),
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (final e in cardColorOptions.entries)
                PressFx(child: GestureDetector(
                  onTap: () => Navigator.pop(ctx, e.key),
                  child: Container(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(20), border: Border.all(color: e.key == cur ? gold : line, width: e.key == cur ? 1.6 : 1)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(width: 14, height: 14, decoration: BoxDecoration(shape: BoxShape.circle, color: e.value == null ? null : Color(e.value!), border: Border.all(color: faint))),
                      SizedBox(width: 8),
                      Text(e.key[0].toUpperCase() + e.key.substring(1), style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                    ]),
                  ),
                )),
            ]),
          ]),
        ),
      ),
    );
    if (v != null) await _save('cardColor', v, data.copyWith(settingsPatch: {'cardColor': v}));
  }

  Future<void> _deleteRoutine(Routine r) async {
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
    try {
      final l = await Repo(widget.uid).deleteRoutine(r.id);
      widget.onData(data.copyWith(routines: parseRoutines(l)));
    } catch (_) {
      _toast('Could not delete. Check your internet.');
    }
  }

  // ---------- Profile hub (hero, how you train, achievements, rest day, settings) ----------
  bool _settingsOpen = false;
  String? _sub;

  @override
  void initState() {
    super.initState();
    TourCtl.settings = (open, sub) {
      if (mounted) setState(() {
        _settingsOpen = open;
        _sub = sub;
      });
    };
  }

  @override
  void dispose() {
    Future.microtask(() => fullPage.value = false);
    super.dispose();
  }

  static const _pages = <String, List<String>>{
    'account': ['Account', 'Email, profile icon, password'],
    'plan': ['Plan', ''],
    'work': ['Workout', 'Units, goal, rest timer, logging'],
    'feel': ['Feedback and alerts', 'Haptics, notifications, reminders'],
    'look': ['Appearance', 'Dark or light, card colour'],
    'rout': ['Routines and brief', 'Saved routines, change history'],
    'data': ['Your data', 'Backup, export, danger zone'],
    'help': ['Help and about', 'Tour, rate, share, terms'],
  };
  static const _pageIcons = <String, IconData>{
    'account': Icons.person_outline,
    'plan': Icons.star_border_rounded,
    'work': Icons.fitness_center,
    'feel': Icons.notifications_none_rounded,
    'look': Icons.palette_outlined,
    'rout': Icons.list_alt_rounded,
    'data': Icons.storage_rounded,
    'help': Icons.help_outline_rounded,
  };

  Widget _trainMix() {
    final m = trainMix(data);
    if (m == null) return SizedBox.shrink();
    const names = {'s': 'Strength', 'm': 'Size', 'e': 'Endurance'};
    final keys = ['s', 'm', 'e'].where((k) => m.c[k]! > 0).toList()..sort((a, b) => m.c[b]!.compareTo(m.c[a]!));
    final cols = [gold, blue, dim];
    return Container(
      margin: EdgeInsets.only(top: 10),
      padding: EdgeInsets.all(16),
      decoration: cardDeco(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('How you train', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: txt))),
          Text('Last 4 weeks', style: TextStyle(fontSize: 13.5, color: dim)),
        ]),
        SizedBox(height: 13),
        SizedBox(
          height: 10,
          child: Row(children: [
            for (int i = 0; i < keys.length; i++) ...[
              if (i > 0) SizedBox(width: 3),
              Expanded(flex: m.c[keys[i]]!, child: Container(decoration: BoxDecoration(color: cols[i], borderRadius: BorderRadius.circular(5)))),
            ],
          ]),
        ),
        SizedBox(height: 11),
        Wrap(spacing: 16, runSpacing: 4, children: [
          for (int i = 0; i < keys.length; i++)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 9, height: 9, decoration: BoxDecoration(color: cols[i], shape: BoxShape.circle)),
              SizedBox(width: 7),
              Text('${names[keys[i]]} ${(100 * m.c[keys[i]]! / m.total).round()}%', style: TextStyle(fontSize: 14, color: txt)),
            ]),
        ]),
      ]),
    );
  }

  /// A small square tile that opens a page.
  Widget _box(IconData icon, String title, String sub, VoidCallback onTap, {Key? key}) => Expanded(
        child: KeyedSubtree(
          key: key,
          child: PressFx(child: GestureDetector(
            onTap: onTap,
            child: Container(
              padding: EdgeInsets.all(16),
              decoration: cardDeco(),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(icon, size: 24, color: goldTxt),
                SizedBox(height: 8),
                FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(title, maxLines: 1, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: txt))),
                FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(sub, maxLines: 1, style: TextStyle(fontSize: 13.5, color: dim))),
              ]),
            ),
          )),
        ),
      );

  Widget _hubRow(IconData icon, String title, String sub, VoidCallback onTap, {Key? key, bool first = false, Color? color}) => KeyedSubtree(
        key: key,
        child: PressFx(child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            padding: EdgeInsets.symmetric(vertical: 13),
            decoration: BoxDecoration(border: first ? null : Border(top: BorderSide(color: line))),
            child: Row(children: [
              Icon(icon, color: color ?? dim, size: 24),
              SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: txt)),
                  if (sub.isNotEmpty) Padding(padding: EdgeInsets.only(top: 1), child: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, color: dim))),
                ]),
              ),
              Icon(Icons.chevron_right_rounded, color: dim, size: 24),
            ]),
          ),
        )),
      );

  Widget _hub() {
    final ach = achSummary(data);
    return ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, 100), children: rising([
      if (data.isGuest)
        Container(
          margin: EdgeInsets.only(bottom: 10),
          padding: EdgeInsets.fromLTRB(18, 16, 18, 18),
          decoration: cardDeco(),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Keep your workouts safe', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: txt)),
            SizedBox(height: 3),
            Text('Make a free account. Everything you logged comes with you.', style: TextStyle(fontSize: 15, height: 1.4, color: dim)),
            SizedBox(height: 14),
            TileBtn('Create account', onTap: _linkGuest),
          ]),
        ),
      ProfileHero(data: data, uid: widget.uid, onData: widget.onData),
      SizedBox(height: 10),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _box(Icons.emoji_events_outlined, 'Achievements', '${ach.$1} of ${ach.$2} medals', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AchievementsScreen(data: data))), key: TourCtl.key('achCard')),
        SizedBox(width: 10),
        _box(Icons.nightlight_outlined, 'Rest day', '10 mini games', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => RestDayScreen(data: data, uid: widget.uid, onData: widget.onData))), key: TourCtl.key('restDayCard')),
      ]),
      SizedBox(height: 10),
      BestLifts(data: data),
      _trainMix(),
      if (widget.onPro != null || data.isDev)
        Container(
          margin: EdgeInsets.only(top: 10),
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          decoration: cardDeco(),
          child: Column(children: [
            if (widget.onPro != null) _hubRow(Icons.star_outline_rounded, 'SaviorFit Pro', data.isPro ? data.planLabel : 'Free trial and plans', widget.onPro!, first: true, color: goldTxt),
            if (data.isDev) _hubRow(Icons.groups_outlined, 'Trainer', 'Your clients and invites', () => _toast('Trainer mode is not in the native app yet.'), first: widget.onPro == null),
          ]),
        ),
    ]));
  }

  Widget _settingsView() {
    final sub = _sub;
    final title = sub == null ? 'Settings' : _pages[sub]![0];
    return Column(children: [
      Padding(
        padding: EdgeInsets.fromLTRB(6, 8, 16, 4),
        child: Row(children: [
          IconButton(
            tooltip: 'Back',
            icon: Icon(Icons.arrow_back_rounded, color: txt),
            onPressed: () => setState(() {
              if (sub == null) _settingsOpen = false;
              _sub = null;
            }),
          ),
          Expanded(child: Text(title, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: txt))),
        ]),
      ),
      Expanded(
        child: ListView(key: ValueKey(sub), padding: EdgeInsets.fromLTRB(16, 4, 16, 40 + MediaQuery.of(context).padding.bottom), children: sub == null ? _settingsHub() : _settingsPage(sub)),
      ),
    ]);
  }

  List<Widget> _settingsHub() => [
        Container(
          padding: EdgeInsets.symmetric(horizontal: 18, vertical: 4),
          decoration: cardDeco(),
          child: Column(children: [
            for (final k in _pages.keys)
              _hubRow(_pageIcons[k]!, _pages[k]![0], k == 'plan' ? (data.planLabel == 'Basic' ? 'Free trial and plans' : data.planLabel) : _pages[k]![1], () => setState(() => _sub = k), first: k == 'account'),
          ]),
        ),
      ];

  List<Widget> _settingsPage(String k) {
    final isPro = data.isPro;
    final done = data.done.length;
    switch (k) {
      case 'account':
        return [SectionTitle('Account', top: 14), SettingsGroup(rows: [
        if (data.isGuest)
          SettingsRow(label: 'Guest mode', sub: 'Sign up free to sync and keep your workouts', trailing: SrAction('Sign up', onTap: _linkGuest))
        else
          SettingsRow(label: data.email.isEmpty ? 'Signed in' : data.email, sub: 'Synced to your account', trailing: SrAction('Log out', onTap: Push.logOut)),
        if (!data.isGuest)
          SettingsRow(
            label: 'Profile icon',
            sub: 'Choose how your account appears',
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              AvatarBadge(data.rawSettings['avatar'] is String ? data.rawSettings['avatar'] as String : 'dumbbell', size: 30),
              SizedBox(width: 10),
              SrAction('Change', onTap: () => pickAvatar(context, data, widget.uid, widget.onData)),
            ]),
          ),
        if (data.isGuest) SettingsRow(label: 'Leave guest mode', sub: 'Log out of this guest session', trailing: SrAction('Log out', onTap: () => confirmLogOut(context, onSignUp: _linkGuest))),
        if (!data.isGuest && (FirebaseAuth.instance.currentUser?.providerData.any((p) => p.providerId == 'password') ?? false))
          SettingsRow(label: 'Change password', sub: 'Needs your current password', trailing: SrAction('Change', onTap: _changePassword)),
      ]), ];
      case 'plan':
        return [SectionTitle('Plan', top: 14), SettingsGroup(rows: [
        SettingsRow(
          label: isPro ? 'Pro' : 'Basic',
          sub: data.planLabel == 'Basic' ? 'Free trial, monthly and yearly plans' : data.planLabel,
          trailing: SrAction(isPro ? (data.paidActive ? 'Manage' : 'Details') : 'Upgrade', onTap: _openPlans),
        ),
      ]), ];
      case 'work':
        return [
          SectionTitle('Training', top: 14),
          SettingsGroup(rows: [
        SettingsRow(
          key: TourCtl.key('unitsRow'),
          label: 'Units',
          sub: 'Applies to new and existing entries',
          trailing: Seg(options: ['kg', 'lb'], selected: data.unit == 'lb' ? 1 : 0, onChanged: (i) => _save('unit', i == 1 ? 'lb' : 'kg', data.copyWith(unit: i == 1 ? 'lb' : 'kg'))),
        ),
        SettingsRow(
          key: TourCtl.key('bwRow'),
          label: 'Bodyweight & Goal',
          sub: 'Powers real load, PRs, and progression tips in Pro Tips',
          value: '${data.rawSettings['bodyweightKg'] is num && (data.rawSettings['bodyweightKg'] as num) > 0 ? '${data.w((data.rawSettings['bodyweightKg'] as num).toDouble())} ${data.unit}' : 'Not set'} · ${const {'strength': 'Strength', 'endurance': 'Endurance'}['${data.rawSettings['goal']}'] ?? 'Hypertrophy'}',
          trailing: SrAction(data.rawSettings['bodyweightKg'] is num ? 'Edit' : 'Set', onTap: () => editProfileSheet(context, data, widget.uid, widget.onData, widget.onReload)),
        ),
          ]),
          SectionTitle('Rest timer', top: 4),
          SettingsGroup(rows: [
        SettingsRow(
          label: 'Rest timer start',
          sub: 'Auto starts the moment you log a set',
          trailing: Seg(options: ['Manual', 'Auto'], selected: data.restAuto ? 1 : 0, onChanged: (i) => _save('restTimerAutoStart', i == 1, data.copyWith(restAuto: i == 1))),
        ),
        SettingsRow(label: 'Rest timer duration', sub: 'Starting time each time you open the rest timer', trailing: SrAction(fmtMMSS(data.restSeconds), onTap: _pickRest)),
        SettingsRow(
          label: 'Rest timer sound',
          sub: 'Chime when rest ends',
          trailing: Seg(options: ['On', 'Off'], selected: data.restSound ? 0 : 1, onChanged: (i) => _save('restTimerSound', i == 0, data.copyWith(restSound: i == 0))),
        ),
        SettingsRow(
          label: 'Rest timer vibrate',
          sub: 'Vibration pulse when rest ends',
          trailing: Seg(options: ['On', 'Off'], selected: data.restVibrate ? 0 : 1, onChanged: (i) => _save('restTimerVibrate', i == 0, data.copyWith(restVibrate: i == 0))),
        ),
          ]),
          SectionTitle('Logging', top: 4),
          SettingsGroup(rows: [
        SettingsRow(label: 'Quick add', sub: 'Skip the “Add exercise?” and “Add a set?” pop-ups. Deleting and finishing still ask first.', trailing: _onOff('quickAdd', def: false)),
        SettingsRow(
          label: 'Assistant tone',
          sub: 'Roast: the Log Assistant teases you (never your body). Friendly: plain and polite.',
          trailing: Seg(options: ['Roast', 'Friendly'], selected: data.rawSettings['assistantTone'] == 'friendly' ? 1 : 0, onChanged: (i) => _save('assistantTone', i == 1 ? 'friendly' : 'roast', data.copyWith(settingsPatch: {'assistantTone': i == 1 ? 'friendly' : 'roast'}))),
        ),
        SettingsRow(label: 'Pre-fill sets', sub: 'Weight and reps boxes start with last time’s numbers. Tap to change.', trailing: _onOff('prefillSets')),
        SettingsRow(label: 'Session summary', sub: 'When you finish a session, see how each exercise did compared with last time.', trailing: _onOff('sessionSummary')),
          ]),
        ];
      case 'feel':
        return [
          SectionTitle('Haptics', top: 14),
          SettingsGroup(rows: [
        SettingsRow(
          label: 'Haptic feedback',
          sub: 'Short vibration when you log a set, hit a PR, finish a session',
          trailing: Seg(options: ['On', 'Off'], selected: data.haptic ? 0 : 1, onChanged: (i) => _save('hapticFeedback', i == 0, data.copyWith(haptic: i == 0))),
        ),
        SettingsRow(label: 'Set flash effect', sub: 'Pulses the sets counter when you log a set', trailing: _onOff('setFlashEffect')),
          ]),
          SectionTitle('Notifications', top: 4),
          SettingsGroup(rows: [
        SettingsRow(
          label: 'Notifications',
          sub: data.isGuest ? 'Create an account to turn this on' : 'A ping when your rest timer ends, even with the app closed',
          trailing: Seg(options: ['On', 'Off'], selected: (data.rawDoc['fcmToken'] is String && '${data.rawDoc['fcmToken']}'.isNotEmpty) ? 0 : 1, onChanged: (i) => _togglePush(i == 0)),
        ),
        SettingsRow(label: 'Workout reminder', sub: 'On days you usually train (every other day until we know them). Skipped if you already worked out.', trailing: Seg(options: ['On', 'Off'], selected: _on('workoutReminder', def: true) ? 0 : 1, onChanged: (i) async {
          if (i == 0) await LocalNotif.ask();
          await _save('workoutReminder', i == 0, data.copyWith(settingsPatch: {'workoutReminder': i == 0}));
        })),
        if (_on('workoutReminder', def: true))
          SettingsRow(
            label: 'Reminder time',
            sub: data.rawSettings['workoutReminderAt'] is num ? 'Your own time' : (Reminder.hasHabit(data) ? 'Auto: 1 hour before your usual gym time' : 'Auto: 9:00 AM until the app learns your days'),
            trailing: SrAction(Reminder.label(data), onTap: _pickReminder),
          ),
        if (!data.isGuest) ...[
          SettingsRow(label: 'Weekly summary', sub: 'Sunday evening: your sessions, volume and PRs for the week', trailing: _onOff('notifWeekly')),
          SettingsRow(label: 'Plan & trial reminders', sub: 'A heads-up shortly before your trial or plan ends', trailing: _onOff('notifPlan')),
        ],
      ]),
        ];
      case 'look':
        return [SectionTitle('Theme', top: 14), SettingsGroup(rows: [
        SettingsRow(
          label: 'Dark / Light mode',
          sub: 'Dark is the default · this phone only',
          trailing: ValueListenableBuilder<String>(
            valueListenable: ThemeCtl.mode,
            builder: (context, m, _) => Seg(options: ['Dark', 'Light', 'Auto'], selected: m == 'light' ? 1 : (m == 'auto' ? 2 : 0), onChanged: (i) => ThemeCtl.set(i == 1 ? 'light' : (i == 2 ? 'auto' : 'dark'))),
          ),
        ),
        SettingsRow(
          label: 'Seasonal theme',
          sub: 'Christmas look (dark mode): Auto shows 15 Dec to 2 Jan · this phone only',
          trailing: ValueListenableBuilder<String>(
            valueListenable: SeasonCtl.mode,
            builder: (context, m, _) => Seg(options: ['Off', 'Auto', 'On'], selected: m == 'off' ? 0 : (m == 'on' ? 2 : 1), onChanged: (i) => SeasonCtl.set(i == 0 ? 'off' : (i == 2 ? 'on' : 'auto'))),
          ),
        ),
        SettingsRow(key: TourCtl.key('cardColorRow'), label: 'Card colour', sub: 'Top colour of exercise cards', trailing: SrAction(((data.rawSettings['cardColor'] ?? 'gold').toString()), onTap: _pickCardColor)),
      ]), ];
      case 'rout':
        return [SectionTitle('Routines', top: 14), SettingsGroup(rows: [
        if (data.routines.isEmpty) SettingsRow(label: 'No saved routines yet', sub: 'Start a workout, then tap "Save as Routine".'),
        for (final r in data.routines)
          SettingsRow(label: r.name, sub: '${r.exercises.length} exercise${r.exercises.length == 1 ? '' : 's'}', trailing: SrAction('Delete', danger: true, onTap: () => _deleteRoutine(r))),
      ]), SectionTitle('Brief', top: 4), SettingsGroup(rows: [
        SettingsRow(label: 'Brief', sub: 'Every add, edit, and rename \u2014 what changed and when', trailing: SrAction('View', onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => BriefScreen(pro: data.isPro, onUpgrade: _openPlans))))),
      ]), ];
      case 'data':
        return [
          SectionTitle('Your data', top: 14),
          SettingsGroup(rows: [
        SettingsRow(label: '$done finished session${done == 1 ? '' : 's'}', sub: 'Everything is stored in your account', trailing: SrAction('Refresh', onTap: widget.onReload)),
        SettingsRow(key: TourCtl.key('backupRow'), label: 'Backup & restore', sub: 'Export a backup file, or add back workouts from one', trailing: SrAction('Open', onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => BackupScreen(data: data, uid: widget.uid, onReload: widget.onReload))))),
        SettingsRow(
          label: 'Export workouts',
          sub: 'A spreadsheet (CSV) of every finished workout',
          trailing: SrAction('Export', onTap: () async {
            final ok = await exportCsv(data);
            if (!ok) _toast('No finished workouts to export yet.');
          }),
        ),
          ]),
      PressFx(child: GestureDetector(
        onTap: () => setState(() => _dangerOpen = !_dangerOpen),
        child: Padding(
          padding: EdgeInsets.only(top: 4, bottom: 10),
          child: Row(children: [
            Text('Danger zone', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFFC1443C))),
            SizedBox(width: 6),
            Icon(_dangerOpen ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down, size: 18, color: Color(0xFFC1443C)),
          ]),
        ),
      )),
      if (_dangerOpen) SettingsGroup(rows: [
        SettingsRow(label: 'Erase all data', sub: 'Erases every workout and routine in this account', trailing: SrAction('Erase', danger: true, onTap: () => eraseAllData(context, widget.uid, widget.onReload))),
        if (!data.isGuest) SettingsRow(label: 'Delete account', sub: 'Permanently erases this account and its log', trailing: SrAction('Delete', danger: true, onTap: () => deleteAccountFlow(context, widget.uid))),
      ]),
        ];
      default:
        return [SectionTitle('Support', top: 14), SettingsGroup(rows: [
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
      Padding(padding: EdgeInsets.only(top: 18), child: Center(child: Text('SaviorFit Logger\nMade by Savior · beatboxer & indie developer from Malaysia', textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: faint, height: 1.5)))),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_settingsOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        setState(() {
          if (_sub != null) {
            _sub = null;
          } else {
            _settingsOpen = false;
          }
        });
      },
      child: Builder(builder: (_) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (fullPage.value != _settingsOpen) fullPage.value = _settingsOpen;
        });
        return _settingsOpen ? _settingsView() : _hub();
      }),
    );
  }
}
