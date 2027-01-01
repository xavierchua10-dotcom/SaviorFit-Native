import 'ex_lib.dart';
import 'outbox.dart';
import 'repo.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

double _d(dynamic v) => v is num ? v.toDouble() : 0;
int _i(dynamic v) => v is num ? v.toInt() : 0;

/// 45 sec, 1:05 min
String holdTxt(int s) => s < 60 ? '$s sec' : '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')} min';

/// A set of a hold (plank, dead hang): the time, with the weight in front when there is one.
String holdSet(double kg, int sec, String unit) => kg > 0 ? '${fmtW(kg, unit)} $unit \u00d7 ${holdTxt(sec)}' : holdTxt(sec);

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String fmtDate(DateTime? d) => d == null ? '' : '${d.day} ${_months[d.month - 1]} ${d.year}';
const _dowShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
String fmtDay(DateTime? d) => d == null ? '' : '${_dowShort[d.weekday - 1]} ${_months[d.month - 1]} ${d.day}';
String fmtDur(Duration d) {
  final m = (d.inSeconds / 60).round();
  return m >= 60 ? '${m ~/ 60} h ${(m % 60).toString().padLeft(2, '0')} min' : '$m min';
}
String fmtClock(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
  final mm = m.toString().padLeft(2, '0'), ss = s.toString().padLeft(2, '0');
  return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
}
String monthLabel(DateTime d) => '${_months[d.month - 1]} ${d.year}';

/// A weight as text: one decimal, but small plates (21.25, 8.75) are shown in full.
String fmtW(double kg, String unit) {
  if (unit != 'lb' && (kg * 4 - (kg * 4).roundToDouble()).abs() < 1e-6) {
    return kg == kg.roundToDouble() ? kg.toStringAsFixed(0) : kg.toString();
  }
  final r = (kg * (unit == 'lb' ? 2.2046226 : 1.0) * 10).round() / 10;
  return r == r.roundToDouble() ? r.toStringAsFixed(0) : r.toString();
}

class SetEntry {
  SetEntry(this.kg, this.reps, [this.id = '', this.isPR = false, this.prType, this.note, this.ts]);
  double kg; // always kg, same as the web app
  int reps;
  String id;
  bool isPR;
  String? prType;
  String? note;
  DateTime? ts;

  static SetEntry fromMap(Map s) => SetEntry(
        _d(s['weightKg']),
        _i(s['reps']),
        '${s['id'] ?? ''}',
        s['isPR'] == true,
        s['prType'] == null ? null : '${s['prType']}',
        (s['note'] == null || '${s['note']}'.isEmpty) ? null : '${s['note']}',
        DateTime.tryParse('${s['timestamp'] ?? ''}')?.toLocal(),
      );
}

class CardioEntry {
  CardioEntry(this.id, this.sec, this.km, this.incline);
  final String id;
  final int sec;
  final double? km;
  final double? incline;
  static CardioEntry fromMap(Map m) => CardioEntry('${m['id'] ?? ''}', _i(m['durationSec']), m['distanceKm'] is num ? (m['distanceKm'] as num).toDouble() : null, m['inclinePct'] is num ? (m['inclinePct'] as num).toDouble() : null);
}

class Exercise {
  Exercise({
    required this.id,
    required this.name,
    required this.muscle,
    required this.target,
    required this.sets,
    this.cardio = false,
    this.cardioCount = 0,
    this.warmups = const [],
    this.cardioList = const [],
    this.coach,
    this.supersetWith,
  });
  final String? supersetWith; // id of the exercise it is paired with (both point at each other)
  final List<SetEntry> warmups;
  final List<CardioEntry> cardioList;
  final String id;
  String name;
  String muscle;
  final int? target;
  final List<SetEntry> sets;
  final bool cardio;
  final int cardioCount;
  final Map<String, dynamic>? coach; // Coach plan fields saved by the web app (sets, reps, kg, tag...)
  bool get done => !cardio && target != null && target! > 0 && sets.length >= target!;

  static Exercise fromMap(Map m) {
    final isCardio = m['kind'] == 'cardio';
    final rawSets = (m['sets'] is List) ? m['sets'] as List : const [];
    return Exercise(
      id: '${m['id'] ?? m['name']}',
      name: '${m['name'] ?? 'Exercise'}',
      muscle: m['muscle'] == null ? '' : '${m['muscle']}',
      target: m['targetSets'] is num ? (m['targetSets'] as num).toInt() : null,
      sets: [
        for (final s in rawSets)
          if (s is Map) SetEntry.fromMap(s)
      ],
      warmups: [
        for (final s in ((m['warmups'] is List) ? m['warmups'] as List : const []))
          if (s is Map) SetEntry.fromMap(s)
      ],
      coach: m['coach'] is Map ? Map<String, dynamic>.from((m['coach'] as Map).map((k, v) => MapEntry('$k', v))) : null,
      supersetWith: m['supersetWith'] == null ? null : '${m['supersetWith']}',
      cardio: isCardio,
      cardioCount: (m['cardio'] is List) ? (m['cardio'] as List).length : 0,
      cardioList: [
        for (final c in ((m['cardio'] is List) ? m['cardio'] as List : const []))
          if (c is Map) CardioEntry.fromMap(c)
      ],
    );
  }
}

