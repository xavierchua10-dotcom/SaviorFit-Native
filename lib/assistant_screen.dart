import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'widgets.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:url_launcher/url_launcher.dart';

import 'ai.dart';
import 'coach.dart';
import 'home.dart' show LogHomeCtl;
import 'season.dart';
import 'ex_lib.dart';
import 'gyms.dart';
import 'models.dart';
import 'pro.dart';
import 'repo.dart';
import 'theme.dart';
import 'tips.dart';

typedef _NoteEx = ({String name, List<({double kg, int reps})> sets});

class _Group {
  _Group(this.ex, this.sets);
  String ex;
  List<({double kg, int reps})> sets;
}

class _Msg {
  _Msg(this.mine, this.text, {this.pending = false, this.undo, this.photo, this.notes, this.nSets = 0, this.groups, this.plan, this.startTitle, this.repeat, this.findGym = false});
  List<_Group>? groups; // a log card waiting for "Log"
  CoachPlan? plan; // a plan card
  String? startTitle; // a "start this workout" card
  WorkoutSession? repeat; // the workout that card starts, when it is not the Log tab's own suggestion
  bool findGym; // a button to the Find gym map
  String status = 'ready'; // ready | done | undone | cancelled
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
  const _Chip(this.label, this.value, {this.action, this.tag = ''});
  final String tag; // LOG, ASK, DO, PLAN, GUIDE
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
  AssistantScreen({super.key, required this.data, required this.uid, required this.onData, required this.onReload, this.onGoTab, this.startMic = false});
  final bool startMic;
  final UserData data;
  final String uid;
  final void Function(UserData) onData;
  final Future<void> Function() onReload;
  final void Function(int tab)? onGoTab;
  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> with SingleTickerProviderStateMixin {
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
  late final AnimationController _wave = AnimationController(vsync: this, duration: Duration(milliseconds: 1100));
  DateTime _listenStart = DateTime.now();

  @override
  void dispose() {
    try {
      _stt.cancel();
    } catch (_) {}
    _wave.dispose();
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
    _listenStart = DateTime.now();
    _wave.repeat();
    setState(() => _listening = true);
    try {
      await _stt.listen(
        onResult: (r) {
          if (!mounted || gen != _micGen) return;
          final words = r.recognizedWords;
          final t = _base.isEmpty ? words : (words.isEmpty ? _base : '$_base $words');
          ctl.value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
          if (r.finalResult) {
            setState(() => _listening = false);
          } else {
            setState(() {});
          }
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
        final lines = [for (final e in notes) '\u2022 ${e.name}: ${e.sets.map((x) => Eff.isHold(e.name) ? holdSet(x.kg, x.reps, _data.unit) : '${x.kg > 0 ? '${_data.w(x.kg)}\u00d7' : ''}${x.reps}').join(', ')}'];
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
    ctl.addListener(() {
      if (mounted) setState(() {});
    });
    _restore();
    if (widget.startMic) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _mic();
      });
    }
  }

  Future<void> _restore() async {
    try {
      final p = await SharedPreferences.getInstance();
      final r = p.getString(_remKey);
      if (r != null) {
        final o = jsonDecode(r);
        if (o is Map && o['d'] == DateTime.now().toUtc().toIso8601String().substring(0, 10) && o['n'] is num) _left = (o['n'] as num).toInt();
      }
      await p.remove(_histKey); // the chat opens fresh every time
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _saveRem() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_remKey, jsonEncode({'d': DateTime.now().toUtc().toIso8601String().substring(0, 10), 'n': _left}));
    } catch (_) {}
  }

  Future<void> _saveHist() async {} // the chat is not kept between visits

  /// Clears the chat and starts again (like SaviorFuel).
  void _newChat() {
    if (busy) return;
    _micGen++;
    try {
      _stt.cancel();
    } catch (_) {}
    _wave.stop();
    ctl.clear();
    setState(() {
      msgs.clear();
      _used.clear();
      _pendingTab = null;
      _staged = null;
      _listening = false;
    });
  }

  bool get _open {
    final s = _data.active;
    return s != null && s.exercises.isNotEmpty;
  }

  bool get _coached {
    final s = _data.active;
    return s != null && coachExercises(s).isNotEmpty;
  }

  /// The exercise you are on right now: the coach's next move, else the first one with sets left.
  Exercise? _curEx(WorkoutSession s) {
    final c = coachCurrent(s);
    if (c != null) return c;
    for (final e in s.exercises) {
      if (!e.cardio && e.sets.length < (e.target ?? 3)) return e;
    }
    return null;
  }

  String get _greetTitle {
    if (_open) {
      final cur = _curEx(_data.active!);
      return cur == null ? 'All sets done.' : '${cur.name}, set ${cur.sets.length + 1}.';
    }
    final hr = DateTime.now().hour;
    return SeasonCtl.greeting ?? '${hr < 12 ? 'Good morning' : hr < 18 ? 'Good afternoon' : 'Good evening'}.';
  }

  String get _greetSub {
    if (_open) {
      final cur = _curEx(_data.active!);
      if (cur == null) return 'Finish when you are ready, or add another exercise. Ask me anything.';
      final b = _data.lastBestFor(cur.name);
      final last = b == null ? '' : 'Last time: ${_fmtSet(cur.name, b)}. ';
      return '${last}Tell me the set, or ask me anything.';
    }
    final n = LogHomeCtl.nextTitle;
    return '${n.isEmpty ? '' : '$n is next. '}Start it, or tell me what you did, like \u201cbench 60 x 10\u201d.';
  }

