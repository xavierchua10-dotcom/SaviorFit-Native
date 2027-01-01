import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'ai.dart';
import 'export.dart';
import 'gyms.dart';
import 'ex_lib.dart';
import 'models.dart';
import 'repo.dart';
import 'safety.dart';
import 'templates_screen.dart';
import 'login_screen.dart';
import 'push.dart';
import 'theme.dart';
import 'widgets.dart';
import 'ex_pic.dart';
import 'hero_tile.dart';
import 'body_stage.dart';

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
  String view = 'hub'; // hub | copies | export
  String range = '30d';
  String fmt = 'file';
  DateTime from = DateTime.now().subtract(Duration(days: 29));
  DateTime to = DateTime.now();
  List<SafetyCopy>? copies;
  late bool auto;

  @override
  void initState() {
    super.initState();
    auto = widget.data.rawSettings['autoSafetyCopy'] != false;
    _loadCopies();
  }

  Future<void> _loadCopies() async {
    final l = await Safety.list(widget.uid);
    if (mounted) setState(() => copies = l);
  }

  static const _dm = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  String _when(int ts) {
    final d = DateTime.fromMillisecondsSinceEpoch(ts), n = DateTime.now();
    final k = _ymd(d);
    final day = k == _ymd(n) ? 'Today' : (k == _ymd(n.subtract(Duration(days: 1))) ? 'Yesterday' : '${d.day} ${_dm[d.month - 1]} ${d.year}');
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return '$day · $h:${d.minute.toString().padLeft(2, '0')} ${d.hour >= 12 ? 'PM' : 'AM'}';
  }

  void _setRange(String r) {
    final n = DateTime.now();
    setState(() {
      range = r;
      to = n;
      if (r == '7d') from = n.subtract(Duration(days: 6));
      else if (r == '3m') from = n.subtract(Duration(days: 89));
      else if (r == 'all') {
        DateTime? e;
        for (final s in widget.data.done) {
          final t = s.when;
          if (t != null && (e == null || t.isBefore(e))) e = t;
        }
        from = e ?? n;
      } else from = n.subtract(Duration(days: 29));
    });
  }

  Future<void> _pickDate(bool isFrom) async {
    final r = await showDatePicker(context: context, initialDate: isFrom ? from : to, firstDate: DateTime(2015), lastDate: DateTime.now().add(Duration(days: 1)));
    if (r != null) setState(() {
      if (isFrom) from = r; else to = r;
      range = 'custom';
    });
  }

  Future<({List<Map<String, dynamic>> list, Map<String, dynamic> payload, String text})> _build() async {
    final raw = await Repo(widget.uid).fetchRaw();
    final a = DateTime(from.year, from.month, from.day);
    final b = DateTime(to.year, to.month, to.day, 23, 59, 59, 999);
    final list = <Map<String, dynamic>>[];
    for (final s in raw.sessions) {
      if (s['status'] != 'done') continue;
      final t = DateTime.tryParse('${s['finishedAt'] ?? s['date'] ?? ''}')?.toLocal();
      if (t == null || t.isBefore(a) || t.isAfter(b)) continue;
      list.add(s);
    }
    list.sort((x, y) => '${x['finishedAt'] ?? x['date']}'.compareTo('${y['finishedAt'] ?? y['date']}'));
    final u = widget.data.unit;
    String w(num kg) => widget.data.w(kg.toDouble());
    final lines = <String>[];
    for (final x in list) {
      final t = DateTime.tryParse('${x['finishedAt'] ?? x['date']}')?.toLocal();
      lines.add('${x['name'] ?? 'Untitled session'} — ${t == null ? '' : _ymd(t)}');
      for (final e in (x['exercises'] is List ? x['exercises'] as List : const [])) {
        if (e is! Map) continue;
        if (e['kind'] == 'cardio') {
          var sec = 0;
          for (final c in (e['cardio'] is List ? e['cardio'] as List : const [])) {
            if (c is Map && c['durationSec'] is num) sec += (c['durationSec'] as num).toInt();
          }
          if (sec > 0) lines.add('  ${e['name']}: ${(sec / 60).round()} min');
          continue;
        }
        String fs(dynamic st) => Eff.isHold('${e['name'] ?? ''}') ? holdSet(((st['weightKg'] as num?) ?? 0).toDouble(), ((st['reps'] as num?) ?? 0).toInt(), u) : '${w((st['weightKg'] as num?) ?? 0)}$u×${st['reps']}';
        final parts = <String>[];
        final wu = e['warmups'] is List ? e['warmups'] as List : const [];
        final ss = e['sets'] is List ? e['sets'] as List : const [];
        if (wu.isNotEmpty) parts.add('warm-up ${wu.map(fs).join(', ')}');
        if (ss.isNotEmpty) parts.add(ss.map(fs).join(', '));
        if (parts.isNotEmpty) lines.add('  ${e['name']}: ${parts.join(' | ')}');
      }
      lines.add('');
    }
    final payload = {
      'app': 'SaviorFit Logger',
      'kind': 'workouts',
      'partial': true,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'range': {'from': _ymd(from), 'to': _ymd(to)},
      'sessions': list,
      'routines': raw.routines,
      'gyms': await _myGyms(),
      'gymSpots': await GymPlaces.export(),
    };
    return (list: list, payload: payload, text: lines.join('\n').trim());
  }

  Future<List<Map<String, dynamic>>> _myGyms() async {
    await GymStore.load();
    return [for (final g in GymStore.list.value) g.toJson()];
  }

  Future<void> _doExport(bool copy) async {
    setState(() => busy = true);
    try {
      final r = await _build();
      if (r.list.isEmpty) {
        _snack(context, 'No finished workouts in that range.');
      } else {
        final text = fmt == 'text' ? r.text : const JsonEncoder.withIndent('  ').convert(r.payload);
        if (copy) {
          await Clipboard.setData(ClipboardData(text: text));
          _snack(context, '${r.list.length} workout${r.list.length == 1 ? '' : 's'} copied');
        } else {
          final name = 'saviorfit-workouts-${_ymd(DateTime.now())}.${fmt == 'text' ? 'txt' : 'json'}';
          await Share.shareXFiles([XFile.fromData(Uint8List.fromList(utf8.encode(text)), mimeType: fmt == 'text' ? 'text/plain' : 'application/json', name: name)], fileNameOverrides: [name]);
        }
      }
    } catch (_) {
      _snack(context, 'Could not export. Check your internet.');
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _now() async {
    setState(() => busy = true);
    final r = await Safety.take(widget.uid, 'manual');
    await _loadCopies();
    if (mounted) {
      setState(() => busy = false);
      _snack(context, r == null ? 'Your latest safety copy is already up to date.' : 'Safety copy saved on this phone.');
    }
  }

  Future<void> _restoreCopy(SafetyCopy c) async {
    setState(() => busy = true);
    try {
      await Safety.take(widget.uid, 'before-restore');
      final b = await Safety.body(widget.uid, c);
      if (b == null) {
        _snack(context, 'That copy could not be read.');
      } else {
        final res = await Repo(widget.uid).restoreMissing(b.sessions, b.routines);
        if (res.sessions == 0 && res.routines == 0) {
          _snack(context, 'Nothing to add. Everything in that copy is already here.');
        } else {
          _snack(context, 'Added back ${res.sessions} workout${res.sessions == 1 ? '' : 's'}${res.routines > 0 ? ' and ${res.routines} routine${res.routines == 1 ? '' : 's'}' : ''}.');
          widget.onReload();
        }
      }
      await _loadCopies();
    } catch (_) {
      _snack(context, 'Could not restore. Check your internet and try again.');
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _restoreFile() async {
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
      await Safety.take(widget.uid, 'before-restore');
      final res = await Repo(widget.uid).restoreMissing(ss, rr);
      final gyms = j is Map ? await GymStore.restore(j['gyms']) + await GymPlaces.restore(j['gymSpots']) : 0;
      if (res.sessions == 0 && res.routines == 0) {
        _snack(context, gyms > 0 ? 'Gyms added back.' : 'Nothing to add. Everything in that file is already here.');
      } else {
        _snack(context, 'Added back ${res.sessions} workout${res.sessions == 1 ? '' : 's'}${res.routines > 0 ? ' and ${res.routines} routine${res.routines == 1 ? '' : 's'}' : ''}.');
        widget.onReload();
      }
      await _loadCopies();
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
          labelStyle: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: range == v ? Color(0xFF1A1300) : dim),
          side: BorderSide(color: line),
          onSelected: (_) => _setRange(v),
        ),
      );

  Widget _status() {
    final c = copies;
    final n = widget.data.done.length;
    final good = c != null && c.isNotEmpty;
    final col = good ? ok : gold;
    return Container(
      padding: EdgeInsets.all(14),
      decoration: BoxDecoration(color: col.withOpacity(.1), borderRadius: BorderRadius.circular(16), border: Border.all(color: col.withOpacity(.4))),
      child: Row(children: [
        Icon(good ? Icons.shield_outlined : Icons.warning_amber_rounded, color: col),
        SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c == null ? 'Checking your safety copies…' : (good ? 'Your workouts are protected' : 'No safety copy yet'), style: TextStyle(fontWeight: FontWeight.w700, color: txt)),
            SizedBox(height: 2),
            Text(c == null ? ' ' : (good ? '$n workout${n == 1 ? '' : 's'} · Last safety copy ${_when(c.first.ts).toLowerCase()}' : 'Make one now. It takes a second.'), style: TextStyle(fontSize: 13, color: dim, height: 1.35)),
          ]),
        ),
        if (c != null && c.isEmpty) SrAction('Make one', onTap: busy ? null : _now),
      ]),
    );
  }

  List<Widget> _hub() => [
        _status(),
        SizedBox(height: 14),
        SettingsGroup(rows: [
          SettingsRow(label: 'Safety copies', sub: '${copies?.length ?? 0} saved on this phone · restore with one tap', trailing: SrAction('Open', onTap: () => setState(() => view = 'copies'))),
          SettingsRow(label: 'Export workouts', sub: 'Finished workouts only · pick the dates', trailing: SrAction('Open', onTap: () => setState(() => view = 'export'))),
          SettingsRow(label: 'Restore from file', sub: 'Adds back anything missing, never deletes', trailing: SrAction(busy ? '…' : 'Choose', onTap: busy ? null : _restoreFile)),
          SettingsRow(
            label: 'Auto safety copy',
            sub: 'Once a day, and before a restore or erase that changes your history',
            trailing: Seg(options: ['ON', 'Off'], selected: auto ? 0 : 1, onChanged: (i) async {
              setState(() => auto = i == 0);
              try {
                await Repo(widget.uid).setSetting('autoSafetyCopy', i == 0);
              } catch (_) {}
            }),
          ),
        ]),
      ];

  List<Widget> _copies() {
    final c = copies;
    final have = {for (final s in widget.data.done) s.id};
    return [
      Container(
        padding: EdgeInsets.all(14),
        decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(14)),
        child: Text.rich(TextSpan(children: [
          TextSpan(text: 'Restoring never deletes. ', style: TextStyle(fontWeight: FontWeight.w700, color: txt)),
          TextSpan(text: 'It only adds back workouts this phone is missing. Anything newer stays.'),
        ]), style: TextStyle(fontSize: 13, color: dim, height: 1.4)),
      ),
      SizedBox(height: 12),
      SizedBox(
        width: double.infinity,
        child: PressFx(child: OutlinedButton(
          onPressed: busy ? null : _now,
          style: OutlinedButton.styleFrom(minimumSize: Size.fromHeight(46), side: BorderSide(color: gold.withOpacity(.6)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
          child: Text(busy ? '…' : 'Make a safety copy now', style: TextStyle(color: goldTxt, fontWeight: FontWeight.w700)),
        )),
      ),
      SizedBox(height: 12),
      if (c == null) Padding(padding: EdgeInsets.all(20), child: Center(child: Text('Loading…', style: TextStyle(color: faint))))
      else if (c.isEmpty) Padding(padding: EdgeInsets.all(20), child: Center(child: Text('No safety copies yet.', style: TextStyle(color: faint))))
      else ...[
        SettingsGroup(rows: [
          for (int i = 0; i < c.length; i++)
            () {
              final missing = c[i].ids.where((id) => !have.contains(id)).length;
              return SettingsRow(
                label: _when(c[i].ts),
                sub: '${c[i].count} workout${c[i].count == 1 ? '' : 's'} · ${c[i].kindLabel}${i == 0 ? ' · latest' : ''}${missing > 0 ? ' · $missing not on this phone' : ''}',
                trailing: missing > 0 ? SrAction('Restore', onTap: busy ? null : () => _restoreCopy(c[i])) : Text('Up to date', style: TextStyle(fontSize: 13, color: faint)),
              );
            }(),
        ]),
        Padding(padding: EdgeInsets.only(top: 10), child: Center(child: Text('Kept for your ${Safety.keep} most recent copies, on this phone only.', style: TextStyle(fontSize: 12.5, color: faint)))),
      ],
    ];
  }

  List<Widget> _exportPage() => [
        SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [_chip('7d', '7 days'), _chip('30d', '30 days'), _chip('3m', '3 months'), _chip('all', 'All')])),
        SizedBox(height: 12),
        Row(children: [
          for (final isFrom in [true, false]) ...[
            if (!isFrom) SizedBox(width: 10),
            Expanded(
              child: PressFx(child: GestureDetector(
                onTap: () => _pickDate(isFrom),
                child: Container(
                  padding: EdgeInsets.fromLTRB(12, 9, 12, 9),
                  decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(12)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(isFrom ? 'From' : 'TO', style: TextStyle(fontFamily: 'Figtree', fontSize: 12, color: faint, fontWeight: FontWeight.w700)),
                    SizedBox(height: 3),
                    Text(_ymd(isFrom ? from : to), style: TextStyle(fontWeight: FontWeight.w600)),
                  ]),
                ),
              )),
            ),
          ],
        ]),
        SectionTitle('Format', top: 16),
        for (final o in [('file', 'Backup file', 'Can be restored into the app later'), ('text', 'Readable text', 'To read, or paste into a chat')])
          PressFx(child: GestureDetector(
            onTap: () => setState(() => fmt = o.$1),
            child: Container(
              margin: EdgeInsets.only(bottom: 8),
              padding: EdgeInsets.all(13),
              decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(14), border: Border.all(color: fmt == o.$1 ? gold : line)),
              child: Row(children: [
                Container(width: 18, height: 18, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: fmt == o.$1 ? gold : faint, width: 2)), child: fmt == o.$1 ? Center(child: Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: gold))) : null),
                SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(o.$2, style: TextStyle(fontWeight: FontWeight.w700)), Text(o.$3, style: TextStyle(fontSize: 13, color: faint))])),
              ]),
            ),
          )),
        SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: PressFx(child: OutlinedButton(
              onPressed: busy ? null : () => _doExport(true),
              style: OutlinedButton.styleFrom(minimumSize: Size.fromHeight(46), side: BorderSide(color: line), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              child: Text('Copy', style: TextStyle(color: txt, fontWeight: FontWeight.w700)),
            )),
          ),
          SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: PressFx(child: FilledButton(
              onPressed: busy ? null : () => _doExport(false),
              style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Color(0xFF1A1300), minimumSize: Size.fromHeight(46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              child: Text(busy ? '…' : 'Save / Share', style: TextStyle(fontWeight: FontWeight.w800)),
            )),
          ),
        ]),
        SizedBox(height: 14),
        Center(
          child: Text.rich(TextSpan(children: [
            TextSpan(text: 'Only finished workouts are included. Need a spreadsheet? '),
            WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: PressFx(child: GestureDetector(
                onTap: busy ? null : () async {
                  final okk = await exportCsv(widget.data);
                  if (!okk) _snack(context, 'No finished workouts to export.');
                },
                child: Text('Export as CSV', style: TextStyle(fontSize: 12.5, color: goldTxt, fontWeight: FontWeight.w700)),
              )),
            ),
          ]), textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: faint)),
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final title = view == 'copies' ? 'SAFETY COPIES' : (view == 'export' ? 'EXPORT WORKOUTS' : 'Backup & restore');
    return PopScope(
      canPop: view == 'hub',
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => view = 'hub');
      },
      child: Scaffold(
        backgroundColor: bg,
        appBar: AppBar(
          backgroundColor: bg,
          elevation: 0,
          leading: view == 'hub' ? null : PressFx(child: IconButton(icon: Icon(Icons.arrow_back), onPressed: () => setState(() => view = 'hub'))),
          title: Text(title, style: TextStyle(fontFamily: 'Figtree', fontSize: 18, fontWeight: FontWeight.w600)),
        ),
        body: ListView(padding: EdgeInsets.fromLTRB(16, 6, 16, 30), children: view == 'copies' ? _copies() : (view == 'export' ? _exportPage() : _hub())),
      ),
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
          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Cancel'))),
          PressFx(child: TextButton(onPressed: c.text.trim().toUpperCase() == 'ERASE' ? () => Navigator.pop(ctx, true) : null, child: Text('Erase', style: TextStyle(color: Color(0xFFE5686B))))),
        ],
      ),
    ),
  );
  if (go != true || !context.mounted) return;
  try {
    await Safety.take(uid, 'before-erase');
    await Repo(uid).eraseAll();
    await GymPlaces.forget();
    _snack(context, 'All data erased.');
    onReload();
  } catch (_) {
    _snack(context, 'Could not erase. Check your internet and try again.');
  }
}

