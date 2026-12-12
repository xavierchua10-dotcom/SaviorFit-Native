import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'ai.dart';
import 'export.dart';
import 'models.dart';
import 'repo.dart';
import 'templates_screen.dart';
import 'theme.dart';
import 'widgets.dart';

void _snack(BuildContext c, String m) {
  if (!c.mounted) return;
  ScaffoldMessenger.of(c).hideCurrentSnackBar();
  ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));
}

String _ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

// ---------------------------------------------------------------- Backup & restore

class BackupScreen extends StatefulWidget {
  BackupScreen({super.key, required this.data, required this.uid, required this.onReload});
  final UserData data;
  final String uid;
  final VoidCallback onReload;
  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  bool busy = false;
  String range = '30d';

  Future<void> _export() async {
    setState(() => busy = true);
    try {
      final raw = await Repo(widget.uid).fetchRaw();
      final now = DateTime.now();
      DateTime? from;
      if (range == '7d') from = now.subtract(Duration(days: 6));
      if (range == '30d') from = now.subtract(Duration(days: 29));
      if (range == '3m') from = now.subtract(Duration(days: 89));
      final list = <Map<String, dynamic>>[];
      for (final s in raw.sessions) {
        if (s['status'] != 'done') continue;
        final t = DateTime.tryParse('${s['finishedAt'] ?? s['date'] ?? ''}');
        if (from != null && (t == null || t.isBefore(from))) continue;
        list.add(s);
      }
      if (list.isEmpty) {
        _snack(context, 'No finished workouts in that range.');
      } else {
        final payload = {
          'app': 'SaviorFit Logger',
          'kind': 'workouts',
          'partial': range != 'all',
          'exportedAt': DateTime.now().toUtc().toIso8601String(),
          'sessions': list,
          'routines': raw.routines,
        };
        final name = 'saviorfit-workouts-${_ymd(now)}.json';
        await Share.shareXFiles([XFile.fromData(Uint8List.fromList(utf8.encode(const JsonEncoder.withIndent('  ').convert(payload))), mimeType: 'application/json', name: name)], fileNameOverrides: [name]);
      }
    } catch (_) {
      _snack(context, 'Could not export. Check your internet.');
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _restore() async {
    try {
      final r = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
      if (r == null || r.files.isEmpty) return;
      final bytes = r.files.first.bytes;
      if (bytes == null) {
        _snack(context, 'Could not read that file.');
        return;
      }
      dynamic j;
      try {
        j = jsonDecode(utf8.decode(bytes, allowMalformed: true).replaceFirst('\u{FEFF}', ''));
      } catch (_) {
        _snack(context, 'That is not a SaviorFit backup file.');
        return;
      }
      List<dynamic> ss = [], rr = [];
      if (j is Map) {
        ss = j['sessions'] is List ? j['sessions'] as List : [];
        rr = j['routines'] is List ? j['routines'] as List : [];
      } else if (j is List) {
        ss = j;
      }
      if (ss.isEmpty && rr.isEmpty) {
        _snack(context, 'No workouts found in that file.');
        return;
      }
      setState(() => busy = true);
      final res = await Repo(widget.uid).restoreMissing(ss, rr);
      if (res.sessions == 0 && res.routines == 0) {
        _snack(context, 'Nothing to add. Everything in that file is already here.');
      } else {
        _snack(context, 'Added back ${res.sessions} workout${res.sessions == 1 ? '' : 's'}${res.routines > 0 ? ' and ${res.routines} routine${res.routines == 1 ? '' : 's'}' : ''}.');
        widget.onReload();
      }
    } catch (_) {
      _snack(context, 'Could not restore. Check your internet and try again.');
    }
    if (mounted) setState(() => busy = false);
  }

  Widget _chip(String v, String t) => Padding(
        padding: EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(t),
          selected: range == v,
          selectedColor: gold,
          backgroundColor: panel2,
          labelStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: range == v ? Color(0xFF1A1300) : dim),
          side: BorderSide(color: line),
          onSelected: (_) => setState(() => range = v),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final n = d.done.length;
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(backgroundColor: bg, elevation: 0, title: Text('BACKUP & RESTORE', style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w600))),
      body: ListView(padding: EdgeInsets.fromLTRB(16, 6, 16, 30), children: [
        Container(
          padding: EdgeInsets.all(14),
          decoration: BoxDecoration(color: ok.withOpacity(.1), borderRadius: BorderRadius.circular(16), border: Border.all(color: ok.withOpacity(.4))),
          child: Row(children: [
            Icon(Icons.shield_outlined, color: ok),
            SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Your workouts are protected', style: TextStyle(fontWeight: FontWeight.w700, color: txt)),
                SizedBox(height: 2),
                Text('$n finished workout${n == 1 ? '' : 's'} are saved in your account, so they follow you to any phone.', style: TextStyle(fontSize: 12, color: dim, height: 1.35)),
              ]),
            ),
          ]),
        ),
        SectionTitle('Export workouts', top: 18),
        Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [_chip('7d', '7 days'), _chip('30d', '30 days'), _chip('3m', '3 months'), _chip('all', 'All')])),
        ),
        SettingsGroup(rows: [
          SettingsRow(label: 'Backup file', sub: 'A file you can keep or send to yourself. Finished workouts and routines.', trailing: SrAction(busy ? '…' : 'Export', onTap: busy ? null : _export)),
          SettingsRow(
            label: 'Spreadsheet (CSV)',
            sub: 'Every finished workout, for Excel or Sheets',
            trailing: SrAction('Export', onTap: busy ? null : () async {
              final okk = await exportCsv(d);
              if (!okk) _snack(context, 'No finished workouts to export.');
            }),
          ),
        ]),
        SectionTitle('Restore', top: 4),
        SettingsGroup(rows: [
          SettingsRow(label: 'Restore from file', sub: 'Adds back anything missing. Never deletes and never changes what is already here.', trailing: SrAction(busy ? '…' : 'Choose file', onTap: busy ? null : _restore)),
        ]),
      ]),
    );
  }
}

