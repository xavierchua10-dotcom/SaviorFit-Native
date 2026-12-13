import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'ai.dart';
import 'ex_lib.dart';
import 'models.dart';
import 'pro.dart';
import 'repo.dart';
import 'theme.dart';
import 'tips.dart';

class _Msg {
  _Msg(this.mine, this.text, {this.pending = false, this.undo});
  final bool mine;
  String text;
  bool pending;
  Future<void> Function()? undo;
}

class _Chip {
  const _Chip(this.label, this.value, {this.action});
  final String label;
  final String value;
  final String? action; // 'bug' opens Instagram
}

const _dailyLimit = 60;
const _bugHandle = '@saviorfitlogger.app';
const _bugUrl = 'https://www.instagram.com/saviorfitlogger.app/';
const _darkBg = Color(0xFF111216);

/// Log Assistant. Same AI as the web app. It answers, and it can log sets for you (with Undo).
class AssistantScreen extends StatefulWidget {
  AssistantScreen({super.key, required this.data, required this.uid, required this.onData, required this.onReload, this.onGoTab});
  final UserData data;
  final String uid;
  final void Function(UserData) onData;
  final Future<void> Function() onReload;
  final void Function(int tab)? onGoTab;
  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  final msgs = <_Msg>[];
  final ctl = TextEditingController();
  final scroll = ScrollController();
  late UserData _data = widget.data;
  bool busy = false;
  int _left = _dailyLimit;
  int? _pendingTab; // "Take me there?" waiting for yes / no
  final _used = <String>{};
  Repo get repo => Repo(widget.uid);

  String get _remKey => 'sfl_chat_ai_rem_${widget.uid}';
  String get _histKey => 'sfl_chat_hist_${widget.uid}';