/// Log out. A guest's workouts cannot be opened again after this, so a guest is always asked first.
Future<void> confirmLogOut(BuildContext context, {VoidCallback? onSignUp}) async {
  if (!(FirebaseAuth.instance.currentUser?.isAnonymous ?? false)) return Push.logOut();
  final pick = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: panel,
      title: Text('Lose your guest workouts?'),
      content: Text('Guest workouts have no account to come back to. If you log out, they are gone for good. Sign up or log in to keep them.', style: TextStyle(fontSize: 13, color: dim, height: 1.4)),
      actions: [
        PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Cancel'))),
        PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, 'out'), child: Text('Log out and lose them', style: TextStyle(color: Color(0xFFE5686B))))),
        if (onSignUp != null) PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, 'signup'), child: Text('Sign up or log in'))),
      ],
    ),
  );
  if (pick == 'signup') onSignUp?.call();
  if (pick == 'out') await Push.logOut();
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
          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Cancel'))),
          PressFx(child: TextButton(
            onPressed: conf.text.trim().toUpperCase() == 'DELETE' && (!hasPw || pw.text.isNotEmpty) ? () => Navigator.pop(ctx, true) : null,
            child: Text('Delete', style: TextStyle(color: Color(0xFFE5686B))),
          )),
        ],
      ),
    ),
  );
  if (go != true || !context.mounted) return;
  try {
    if (hasPw && user.email != null) {
      await user.reauthenticateWithCredential(EmailAuthProvider.credential(email: user.email!, password: pw.text));
    } else if (user.providerData.any((p) => p.providerId == 'google.com')) {
      // Firebase only deletes a login that was just checked, so check it BEFORE anything is erased.
      final gc = await googleCredential();
      if (gc == null) return; // closed the Google box: nothing is deleted
      await user.reauthenticateWithCredential(gc);
    }
    await Repo(uid).deleteAllData();
    await GymStore.wipe();
    await user.delete();
    await FirebaseAuth.instance.signOut();
  } on FirebaseAuthException catch (e) {
    _snack(context, e.code == 'requires-recent-login' ? 'Sign out and back in, then try deleting again.' : (e.code == 'user-mismatch' ? 'That is a different Google account. Nothing was deleted.' : e.code == 'wrong-password' || e.code == 'invalid-credential' ? 'That password is not right.' : 'Could not delete the account. Try again.'));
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
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Padding(
        padding: EdgeInsets.fromLTRB(20, 16, 20, 16 + MediaQuery.of(ctx).viewInsets.bottom),
        child: SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Rate SaviorFit Logger', style: TextStyle(fontFamily: 'Figtree', fontSize: 18, fontWeight: FontWeight.w600, color: txt)),
            SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (int i = 1; i <= 5; i++) PressFx(child: IconButton(iconSize: 38, onPressed: () => set(() => stars = i), icon: Icon(i <= stars ? Icons.star_rounded : Icons.star_outline_rounded, color: i <= stars ? gold : faint))),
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
              child: PressFx(child: FilledButton(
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
              )),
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

  Widget _card(String label, String desc, bool sel, VoidCallback tap) => PressFx(child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: tap,
        child: Container(
          margin: EdgeInsets.only(bottom: 12),
          padding: EdgeInsets.fromLTRB(18, 16, 18, 16),
          decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(26), border: Border.all(color: sel ? gold : panel, width: 2)),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: txt)),
                Text(desc, style: TextStyle(fontSize: 15, height: 1.4, color: dim)),
              ]),
            ),
            Container(width: 30, height: 30, decoration: BoxDecoration(color: sel ? gold : panel2, shape: BoxShape.circle), child: sel ? Icon(Icons.check_rounded, size: 19, color: inkOnGold) : null),
          ]),
        ),
      ));

  Widget _page(String q, String sub, List<Widget> body) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(q, style: TextStyle(fontSize: 33, height: 1.1, letterSpacing: -.3, fontWeight: FontWeight.w700, color: txt)),
        SizedBox(height: 8),
        Text(sub, style: TextStyle(fontSize: 16, height: 1.4, color: dim)),
        SizedBox(height: 24),
        ...body,
      ]);

  Widget _body() {
    switch (step) {
      case 0:
        Widget b(IconData i, String say, int d) => PressFx(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => _bwStep(d), child: SizedBox(width: 74, height: 84, child: Icon(i, size: 27, color: txt, semanticLabel: say))));
        final st = TextStyle(fontSize: 40, height: 1.2, fontWeight: FontWeight.w700, color: txt);
        return _page('What\u2019s your bodyweight?', 'Used for bodyweight exercises, like pull-ups.', [
          Container(
            height: 84,
            decoration: cardDeco(),
            child: Row(children: [
              b(Icons.remove_rounded, 'Less', -1),
              Expanded(
                child: Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(minWidth: 46, maxWidth: 130),
                    child: IntrinsicWidth(
                      child: TextField(
                        controller: bw,
                        keyboardType: TextInputType.numberWithOptions(decimal: true),
                        textAlign: TextAlign.center,
                        style: st,
                        decoration: InputDecoration(hintText: widget.data.unit == 'lb' ? '155' : '70', hintStyle: st.copyWith(color: dim.withOpacity(.45)), isCollapsed: true, border: InputBorder.none),
                      ),
                    ),
                  ),
                  SizedBox(width: 6),
                  Text(widget.data.unit, style: TextStyle(fontSize: 18, color: dim)),
                ]),
              ),
              b(Icons.add_rounded, 'More', 1),
            ]),
          ),
        ]);
      case 1:
        return _page('What\u2019s your main goal?', 'We suggest reps that fit it.', [
          _card('Strength', 'Max power', goal == 'strength', () => setState(() => goal = 'strength')),
          _card('Muscle size', 'Grow bigger', goal == 'hypertrophy', () => setState(() => goal = 'hypertrophy')),
          _card('Endurance', 'Stamina', goal == 'endurance', () => setState(() => goal = 'endurance')),
        ]);
      case 2:
        return _page('How long have you trained?', 'So your first plan fits you.', [
          _card('Beginner', 'New to the gym', level == 'beginner', () => setState(() => level = 'beginner')),
          _card('Intermediate', 'Been at it a while', level == 'intermediate', () => setState(() => level = 'intermediate')),
          _card('Advanced', 'Years of steady training', level == 'advanced', () => setState(() => level = 'advanced')),
        ]);
      case 3:
        return _page('How many days a week?', level == 'intermediate' || level == 'advanced' ? 'This decides how we split your muscles.' : 'Beginners start with a full-body plan.', [
          Row(children: [
            for (final n in [2, 3, 4, 5, 6]) ...[
              if (n > 2) SizedBox(width: 8),
              Expanded(
                child: PressFx(child: GestureDetector(
                  onTap: () => setState(() => days = n),
                  child: Container(
                    height: 72,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: days == n ? gold : panel, borderRadius: BorderRadius.circular(20)),
                    child: Text('$n', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: days == n ? inkOnGold : txt)),
                  ),
                )),
              ),
            ],
          ]),
        ]);
      default:
        final t = _tpl();
        return _page('Your starting plan', _canLoad ? 'Picked from your answers, ready to log.' : 'You already have sets logged today, so nothing is loaded over them.', [
          if (t != null)
            Container(
              padding: EdgeInsets.fromLTRB(18, 0, 18, 6),
              decoration: cardDeco(),
              child: Column(children: [
                Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(t.label, style: disp(27)),
                      SizedBox(height: 4),
                      Text(muscleWords([for (final e in t.exercises) e.muscle]), style: TextStyle(fontSize: 15, height: 1.4, color: dim)),
                    ]),
                  ),
                  SizedBox(width: 118, height: 190, child: BodyStage(id: t.key, look: lookOf([for (final e in t.exercises) (e.muscle, e.sets ?? 3)]), fill: .9)),
                ]),
                for (final e in t.exercises)
                  Container(
                    constraints: BoxConstraints(minHeight: 58),
                    decoration: BoxDecoration(border: Border(top: BorderSide(color: line))),
                    child: Row(children: [
                      if (ExPic.has(e.name)) ...[ExPic(name: e.name, size: 42), SizedBox(width: 14)],
                      Expanded(child: Text(e.name, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: txt))),
                      if (e.sets != null) Text('${e.sets} sets', style: TextStyle(fontSize: 15, color: dim)),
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

  @override
  Widget build(BuildContext context) {
    final last = step == 4;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: EdgeInsets.fromLTRB(20, 12, 8, 0),
            child: Row(children: [
              Expanded(
                child: Semantics(
                  label: 'Step ${step + 1} of 5',
                  child: Row(children: [for (int i = 0; i < 5; i++) Expanded(child: AnimatedContainer(duration: Duration(milliseconds: 180), height: 6, margin: EdgeInsets.only(right: 6), decoration: BoxDecoration(color: i <= step ? gold : panel2, borderRadius: BorderRadius.circular(3))))]),
                ),
              ),
              TextButton(onPressed: busy ? null : () => Navigator.pop(context, false), child: Text('Skip', style: TextStyle(color: dim))),
            ]),
          ),
          Expanded(child: SingleChildScrollView(key: ValueKey(step), padding: EdgeInsets.fromLTRB(16, 20, 16, 20), child: _body())),
          Padding(
            padding: EdgeInsets.fromLTRB(16, 10, 16, 14),
            child: Row(children: [
              if (step > 0) ...[TileBtn('Back', card: true, onTap: busy ? null : () => setState(() => step--)), SizedBox(width: 10)],
              Expanded(child: TileBtn(busy ? 'One moment\u2026' : (last ? (_canLoad ? 'Load this plan' : 'Save') : 'Next'), onTap: busy ? null : (last ? _finish : () => setState(() => step++)))),
            ]),
          ),
        ]),
      ),
    );
  }
}
