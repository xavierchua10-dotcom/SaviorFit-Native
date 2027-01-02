import 'package:flutter/material.dart';

import 'brief.dart';
import 'ex_lib.dart';
import 'ex_pic.dart';
import 'export.dart';
import 'free_limit.dart';
import 'routines_screen.dart';
import 'models.dart';
import 'pro.dart';
import 'receipt.dart';
import 'repo.dart';
import 'theme.dart';
import 'widgets.dart';

const _red = Color(0xFFE5686B);

/// Workouts being deleted right now. History hides them at once, before the server has answered.
final ValueNotifier<Set<String>> hiddenSessions = ValueNotifier<Set<String>>(<String>{});
void _hide(String id, bool on) {
  final n = {...hiddenSessions.value};
  on ? n.add(id) : n.remove(id);
  hiddenSessions.value = n;
}

void _say(BuildContext c, String m) {
  ScaffoldMessenger.of(c).hideCurrentSnackBar();
  ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));
}

/// The ⋮ menu on a session: Edit, Share, Repeat, Save as routine, Delete.
Future<void> showSessionMenu(
  BuildContext context, {
  required UserData data,
  required WorkoutSession s,
  required String uid,
  required Future<void> Function() onReload,
  required VoidCallback onGoLog,
  bool popAfter = false,
}) async {
  final act = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: panel,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(height: 8),
        for (final r in const [
          ['edit', 'Edit session', Icons.edit_outlined],
          ['share', 'Share workout', Icons.ios_share],
          ['print', 'Print PDF', Icons.print_outlined],
          ['printpro', 'Print PDF Pro', Icons.workspace_premium_outlined],
          ['repeat', 'Repeat', Icons.repeat],
          ['routine', 'Save as routine', Icons.bookmark_border],
          ['delete', 'Delete session', Icons.delete_outline],
        ])
          ListTile(
            leading: Icon(r[2] as IconData, color: r[0] == 'delete' ? _red : dim),
            title: Text(r[1] as String, style: TextStyle(fontWeight: FontWeight.w600, color: r[0] == 'delete' ? _red : txt)),
            onTap: () => Navigator.pop(ctx, r[0] as String),
          ),
        SizedBox(height: 6),
      ]),
    ),
  );
  if (act == null || !context.mounted) return;
  final repo = Repo(uid);
  switch (act) {
    case 'edit':
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => SessionEditScreen(data: data, s: s, uid: uid)));
      await onReload();
      if (popAfter && context.mounted) Navigator.of(context).pop();
      break;
    case 'share':
      await shareWorkout(data, s);
      break;
    case 'print':
      await printSessionPdf(context, data, s, pro: false);
      break;
    case 'printpro':
      if (!data.isPro) {
        _say(context, 'Print PDF Pro is a Pro feature. See Profile > Plan.');
        return;
      }
      await printSessionPdf(context, data, s, pro: true);
      break;
    case 'repeat':
      final a = data.active;
      if (a != null && a.exercises.any((e) => e.sets.isNotEmpty || e.cardioCount > 0)) {
        _say(context, 'Finish today’s workout first, then repeat this one.');
        return;
      }
      try {
        await repo.startWith(s.title, [for (final e in s.exercises) {'name': e.name, 'muscle': e.muscle, 'kind': e.cardio ? 'cardio' : null}], reuseId: a?.id);
        Brief.log('Started new session repeating "${s.title}"', 'History');
        await onReload();
        if (popAfter && context.mounted) Navigator.of(context).pop();
        onGoLog();
      } on SaveException catch (e) {
        if (context.mounted) _say(context, e.message);
      } catch (_) {
        if (context.mounted) _say(context, 'Could not start. Check your internet.');
      }
      break;
    case 'routine':
      final now = latestData ?? data;
      if (routinesFull(now)) {
        final act = await showRoutinesFull(context, now.routines.length);
        if (!context.mounted) return;
        Future<void> pro() => openProPage(context, latestData ?? data, uid, (_) => onReload(), onReload);
        if (act == 'pro') await pro();
        if (act == 'manage') {
          await Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => RoutinesScreen(
              routines: now.routines,
              canStart: false,
              onPro: pro,
              onDelete: (r) async {
                try {
                  await repo.deleteRoutine(r.id);
                  await onReload();
                  return true;
                } on SaveException catch (e) {
                  if (context.mounted) _say(context, e.message);
                } catch (_) {
                  if (context.mounted) _say(context, 'Could not delete. Check your internet.');
                }
                return false;
              },
            ),
          ));
        }
        return;
      }
      final c = TextEditingController(text: s.title);
      final name = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: panel,
          title: Text('Save as routine'),
          content: TextField(controller: c, autofocus: true, decoration: InputDecoration(hintText: 'Routine name')),
          actions: [
            PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Cancel'))),
            PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: Text('Save'))),
          ],
        ),
      );
      if (name == null || name.isEmpty || !context.mounted) return;
      try {
        await repo.saveRoutine(name, [for (final e in s.exercises) {'name': e.name, 'muscle': e.muscle, 'kind': e.cardio ? 'cardio' : null}]);
        Brief.log('Saved routine "$name" from "${s.title}"', 'History');
        await onReload();
        if (context.mounted) _say(context, 'Routine saved');
      } on SaveException catch (e) {
        if (context.mounted) _say(context, e.message);
      } catch (_) {
        if (context.mounted) _say(context, 'Could not save. Check your internet.');
      }
      break;
    case 'delete':
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: panel,
          title: Text('Delete ${s.title}?'),
          content: Text('This removes the whole session and everything logged in it. This can’t be undone.'),
          actions: [
            PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Cancel'))),
            PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Delete', style: TextStyle(color: _red)))),
          ],
        ),
      );
      if (yes != true || !context.mounted) return;
      // Gone from the screen right away. The save and the reload carry on behind it, and it comes back only if the save fails.
      final messenger = ScaffoldMessenger.of(context);
      void say(String m) {
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(SnackBar(content: Text(m)));
      }
      _hide(s.id, true);
      if (popAfter) Navigator.of(context).pop();
      try {
        await repo.deleteSession(s.id);
        Brief.log('Deleted session "${s.title}"', 'History');
        await onReload();
        _hide(s.id, false);
      } on SaveException catch (e) {
        _hide(s.id, false);
        say(e.message);
      } catch (_) {
        _hide(s.id, false);
        say('Could not delete. Check your internet.');
      }
      break;
  }
}