  /// What to tap, picked from where you are right now.
  List<_Chip> get _tries {
    if (_open) {
      final s = _data.active!;
      final cur = _curEx(s);
      return [
        if (cur != null && (cur.sets.isNotEmpty || _data.prevSetsFor(cur.name).isNotEmpty)) const _Chip('Same as my last set', '__same__', tag: 'LOG'),
        if (!_coached && s.exercises.any((e) => !e.cardio)) const _Chip('Guide me through this workout', 'guide me through this workout', tag: 'GUIDE'),
        if (_coached) const _Chip('What is my next move?', '__next_move__', tag: 'GUIDE'),
        if (cur != null) _Chip('What did I do on ${cur.name} last time?', '__last_ex__', tag: 'ASK'),
      ];
    }
    final n = LogHomeCtl.nextTitle;
    return [
      if (n.isNotEmpty) _Chip('Start $n', 'start ${n.toLowerCase()}', tag: 'DO'),
      const _Chip('What did I do last workout?', 'what did i do last workout', tag: 'ASK'),
      const _Chip('I feel tired, plan me a short workout', 'I feel tired, plan me a short workout', tag: 'PLAN'),
      const _Chip('What should I do at this gym?', 'what should i do at this gym', tag: 'GYM'),
      const _Chip('Find a gym near me', 'find a gym near me', tag: 'GYM'),
    ];
  }

  List<_Chip> get _chips {
    final pn = _pendingNotes;
    if (pn != null) return [_Chip('Log all ${pn.nSets} set${pn.nSets == 1 ? '' : 's'}', '__notes_log__'), const _Chip('Cancel', '__notes_cancel__')];
    if (_pendingTab != null) return const [_Chip('Take me there', 'yes'), _Chip('Not now', 'no')];
    if (msgs.isEmpty) return const [];
    final fresh = _tries.where((c) => !_used.contains(c.value.toLowerCase()) && !_used.contains(c.label.toLowerCase())).take(2).toList();
    const bug = _Chip('Report a bug', 'report a bug');
    return [...fresh, if (!_used.contains(bug.value)) bug];
  }