  static const _tabNames = ['log', 'history', 'insight', 'progress', 'profile'];

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    try {
      final p = await SharedPreferences.getInstance();
      final r = p.getString(_remKey);
      if (r != null) {
        final o = jsonDecode(r);
        if (o is Map && o['d'] == DateTime.now().toIso8601String().substring(0, 10) && o['n'] is num) _left = (o['n'] as num).toInt();
      }
      final h = p.getString(_histKey);
      if (h != null) {
        final o = jsonDecode(h);
        if (o is Map && o['m'] is List && DateTime.now().millisecondsSinceEpoch - ((o['t'] as num?)?.toInt() ?? 0) < 24 * 3600 * 1000) {
          for (final m in o['m'] as List) {
            if (m is Map && m['text'] is String) msgs.add(_Msg(m['role'] == 'user', m['text'] as String));
          }
        }
      }
    } catch (_) {}
    if (msgs.isEmpty) msgs.add(_Msg(false, 'Ask me about an exercise, your training, or how to log. You can also say things like "bench 60 x 10" and I will log it.'));
    if (mounted) setState(() {});
  }

  Future<void> _saveRem() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_remKey, jsonEncode({'d': DateTime.now().toIso8601String().substring(0, 10), 'n': _left}));
    } catch (_) {}
  }

  Future<void> _saveHist() async {
    try {
      final p = await SharedPreferences.getInstance();
      final keep = msgs.where((m) => !m.pending && m.text.isNotEmpty).toList();
      final last = keep.length > 30 ? keep.sublist(keep.length - 30) : keep;
      await p.setString(_histKey, jsonEncode({'t': DateTime.now().millisecondsSinceEpoch, 'm': [for (final m in last) {'role': m.mine ? 'user' : 'bot', 'text': m.text.length > 1200 ? m.text.substring(0, 1200) : m.text}]}));
    } catch (_) {}
  }

  bool get _hasUserMsg => msgs.any((m) => m.mine);

  List<_Chip> get _chips {
    if (_pendingTab != null) return const [_Chip('Take me there', 'yes'), _Chip('Not now', 'no')];
    final all = const [
      _Chip('What’s my next workout?', 'what’s my next workout'),
      _Chip('My PRs', 'my prs'),
      _Chip('Recap this week', 'stats this week'),
    ];
    final bug = const _Chip('Report a bug', 'report a bug');
    if (!_hasUserMsg) return [...all, bug];
    final fresh = all.where((c) => !_used.contains(c.value)).toList();
    return [if (fresh.isNotEmpty) fresh.first, if (!_used.contains(bug.value)) bug];
  }

  void _down() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scroll.hasClients) scroll.animateTo(0, duration: Duration(milliseconds: 200), curve: Curves.easeOut);
      });

  void _add(_Msg m) {
    setState(() => msgs.add(m));
    _down();
    _saveHist();
  }

  // ---------- local answers (no AI question used) ----------

  String _prsText() {
    final d = _data;
    final best = <String, ({double e, SetEntry st})>{};
    final count = <String, int>{};
    for (final s in d.done) {
      for (final e in s.exercises) {
        if (e.cardio || Eff.isHold(e.name)) continue;
        for (final st in e.sets) {
          final k = e.name;
          count[k] = (count[k] ?? 0) + 1;
          final v = e1rm(Eff.load(e.name, st.kg), st.reps);
          if (best[k] == null || v > best[k]!.e) best[k] = (e: v, st: st);
        }
      }
    }
    if (best.isEmpty) return 'No lifts logged yet. Log a few sets and I will show your best ones here.';
    final names = best.keys.toList()..sort((a, b) => (count[b] ?? 0).compareTo(count[a] ?? 0));
    final lines = [
      for (final n in names.take(5)) '• $n: ${d.w(best[n]!.st.kg)} ${d.unit} × ${best[n]!.st.reps} (est. 1RM ${d.w(best[n]!.e)} ${d.unit})'
    ];
    return 'Your best lifts, from the exercises you train most:\n${lines.join('\n')}';
  }

  String _statsText() {
    final d = _data;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
    final list = d.done.where((s) => s.when != null && !s.when!.isBefore(start)).toList();
    if (list.isEmpty) return 'Nothing logged this week yet. Start a workout and I will recap it here.';
    final sets = list.fold<int>(0, (a, s) => a + s.setCount);
    final vol = list.fold<double>(0, (a, s) => a + s.volumeKg);
    final prs = list.fold<int>(0, (a, s) => a + s.exercises.fold<int>(0, (b, e) => b + e.sets.where((x) => x.isPR).length));
    return 'This week: ${list.length} workout${list.length == 1 ? '' : 's'}, $sets sets, ${d.vol(vol)} lifted${prs > 0 ? ', $prs new PR${prs == 1 ? '' : 's'}' : ''}.';
  }

  String _nextText() {
    final d = _data;
    if (!d.isPro) return 'Next-workout targets are part of Pro. Open the Profile tab to see the plans.';
    final act = d.active;
    List<String> names;
    String head;
    final planned = act == null ? <Exercise>[] : act.exercises.where((e) => !e.cardio).toList();
    if (planned.isNotEmpty) {
      names = [for (final e in planned) e.name];
      head = 'Your targets for today’s workout:';
    } else if (d.done.isNotEmpty) {
      final last = d.done.first;
      names = [for (final e in last.exercises) if (e.sets.isNotEmpty && !e.cardio) e.name];
      head = 'Next up, based on your last workout (${last.title}):';
    } else {
      return 'No workouts yet. Log one and I will set your targets for next time.';
    }
    final lines = <String>[];
    for (final n in names.take(8)) {
      final ex = mostRecentEntry(d, n);
      final tip = ex == null ? null : overloadTip(d, ex);
      lines.add('• $n: ${tip == null ? 'start light and find a weight you can control' : tip.target}');
    }
    return lines.isEmpty ? 'No exercises to plan yet.' : '$head\n${lines.join('\n')}';
  }

  // ---------- logging from chat ----------

  Exercise _copy(Exercise e, List<SetEntry> sets) => Exercise(
        id: e.id,
        name: e.name,
        muscle: e.muscle,
        target: e.target,
        sets: sets,
        cardio: e.cardio,
        cardioCount: e.cardioCount,
        warmups: e.warmups,
        cardioList: e.cardioList,
        coach: e.coach,
        supersetWith: e.supersetWith,
      );

  void _bg(Future<void> Function() op) {
    op().catchError((e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save: $e')));
      }
      widget.onReload();
    });
  }

  void _put(WorkoutSession s) {
    _data = _data.withSession(s);
    widget.onData(_data);
  }

  /// Returns the reply text and an Undo, or null if it could not log.
  ({String text, Future<void> Function() undo})? _applySets(String name, List<({double kg, int reps})> sets) {
    final s = _data.active;
    if (s == null) return null;
    final low = name.trim().toLowerCase();
    Exercise? ex;
    for (final e in s.exercises) {
      if (!e.cardio && e.name.toLowerCase() == low) ex = e;
    }
    if (ex == null) {
      for (final e in s.exercises) {
        if (!e.cardio && e.name.isNotEmpty && (e.name.toLowerCase().contains(low) || low.contains(e.name.toLowerCase()))) {
          ex = e;
          break;
        }
      }
    }
    var sess = s;
    var added = false;
    if (ex == null) {
      final lib = ExLib.all.where((x) => !x.cardio && x.name.toLowerCase() == low).toList();
      final exId = newId();
      final nm = lib.isEmpty ? name.trim() : lib.first.name;
      final mu = lib.isEmpty ? '' : lib.first.muscle;
      ex = Exercise(id: exId, name: nm, muscle: mu, target: null, sets: []);
      sess = WorkoutSession(id: s.id, name: s.name, when: s.when, active: s.active, coach: s.coach, exercises: [...s.exercises, ex]);
      added = true;
      _bg(() => repo.addExercise(s.id, exId, nm, mu));
    }
    final exName = ex.name;
    final exId = ex.id;
    final ids = <String>[];
    final lines = <String>[];
    var cur = ex;
    for (final st in sets) {
      final pr = _data.withSession(sess).prKind(exName, st.kg, st.reps);
      final id = newId();
      ids.add(id);
      cur = _copy(cur, [...cur.sets, SetEntry(roundNice(st.kg), st.reps, id, pr != null, pr, null, DateTime.now())]);
      sess = WorkoutSession(id: sess.id, name: sess.name, when: sess.when, active: sess.active, coach: sess.coach, exercises: [for (final e in sess.exercises) e.id == exId ? cur : e]);
      lines.add('${_data.w(st.kg)} ${_data.unit} × ${st.reps}${pr != null ? ' — new PR!' : ''}');
      final stc = st;
      final pid = id;
      final prc = pr;
      _bg(() => repo.addSet(s.id, exId, pid, stc.kg, stc.reps, prType: prc));
    }
    _put(sess);
    final sid = s.id;
    Future<void> undo() async {
      final now = _data.active;
      if (now == null || now.id != sid) return;
      var list = [for (final e in now.exercises) e];
      final target = list.where((e) => e.id == exId).toList();
      if (target.isEmpty) return;
      final left = target.first.sets.where((x) => !ids.contains(x.id)).toList();
      if (added && left.isEmpty) {
        list = list.where((e) => e.id != exId).toList();
        _bg(() => repo.deleteExercise(sid, exId));
      } else {
        list = [for (final e in list) e.id == exId ? _copy(e, left) : e];
        for (final id in ids) {
          _bg(() => repo.deleteSet(sid, exId, id));
        }
      }
      _put(WorkoutSession(id: now.id, name: now.name, when: now.when, active: now.active, coach: now.coach, exercises: list));
    }

    return (text: 'Logged $exName:\n${lines.join('\n')}', undo: undo);
  }

  // ---------- sending ----------

  Future<void> _send([String? preset]) async {
    final t = (preset ?? ctl.text).trim();
    if (t.isEmpty || busy) return;
    ctl.clear();
    final low = t.toLowerCase().replaceAll('’', "'");
    _used.add(low);
    _add(_Msg(true, t));

    // answers that need no AI question
    if (_pendingTab != null && RegExp(r'^(yes|yeah|yep|ok|okay|sure|take me there)\b').hasMatch(low)) {
      final tab = _pendingTab!;
      _pendingTab = null;
      _go(tab);
      return;
    }
    if (_pendingTab != null && RegExp(r'^(no|nope|not now|nah)\b').hasMatch(low)) {
      setState(() => _pendingTab = null);
      _add(_Msg(false, 'No problem. Ask me anything else.'));
      return;
    }
    _pendingTab = null;
    if (RegExp(r"(next workout|what'?s next|my targets)").hasMatch(low) && low.split(' ').length <= 5) {
      _add(_Msg(false, _nextText()));
      return;
    }
    if (RegExp(r'^(my )?prs?$|^show (my )?prs?$|^my records$|^personal records$').hasMatch(low)) {
      _add(_Msg(false, _prsText()));
      return;
    }
    if (RegExp(r'^(stats|recap)( this week)?$|^stats this week$|^recap this week$').hasMatch(low)) {
      _add(_Msg(false, _statsText()));
      return;
    }
    if (RegExp(r'bug').hasMatch(low) && low.split(' ').length <= 4) {
      _add(_Msg(false, 'Found a bug? Send it to $_bugHandle on Instagram, with a screenshot if you can. Thank you!'));
      return;
    }

    final recent = msgs.where((m) => !m.pending).toList();
    final prev = recent.length > 1 ? recent.sublist(0, recent.length - 1) : <_Msg>[];
    final last10 = prev.length > 10 ? prev.sublist(prev.length - 10) : prev;
    final thinking = _Msg(false, 'Thinking…', pending: true);
    setState(() {
      msgs.add(thinking);
      busy = true;
    });
    _down();
    final s = _data.active;
    final d = _data;
    final context0 = {
      'loggedExercises': s == null
          ? <String>[]
          : [
              for (final e in s.exercises)
                e.cardio ? '${e.name}: ${e.cardioCount} cardio entries' : '${e.name}${e.sets.isEmpty ? '' : ' | today: ${e.sets.asMap().entries.map((x) => 'set ${x.key + 1} ${d.w(x.value.kg)}${d.unit}×${x.value.reps}').join(', ')}'}'
            ],
      'sessionName': s?.name ?? '',
      'unit': d.unit,
      'recentMessages': [for (final m in last10) {'role': m.mine ? 'user' : 'model', 'text': m.text}],
      'rememberedNotes': <String>[],
      'currentTab': 'log',
    };
    var reply = '';
    Map<String, dynamic>? r;
    try {
      r = await callFn('chatAssistant', {'message': t, 'context': context0});
      reply = '${r['reply'] ?? 'Got it.'}';
      final rem = r['remaining'];
      if (rem is num) {
        _left = rem.toInt();
        _saveRem();
      }
    } catch (e) {
      reply = fnError(e);
    }
    if (!mounted) return;
    msgs.remove(thinking);
    busy = false;
    final intent = r == null ? '' : '${r['intent'] ?? ''}';
    if (r != null && intent == 'log_set') {
      final sets = <({double kg, int reps})>[];
      void take(dynamic kg, dynamic reps) {
        if (kg is num && reps is num && reps > 0) sets.add((kg: kg.toDouble(), reps: reps.toInt()));
      }

      take(r['weightKg'], r['reps']);
      if (r['extraSets'] is List) {
        for (final x in r['extraSets'] as List) {
          if (x is Map) take(x['weightKg'], x['reps']);
        }
      }
      final ex = '${r['exercise'] ?? ''}'.trim();
      if (ex.isEmpty || sets.isEmpty) {
        _add(_Msg(false, reply));
        return;
      }
      if (_data.active == null) {
        _add(_Msg(false, 'No workout is open. Start one on the Log tab, then tell me the set again.'));
        return;
      }
      final done = _applySets(ex, sets);
      _add(done == null ? _Msg(false, reply) : _Msg(false, done.text, undo: done.undo));
      return;
    }
    if (r != null && (intent == 'navigate' || intent == 'suggest_navigate') && r['target'] != null) {
      final i = _tabNames.indexOf('${r['target']}'.toLowerCase());
      if (i >= 0) {
        if (intent == 'navigate') {
          _add(_Msg(false, reply));
          _go(i);
        } else {
          _pendingTab = i;
          _add(_Msg(false, reply));
        }
        return;
      }
    }
    if (r != null && intent == 'show_prs') {
      _add(_Msg(false, _prsText()));
      return;
    }
    if (r != null && intent == 'show_stats') {
      _add(_Msg(false, _statsText()));
      return;
    }
    if (r != null && intent == 'next_workout') {
      _add(_Msg(false, _nextText()));
      return;
    }
    _add(_Msg(false, reply));
  }

  void _go(int tab) {
    if (widget.onGoTab != null) {
      Navigator.of(context).pop();
      widget.onGoTab!(tab);
    } else {
      _add(_Msg(false, 'Open the ${const ['Log', 'History', 'Insight', 'Progress', 'Profile'][tab]} tab at the bottom.'));
    }
  }

  Future<void> _undo(_Msg m) async {
    final u = m.undo;
    if (u == null) return;
    setState(() => m.undo = null);
    await u();
    _add(_Msg(false, 'Undone.'));
  }

  // ---------- look ----------

  Color get _pageBg => Pal.light ? bg : _darkBg;

  Widget _avatar() => Container(
        width: 44,
        height: 44,
        margin: EdgeInsets.only(right: 10),
        decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.black, border: Border.all(color: gold, width: 1.4)),
        child: ClipOval(child: Image.asset('assets/logo-mark.png', fit: BoxFit.cover, errorBuilder: (_, __, ___) => SizedBox.shrink())),
      );

  Widget _bubble(_Msg m) {
    final w = MediaQuery.of(context).size.width;
    if (m.mine) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: EdgeInsets.only(bottom: 12, left: 48),
          padding: EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          constraints: BoxConstraints(maxWidth: w * .8),
          decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.only(topLeft: Radius.circular(22), topRight: Radius.circular(22), bottomLeft: Radius.circular(22), bottomRight: Radius.circular(6))),
          child: Text(m.text, style: TextStyle(color: Colors.black, fontSize: 16, height: 1.35, fontWeight: FontWeight.w500)),
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.only(bottom: 12, right: 24),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        _avatar(),
        Flexible(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              padding: EdgeInsets.symmetric(horizontal: 18, vertical: 13),
              constraints: BoxConstraints(maxWidth: w * .74),
              decoration: BoxDecoration(color: Pal.light ? panel : Color(0xFF262A36), borderRadius: BorderRadius.only(topLeft: Radius.circular(22), topRight: Radius.circular(22), bottomRight: Radius.circular(22), bottomLeft: Radius.circular(6)), border: Border.all(color: line.withOpacity(.6))),
              child: Text(m.text, style: TextStyle(color: m.pending ? dim : txt, fontSize: 16, height: 1.4, fontStyle: m.pending ? FontStyle.italic : FontStyle.normal)),
            ),
            if (m.undo != null)
              GestureDetector(
                onTap: () => _undo(m),
                child: Container(
                  margin: EdgeInsets.only(top: 6),
                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(color: gold.withOpacity(.10), borderRadius: BorderRadius.circular(18), border: Border.all(color: gold.withOpacity(.4))),
                  child: Text('Undo', style: TextStyle(color: gold, fontWeight: FontWeight.w700, fontSize: 13)),
                ),
              ),
          ]),
        ),
      ]),
    );
  }

  Widget _chipRow() {
    final chips = _chips;
    if (chips.isEmpty || busy) return SizedBox.shrink();
    return SizedBox(
      height: 58,
      child: ListView(scrollDirection: Axis.horizontal, padding: EdgeInsets.fromLTRB(16, 8, 16, 8), children: [
        for (final c in chips)
          GestureDetector(
            onTap: () => c.value == 'report a bug' ? _bugTap() : _send(c.value),
            child: Container(
              margin: EdgeInsets.only(right: 10),
              padding: EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: gold.withOpacity(.08), borderRadius: BorderRadius.circular(22), border: Border.all(color: gold.withOpacity(.4))),
              child: Row(children: [
                Icon(Icons.bolt_outlined, size: 18, color: gold),
                SizedBox(width: 8),
                Text(c.label, style: TextStyle(color: Pal.light ? txt : Color(0xFFF5C566), fontWeight: FontWeight.w700, fontSize: 15)),
              ]),
            ),
          ),
      ]),
    );
  }

  Future<void> _bugTap() async {
    _used.add('report a bug');
    _add(_Msg(true, 'Report a bug'));
    _add(_Msg(false, 'Found a bug? Send it to $_bugHandle on Instagram, with a screenshot if you can. Thank you!'));
    try {
      await launchUrl(Uri.parse(_bugUrl), mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final low = _left <= 10;
    return Scaffold(
      backgroundColor: _pageBg,
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Row(children: [
              Container(width: 4, height: 30, decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(2))),
              SizedBox(width: 12),
              Expanded(child: Text('ASSISTANT', style: TextStyle(fontFamily: 'Oswald', fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: 3))),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(color: (low ? Color(0xFFC1443C) : gold).withOpacity(.12), borderRadius: BorderRadius.circular(22), border: Border.all(color: (low ? Color(0xFFC1443C) : gold).withOpacity(.6))),
                child: Text('$_left/$_dailyLimit AI', style: TextStyle(fontFamily: 'JBMono', fontSize: 15, fontWeight: FontWeight.w700, color: low ? Color(0xFFE0645C) : gold, letterSpacing: 1)),
              ),
              SizedBox(width: 10),
              GestureDetector(
                onTap: () => Navigator.of(context).pop(),
                child: Container(width: 52, height: 52, decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: line)), child: Icon(Icons.close, size: 26)),
              ),
            ]),
          ),
          Divider(height: 1, color: line.withOpacity(.6)),
          Expanded(
            child: Stack(children: [
              Center(child: Opacity(opacity: Pal.light ? .08 : .07, child: Image.asset('assets/logo-mark.png', width: MediaQuery.of(context).size.width * .72, errorBuilder: (_, __, ___) => SizedBox.shrink()))),
              ListView(
                controller: scroll,
                reverse: true,
                padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                children: [for (final m in msgs.reversed) _bubble(m)],
              ),
            ]),
          ),
          _chipRow(),
          Divider(height: 1, color: line.withOpacity(.6)),
          Padding(
            padding: EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: ctl,
                  onSubmitted: (_) => _send(),
                  textInputAction: TextInputAction.send,
                  style: TextStyle(fontSize: 17),
                  decoration: InputDecoration(
                    hintText: 'Type here…',
                    hintStyle: TextStyle(color: faint),
                    filled: true,
                    fillColor: Pal.light ? panel2 : Color(0xFF1B1E26),
                    contentPadding: EdgeInsets.symmetric(horizontal: 22, vertical: 16),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide(color: line)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide(color: line)),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide(color: gold.withOpacity(.7))),
                  ),
                ),
              ),
              SizedBox(width: 10),
              GestureDetector(
                onTap: busy ? null : _send,
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: Pal.light ? panel2 : Color(0xFF262A36), border: Border.all(color: line)),
                  child: Icon(Icons.send_outlined, size: 24, color: busy ? faint : gold),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