/// Pick a start and end date to narrow History. Returns null if cancelled, an empty range to clear.
Future<DateTimeRange?> pickHistoryRange(BuildContext context, DateTimeRange? cur) {
  final now = DateTime.now();
  return showDateRangePicker(
    context: context,
    firstDate: DateTime(now.year - 6),
    lastDate: DateTime(now.year, now.month, now.day),
    initialDateRange: cur,
    helpText: 'Show sessions between',
    saveText: 'Show',
    builder: (ctx, child) => Theme(
      data: Theme.of(ctx).copyWith(colorScheme: Pal.light ? const ColorScheme.light(primary: gold) : const ColorScheme.dark(primary: gold)),
      child: child!,
    ),
  );
}

/// Edit a finished session. Changes stay in a draft until Save (Cancel throws them away), like the web app.
class SessionEditScreen extends StatefulWidget {
  SessionEditScreen({super.key, required this.data, required this.s, required this.uid});
  final UserData data;
  final WorkoutSession s;
  final String uid;
  @override
  State<SessionEditScreen> createState() => _SessionEditState();
}

class _SessionEditState extends State<SessionEditScreen> {
  Map<String, dynamic>? draft;
  String? err;
  bool saving = false;
  bool dirty = false;
  final Set<String> open = {};
  final name = TextEditingController();
  late final Repo repo = Repo(widget.uid);