class WorkoutSession {
  WorkoutSession({required this.id, required this.name, required this.when, required this.active, required this.exercises, this.coach, this.started});
  final DateTime? started; // when the workout was started (the 'date' field the web app saves)
  /// How long the workout took. Uses the first and last logged set times when it can, so a workout opened long
  /// before the first set (or finished long after the last) does not look hours long. Null when unknown or not believable.
  Duration? get duration {
    final r = _span;
    return r == null ? null : r.to.difference(r.from);
  }

  /// Start and end shown on the history page. They follow the first and last logged set, so they agree with the duration.
  DateTime? get spanStart => _span?.from;
  DateTime? get spanEnd => _span?.to;

  ({DateTime from, DateTime to})? get _span {
    final a = started, b = when;
    if (a == null || b == null || active) return null;
    DateTime? first, last;
    for (final e in exercises) {
      for (final st in e.sets) {
        final t = st.ts;
        if (t == null) continue;
        if (first == null || t.isBefore(first)) first = t;
        if (last == null || t.isAfter(last)) last = t;
      }
    }
    var from = a, to = b;
    if (first != null && last != null) {
      final f = first.subtract(Duration(minutes: 1));
      if (f.isAfter(from)) from = f;
      // Cardio has no set times, so the end is only tightened when there is none.
      if (!exercises.any((e) => e.cardioCount > 0)) {
        final l = last.add(Duration(minutes: 1));
        if (l.isBefore(to)) to = l;
      }
    }
    final d = to.difference(from);
    if (d.inSeconds < 60 || d.inHours >= 6) return null;
    return (from: from, to: to);
  }
  final Map<String, dynamic>? coach;
  final String id;
  final String name;
  final DateTime? when;
  final bool active;
  final List<Exercise> exercises;

  /// Weight × reps. A hold (plank) has seconds, not reps, so it does not count here.
  double get volumeKg => exercises.fold(0.0, (a, e) => Eff.isHold(e.name) ? a : a + e.sets.fold(0.0, (b, s) => b + Eff.load(e.name, s.kg) * s.reps));
  int get setCount => exercises.fold(0, (a, e) => a + e.sets.length);
  int get exerciseCount => exercises.where((e) => e.sets.isNotEmpty || e.cardioCount > 0).length;
  String get title => name.trim().isEmpty ? 'Workout' : name.trim();

  static WorkoutSession fromMap(Map m) {
    final exs = (m['exercises'] is List) ? m['exercises'] as List : const [];
    return WorkoutSession(
      id: '${m['id'] ?? ''}',
      name: m['name'] == null ? '' : '${m['name']}',
      when: DateTime.tryParse('${m['finishedAt'] ?? m['date'] ?? ''}')?.toLocal(),
      active: m['status'] == 'active',
      exercises: [for (final e in exs) if (e is Map) Exercise.fromMap(e)],
      started: m['finishedAt'] == null ? null : DateTime.tryParse('${m['date'] ?? ''}')?.toLocal(),
      coach: m['coach'] is Map ? Map<String, dynamic>.from((m['coach'] as Map).map((k, v) => MapEntry('$k', v))) : null,
    );
  }
}

class RoutineEx {
  RoutineEx(this.name, this.muscle, this.cardio);
  final String name;
  final String muscle;
  final bool cardio;
}

class Routine {
  Routine({required this.id, required this.name, required this.exercises});
  final String id;
  final String name;
  final List<RoutineEx> exercises;

  static Routine? fromMap(dynamic m) {
    if (m is! Map || m['id'] == null) return null;
    final exs = (m['exercises'] is List) ? m['exercises'] as List : const [];
    final list = [
      for (final e in exs)
        if (e is Map && e['name'] != null) RoutineEx('${e['name']}', e['muscle'] == null ? '' : '${e['muscle']}', e['kind'] == 'cardio')
    ];
    if (list.isEmpty) return null;
    return Routine(id: '${m['id']}', name: m['name'] == null ? 'Routine' : '${m['name']}', exercises: list);
  }
}

List<Routine> parseRoutines(dynamic raw) {
  final l = raw is List ? raw : const [];
  return [for (final r in l) if (Routine.fromMap(r) != null) Routine.fromMap(r)!];
}