// ---------------------------------------------------------------- Danger zone

Future<void> eraseAllData(BuildContext context, String uid, VoidCallback onReload) async {
  final c = TextEditingController();
  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        backgroundColor: panel,
        title: Text('Erase all data?'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Every workout and routine in this account will be erased on all your devices. This cannot be undone. Make a backup first if you are not sure.', style: TextStyle(fontSize: 13, color: dim, height: 1.4)),
          SizedBox(height: 12),
          TextField(controller: c, autofocus: true, onChanged: (_) => set(() {}), decoration: InputDecoration(labelText: 'Type ERASE to confirm')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Cancel')),
          TextButton(onPressed: c.text.trim().toUpperCase() == 'ERASE' ? () => Navigator.pop(ctx, true) : null, child: Text('Erase', style: TextStyle(color: Color(0xFFE5686B)))),
        ],
      ),
    ),
  );
  if (go != true || !context.mounted) return;
  try {
    await Repo(uid).eraseAll();
    _snack(context, 'All data erased.');
    onReload();
  } catch (_) {
    _snack(context, 'Could not erase. Check your internet and try again.');
  }
}

Future<void> deleteAccountFlow(BuildContext context, String uid) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) return;
  final hasPw = user.providerData.any((p) => p.providerId == 'password');
  final pw = TextEditingController();
  final conf = TextEditingController();
  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        backgroundColor: panel,
        title: Text('Delete account?'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('This permanently erases your account, your workouts and your plan. It cannot be undone.', style: TextStyle(fontSize: 13, color: dim, height: 1.4)),
          SizedBox(height: 12),
          TextField(controller: conf, onChanged: (_) => set(() {}), decoration: InputDecoration(labelText: 'Type DELETE to confirm')),
          if (hasPw) ...[SizedBox(height: 8), TextField(controller: pw, obscureText: true, onChanged: (_) => set(() {}), decoration: InputDecoration(labelText: 'Your password'))],
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Cancel')),
          TextButton(
            onPressed: conf.text.trim().toUpperCase() == 'DELETE' && (!hasPw || pw.text.isNotEmpty) ? () => Navigator.pop(ctx, true) : null,
            child: Text('Delete', style: TextStyle(color: Color(0xFFE5686B))),
          ),
        ],
      ),
    ),
  );
  if (go != true || !context.mounted) return;
  try {
    if (hasPw && user.email != null) {
      await user.reauthenticateWithCredential(EmailAuthProvider.credential(email: user.email!, password: pw.text));
    }
    await Repo(uid).deleteAllData();
    await user.delete();
    await FirebaseAuth.instance.signOut();
  } on FirebaseAuthException catch (e) {
    _snack(context, e.code == 'requires-recent-login' ? 'Sign out and back in, then try deleting again.' : (e.code == 'wrong-password' || e.code == 'invalid-credential' ? 'That password is not right.' : 'Could not delete the account. Try again.'));
  } catch (_) {
    _snack(context, 'Could not delete the account. Check your internet and try again.');
  }
}

