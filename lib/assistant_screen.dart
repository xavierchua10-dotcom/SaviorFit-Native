import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'widgets.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:url_launcher/url_launcher.dart';

import 'ai.dart';
import 'ex_lib.dart';
import 'models.dart';
import 'pro.dart';
import 'repo.dart';
import 'theme.dart';
import 'tips.dart';

typedef _NoteEx = ({String name, List<({double kg, int reps})> sets});

class _Msg {
  _Msg(this.mine, this.text, {this.pending = false, this.undo, this.photo, this.notes, this.nSets = 0});
  final bool mine;
  String text;
  bool pending;
  Future<void> Function()? undo;
  Uint8List? photo; // picture the person sent
  List<_NoteEx>? notes; // exercises read from a photo, waiting for "Log all"
  int nSets;
  bool notesDone = false;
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

  final stt.SpeechToText _stt = stt.SpeechToText();
  bool _listening = false;
  String _base = '';
  int _micGen = 0; // late speech results from an old listen are ignored
  Uint8List? _staged; // picture waiting to be sent
  final _picker = ImagePicker();

  @override
  void dispose() {
    try {
      _stt.cancel();
    } catch (_) {}
    ctl.dispose();
    scroll.dispose();
    super.dispose();
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  // ---------- microphone: words appear in the box while you speak; you press send ----------

  Future<void> _mic() async {
    if (_listening) {
      try {
        await _stt.stop();
      } catch (_) {}
      if (mounted) setState(() => _listening = false);
      return;
    }
    bool ok = false;
    try {
      ok = await _stt.initialize(
        onStatus: (st) {
          if ((st == 'done' || st == 'notListening') && mounted) setState(() => _listening = false);
        },
        onError: (e) {
          if (!mounted) return;
          setState(() => _listening = false);
          if (e.errorMsg != 'error_no_match' && e.errorMsg != 'error_speech_timeout') _snack('Mic problem: ${e.errorMsg}');
        },
      );
    } catch (_) {}
    if (!ok) {
      _snack('Could not use the microphone. Allow the microphone for SaviorFit in your phone settings.');
      return;
    }
    _base = ctl.text.trimRight();
    final gen = ++_micGen;
    setState(() => _listening = true);
    try {
      await _stt.listen(
        onResult: (r) {
          if (!mounted || gen != _micGen) return;
          final words = r.recognizedWords;
          final t = _base.isEmpty ? words : (words.isEmpty ? _base : '$_base $words');
          ctl.value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
          if (r.finalResult) setState(() => _listening = false);
        },
        listenFor: const Duration(seconds: 90),
        pauseFor: const Duration(seconds: 8),
        listenOptions: stt.SpeechListenOptions(partialResults: true, listenMode: stt.ListenMode.dictation, cancelOnError: true),
      );
    } catch (_) {
      if (mounted) setState(() => _listening = false);
      _snack('Could not start listening.');
    }
  }

  // ---------- "+" : a picture of your workout notes ----------

  Future<void> _plus() async {
    if (_listening) await _mic();
    final src = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(18, 16, 18, 18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('PICTURE OF YOUR WORKOUT NOTES', style: TextStyle(fontFamily: 'Oswald', fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: .8)),
            SizedBox(height: 4),
            Text('I read the sets from it and you choose what to log. Pro, 5 a day.', style: TextStyle(color: dim, fontSize: 13)),
            SizedBox(height: 10),
            ListTile(leading: Icon(Icons.photo_library_outlined, color: gold), title: Text('Choose from gallery'), onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
            ListTile(leading: Icon(Icons.photo_camera_outlined, color: gold), title: Text('Take a photo'), onTap: () => Navigator.pop(ctx, ImageSource.camera)),
          ]),
        ),
      ),
    );
    if (src == null) return;
    try {
      var f = await _picker.pickImage(source: src, maxWidth: 1600, maxHeight: 1600, imageQuality: 80);
      if (f == null) return;
      var bytes = await f.readAsBytes();
      if (base64Encode(bytes).length > 1400000) {
        f = await _picker.pickImage(source: src, maxWidth: 1280, maxHeight: 1280, imageQuality: 65) ?? f;
        bytes = await f.readAsBytes();
      }
      if (base64Encode(bytes).length > 1450000) {
        _snack('That picture is too big. Try a smaller one.');
        return;
      }
      if (mounted) setState(() => _staged = bytes);
    } catch (_) {
      _snack('Could not open the picture.');
    }
  }

  List<_NoteEx> _parseNotes(Map<String, dynamic> res) {
    final f = res['unit'] == 'lb' ? 0.45359237 : (res['unit'] == 'kg' ? 1.0 : (_data.unit == 'lb' ? 0.45359237 : 1.0));
    final out = <_NoteEx>[];
    final list = res['exercises'];
    if (list is! List) return out;
    for (final e in list.take(15)) {
      if (e is! Map || e['name'] is! String || (e['name'] as String).trim().isEmpty) continue;
      final sets = <({double kg, int reps})>[];
      final ss = e['sets'];
      if (ss is List) {
        for (final st in ss.take(20)) {
          if (st is! Map) continue;
          final w = st['weight'], r = st['reps'];
          if (w is! num || r is! num) continue;
          final reps = r.round();
          if (w < 0 || w > 1000 || reps < 1 || reps > 200) continue;
          sets.add((kg: (w * f * 100).round() / 100, reps: reps));
        }
      }
      if (sets.isNotEmpty) {
        final nm = (e['name'] as String).trim();
        out.add((name: nm.length > 60 ? nm.substring(0, 60) : nm, sets: sets));
      }
    }
    return out;
  }

  Future<void> _sendPhoto(Uint8List bytes, String note) async {
    final n = note.length > 300 ? note.substring(0, 300) : note;
    _add(_Msg(true, n.isEmpty ? '\u{1F4F7} Photo' : n, photo: bytes));
    final thinking = _Msg(false, 'Looking at your picture\u2026', pending: true);
    setState(() {
      msgs.add(thinking);
      busy = true;
    });
    _down();
    _Msg reply;
    try {
      final res = await callFn('readWorkoutNotes', {'image': base64Encode(bytes), 'unit': _data.unit, 'note': n});
      final notes = _parseNotes(res);
      if (notes.isEmpty) {
        final seen = '${res['description'] ?? ''}'.trim(), ans = '${res['answer'] ?? ''}'.trim();
        if (seen.isNotEmpty || ans.isNotEmpty) {
          reply = _Msg(false, '${seen.isNotEmpty ? 'I see: $seen${RegExp(r'[.!?]$').hasMatch(seen) ? '' : '.'}' : ''}${ans.isNotEmpty ? '${seen.isNotEmpty ? '\n\n' : ''}$ans' : ''}${res['kind'] == 'workout_notes' ? '\n\nI could not read any sets in it. Try a closer, sharper picture of just the workout part.' : ''}');
        } else {
          reply = _Msg(false, 'I could not find any logged sets in that picture. Try a closer, sharper picture of just the workout part.');
        }
      } else {
        final nSets = notes.fold<int>(0, (a, e) => a + e.sets.length);
        final lines = [for (final e in notes) '\u2022 ${e.name}: ${e.sets.map((x) => '${x.kg > 0 ? '${_data.w(x.kg)}\u00d7' : ''}${x.reps}').join(', ')}'];
        var txt = 'Here\u2019s what I found (${notes.length} exercise${notes.length == 1 ? '' : 's'}, $nSets set${nSets == 1 ? '' : 's'}, in ${_data.unit}):\n${lines.join('\n')}';
        final dt = '${res['dateText'] ?? ''}'.trim();
        if (dt.isNotEmpty) txt += '\n\nNotes say \u201c$dt\u201d. I\u2019ll log them into today\u2019s workout.';
        final sk = '${res['skipped'] ?? ''}'.trim();
        if (sk.isNotEmpty) txt += '\n\nCould not read: $sk';
        txt += '\n\nLog these?';
        reply = _Msg(false, txt, notes: notes, nSets: nSets);
      }
    } on FirebaseFunctionsException catch (e) {
      reply = _Msg(
          false,
          e.code == 'resource-exhausted'
              ? 'You used today\u2019s picture reads (5 a day). Try again tomorrow, or type your sets here.'
              : (e.code == 'permission-denied' ? 'Reading notes is a Pro feature.' : 'Could not read that picture right now. Try again in a bit, or type your sets here.'));
    } catch (_) {
      reply = _Msg(false, 'Could not read that picture right now. Check your internet, or type your sets here.');
    }
    if (!mounted) return;
    msgs.remove(thinking);
    busy = false;
    _add(reply);
  }

  _Msg? get _pendingNotes {
    if (msgs.isEmpty) return null;
    final m = msgs.last;
    return !m.mine && m.notes != null && !m.notesDone ? m : null;
  }

  void _logNotes(_Msg m) {
    m.notesDone = true;
    if (_data.active == null) {
      _add(_Msg(false, 'No workout is open. Start one on the Log tab, then send the picture again.'));
      return;
    }
    final undos = <Future<void> Function()>[];
    var okEx = 0, okSets = 0;
    for (final e in m.notes!) {
      final r = _applySets(e.name, e.sets);
      if (r != null) {
        okEx++;
        okSets += e.sets.length;
        undos.add(r.undo);
      }
    }
    if (okEx == 0) {
      _add(_Msg(false, 'Could not log those. Add them with the Add Set button.'));
      return;
    }
    Future<void> undoAll() async {
      for (final u in undos.reversed) {
        await u();
      }
    }

    _add(_Msg(false, 'Logged $okEx exercise${okEx == 1 ? '' : 's'} ($okSets set${okSets == 1 ? '' : 's'}) into today\u2019s workout.', undo: undoAll));
  }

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
    final pn = _pendingNotes;
    if (pn != null) return [_Chip('Log all ${pn.nSets} set${pn.nSets == 1 ? '' : 's'}', '__notes_log__'), const _Chip('Cancel', '__notes_cancel__')];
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
      sess = WorkoutSession(id: s.id, name: s.name, when: s.when, started: s.started, active: s.active, coach: s.coach, exercises: [...s.exercises, ex]);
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
      sess = WorkoutSession(id: sess.id, name: sess.name, when: sess.when, started: sess.started, active: sess.active, coach: sess.coach, exercises: [for (final e in sess.exercises) e.id == exId ? cur : e]);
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
      _put(WorkoutSession(id: now.id, name: now.name, when: now.when, started: now.started, active: now.active, coach: now.coach, exercises: list));
    }

    return (text: 'Logged $exName:\n${lines.join('\n')}', undo: undo);
  }

  // ---------- sending ----------

  Future<void> _send([String? preset]) async {
    _micGen++;
    if (_listening) {
      try {
        await _stt.cancel();
      } catch (_) {}
      if (mounted) setState(() => _listening = false);
    }
    final t = (preset ?? ctl.text).trim();
    final pic = preset == null ? _staged : null;
    if (busy || (t.isEmpty && pic == null)) return;
    ctl.clear();
    if (pic != null) {
      setState(() => _staged = null);
      await _sendPhoto(pic, t);
      return;
    }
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
      _add(_Msg(false, 'Open the ${const ['Log', 'History', 'Insights', 'Insights', 'Profile'][tab]} tab at the bottom.'));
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
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
            if (m.photo != null)
              Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.memory(m.photo!, width: w * .55, fit: BoxFit.cover)),
              ),
            if (m.photo == null || !m.text.startsWith('\u{1F4F7}')) Text(m.text, style: TextStyle(color: Colors.black, fontSize: 14.5, height: 1.35, fontWeight: FontWeight.w500)),
          ]),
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
              child: Text(m.text, style: TextStyle(color: m.pending ? dim : txt, fontSize: 14.5, height: 1.4, fontStyle: m.pending ? FontStyle.italic : FontStyle.normal)),
            ),
            if (m.undo != null)
              PressFx(child: GestureDetector(
                onTap: () => _undo(m),
                child: Container(
                  margin: EdgeInsets.only(top: 6),
                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(color: gold.withOpacity(.10), borderRadius: BorderRadius.circular(18), border: Border.all(color: gold.withOpacity(.4))),
                  child: Text('Undo', style: TextStyle(color: gold, fontWeight: FontWeight.w700, fontSize: 13)),
                ),
              )),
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
          PressFx(child: GestureDetector(
            onTap: () {
              if (c.value == 'report a bug') {
                _bugTap();
              } else if (c.value == '__notes_log__' || c.value == '__notes_cancel__') {
                final pn = _pendingNotes;
                if (pn == null) return;
                _add(_Msg(true, c.label));
                if (c.value == '__notes_log__') {
                  _logNotes(pn);
                } else {
                  pn.notesDone = true;
                  _add(_Msg(false, 'Okay, nothing logged.'));
                }
              } else {
                _send(c.value);
              }
            },
            child: Container(
              margin: EdgeInsets.only(right: 10),
              padding: EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: gold.withOpacity(.08), borderRadius: BorderRadius.circular(22), border: Border.all(color: gold.withOpacity(.4))),
              child: Row(children: [
                Icon(Icons.bolt_outlined, size: 18, color: gold),
                SizedBox(width: 8),
                Text(c.label, style: TextStyle(color: Pal.light ? txt : Color(0xFFF5C566), fontWeight: FontWeight.w700, fontSize: 13.5)),
              ]),
            ),
          )),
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
              Container(width: 4, height: 24, decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(2))),
              SizedBox(width: 12),
              Expanded(child: Text('ASSISTANT', style: TextStyle(fontFamily: 'Oswald', fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: 3))),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: (low ? Color(0xFFC1443C) : gold).withOpacity(.12), borderRadius: BorderRadius.circular(22), border: Border.all(color: (low ? Color(0xFFC1443C) : gold).withOpacity(.6))),
                child: Text('$_left/$_dailyLimit AI', style: TextStyle(fontFamily: 'JBMono', fontSize: 11.5, fontWeight: FontWeight.w700, color: low ? Color(0xFFE0645C) : gold, letterSpacing: 1)),
              ),
              SizedBox(width: 10),
              PressFx(child: GestureDetector(
                onTap: () => Navigator.of(context).pop(),
                child: Container(width: 52, height: 52, decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: line)), child: Icon(Icons.close, size: 26)),
              )),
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
          if (_staged != null)
            Padding(
              padding: EdgeInsets.fromLTRB(14, 10, 14, 0),
              child: Row(children: [
                ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.memory(_staged!, width: 54, height: 54, fit: BoxFit.cover)),
                SizedBox(width: 12),
                Expanded(child: Text('Add a message if you like, then send', style: TextStyle(color: dim, fontSize: 13))),
                PressFx(child: GestureDetector(onTap: () => setState(() => _staged = null), child: Padding(padding: EdgeInsets.all(8), child: Icon(Icons.close, size: 20, color: dim)))),
              ]),
            ),
          Padding(
            padding: EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Row(children: [
              PressFx(child: GestureDetector(
                onTap: busy ? null : _plus,
                child: Container(width: 46, height: 46, decoration: BoxDecoration(shape: BoxShape.circle, color: Pal.light ? panel2 : Color(0xFF262A36), border: Border.all(color: line)), child: Icon(Icons.add, size: 24, color: dim)),
              )),
              SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: ctl,
                  onSubmitted: (_) => _send(),
                  textInputAction: TextInputAction.send,
                  minLines: 1,
                  maxLines: 4,
                  style: TextStyle(fontSize: 15),
                  decoration: InputDecoration(
                    hintText: _listening ? 'Listening\u2026' : 'Type here\u2026',
                    hintStyle: TextStyle(color: _listening ? gold : faint),
                    filled: true,
                    fillColor: Pal.light ? panel2 : Color(0xFF1B1E26),
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: BorderSide(color: line)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: BorderSide(color: _listening ? gold.withOpacity(.7) : line)),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: BorderSide(color: gold.withOpacity(.7))),
                  ),
                ),
              ),
              SizedBox(width: 8),
              PressFx(child: GestureDetector(
                onTap: _mic,
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: _listening ? gold : (Pal.light ? panel2 : Color(0xFF262A36)), border: Border.all(color: _listening ? gold : line), boxShadow: _listening ? [BoxShadow(color: gold.withOpacity(.45), blurRadius: 14, spreadRadius: 2)] : null),
                  child: Icon(_listening ? Icons.stop_rounded : Icons.mic_none_rounded, size: 24, color: _listening ? Colors.black : dim),
                ),
              )),
              SizedBox(width: 8),
              PressFx(child: GestureDetector(
                onTap: busy ? null : _send,
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: Pal.light ? panel2 : Color(0xFF262A36), border: Border.all(color: line)),
                  child: Icon(Icons.send_outlined, size: 22, color: busy ? faint : gold),
                ),
              )),
            ]),
          ),
        ]),
      ),
    );
  }
}