class UserData {
  UserData({
    required this.unit,
    required this.tier,
    required this.email,
    required this.sessions,
    this.routines = const [],
    this.restSeconds = 90,
    this.restAuto = false,
    this.goal = 'hypertrophy',
    this.challenge = const {},
    this.rawSettings = const {},
    this.rawDoc = const {},
    this.weekGoal,
    this.restSound = true,
    this.restVibrate = true,
    this.haptic = true,
  }) {
    final b = rawSettings['bodyweightKg'];
    Eff.bw = b is num && b > 0 ? b.toDouble() : 0;
  }
  final bool restSound;
  final bool restVibrate;
  final bool haptic;
  final int? weekGoal; // settings.trainingDaysPerWeek
  final String goal;
  final Map<String, dynamic> challenge; // settings.challenge from the web app
  final Map<String, dynamic> rawSettings; // every settings.* field, as saved by the web app
  final Map<String, dynamic> rawDoc; // top-level user doc fields (subscription, trial dates...)
  final String unit; // 'kg' or 'lb'
  final String tier;
  final String email;
  final List<WorkoutSession> sessions;
  final List<Routine> routines;
  final int restSeconds;
  final bool restAuto;

  UserData copyWith({String? unit, List<WorkoutSession>? sessions, List<Routine>? routines, int? restSeconds, bool? restAuto, Map<String, dynamic>? challenge, bool? restSound, bool? restVibrate, bool? haptic, Map<String, dynamic>? settingsPatch, Map<String, dynamic>? docPatch}) => UserData(
        unit: unit ?? this.unit,
        tier: tier,
        email: email,
        sessions: sessions ?? this.sessions,
        routines: routines ?? this.routines,
        restSeconds: restSeconds ?? this.restSeconds,
        restAuto: restAuto ?? this.restAuto,
        goal: goal,
        challenge: challenge ?? this.challenge,
        rawSettings: settingsPatch == null ? rawSettings : {...rawSettings, ...settingsPatch},
        rawDoc: docPatch == null ? rawDoc : {...rawDoc, ...docPatch},
        weekGoal: weekGoal,
        restSound: restSound ?? this.restSound,
        restVibrate: restVibrate ?? this.restVibrate,
        haptic: haptic ?? this.haptic,
      );

  /// Same PR rules as the web app (weight / reps / e1RM). Warm-ups never count.
  /// Not handled yet: bodyweight-adjusted load.
  String? prKind(String name, double kg, int reps) {
    kg = roundNice(kg); // saved sets are rounded, so compare like with like (135 lb must equal 135 lb)
    final key = name.trim().toLowerCase();
    return prKindOf([
      for (final s in sessions)
        for (final e in s.exercises)
          if (e.name.trim().toLowerCase() == key)
            for (final x in e.sets) (x.kg, x.reps)
    ], kg, reps, goal == 'strength' ? 1 : 5, hold: Eff.isHold(name));
  }

  /// The longest hold so far at this weight or heavier (history and today). 0 = none yet.
  int holdBest(String name, double kg) {
    final key = name.trim().toLowerCase();
    var b = 0;
    for (final s in sessions) {
      for (final e in s.exercises) {
        if (e.name.trim().toLowerCase() != key) continue;
        for (final x in e.sets) {
          if (x.kg >= kg - .001 && x.reps > b) b = x.reps;
        }
      }
    }
    return b;
  }

  double get factor => unit == 'lb' ? 2.2046226 : 1.0;
  String w(double kg) => fmtW(kg, unit);

  String vol(double kg) {
    final r = (kg * factor).round().toString();
    final b = StringBuffer();
    for (int i = 0; i < r.length; i++) {
      if (i > 0 && (r.length - i) % 3 == 0) b.write(',');
      b.write(r[i]);
    }
    return b.toString();
  }

  WorkoutSession? get active {
    for (final s in sessions) {
      if (s.active) return s;
    }
    return null;
  }

  List<WorkoutSession> get done {
    final l = sessions.where((s) => !s.active).toList();
    l.sort((a, b) => (b.when ?? DateTime(2000)).compareTo(a.when ?? DateTime(2000)));
    return l;
  }

  WorkoutSession? get lastDone => done.isEmpty ? null : done.first;

  UserData withSession(WorkoutSession ws) {
    final l = List<WorkoutSession>.from(sessions);
    final i = l.indexWhere((x) => x.id == ws.id);
    if (i >= 0) {
      l[i] = ws;
    } else {
      l.insert(0, ws);
    }
    return copyWith(sessions: l);
  }

  /// Ids of the workouts finished at the spot you are at now (empty when elsewhere).
  static Set<String> hereIds = <String>{};

  /// Finished workouts, newest first, with the ones done where you are now ahead of the rest.
  List<WorkoutSession> get doneHereFirst {
    final d = done;
    if (hereIds.isEmpty) return d;
    return [...d.where((s) => hereIds.contains(s.id)), ...d.where((s) => !hereIds.contains(s.id))];
  }