  UserData get d => widget.data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final raw = await repo.fetchRaw();
      final m = raw.sessions.where((x) => '${x['id']}' == widget.s.id).toList();
      if (m.isEmpty) {
        setState(() => err = 'That workout was not found.');
        return;
      }
      final copy = _clone(m.first) as Map<String, dynamic>;
      setState(() {
        draft = copy;
        name.text = '${copy['name'] ?? ''}';
      });
    } catch (_) {
      if (mounted) setState(() => err = 'Could not load this workout. Check your internet.');
    }
  }

  static dynamic _clone(dynamic v) {
    if (v is Map) return <String, dynamic>{for (final e in v.entries) '${e.key}': _clone(e.value)};
    if (v is List) return <dynamic>[for (final x in v) _clone(x)];
    return v;
  }

  List<Map<String, dynamic>> get _exs {
    final l = draft!['exercises'];
    return l is List ? [for (final e in l) if (e is Map) e as Map<String, dynamic>] : [];
  }

  List<Map<String, dynamic>> _sets(Map<String, dynamic> e) {
    final l = e['sets'];
    return l is List ? [for (final x in l) if (x is Map) x as Map<String, dynamic>] : [];
  }

  double _kg(dynamic v) => v is num ? v.toDouble() : (double.tryParse('$v') ?? 0);

  String _fmt(double kg) => d.w(kg);

  Future<bool> _leave() async {
    if (!dirty) return true;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: Text('Discard your changes?'),
        actions: [
          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Keep editing'))),
          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Discard', style: TextStyle(color: _red)))),
        ],
      ),
    );
    return yes == true;
  }

  Future<void> _save() async {
    if (draft == null || saving) return;
    setState(() => saving = true);
    try {
      final out = _clone(draft) as Map<String, dynamic>;
      final n = name.text.trim();
      if (n.isEmpty) {
        out.remove('name');
      } else {
        out['name'] = n.length > 60 ? n.substring(0, 60) : n;
      }
      await repo.replaceSession(widget.s.id, out);
      Brief.log('Edited session "${n.isEmpty ? 'Untitled session' : n}"', 'History');
      if (mounted) Navigator.of(context).pop();
    } on SaveException catch (e) {
      if (mounted) {
        setState(() => saving = false);
        _say(context, e.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() => saving = false);
        _say(context, 'Could not save. Check your internet.');
      }
    }
  }

  void _touch(VoidCallback f) => setState(() {
        f();
        dirty = true;
      });

  Future<void> _editSet(Map<String, dynamic> e, Map<String, dynamic>? st) async {
    final kgC = TextEditingController(text: st == null ? '' : _fmt(_kg(st['weightKg'])));
    final repsC = TextEditingController(text: st == null ? '' : '${st['reps'] ?? ''}');
    String? msg;
    final hold = Eff.isHold('${e['name'] ?? ''}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          backgroundColor: panel,
          title: Text(st == null ? 'Add set' : 'Edit set'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: kgC, keyboardType: TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: hold ? 'Weight (${d.unit}), 0 if none' : 'Weight (${d.unit})')),
            SizedBox(height: 8),
            TextField(controller: repsC, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: hold ? 'Seconds' : 'Reps')),
            if (msg != null) Padding(padding: EdgeInsets.only(top: 8), child: Text(msg!, style: TextStyle(color: _red, fontSize: 13))),
          ]),
          actions: [
            PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Cancel'))),
            PressFx(child: TextButton(
              onPressed: () {
                if (hold && kgC.text.trim().isEmpty) kgC.text = '0';
                final w = double.tryParse(kgC.text.trim().replaceAll(',', '.'));
                final r = int.tryParse(repsC.text.trim());
                if (w == null || w < 0 || w > 2000) return set(() => msg = 'Enter a weight (0 for bodyweight).');
                if (r == null || r < 1 || r > (hold ? 3600 : 999)) return set(() => msg = hold ? 'Enter seconds (1 to 3600).' : 'Enter reps (1 or more).');
                Navigator.pop(ctx, true);
              },
              child: Text('Save'),
            )),
          ],
        ),
      ),
    );
    if (ok != true) return;
    // Saved without changing anything: keep the set (and its PR badge) as it was.
    if (st != null && kgC.text == _fmt(_kg(st['weightKg'])) && repsC.text == '${st['reps'] ?? ''}') return;
    // weight text not touched: keep the exact saved weight
    final w = st != null && kgC.text == _fmt(_kg(st['weightKg'])) ? _kg(st['weightKg']) : double.parse(kgC.text.trim().replaceAll(',', '.')) / d.factor;
    final r = int.parse(repsC.text.trim());
    _touch(() {
      if (st != null) {
        st['weightKg'] = roundNice(w);
        st['reps'] = r;
        st['isPR'] = false;
        st.remove('prType');
      } else {
        final l = e['sets'];
        final list = l is List ? l : <dynamic>[];
        list.add({'id': newId(), 'weightKg': roundNice(w), 'reps': r, 'isPR': false, 'timestamp': isoNow()});
        e['sets'] = list;
      }
    });
  }

  Future<void> _addExercise() async {
    final pick = await pickExercise(context);
    if (pick == null) return;
    final id = newId();
    _touch(() {
      final l = draft!['exercises'];
      final list = l is List ? l : <dynamic>[];
      list.add({
        'id': id,
        'name': pick.name,
        'muscle': pick.muscle.isEmpty ? null : pick.muscle,
        'sets': <dynamic>[],
        'done': false,
        if (pick.cardio) ...{'kind': 'cardio', 'cardio': <dynamic>[]},
      });
      draft!['exercises'] = list;
      open.add(id);
    });
  }

  Future<void> _addCardio(Map<String, dynamic> e) async {
    final min = TextEditingController(), sec = TextEditingController(), dist = TextEditingController(), inc = TextEditingController();
    final mi = d.unit == 'lb';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: Text('Add cardio entry'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Expanded(child: TextField(controller: min, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'Min'))),
            SizedBox(width: 8),
            Expanded(child: TextField(controller: sec, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'Sec'))),
          ]),
          TextField(controller: dist, keyboardType: TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: mi ? 'Miles (optional)' : 'Km (optional)')),
          TextField(controller: inc, keyboardType: TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: 'Incline % (optional)')),
        ]),
        actions: [
          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Cancel'))),
          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Save'))),
        ],
      ),
    );
    if (ok != true) return;
    final total = (int.tryParse(min.text.trim()) ?? 0) * 60 + (int.tryParse(sec.text.trim()) ?? 0);
    if (total <= 0) {
      if (mounted) _say(context, 'Enter a time first.');
      return;
    }
    final dv = double.tryParse(dist.text.trim().replaceAll(',', '.'));
    final iv = double.tryParse(inc.text.trim().replaceAll(',', '.'));
    _touch(() {
      final l = e['cardio'];
      final list = l is List ? l : <dynamic>[];
      list.add({'id': newId(), 'durationSec': total, if (dv != null && dv > 0) 'distanceKm': mi ? dv / 0.621371 : dv, if (iv != null && iv > 0) 'inclinePct': iv, 'timestamp': isoNow()});
      e['cardio'] = list;
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _leave() && mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: bg,
          elevation: 0,
          leadingWidth: 84,
          leading: PressFx(child: TextButton(onPressed: () async { if (await _leave() && mounted) Navigator.of(context).pop(); }, child: Text('Cancel', style: TextStyle(color: dim, fontWeight: FontWeight.w600)))),
          centerTitle: true,
          title: Text('Edit session', style: TextStyle(fontFamily: 'Figtree', fontSize: 17, fontWeight: FontWeight.w600)),
          actions: [
            PressFx(child: TextButton(onPressed: draft == null || saving ? null : _save, child: Text(saving ? 'Saving…' : 'Save', style: TextStyle(color: goldTxt, fontWeight: FontWeight.w800)))),
          ],
        ),
        body: err != null
            ? Center(child: Padding(padding: EdgeInsets.all(24), child: Text(err!, style: TextStyle(color: dim), textAlign: TextAlign.center)))
            : draft == null
                ? Center(child: CircularProgressIndicator(color: gold))
                : ListView(padding: EdgeInsets.fromLTRB(14, 6, 14, 60), children: [
                    TextField(
                      controller: name,
                      maxLength: 60,
                      onChanged: (_) {
                        if (!dirty) setState(() => dirty = true);
                      },
                      decoration: InputDecoration(hintText: 'Untitled session', counterText: '', filled: true, fillColor: panel, enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: line)), focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: gold))),
                    ),
                    SizedBox(height: 6),
                    SectionTitle('Exercises', top: 12),
                    for (final e in _exs) _exCard(e),
                    SizedBox(height: 6),
                    OutlinedButton.icon(
                      onPressed: _addExercise,
                      icon: Icon(Icons.add, color: gold),
                      label: Text('Add exercise', style: TextStyle(color: goldTxt, fontWeight: FontWeight.w700)),
                      style: OutlinedButton.styleFrom(side: BorderSide(color: gold.withOpacity(.5)), padding: EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                    ),
                  ]),
      ),
    );
  }

  Widget _exCard(Map<String, dynamic> e) {
    final id = '${e['id']}';
    final isOpen = open.contains(id);
    final cardio = e['kind'] == 'cardio';
    final sets = _sets(e);
    final cl = e['cardio'] is List ? [for (final x in e['cardio'] as List) if (x is Map) x as Map<String, dynamic>] : <Map<String, dynamic>>[];
    final nm = '${e['name'] ?? 'Exercise'}';
    final vol = Eff.isHold(nm) ? 0.0 : sets.fold<double>(0, (a, s) => a + _kg(s['weightKg']) * ((s['reps'] is num) ? (s['reps'] as num).toDouble() : 0));
    return Container(
      margin: EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: isOpen ? gold.withOpacity(.4) : line)),
      child: Column(children: [
        PressFx(child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => setState(() => isOpen ? open.remove(id) : open.add(id)),
          child: Padding(
            padding: EdgeInsets.fromLTRB(12, 10, 6, 10),
            child: Row(children: [
              if (ExPic.has(nm)) ...[ExPic(name: nm, size: 40), SizedBox(width: 10)],
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(nm, style: TextStyle(fontFamily: 'Figtree', fontSize: 15, fontWeight: FontWeight.w600)),
                  SizedBox(height: 3),
                  Text(cardio ? '${cl.length} entr${cl.length == 1 ? 'y' : 'ies'}' : '${sets.length} set${sets.length == 1 ? '' : 's'}${vol > 0 ? ' · ${d.vol(vol)} ${d.unit}' : ''}', style: TextStyle(fontSize: 12.5, color: dim)),
                ]),
              ),
              if (isOpen)
                PressFx(child: IconButton(
                  icon: Icon(Icons.delete_outline, color: _red, size: 21),
                  onPressed: () async {
                    final yes = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        backgroundColor: panel,
                        title: Text('Remove $nm?'),
                        content: Text('It is removed from this session when you tap Save.'),
                        actions: [
                          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Cancel'))),
                          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Remove', style: TextStyle(color: _red)))),
                        ],
                      ),
                    );
                    if (yes == true) _touch(() => (draft!['exercises'] as List).removeWhere((x) => x is Map && '${x['id']}' == id));
                  },
                )),
              Icon(isOpen ? Icons.expand_less : Icons.expand_more, color: dim),
            ]),
          ),
        )),
        if (isOpen)
          Padding(
            padding: EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(children: [
              if (cardio)
                for (final c in cl)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(_cardioText(c), style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                    trailing: PressFx(child: IconButton(icon: Icon(Icons.close, color: dim, size: 19), onPressed: () => _touch(() => (e['cardio'] as List).removeWhere((x) => x is Map && '${x['id']}' == '${c['id']}')))),
                  )
              else
                for (int i = 0; i < sets.length; i++)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(radius: 12, backgroundColor: panel2, child: Text('${i + 1}', style: TextStyle(fontSize: 12.5, color: dim, fontWeight: FontWeight.w700))),
                    title: Text(Eff.isHold('${e['name'] ?? ''}') ? holdSet(_kg(sets[i]['weightKg']), (sets[i]['reps'] as num?)?.toInt() ?? 0, d.unit) : '${_fmt(_kg(sets[i]['weightKg']))} ${d.unit}  ×  ${sets[i]['reps']} reps', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                    onTap: () => _editSet(e, sets[i]),
                    trailing: PressFx(child: IconButton(icon: Icon(Icons.close, color: dim, size: 19), onPressed: () => _touch(() => (e['sets'] as List).removeWhere((x) => x is Map && '${x['id']}' == '${sets[i]['id']}')))),
                  ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => cardio ? _addCardio(e) : _editSet(e, null),
                  icon: Icon(Icons.add, color: gold, size: 18),
                  label: Text(cardio ? 'Add entry' : 'Add set', style: TextStyle(color: goldTxt, fontWeight: FontWeight.w700)),
                ),
              ),
            ]),
          ),
      ]),
    );
  }

  String _cardioText(Map<String, dynamic> c) {
    final sec = (c['durationSec'] is num) ? (c['durationSec'] as num).toInt() : 0;
    final km = (c['distanceKm'] is num) ? (c['distanceKm'] as num).toDouble() : 0.0;
    final inc = (c['inclinePct'] is num) ? (c['inclinePct'] as num).toDouble() : 0.0;
    final mi = d.unit == 'lb';
    return [
      '${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')} min',
      if (km > 0) '${((km * (mi ? 0.621371 : 1)) * 100).round() / 100} ${mi ? 'mi' : 'km'}',
      if (inc > 0) '${inc.toStringAsFixed(inc == inc.roundToDouble() ? 0 : 1)}% incline',
    ].join(' · ');
  }
}