  void _chipTap(_Chip c) {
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
    } else if (c.value.startsWith('__')) {
      _localChip(c);
    } else {
      _send(c.value);
    }
  }

  void _localChip(_Chip c) {
    if (busy) return;
    _used.add(c.label.toLowerCase());
    _add(_Msg(true, c.label));
    switch (c.value) {
      case '__same__':
        _sameAsLast();
      case '__next_move__':
        _add(_Msg(false, _nextMoveText()));
      case '__last_ex__':
        final cur = _open ? _curEx(_data.active!) : null;
        _add(_Msg(false, cur == null ? 'No exercise is open right now.' : _lastExText(cur.name)));
    }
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
    // A real library name that is not in today's workout is its own exercise, not a look-alike.
    if (ex == null && !ExLib.all.any((x) => !x.cardio && x.name.toLowerCase() == low)) {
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
      lines.add('${Eff.isHold(exName) ? holdSet(st.kg, st.reps, _data.unit) : '${_data.w(st.kg)} ${_data.unit} × ${st.reps}'}${pr != null ? ' — new PR!' : ''}');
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

  // ---------- cards, plans, guide, local answers ----------

  String _fmtSet(String name, SetEntry x) => Eff.isHold(name) ? holdSet(x.kg, x.reps, _data.unit) : '${x.kg > 0 ? '${_data.w(x.kg)} ${_data.unit} \u00d7 ' : ''}${x.reps}';
  String _fmtRec(String name, ({double kg, int reps}) x) => Eff.isHold(name) ? holdSet(x.kg, x.reps, _data.unit) : '${x.kg > 0 ? '${_data.w(x.kg)} ${_data.unit} \u00d7 ' : ''}${x.reps}';

  String _cardText(_Msg m) {
    final body = m.groups!.map((g) => '${g.ex} ${g.sets.map((x) => _fmtRec(g.ex, x)).join(', ')}').join('; ');
    final head = switch (m.status) {
      'done' => 'Logged',
      'undone' => 'Undone',
      'cancelled' => 'Cancelled',
      _ => 'Ready to log (not saved yet)',
    };
    return '$head: $body';
  }

  void _addLogCard(List<_Group> g) {
    final m = _Msg(false, '', groups: g);
    m.text = _cardText(m);
    _add(m);
  }

  _Msg? get _readyCard {
    for (final m in msgs.reversed.take(6)) {
      if (!m.mine && m.groups != null && m.status == 'ready') return m;
    }
    return null;
  }

  void _sameAsLast() {
    final s = _data.active;
    final cur = s == null ? null : _curEx(s);
    SetEntry? last;
    if (cur != null) {
      final prev = _data.prevSetsFor(cur.name);
      last = cur.sets.isNotEmpty ? cur.sets.last : (prev.isNotEmpty ? prev.first : null);
    }
    if (cur == null || last == null) {
      _add(_Msg(false, 'Tell me the exercise and the set, like "bench 60 x 10".'));
      return;
    }
    _addLogCard([_Group(cur.name, [(kg: last.kg, reps: last.reps)])]);
  }

  Future<void> _confirmLog(_Msg m) async {
    if (m.status != 'ready' || m.groups == null || busy) return;
    setState(() => busy = true);
    try {
      final undos = <Future<void> Function()>[];
      var n = 0;
      for (final g in m.groups!) {
        var name = g.ex;
        if (_data.active == null) {
          final lib = ExLib.all.where((x) => !x.cardio && x.name.toLowerCase() == g.ex.toLowerCase()).toList();
          final nm = lib.isEmpty ? g.ex : lib.first.name;
          final mu = lib.isEmpty ? '' : lib.first.muscle;
          final map = await repo.startWith('', [{'name': nm, 'muscle': mu}]);
          _put(WorkoutSession.fromMap(map));
          name = nm;
        }
        final r = _applySets(name, g.sets);
        if (r != null) {
          undos.add(r.undo);
          n += g.sets.length;
        }
      }
      if (n == 0) {
        _add(_Msg(false, 'Could not log those. Add them with the Add Set button on the Log screen.'));
      } else {
        Future<void> undoAll() async {
          for (final u in undos.reversed) {
            await u();
          }
        }

        m.status = 'done';
        m.text = _cardText(m);
        m.undo = undoAll;
      }
    } on SaveException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('Could not log. Check your internet.');
    }
    if (mounted) setState(() => busy = false);
    _saveHist();
  }

  void _cancelLog(_Msg m) {
    setState(() {
      m.status = 'cancelled';
      m.text = _cardText(m);
    });
    _saveHist();
  }

  String _sessLines(WorkoutSession s) {
    final lines = [
      for (final e in s.exercises)
        if (e.sets.isNotEmpty && !e.cardio) '\u2022 ${e.name}: ${e.sets.map((x) => _fmtSet(e.name, x)).join(', ')}'
    ];
    return lines.isEmpty ? 'No sets were logged.' : lines.join('\n');
  }

  String _lastText() {
    final done = _data.done;
    if (done.isEmpty) return 'No finished workouts yet. Finish one and I can show it here.';
    final s = done.first;
    return 'Your last workout, ${s.title} (${fmtDay(s.when)}):\n${_sessLines(s)}';
  }

  String _lastExText(String name) {
    final p = _data.prevSetsFor(name);
    if (p.isEmpty) return 'No earlier sets for $name yet.';
    return 'Last time on $name:\n${[for (int i = 0; i < p.length; i++) '${i + 1}. ${_fmtSet(name, p[i])}'].join('\n')}';
  }

  String _dayText(String low) {
    const names = ['monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday'];
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yest = low.contains('yesterday');
    var wd = 0;
    for (var i = 0; i < 7; i++) {
      if (low.contains(names[i])) wd = i + 1;
    }
    if (!yest && wd == 0) return 'Which day do you mean? Try "what did I do last Tuesday".';
    WorkoutSession? hit;
    for (final s in _data.done) {
      final t = s.when;
      if (t == null) continue;
      final w = DateTime(t.year, t.month, t.day);
      if (w == today) continue;
      final age = today.difference(w).inDays;
      final ok = yest ? age == 1 : (w.weekday == wd && age <= 14);
      if (ok) {
        hit = s;
        break;
      }
    }
    if (hit == null) return yest ? 'Nothing was logged yesterday.' : 'I found no workout on that day in the last two weeks.';
    return '${fmtDay(hit.when)}: ${hit.title}\n${_sessLines(hit)}';
  }

  String _progressText(String q) {
    final low = q.toLowerCase();
    final rows = <String>[];
    double? first, lastE;
    var shown = q;
    final sessions = _data.done.where((s) => s.when != null).toList().reversed;
    for (final s in sessions) {
      SetEntry? best;
      var be = 0.0;
      var nm = '';
      for (final e in s.exercises) {
        final n = e.name.toLowerCase();
        if (e.cardio || e.sets.isEmpty || !(n.contains(low) || low.contains(n))) continue;
        for (final st in e.sets) {
          final v = Eff.isHold(e.name) ? st.reps.toDouble() : e1rm(Eff.load(e.name, st.kg), st.reps);
          if (v > be) {
            be = v;
            best = st;
            nm = e.name;
          }
        }
      }
      if (best != null) {
        rows.add('${fmtDay(s.when)}: ${_fmtSet(nm, best)}');
        shown = nm;
        first ??= be;
        lastE = be;
      }
    }
    if (rows.isEmpty) return 'I found no logged sets for $q yet.';
    final tail = rows.length > 6 ? rows.sublist(rows.length - 6) : rows;
    final f = first, l = lastE;
    final delta = (f != null && l != null && rows.length > 1 && !Eff.isHold(shown)) ? '\nEstimated 1RM: ${l >= f ? 'up' : 'down'} ${_data.w((l - f).abs())} ${_data.unit} since your first log.' : '';
    return 'Your best set on $shown, session by session:\n${tail.join('\n')}$delta';
  }

  String _nextMoveText() {
    final s = _data.active;
    if (s == null || coachExercises(s).isEmpty) return 'No guide is running. Say "guide me through this workout" and I will set one up.';
    final c = coachCurrent(s);
    if (c == null) return 'All moves are done. Finish the workout when you are ready.';
    final m = c.coach!;
    final sets = (m['sets'] is num) ? (m['sets'] as num).toInt() : 3;
    final reps = (m['reps'] is num) ? (m['reps'] as num).toInt() : 0;
    final kg = (m['kg'] is num) ? (m['kg'] as num).toDouble() : 0.0;
    final bits = <String>[if (reps > 0) '$sets \u00d7 $reps${m['hold'] == true ? 's' : ''}', if (kg > 0) '${_data.w(kg)} ${_data.unit}'];
    return 'Next move: ${c.name}${bits.isEmpty ? '' : ' \u00b7 ${bits.join(', ')}'}. It also shows in the bar at the bottom.';
  }

  Future<void> _guide() async {
    if (!_data.isPro) {
      _add(_Msg(false, 'The guide is part of Pro. Open the Profile tab to see the plans.'));
      return;
    }
    final s = _data.active;
    if (s == null || !s.exercises.any((e) => !e.cardio)) {
      _add(_Msg(false, 'Add an exercise to your workout first, then ask me to guide you.'));
      return;
    }
    if (_coached) {
      _add(_Msg(false, _nextMoveText()));
      return;
    }
    final thinking = _Msg(false, 'Setting up your guide\u2026', pending: true);
    setState(() {
      msgs.add(thinking);
      busy = true;
    });
    _down();
    String text;
    try {
      final r = await coachAdoptSession(_data, repo);
      if (r != null) {
        _data = r;
        widget.onData(r);
      }
      text = 'Done. Your next move shows in the bar at the bottom, and it updates after every set.\n\n${_nextMoveText()}';
    } catch (_) {
      text = 'Could not start the guide. Check your internet.';
    }
    if (!mounted) return;
    msgs.remove(thinking);
    busy = false;
    _add(_Msg(false, text));
  }

  void _plan(String low) {
    if (!_data.isPro) {
      _add(_Msg(false, 'Coach plans are part of Pro. Open the Profile tab to see the plans.'));
      return;
    }
    if (_open) {
      _add(_Msg(false, 'A workout is already open. Finish or reset it first, then ask me for a plan.'));
      return;
    }
    final o = CoachOpts(focus: coachDefaultFocus(_data));
    if (RegExp(r'tired|low energy|exhaust|sore|lazy|drained').hasMatch(low)) {
      o.energy = 'low';
    } else if (RegExp(r'fired up|pumped|energi[sz]ed').hasMatch(low)) {
      o.energy = 'fired';
    }
    if (RegExp(r'short|quick|half hour').hasMatch(low)) {
      o.time = 30;
    } else if (RegExp(r'long|full hour|60 min').hasMatch(low)) {
      o.time = 60;
    }
    final plan = coachBuild(_data, o);
    if (plan.items.isEmpty) {
      _add(_Msg(false, 'I could not build a plan for that. Try the + button to pick a workout.'));
      return;
    }
    _add(_Msg(false, 'Plan: ${plan.title}, ${plan.items.length} moves, about ${plan.est} min.', plan: plan));
  }

  bool _starting = false;

  Future<void> _startPlan(_Msg m) async {
    final plan = m.plan;
    if (plan == null || m.status != 'ready' || _starting) return;
    final act = _data.active;
    if (act != null && act.exercises.isNotEmpty) {
      _snack('Finish or reset your current workout first.');
      return;
    }
    setState(() => _starting = true);
    try {
      final map = await repo.startCoachPlan('Coach: ${plan.label}', coachSessionMeta(plan), [
        for (final it in plan.items) {'name': it.name, 'muscle': it.muscle, 'coach': it.toCoach()}
      ], reuseId: act?.id);
      final d = _data.withSession(WorkoutSession.fromMap(map));
      _data = d;
      widget.onData(d);
      m.status = 'done';
      m.text = 'Plan started: ${plan.title}';
      _saveHist();
      if (mounted) _go(0);
    } on SaveException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('Could not start. Check your internet.');
    }
    if (mounted) setState(() => _starting = false);
  }

  void _startNext(_Msg m) {
    final r = m.repeat;
    final rf = LogHomeCtl.repeat;
    final f = r == null ? LogHomeCtl.startTop : (rf == null ? null : () => rf(r));
    final go = widget.onGoTab;
    if (f == null || _open || go == null) {
      _snack('Open the Log tab and tap START.');
      return;
    }
    m.status = 'done';
    Navigator.of(context).pop();
    go(0);
    WidgetsBinding.instance.addPostFrameCallback((_) => f());
  }

  /// What the coach knows about your training, sent along with every message.
  Map<String, dynamic> _coachCtx() {
    final d = _data;
    final now = DateTime.now();
    const dows = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    String exTxt(Exercise e) => '${e.name} ${e.sets.take(6).map((x) => Eff.isHold(e.name) ? '${x.kg > 0 ? '${d.w(x.kg)}\u00d7' : ''}${x.reps}s' : '${d.w(x.kg)}\u00d7${x.reps}').join('/')}';
    String sess(WorkoutSession s) {
      final ex = [for (final e in s.exercises) if (!e.cardio && e.sets.isNotEmpty) exTxt(e)];
      return '${fmtDay(s.when)} ${s.title}: ${ex.take(6).join(', ')}';
    }

    DateTime day(DateTime t) => DateTime(t.year, t.month, t.day);
    final today = day(now);
    final done = d.done;
    final yest = done.where((s) => s.when != null && today.difference(day(s.when!)).inDays == 1).toList();
    final sameDow = done.where((s) => s.when != null && day(s.when!) != today && s.when!.weekday == now.weekday && today.difference(day(s.when!)).inDays <= 42).toList();
    var open = '';
    final act = d.active;
    if (act != null && act.exercises.isNotEmpty) {
      final cur = _curEx(act);
      open = '${act.title}${cur == null ? '' : ', now on ${cur.name} set ${cur.sets.length + 1}'}: ${[for (final e in act.exercises) if (!e.cardio) (e.sets.isEmpty ? e.name : exTxt(e))].take(8).join(', ')}';
      if (_coached) {
        final c = coachCurrent(act);
        open += c == null ? '. Guide: all moves done' : '. Guide next move: ${c.name}';
      }
    }
    return {
      'today': '${dows[now.weekday - 1]} ${fmtDay(now)} (weights are in ${d.unit})',
      if (open.isNotEmpty) 'openSession': open,
      if (yest.isNotEmpty) 'yesterday': sess(yest.first),
      if (sameDow.isNotEmpty) 'sameWeekday': sess(sameDow.first),
      'recentSessions': [for (final x in done.take(8)) sess(x)],
    };
  }

  static const _cantDo = {'edit_set', 'add_exercise', 'remove_exercise', 'delete_set', 'rename_session', 'toggle_warmup', 'exercise_done', 'set_note', 'change_setting', 'open_panel', 'show_tip', 'finish_session', 'edit_history'};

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
    if (GymBrain.asks(low)) {
      final wait = _Msg(false, 'Checking where you are…', pending: true);
      setState(() {
        msgs.add(wait);
        busy = true;
      });
      final a = await GymBrain.answer(low, _data);
      if (!mounted) return;
      msgs.remove(wait);
      busy = false;
      _add(_Msg(false, a.text, findGym: a.find));
      if (a.next != null) _add(_Msg(false, 'Up next: ${a.next!.title}', startTitle: a.next!.title, repeat: a.next));
      return;
    }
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

    if (RegExp(r'\b(guide me|coach me|walk me through)\b').hasMatch(low)) {
      await _guide();
      return;
    }
    if (RegExp(r'\bplan (me|my|a)\b|\b(build|make|give) me a (short |quick |light |easy |full |leg |push |pull )?(workout|session)\b|\b(short|quick) workout\b').hasMatch(low)) {
      _plan(low);
      return;
    }
    if (RegExp(r'^(start|begin)\b').hasMatch(low) && LogHomeCtl.nextTitle.isNotEmpty && !_open) {
      _add(_Msg(false, 'Up next: ${LogHomeCtl.nextTitle}', startTitle: LogHomeCtl.nextTitle));
      return;
    }
    if (RegExp(r'(last|previous) (workout|session)').hasMatch(low) && low.split(' ').length <= 8) {
      _add(_Msg(false, _lastText()));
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
      'app': 'native',
      'loggedExercises': s == null
          ? <String>[]
          : [
              for (final e in s.exercises)
                e.cardio ? '${e.name}: ${e.cardioCount} cardio entries' : '${e.name}${e.sets.isEmpty ? '' : ' | today: ${e.sets.asMap().entries.map((x) => 'set ${x.key + 1} ${Eff.isHold(e.name) ? holdSet(x.value.kg, x.value.reps, d.unit) : '${d.w(x.value.kg)}${d.unit}×${x.value.reps}'}').join(', ')}'}'
            ],
      'sessionName': s?.name ?? '',
      'unit': d.unit,
      'recentMessages': [for (final m in last10) {'role': m.mine ? 'user' : 'model', 'text': m.text}],
      'rememberedNotes': <String>[],
      'currentTab': 'log',
      'coach': _coachCtx(),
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
      if (e is FirebaseFunctionsException && e.code == 'resource-exhausted') {
        _left = 0;
        _saveRem();
      }
    }
    if (!mounted) return;
    msgs.remove(thinking);
    busy = false;
    final intent = r == null ? '' : '${r['intent'] ?? ''}';
    if (r != null && intent == 'log_set') {
      final groups = <_Group>[];
      void take(String ex, dynamic kg, dynamic reps) {
        if (ex.isEmpty || kg is! num || reps is! num || reps <= 0) return;
        final st = (kg: kg.toDouble(), reps: reps.toInt());
        if (groups.isNotEmpty && groups.last.ex.toLowerCase() == ex.toLowerCase()) {
          groups.last.sets.add(st);
        } else {
          groups.add(_Group(ex, [st]));
        }
      }

      // a correction to the card that is waiting, like "make the last set 26 kg"
      final pend = _readyCard;
      if (pend != null && RegExp(r'\b(make|change|fix|actually|instead|should be|not)\b').hasMatch(low)) {
        final kg = r['weightKg'], reps = r['reps'];
        if (kg is num || (reps is num && reps > 0)) {
          final fixed = [for (final g in pend.groups!) _Group(g.ex, [...g.sets])];
          final lg = fixed.last;
          final prev = lg.sets.last;
          lg.sets[lg.sets.length - 1] = (kg: kg is num ? kg.toDouble() : prev.kg, reps: reps is num && reps > 0 ? reps.toInt() : prev.reps);
          setState(() => msgs.remove(pend));
          _addLogCard(fixed);
          return;
        }
      }
      final ex0 = '${r['exercise'] ?? ''}'.trim();
      take(ex0, r['weightKg'], r['reps']);
      if (r['extraSets'] is List) {
        for (final x in r['extraSets'] as List) {
          if (x is Map) take(ex0, x['weightKg'], x['reps']);
        }
      }
      if (r['extraActions'] is List) {
        for (final x in r['extraActions'] as List) {
          if (x is Map && x['intent'] == 'log_set') take('${x['exercise'] ?? ''}'.trim(), x['weightKg'], x['reps']);
        }
      }
      if (groups.isEmpty) {
        _add(_Msg(false, reply));
        return;
      }
      _addLogCard(groups);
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
    if (r != null && intent == 'show_day') {
      _add(_Msg(false, _dayText(low)));
      return;
    }
    if (r != null && intent == 'show_progress' && '${r['exercise'] ?? ''}'.trim().isNotEmpty) {
      _add(_Msg(false, _progressText('${r['exercise']}'.trim())));
      return;
    }
    if (r != null && (intent == 'show_insight' || intent == 'show_worst_muscle' || intent == 'show_progress')) {
      _pendingTab = 2;
      _add(_Msg(false, 'That lives on the Insights tab. Want me to take you there?'));
      return;
    }
    if (r != null && _cantDo.contains(intent)) {
      _add(_Msg(false, 'I cannot change that from chat yet. You can do it on the Log screen.'));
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
    if (m.groups != null) {
      if (mounted) {
        setState(() {
          m.status = 'undone';
          m.text = _cardText(m);
        });
      }
      _saveHist();
      return;
    }
    _add(_Msg(false, 'Undone.'));
  }

  // ---------- look ----------

  Color get _pageBg => bg;

  Color get _botBg => Pal.light ? panel : Color(0xFF262A36);

  Widget _bubble(_Msg m) {
    final w = MediaQuery.of(context).size.width;
    if (m.mine) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: EdgeInsets.only(bottom: 8, left: 48),
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          constraints: BoxConstraints(maxWidth: w * .84),
          decoration: BoxDecoration(color: gold.withOpacity(.18), borderRadius: BorderRadius.circular(16)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
            if (m.photo != null)
              Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.memory(m.photo!, width: w * .55, fit: BoxFit.cover)),
              ),
            if (m.photo == null || !m.text.startsWith('\u{1F4F7}')) Text(m.text, style: TextStyle(color: txt, fontSize: 14.5, height: 1.35)),
          ]),
        ),
      );
    }
    if (m.pending) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 10, horizontal: 2),
        child: Row(children: [
          SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: gold)),
          SizedBox(width: 12),
          Text('Working it out\u2026', style: TextStyle(color: dim, fontSize: 14)),
        ]),
      );
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.only(bottom: 8, right: 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (m.groups != null)
            _logCard(m)
          else if (m.plan != null)
            _planCard(m)
          else if (m.startTitle != null)
            _startCard(m)
          else
            Container(
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              constraints: BoxConstraints(maxWidth: w * .88),
              decoration: BoxDecoration(color: _botBg, borderRadius: BorderRadius.circular(16), border: Border.all(color: line.withOpacity(.7))),
              child: Text(m.text, style: TextStyle(color: txt, fontSize: 14.5, height: 1.4)),
            ),
          if (m.undo != null)
            PressFx(child: GestureDetector(
              onTap: () => _undo(m),
              child: Container(
                margin: EdgeInsets.only(top: 6),
                padding: EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(color: gold.withOpacity(.10), borderRadius: BorderRadius.circular(18), border: Border.all(color: gold.withOpacity(.4))),
                child: Text('Undo', style: TextStyle(color: gold, fontWeight: FontWeight.w700, fontSize: 13)),
              ),
            )),
          if (m.findGym) Padding(padding: EdgeInsets.only(top: 8), child: _goldBtn('FIND GYM', () => GymBrain.openFind(context))),
        ]),
      ),
    );
  }

  Widget _cardShell(Widget child, {bool hot = false}) => Container(
        padding: EdgeInsets.all(14),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .88),
        decoration: BoxDecoration(color: _botBg, borderRadius: BorderRadius.circular(20), border: Border.all(color: hot ? gold.withOpacity(.6) : line.withOpacity(.6))),
        child: child,
      );

  Widget _cardHead(String t, bool hot) => Text(t, style: TextStyle(fontFamily: 'JBMono', fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 1.3, color: hot ? gold : dim));

  Widget _goldBtn(String t, VoidCallback? onTap) => PressFx(child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(vertical: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: onTap == null ? panel3 : gold, borderRadius: BorderRadius.circular(14)),
          child: Text(t, style: TextStyle(fontFamily: 'Oswald', fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 1, color: ink)),
        ),
      ));

  Widget _logCard(_Msg m) {
    final g = m.groups!;
    final n = g.fold<int>(0, (a, x) => a + x.sets.length);
    final ready = m.status == 'ready';
    final sets = '$n SET${n == 1 ? '' : 'S'}';
    final head = switch (m.status) {
      'done' => 'LOGGED \u00b7 $sets',
      'undone' => 'UNDONE',
      'cancelled' => 'CANCELLED',
      _ => 'READY TO LOG \u00b7 $sets',
    };
    return _cardShell(
      hot: ready,
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _cardHead(head, ready),
        for (final x in g) ...[
          SizedBox(height: 10),
          Text(x.ex, style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w700, color: txt)),
          for (int i = 0; i < x.sets.length; i++)
            Padding(
              padding: EdgeInsets.only(top: 4),
              child: Row(children: [
                SizedBox(width: 24, child: Text('${i + 1}', style: TextStyle(fontFamily: 'JBMono', fontSize: 12, color: dim))),
                Text(_fmtRec(x.ex, x.sets[i]), style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: ready || m.status == 'done' ? txt : dim)),
              ]),
            ),
        ],
        if (ready) ...[
          SizedBox(height: 12),
          Row(children: [
            Expanded(child: _goldBtn('LOG $sets', busy ? null : () => _confirmLog(m))),
            SizedBox(width: 8),
            PressFx(child: GestureDetector(
              onTap: busy ? null : () => _cancelLog(m),
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: line)),
                child: Text('Cancel', style: TextStyle(color: dim, fontWeight: FontWeight.w600, fontSize: 13.5)),
              ),
            )),
          ]),
          SizedBox(height: 8),
          Text('Wrong? Just tell me what to change.', style: TextStyle(color: dim, fontSize: 12)),
        ],
      ]),
    );
  }

  Widget _planCard(_Msg m) {
    final p = m.plan!;
    final ready = m.status == 'ready';
    return _cardShell(
      hot: ready,
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _cardHead(ready ? 'YOUR PLAN \u00b7 ABOUT ${p.est} MIN' : 'PLAN STARTED', ready),
        SizedBox(height: 6),
        Text(p.title, style: TextStyle(fontFamily: 'Oswald', fontSize: 20, fontWeight: FontWeight.w700, color: txt)),
        SizedBox(height: 6),
        for (final it in p.items)
          Padding(
            padding: EdgeInsets.only(top: 5),
            child: Row(children: [
              Expanded(child: Text(it.name, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: txt))),
              SizedBox(width: 8),
              Text('${it.sets} \u00d7 ${(it.t['reps'] as num?)?.toInt() ?? 8}${it.t['hold'] == true ? 's' : ''}', style: TextStyle(fontFamily: 'JBMono', fontSize: 12.5, fontWeight: FontWeight.w700, color: dim)),
            ]),
          ),
        if (ready) ...[
          SizedBox(height: 12),
          _goldBtn('START THIS PLAN', _starting ? null : () => _startPlan(m)),
        ],
      ]),
    );
  }

  Widget _startCard(_Msg m) {
    final ready = m.status == 'ready';
    return _cardShell(
      hot: ready,
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _cardHead(ready ? 'UP NEXT' : 'STARTED', ready),
        SizedBox(height: 6),
        Text(m.startTitle!, style: TextStyle(fontFamily: 'Oswald', fontSize: 22, fontWeight: FontWeight.w700, color: txt)),
        if (ready) ...[
          SizedBox(height: 12),
          _goldBtn('START WORKOUT', () => _startNext(m)),
        ],
      ]),
    );
  }

  Widget _pill(_Chip c) => PressFx(child: GestureDetector(
        onTap: busy ? null : () => _chipTap(c),
        child: Container(
          constraints: BoxConstraints(minHeight: 40),
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(color: _botBg, borderRadius: BorderRadius.circular(20), border: Border.all(color: line.withOpacity(.8))),
          child: Text(c.label, style: TextStyle(fontSize: 14, height: 1.25, color: txt)),
        ),
      ));

  Widget _emptyState() => ListView(
        padding: EdgeInsets.fromLTRB(20, 28, 20, 20),
        children: [
          Align(alignment: Alignment.centerLeft, child: Icon(Icons.auto_awesome, size: 28, color: gold)),
          SizedBox(height: 12),
          Text(_greetTitle, style: TextStyle(fontFamily: 'Oswald', fontSize: 28, fontWeight: FontWeight.w700, height: 1.15, color: txt)),
          SizedBox(height: 6),
          Text(_greetSub, style: TextStyle(fontSize: 14.5, height: 1.4, color: dim)),
          SizedBox(height: 18),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final c in _tries) _pill(c)]),
        ],
      );

  Widget _chipRow() {
    final chips = _chips;
    if (chips.isEmpty || busy) return SizedBox.shrink();
    return SizedBox(
      height: 54,
      child: ListView(scrollDirection: Axis.horizontal, padding: EdgeInsets.fromLTRB(16, 6, 16, 8), children: [
        for (final c in chips)
          PressFx(child: GestureDetector(
            onTap: () => _chipTap(c),
            child: Container(
              margin: EdgeInsets.only(right: 10),
              padding: EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: _botBg, borderRadius: BorderRadius.circular(20), border: Border.all(color: line.withOpacity(.8))),
              child: Text(c.label, style: TextStyle(color: txt, fontSize: 13.5)),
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

  void _micCancel() {
    _micGen++;
    try {
      _stt.cancel();
    } catch (_) {}
    _wave.stop();
    ctl.value = TextEditingValue(text: _base, selection: TextSelection.collapsed(offset: _base.length));
    setState(() => _listening = false);
  }

  Widget _recBar() {
    return Container(
      color: panel,
      padding: EdgeInsets.fromLTRB(10, 10, 10, 12),
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: EdgeInsets.fromLTRB(8, 2, 8, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(ctl.text.isEmpty ? 'Listening\u2026' : ctl.text, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, height: 1.4, color: ctl.text.isEmpty ? faint : txt)),
            ),
          ),
          Row(children: [
            PressFx(child: GestureDetector(
              onTap: _micCancel,
              child: Container(width: 46, height: 46, decoration: BoxDecoration(shape: BoxShape.circle, color: panel2), child: Icon(Icons.close, size: 22, color: txt)),
            )),
            SizedBox(width: 8),
            Expanded(
              child: AnimatedBuilder(
                animation: _wave,
                builder: (_, __) {
                  final secs = DateTime.now().difference(_listenStart).inSeconds;
                  return Row(children: [
                    Expanded(
                      child: SizedBox(
                        height: 34,
                        child: Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.center, children: [
                          for (var k = 0; k < 22; k++)
                            Container(
                              width: 3,
                              margin: EdgeInsets.symmetric(horizontal: 1.5),
                              height: 6 + 24 * (0.5 + 0.5 * math.sin((_wave.value * 2 * math.pi) + k * .7)).abs(),
                              decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(2)),
                            ),
                        ]),
                      ),
                    ),
                    SizedBox(width: 8),
                    Text('${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: dim)),
                  ]);
                },
              ),
            ),
            SizedBox(width: 8),
            PressFx(child: GestureDetector(
              onTap: _mic,
              child: Container(width: 46, height: 46, decoration: BoxDecoration(shape: BoxShape.circle, color: gold), child: Icon(Icons.check, size: 24, color: ink)),
            )),
          ]),
        ]),
      ),
    );
  }

  /// When the daily count resets: 00:00 UTC, shown in the phone's own time.
  String get _resetAt {
    final n = DateTime.now().toUtc();
    final l = DateTime.utc(n.year, n.month, n.day + 1).toLocal();
    final h = l.hour % 12 == 0 ? 12 : l.hour % 12;
    return '$h:${l.minute.toString().padLeft(2, '0')} ${l.hour < 12 ? 'AM' : 'PM'}';
  }

  Widget _leftPill() {
    final warn = _left <= 10;
    return Padding(
      padding: EdgeInsets.only(right: 10),
      child: Center(
        child: Container(
          height: 30,
          padding: EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: warn ? gold.withOpacity(.14) : _botBg,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: warn ? gold.withOpacity(.5) : line.withOpacity(.8)),
          ),
          child: Text('$_left left', style: TextStyle(fontFamily: 'JBMono', fontSize: 12.5, fontWeight: FontWeight.w700, color: warn ? gold : dim)),
        ),
      ),
    );
  }

  Widget _usedUp() {
    return Container(
      margin: EdgeInsets.fromLTRB(14, 6, 14, 16),
      padding: EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(24), border: Border.all(color: line.withOpacity(.8))),
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(shape: BoxShape.circle, color: gold.withOpacity(.16)),
              child: Icon(Icons.nightlight_round, size: 19, color: gold),
            ),
            SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('You used all $_dailyLimit chats today', style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w700)),
                SizedBox(height: 2),
                Text('Coach is back at $_resetAt', style: TextStyle(fontSize: 13, color: dim)),
              ]),
            ),
          ]),
          SizedBox(height: 12),
          Text('You can still log every set the normal way. Nothing else is limited.', style: TextStyle(fontSize: 13, color: dim, height: 1.4)),
          SizedBox(height: 12),
          PressFx(child: GestureDetector(
            onTap: () => Navigator.of(context).maybePop(),
            child: Container(
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(16)),
              child: Text('BACK TO MY WORKOUT', style: TextStyle(fontFamily: 'Oswald', fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: 1.4, color: ink)),
            ),
          )),
        ]),
      ),
    );
  }

  /// Free and guest users: the chat is a Pro feature, so show this instead of a chat that would only fail.
  Widget _lockedPage() {
    final guest = _data.isGuest;
    Widget tick(String s) => Padding(
          padding: EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Icon(Icons.check_rounded, size: 18, color: gold),
            SizedBox(width: 10),
            Expanded(child: Text(s, style: TextStyle(fontSize: 13.5, color: dim))),
          ]),
        );
    return ListView(
      padding: EdgeInsets.fromLTRB(20, 30, 20, 24),
      children: [
        Align(alignment: Alignment.centerLeft, child: Icon(Icons.auto_awesome, size: 28, color: gold)),
        SizedBox(height: 10),
        Text('Talk to your coach', style: TextStyle(fontFamily: 'Oswald', fontSize: 32, fontWeight: FontWeight.w700, height: 1.1, color: txt)),
        SizedBox(height: 10),
        Text(
          guest
              ? 'Say \u201cbench 60 \u00d7 10\u201d and it logs the set. Make a free account first, then Coach is part of Pro.'
              : 'Say \u201cbench 60 \u00d7 10\u201d and it logs the set. Ask about your training any time. Coach is part of Pro.',
          style: TextStyle(fontSize: 14, color: dim, height: 1.5),
        ),
        SizedBox(height: 22),
        Container(
          padding: EdgeInsets.fromLTRB(18, 14, 18, 14),
          decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(24), border: Border.all(color: line.withOpacity(.8))),
          child: Column(children: [
            tick('Log sets by talking or by photo'),
            tick('Plan a workout when you feel tired'),
            tick('Up to $_dailyLimit chats a day'),
          ]),
        ),
        SizedBox(height: 20),
        PressFx(child: GestureDetector(
          onTap: () => _go(4),
          child: Container(
            height: 54,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(18)),
            child: Text(guest ? 'SIGN UP' : 'SEE PRO', style: TextStyle(fontFamily: 'Oswald', fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 1.6, color: ink)),
          ),
        )),
        SizedBox(height: 4),
        PressFx(child: GestureDetector(
          onTap: () => Navigator.of(context).maybePop(),
          child: Container(height: 44, alignment: Alignment.center, child: Text('Not now', style: TextStyle(fontSize: 14, color: dim))),
        )),
      ],
    );
  }

  Widget _inputBar() {
    final hasText = ctl.text.trim().isNotEmpty || _staged != null;
    return Container(
      color: panel,
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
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
            padding: EdgeInsets.fromLTRB(8, 8, 8, 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              PressFx(child: GestureDetector(
                onTap: busy ? null : _plus,
                child: SizedBox(width: 46, height: 46, child: Icon(Icons.photo_camera_outlined, size: 24, color: gold)),
              )),
              SizedBox(width: 2),
              Expanded(
                child: TextField(
                  controller: ctl,
                  onSubmitted: (_) => _send(),
                  textInputAction: TextInputAction.send,
                  minLines: 1,
                  maxLines: 4,
                  style: TextStyle(fontSize: 15),
                  decoration: InputDecoration(
                    hintText: msgs.isEmpty ? 'Tell me, or ask me\u2026' : 'Fix it, or ask me anything\u2026',
                    hintStyle: TextStyle(color: faint),
                    filled: true,
                    fillColor: Pal.light ? panel2 : Color(0xFF1B1E26),
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide(color: line)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide(color: line)),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide(color: gold.withOpacity(.7))),
                  ),
                ),
              ),
              SizedBox(width: 6),
              PressFx(child: GestureDetector(
                onTap: hasText ? (busy ? null : _send) : _mic,
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: hasText ? (busy ? panel3 : gold) : gold.withOpacity(.16)),
                  child: Icon(hasText ? Icons.arrow_upward_rounded : Icons.mic_none_rounded, size: 24, color: hasText ? ink : gold),
                ),
              )),
            ]),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_listening && _wave.isAnimating) _wave.stop();
    return Scaffold(
      backgroundColor: _pageBg,
      appBar: AppBar(
        backgroundColor: _pageBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text('Tell Coach', style: TextStyle(fontFamily: 'Oswald', fontSize: 21, fontWeight: FontWeight.w600)),
        actions: [
          if (_data.isPro && _left > 0) _leftPill(),
          if (msgs.isNotEmpty && !busy)
            Padding(
              padding: EdgeInsets.only(right: 10),
              child: Center(
                child: PressFx(child: GestureDetector(
                  onTap: _newChat,
                  child: Container(
                    height: 38,
                    padding: EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(color: _botBg, borderRadius: BorderRadius.circular(19), border: Border.all(color: line.withOpacity(.8))),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.refresh_rounded, size: 16, color: gold),
                      SizedBox(width: 6),
                      Text('New chat', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: gold)),
                    ]),
                  ),
                )),
              ),
            ),
        ],
      ),
      body: !_data.isPro ? _lockedPage() : Column(children: [
        Expanded(
          child: msgs.isEmpty
              ? _emptyState()
              : ListView(
                  controller: scroll,
                  reverse: true,
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
                  children: [for (final m in msgs.reversed) _bubble(m)],
                ),
        ),
        if (_data.isPro && _left <= 0)
          _usedUp()
        else ...[
          if (!_listening) _chipRow(),
          _listening ? _recBar() : _inputBar(),
        ],
      ]),
    );
  }
}