// ---------------------------------------------------------------- Rate & share

const playUrl = 'https://play.google.com/store/apps/details?id=com.saviorfitlogger.app';

Future<void> openPlayStore() async {
  try {
    final ok = await launchUrl(Uri.parse('market://details?id=com.saviorfitlogger.app'), mode: LaunchMode.externalApplication);
    if (ok) return;
  } catch (_) {}
  try {
    await launchUrl(Uri.parse(playUrl), mode: LaunchMode.externalApplication);
  } catch (_) {}
}

Future<void> shareApp() => Share.share('I’ve been using SaviorFit Logger to track my workouts — check it out: https://saviorfitlogger.com/');

Future<void> showRatingSheet(BuildContext context, UserData data, String uid, void Function(UserData) onData) async {
  var stars = (data.rawSettings['appRating'] is num) ? (data.rawSettings['appRating'] as num).toInt() : 0;
  final fb = TextEditingController();
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: panel,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Padding(
        padding: EdgeInsets.fromLTRB(20, 16, 20, 16 + MediaQuery.of(ctx).viewInsets.bottom),
        child: SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('RATE SAVIORFIT LOGGER', style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w600, color: txt)),
            SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (int i = 1; i <= 5; i++) IconButton(iconSize: 38, onPressed: () => set(() => stars = i), icon: Icon(i <= stars ? Icons.star_rounded : Icons.star_outline_rounded, color: i <= stars ? gold : faint)),
            ]),
            SizedBox(height: 6),
            Text(stars == 0 ? 'Let us know how it’s going' : (stars >= 4 ? 'Awesome, glad to hear it! Tap below to post your review on Google Play.' : 'Thanks for the honesty. What could we do better?'), style: TextStyle(fontSize: 13, color: dim)),
            if (stars > 0) ...[
              SizedBox(height: 10),
              TextField(controller: fb, maxLines: 3, maxLength: 500, decoration: InputDecoration(hintText: stars >= 4 ? 'Anything you’d love to see next? (optional)' : 'Tell us what’s not working (optional)')),
            ],
            SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Color(0xFF1A1300), padding: EdgeInsets.symmetric(vertical: 14)),
                onPressed: () async {
                  Navigator.pop(ctx);
                  if (stars > 0) {
                    onData(data.copyWith(settingsPatch: {'appRating': stars}));
                    try {
                      await Repo(uid).setSetting('appRating', stars);
                    } catch (_) {}
                    try {
                      await callFn('sendRatingNotification', {'stars': stars, 'feedback': fb.text.trim()});
                    } catch (_) {}
                  }
                  await openPlayStore();
                },
                child: Text(stars == 0 ? 'Rate us on Google Play' : 'Submit & rate on Google Play'),
              ),
            ),
          ]),
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------- Setup wizard

/// One question per screen, like the web app. Nothing is saved until the last button.
class SetupWizard extends StatefulWidget {
  SetupWizard({super.key, required this.data, required this.uid, required this.onData, required this.onReload});
  final UserData data;
  final String uid;
  final void Function(UserData) onData;
  final VoidCallback onReload;
  @override
  State<SetupWizard> createState() => _SetupWizardState();
}

class _SetupWizardState extends State<SetupWizard> {
  int step = 0;
  bool busy = false;
  late final TextEditingController bw = TextEditingController(text: _bwInit());
  String? goal, level;
  int? days;

  String _bwInit() {
    final v = widget.data.rawSettings['bodyweightKg'];
    if (v is num && v > 0) return widget.data.w(v.toDouble());
    return '';
  }

  @override
  void initState() {
    super.initState();
    final s = widget.data.rawSettings;
    goal = s['goal'] is String ? s['goal'] as String : null;
    level = s['experienceLevel'] is String ? s['experienceLevel'] as String : null;
    days = s['trainingDaysPerWeek'] is num ? (s['trainingDaysPerWeek'] as num).toInt() : null;
  }

  @override
  void dispose() {
    bw.dispose();
    super.dispose();
  }