  /// True when the last numbers for this exercise come from the spot you are at.
  bool isFromHere(String name) => done.any((s) => hereIds.contains(s.id) && s.exercises.any((e) => e.name == name && e.sets.isNotEmpty));

  /// Working sets of this exercise from the most recent finished workout, here if possible.
  List<SetEntry> prevSetsFor(String name) {
    for (final s in doneHereFirst) {
      for (final e in s.exercises) {
        if (e.name == name && e.sets.isNotEmpty) return e.sets;
      }
    }
    return const [];
  }

  /// Best set of the last finished workout (heaviest, then most reps).
  SetEntry? lastBestFor(String name) {
    final l = prevSetsFor(name);
    if (l.isEmpty) return null;
    var b = l.first;
    for (final x in l) {
      if (x.kg > b.kg + .001 || ((x.kg - b.kg).abs() <= .001 && x.reps > b.reps)) b = x;
    }
    return b;
  }

  /// Rep range for the goal, same as the web app.
  (int, int) get repRange => goal == 'strength' ? (1, 5) : (goal == 'endurance' ? (15, 20) : (8, 12));

  /// Last set of this exercise: today's workout first, otherwise the most recent finished one.
  SetEntry? lastSetFor(String name) {
    final a = active;
    if (a != null) {
      for (final e in a.exercises.reversed) {
        if (e.name == name && e.sets.isNotEmpty) return e.sets.last;
      }
    }
    for (final s in doneHereFirst) {
      for (final e in s.exercises) {
        if (e.name == name && e.sets.isNotEmpty) return e.sets.last;
      }
    }
    return null;
  }
}

/// READ ONLY. This never writes to Firestore, so it cannot change anything the web app saved.
Future<UserData> loadUserData(String uid, String email, {bool cacheOnly = false}) async {
  final db = FirebaseFirestore.instance;
  final opt = cacheOnly ? const GetOptions(source: Source.cache) : null;
  final box = (await Outbox.of(uid)).now();
  final snap = await db.collection('users').doc(uid).get(opt);
  if (cacheOnly && !snap.exists) throw StateError('nothing saved on this phone yet');
  final data = {...?snap.data()};
  for (final n in Outbox.names) {
    if (box.lists[n]!.isNotEmpty) data[n] = box.over(n, data[n]); // saved here with no internet, not in the cloud yet
  }
  final settings = (data['settings'] is Map) ? data['settings'] as Map : const {};
  final all = <Map>[];
  final seen = {...box.deleted}; // deleted here, maybe still in the archive
  void take(dynamic list) {
    if (list is! List) return;
    for (final s in list) {
      if (s is! Map) continue;
      final id = '${s['id'] ?? ''}';
      if (id.isNotEmpty) {
        if (seen.contains(id)) continue;
        seen.add(id);
      }
      all.add(s);
    }
  }

  take(data['sessions']);
  for (final m in all) {
    if (m['status'] == 'active') Repo.remember(m);
  }
  final ids = (data['archiveIds'] is List) ? List<String>.from((data['archiveIds'] as List).map((e) => '$e')) : <String>[];
  final chunks = await Future.wait(ids.map((k) async {
    try {
      final c = await db.collection('users').doc(uid).collection('archive').doc(k).get(opt);
      return c.data();
    } catch (_) {
      return null;
    }
  }));
  for (final c in chunks) {
    if (c != null) take(c['sessions']);
  }
  final rs = settings['restTimerDefaultSeconds'];
  return UserData(
    unit: settings['unit'] == 'lb' ? 'lb' : 'kg',
    tier: '${data['tier'] ?? 'basic'}',
    email: email,
    sessions: [for (final m in all) WorkoutSession.fromMap(m)],
    routines: parseRoutines(data['routines']),
    restSeconds: rs is num && rs > 0 ? rs.toInt() : 90,
    restAuto: settings['restTimerAutoStart'] == true,
    restSound: settings['restTimerSound'] != false,
    restVibrate: settings['restTimerVibrate'] != false,
    haptic: settings['hapticFeedback'] != false,
    goal: '${settings['goal'] ?? 'hypertrophy'}',
    weekGoal: settings['trainingDaysPerWeek'] is num ? (settings['trainingDaysPerWeek'] as num).toInt() : null,
    challenge: settings['challenge'] is Map ? Map<String, dynamic>.from((settings['challenge'] as Map).map((k, v) => MapEntry('$k', v))) : const {},
    rawSettings: Map<String, dynamic>.from(settings.map((k, v) => MapEntry('$k', v))),
    rawDoc: {for (final e in data.entries) if (e.key != 'sessions' && e.key != 'settings') '${e.key}': e.value},
  );
}