  void _bwStep(int d) {
    final cur = double.tryParse(bw.text.replaceAll(',', '.')) ?? 0;
    final n = (cur + d).clamp(0, 999).toDouble();
    setState(() => bw.text = n == n.roundToDouble() ? n.toStringAsFixed(0) : n.toString());
  }

  Future<void> _finish() async {
    setState(() => busy = true);
    final kv = <String, dynamic>{};
    final v = double.tryParse(bw.text.trim().replaceAll(',', '.'));
    if (v != null && v > 0) {
      final kg = (v / widget.data.factor).clamp(20, 400).toDouble();
      kv['bodyweightKg'] = (kg * 100).round() / 100;
    }
    if (goal != null) kv['goal'] = goal;
    if (level != null) kv['experienceLevel'] = level;
    if (days != null) kv['trainingDaysPerWeek'] = days;
    try {
      if (kv.isNotEmpty) await Repo(widget.uid).setSettings(kv);
      widget.onData(widget.data.copyWith(settingsPatch: kv));
      final t = _tpl();
      if (t != null && _canLoad) {
        await Repo(widget.uid).startWith(t.label, [for (final e in t.exercises) {'name': e.name, 'muscle': e.muscle, 'targetSets': e.sets}], reuseId: widget.data.active?.id);
      }
      widget.onReload();
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      _snack(context, 'Could not save. Check your internet.');
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _card(String label, String desc, bool sel, VoidCallback tap, {String? chip}) => GestureDetector(
        onTap: tap,
        child: Container(
          margin: EdgeInsets.only(bottom: 12),
          padding: EdgeInsets.all(16),
          decoration: BoxDecoration(color: sel ? gold.withOpacity(.12) : panel, borderRadius: BorderRadius.circular(18), border: Border.all(color: sel ? gold : line, width: sel ? 1.6 : 1)),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: TextStyle(fontFamily: 'Oswald', fontSize: 17, fontWeight: FontWeight.w600, color: txt)),
                SizedBox(height: 2),
                Text(desc, style: TextStyle(fontSize: 12.5, color: dim)),
              ]),
            ),
            if (chip != null) Text(chip, style: TextStyle(fontFamily: 'JBMono', fontSize: 11, color: gold)),
            SizedBox(width: 8),
            Icon(sel ? Icons.check_circle : Icons.circle_outlined, color: sel ? gold : faint),
          ]),
        ),
      );

  Widget _body() {
    switch (step) {
      case 0:
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('What’s your bodyweight?', style: _h),
          SizedBox(height: 6),
          Text('Used for accurate load calculations on bodyweight exercises. Change it anytime in Settings.', style: _s),
          SizedBox(height: 28),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton.outlined(onPressed: () => _bwStep(-1), icon: Icon(Icons.remove)),
            SizedBox(width: 16),
            SizedBox(
              width: 120,
              child: TextField(
                controller: bw,
                textAlign: TextAlign.center,
                keyboardType: TextInputType.numberWithOptions(decimal: true),
                style: TextStyle(fontFamily: 'Oswald', fontSize: 38, fontWeight: FontWeight.w600, color: txt),
                decoration: InputDecoration(hintText: '0', suffixText: widget.data.unit),
              ),
            ),
            SizedBox(width: 16),
            IconButton.outlined(onPressed: () => _bwStep(1), icon: Icon(Icons.add)),
          ]),
        ]);
      case 1:
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('What’s your main goal?', style: _h),
          SizedBox(height: 6),
          Text('Tunes rep-range suggestions across the app.', style: _s),
          SizedBox(height: 20),
          _card('Strength', 'Max power', goal == 'strength', () => setState(() => goal = 'strength'), chip: '1–5 reps'),
          _card('Hypertrophy', 'Muscle size', goal == 'hypertrophy', () => setState(() => goal = 'hypertrophy'), chip: '8–12 reps'),
          _card('Endurance', 'Stamina', goal == 'endurance', () => setState(() => goal = 'endurance'), chip: '15–20 reps'),
        ]);
      case 2:
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Your training experience?', style: _h),
          SizedBox(height: 6),
          Text('Helps us suggest a starting routine that actually fits.', style: _s),
          SizedBox(height: 20),
          _card('Beginner', 'New to structured training', level == 'beginner', () => setState(() => level = 'beginner')),
          _card('Intermediate', 'Been at it a while', level == 'intermediate', () => setState(() => level = 'intermediate')),
          _card('Advanced', 'Years of consistent training', level == 'advanced', () => setState(() => level = 'advanced')),
        ]);
      case 3:
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('How many days a week can you train?', style: _h),
          SizedBox(height: 6),
          Text(level == 'intermediate' || level == 'advanced' ? 'Decides whether Coach suggests full-body, upper/lower, or a push/pull/legs split.' : 'Beginners start with a full-body routine. Days a week tells us how often you train.', style: _s),
          SizedBox(height: 28),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            for (final n in [2, 3, 4, 5, 6])
              GestureDetector(
                onTap: () => setState(() => days = n),
                child: Container(
                  width: 54,
                  height: 54,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: days == n ? gold : panel, border: Border.all(color: days == n ? gold : line)),
                  child: Text('$n', style: TextStyle(fontFamily: 'Oswald', fontSize: 22, fontWeight: FontWeight.w700, color: days == n ? Color(0xFF1A1300) : txt)),
                ),
              ),
          ]),
          SizedBox(height: 10),
          Center(child: Text('Days per week', style: TextStyle(fontSize: 12, color: faint))),
        ]);
      default:
        final t = _tpl();
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Your starting plan', style: _h),
          SizedBox(height: 6),
          Text(_canLoad ? 'Picked from your answers. It loads into today\u2019s workout, ready to log.' : 'You already have sets logged today, so your plan is saved but nothing is loaded over it.', style: _s),
          SizedBox(height: 18),
          if (t != null)
            Container(
              padding: EdgeInsets.all(16),
              decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(18), border: Border.all(color: gold.withOpacity(.5))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t.label.toUpperCase(), style: TextStyle(fontFamily: 'Oswald', fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: .6, color: gold)),
                SizedBox(height: 10),
                for (final e in t.exercises)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      Expanded(child: Text(e.name, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14))),
                      if (e.sets != null) Text('${e.sets} sets', style: TextStyle(fontFamily: 'JBMono', fontSize: 11, color: faint)),
                    ]),
                  ),
              ]),
            ),
        ]);
    }
  }

  /// Same pick as the web app: beginners (or unknown) get the machine-based routine, otherwise days a week decides.
  String get _tplKey {
    if (level == null || level == 'beginner') return 'beginnerFullBody';
    final d = days ?? 3;
    if (d <= 3) return 'fullBodyA';
    if (d == 4) return 'upper';
    return 'push';
  }

  Tpl? _tpl() {
    for (final t in Templates.all) {
      if (t.key == _tplKey) return t;
    }
    return null;
  }

  bool get _canLoad {
    final a = widget.data.active;
    return _tpl() != null && (a == null || (a.exercises.isEmpty));
  }

  TextStyle get _h => TextStyle(fontFamily: 'Oswald', fontSize: 26, fontWeight: FontWeight.w600, color: txt, height: 1.15);
  TextStyle get _s => TextStyle(fontSize: 13.5, color: dim, height: 1.4);

  @override
  Widget build(BuildContext context) {
    final last = step == 4;
    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(22, 14, 22, 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Row(children: [for (int i = 0; i < 5; i++) Expanded(child: Container(height: 4, margin: EdgeInsets.only(right: 6), decoration: BoxDecoration(color: i <= step ? gold : line, borderRadius: BorderRadius.circular(4))))])),
              SizedBox(width: 10),
              TextButton(onPressed: busy ? null : () => Navigator.pop(context, false), child: Text('Skip', style: TextStyle(color: dim))),
            ]),
            SizedBox(height: 6),
            Text('Step ${step + 1} of 5', style: TextStyle(fontSize: 12, color: faint)),
            SizedBox(height: 22),
            Expanded(child: SingleChildScrollView(child: _body())),
            Row(children: [
              if (step > 0) Expanded(child: OutlinedButton(onPressed: busy ? null : () => setState(() => step--), child: Text('Back'))),
              if (step > 0) SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Color(0xFF1A1300), padding: EdgeInsets.symmetric(vertical: 15)),
                  onPressed: busy ? null : (last ? _finish : () => setState(() => step++)),
                  child: Text(last ? (_canLoad ? 'Load this plan' : 'Save') : 'Next', style: TextStyle(fontFamily: 'Oswald', fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: 1)),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}
