import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'archive.dart';
import 'ex_lib.dart';
import 'outbox.dart';

dynamic _deep(dynamic v) {
  if (v is Map) return <String, dynamic>{for (final e in v.entries) '${e.key}': _deep(e.value)};
  if (v is List) return <dynamic>[for (final x in v) _deep(x)];
  return v;
}

final _rnd = Random();
// ---- instant preview of a save (so the screen never waits for the cloud) ----
List<String>? _rec; // while previewing: ids that get made are written here
List<String>? _play; // while replaying the real save: the same ids are handed out again
final Map<String, Map<String, dynamic>> _local = {}; // latest known copy of each active workout
int _replaying = 0;

String _id() {
  final r = _rec;
  if (r != null) {
    final v = newId();
    r.add(v);
    return v;
  }
  final p = _play;
  if (p != null && p.isNotEmpty) return p.removeAt(0);
  return newId();
}

String newId() => DateTime.now().microsecondsSinceEpoch.toRadixString(36) + _rnd.nextInt(1 << 30).toRadixString(36);
double roundNice(double v) => (v * 100).round() / 100;
String isoNow() => '${DateTime.now().toUtc().toIso8601String().substring(0, 23)}Z';

/// Saves run one after another, and work with no internet: the newest copy is read from the server
/// (or from this phone when offline). Offline, only the workouts that changed are kept (see Outbox) and are
/// put into the newest list from the server once the phone is back online.
Future<void> _queue = Future.value();

class _Snap {
  _Snap(this._d);
  final Map<String, dynamic>? _d;
  bool get exists => _d != null;
  Map<String, dynamic>? data() => _d;
}

class _OfflineTx {
  _OfflineTx(this.main);
  final DocumentReference<Map<String, dynamic>> main; // users/{uid}
  final List<Future<void> Function()> _writes = [];
  bool offline = false;
  bool _mainWritten = false;
  List<String> _archiveIds = const [];
  Map<String, List<dynamic>> _before = {};

  Future<_Snap> get(DocumentReference<Map<String, dynamic>> ref) async {
    Map<String, dynamic>? d;
    try {
      d = (await ref.get(const GetOptions(source: Source.server)).timeout(const Duration(seconds: 4))).data();
    } catch (_) {
      if (ref.path == main.path) offline = true;
      try {
        d = (await ref.get(const GetOptions(source: Source.cache))).data();
      } catch (_) {
        throw SaveException('No internet, and this phone has no saved copy yet. Open the app online once.');
      }
    }
    if (d == null || ref.path != main.path) return _Snap(d);
    _archiveIds = Archive.idsOf(d);
    final box = await Outbox.of(main.id);
    d = {...d, for (final n in Outbox.names) if (d[n] is List || box.lists[n]!.isNotEmpty) n: box.over(n, d[n])};
    // every change is made on a deep copy, so this stays as it was
    _before = {for (final n in Outbox.names) n: d[n] is List ? d[n] as List<dynamic> : const <dynamic>[]};
    return _Snap(d);
  }

  void set(DocumentReference<Map<String, dynamic>> ref, Map<String, dynamic> data, [SetOptions? options]) {
    final lists = [for (final n in Outbox.names) if (data[n] is List) n];
    if (ref.path != main.path || lists.isEmpty) {
      _writes.add(() => ref.set(data, options));
      return;
    }
    _writes.add(() async {
      final box = await Outbox.of(main.id);
      if (offline) {
        // never the whole list: only what changed
        for (final n in lists) {
          await box.keep(n, _before[n] ?? const [], data[n] as List<dynamic>);
        }
        return;
      }
      // what was waiting goes out together with this save
      final all = {...data, for (final n in Outbox.names) if (!data.containsKey(n) && box.lists[n]!.isNotEmpty) n: _before[n]};
      final sent = !box.isEmpty;
      if (sent) _mainWritten = true;
      await ref.set(all, options);
    });
  }

  Future<void> flush() async {
    var sure = true;
    for (final w in _writes) {
      // offline, the write waits on the phone and the future never answers, so do not wait for it
      try {
        await w().timeout(const Duration(milliseconds: 2500));
      } on TimeoutException {
        sure = false; // queued on the phone
      }
    }
    if (!_mainWritten || !sure) return;
    // the cloud has them now
    final box = await Outbox.of(main.id);
    final gone = box.deleted;
    if (gone.isNotEmpty && _archiveIds.isNotEmpty) {
      try {
        await _dropArchived(main, gone);
      } catch (_) {
        return box.clear(keep: gone); // tried again with the next save
      }
    }
    await box.clear();
  }
}

/// Takes workouts out of the archive, wherever they are in it.
Future<void> _dropArchived(DocumentReference<Map<String, dynamic>> main, Set<String> gone) {
  return FirebaseFirestore.instance.runTransaction<void>((t) async {
    final found = <DocumentReference<Map<String, dynamic>>, List<dynamic>>{};
    for (final k in Archive.idsOf((await t.get(main)).data())) {
      final ref = main.collection('archive').doc(k);
      final l = (await t.get(ref)).data()?['sessions'];
      if (l is! List) continue;
      final left = [for (final x in l) if (!(x is Map && gone.contains('${x['id']}'))) x];
      if (left.length != l.length) found[ref] = left;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    found.forEach((ref, l) => t.set(ref, {'sessions': l, 'updatedAt': now}, SetOptions(merge: true)));
  }, timeout: const Duration(seconds: 15));
}

Future<T> _txn<T>(DocumentReference<Map<String, dynamic>> ref, Future<T> Function(_OfflineTx tx) body) {
  final run = _queue.then((_) async {
    final tx = _OfflineTx(ref);
    final r = await body(tx);
    await tx.flush();
    return r;
  });
  _queue = run.then<void>((_) {}, onError: (_) {});
  return run;
}

class SaveException implements Exception {
  SaveException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Is this set a record compared with the sets done [before] it? 'weight', 'reps', 'e1rm' or null. Same rules as the web app.
/// [hold]: the number is seconds (plank). A record is longer than every hold at this weight or heavier, and at least as long as
/// the best at some weight that is not heavier. So a short hold with more weight is not a record.
String? prKindOf(Iterable<(double, int)> before, double kg, int reps, int floor, {bool hold = false}) {
  if (hold) {
    final best = <int, int>{};
    for (final (w, s) in before) {
      if (w >= kg - 0.001 && s >= reps) return null;
      final k = (w * 1000).round();
      if ((best[k] ?? 0) < s) best[k] = s;
    }
    final here = (kg * 1000).round();
    return best.entries.any((e) => e.key <= here && e.value <= reps) ? 'e1rm' : null; // the same label the web app gives a hold
  }
  double e1(double w, int r) => r <= 1 ? w : w * (1 + r / 30);
  double bestE = 0, bestW = 0, bestQ = 0;
  final repsAt = <int, int>{};
  int n = 0;
  for (final (w, r) in before) {
    n++;
    final v = e1(w, r);
    if (v > bestE) bestE = v;
    if (w > bestW) bestW = w;
    if (r >= floor && w > bestQ) bestQ = w;
    final k = (w * 1000).round();
    if ((repsAt[k] ?? 0) < r) repsAt[k] = r;
  }
  if (n == 0) return null;
  final thisE = e1(kg, reps);
  if (reps >= floor && kg > 0 && bestQ > 0 && kg > bestQ + 0.001) return 'weight';
  final topW = bestQ > 0 ? bestQ : bestW;
  final prev = repsAt[(kg * 1000).round()] ?? 0;
  if (prev > 0 && reps > prev && kg >= topW - 0.001) return 'reps';
  if (thisE > bestE + 0.001) return 'e1rm';
  return null;
}

/// Saves to the SAME Firestore document the web app uses.
/// Every change is one transaction that reads the newest copy, changes ONE workout, and writes the list back.
/// It never deletes a workout by itself, and keeps every field it does not understand.
class Repo {
  Repo(this.uid);
  final String uid;

  DocumentReference<Map<String, dynamic>> get _ref => FirebaseFirestore.instance.collection('users').doc(uid);

  /// Sends what was saved with no internet. True when nothing is left waiting.
  Future<bool> sendWaiting() async {
    if ((await Outbox.of(uid)).isEmpty) return true;
    try {
      await _txn<void>(_ref, (tx) async {
        final d = (await tx.get(_ref)).data();
        if (d == null || tx.offline) return;
        final box = await Outbox.of(uid);
        if (box.isEmpty) return;
        tx.set(_ref, {for (final n in Outbox.names) if (box.lists[n]!.isNotEmpty) n: d[n], 'updatedAt': DateTime.now().millisecondsSinceEpoch}, SetOptions(merge: true));
      });
    } catch (_) {}
    return (await Outbox.of(uid)).isEmpty;
  }

  // ---------- Archive ----------
  static bool _archiveDenied = false; // the database rules do not allow it: everything stays in the main document

  /// Every workout (main list + archive) is read, [drop] taken out, [add] put in, and split again, in ONE transaction:
  /// all of it is saved or nothing is. False = the archive is not allowed and nothing was changed.
  Future<bool> _split({List<dynamic> add = const [], Set<String> drop = const {}, Map<String, dynamic> extra = const {}}) async {
    try {
      await FirebaseFirestore.instance.runTransaction<void>((t) async {
        final main = (await t.get(_ref)).data();
        if (main == null) throw SaveException('Account data not found. Nothing was saved.');
        final ids = Archive.idsOf(main);
        final old = <String, List<dynamic>>{};
        for (final k in ids) {
          final c = (await t.get(_ref.collection('archive').doc(k))).data();
          if (c == null) continue;
          if (c['sessions'] is! List) throw SaveException('Safety stop: nothing was saved.');
          old[k] = c['sessions'] as List<dynamic>;
        }
        final full = [for (final x in Archive.assemble(main['sessions'], old)) if (!(x is Map && drop.contains('${x['id']}'))) x];
        final have = {for (final x in full) if (x is Map) '${x['id']}'};
        full.addAll([for (final x in add) if (x is Map && have.add('${x['id']}')) x]);
        final part = Archive.partition(full, ids, DateTime.now());
        if (!Archive.keepsAll(full, part.recent, part.chunks)) throw SaveException('Safety stop: nothing was saved.');
        final keys = part.chunks.keys.toList()..sort();
        final now = DateTime.now().millisecondsSinceEpoch;
        for (final k in keys) {
          if (!Outbox.same(old[k], part.chunks[k])) t.set(_ref.collection('archive').doc(k), {'sessions': part.chunks[k], 'updatedAt': now});
        }
        for (final k in ids) {
          if (!keys.contains(k)) t.delete(_ref.collection('archive').doc(k));
        }
        t.set(_ref, {...extra, 'sessions': part.recent, 'archiveIds': keys, 'updatedAt': now}, SetOptions(merge: true));
      }, timeout: const Duration(seconds: 20), maxAttempts: 3);
      return true;
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
      _archiveDenied = true;
      return false;
    }
  }

  /// When the history gets too big for one document, old finished workouts move to the archive. They still show everywhere.
  /// True when something moved. With no internet, or with changes still waiting, nothing happens: next time.
  Future<bool> tidy() {
    final run = _queue.then((_) async {
      if (_archiveDenied || !(await Outbox.of(uid)).isEmpty) return false;
      final main = (await _ref.get(const GetOptions(source: Source.cache))).data();
      final list = main?['sessions'];
      if (list is! List || list.any((x) => x is Map && x['status'] == 'active' && _has(x))) return false;
      if (Archive.sizeOf(list) <= Archive.trigger) return false;
      if (Archive.partition(list, Archive.idsOf(main), DateTime.now()).recent.length == list.length) return false; // all of it is recent
      await FirebaseFirestore.instance.waitForPendingWrites().timeout(const Duration(seconds: 5));
      if (!await _split()) return false;
      // keep a copy on the phone, so the old workouts also show with no internet
      final now = (await _ref.get()).data();
      await Future.wait([for (final k in Archive.idsOf(now)) _ref.collection('archive').doc(k).get()]);
      return true;
    }).timeout(const Duration(seconds: 40));
    final safe = run.catchError((Object _) => false);
    _queue = safe.then<void>((_) {});
    return safe;
  }

  /// Remember the newest copy of a workout (used to show a change instantly).
  static void remember(Map m) {
    final id = '${m['id'] ?? ''}';
    if (id.isEmpty) return;
    _local[id] = _deep(m) as Map<String, dynamic>;
  }

  /// Runs [op] on the phone's own copy only, and returns what the workout will look like. Null = could not (use the normal slow way).
  static Future<Map<String, dynamic>?> preview(Future<Map<String, dynamic>> Function() op, List<String> tape) async {
    _rec = tape;
    Future<Map<String, dynamic>> f;
    try {
      f = op();
    } catch (_) {
      _rec = null;
      return null;
    }
    _rec = null;
    try {
      return await f;
    } catch (_) {
      return null;
    }
  }

  /// The real save for something already shown: same ids as the preview.
  static Future<Map<String, dynamic>> replay(List<String> tape, Future<Map<String, dynamic>> Function() op) {
    _play = List<String>.of(tape);
    _replaying++;
    Future<Map<String, dynamic>> f;
    try {
      f = op();
    } catch (e) {
      _replaying--;
      rethrow;
    } finally {
      _play = null;
    }
    return f.whenComplete(() => _replaying--);
  }

  Future<Map<String, dynamic>> _mutate(String sessionId, void Function(Map<String, dynamic> s) fn, {Map<String, dynamic>? create}) {
    if (_rec != null) {
      try {
        final base = _local[sessionId];
        Map<String, dynamic> s;
        if (base != null) {
          s = _deep(base) as Map<String, dynamic>;
        } else if (create != null) {
          s = _deep(create) as Map<String, dynamic>;
        } else {
          return Future.error(SaveException('No local copy.'));
        }
        fn(s);
        _local[sessionId] = _deep(s) as Map<String, dynamic>;
        return Future.value(s);
      } catch (e) {
        return Future.error(e);
      }
    }
    final play = _play;
    return _txn<Map<String, dynamic>>(_ref, (tx) async {
      final snap = await tx.get(_ref);
      if (!snap.exists) throw SaveException('Account data not found. Nothing was saved.');
      final data = snap.data() ?? <String, dynamic>{};
      final raw = data['sessions'];
      final list = raw is List ? (_deep(raw) as List<dynamic>) : <dynamic>[];
      final before = list.length;
      var idx = list.indexWhere((x) => x is Map && '${x['id']}' == sessionId);
      Map<String, dynamic> s;
      if (idx >= 0) {
        s = list[idx] as Map<String, dynamic>;
      } else if (create != null) {
        if (list.any((x) => x is Map && x['status'] == 'active')) {
          throw SaveException('A workout is already in progress. Pull down to refresh.');
        }
        s = Map<String, dynamic>.from(create);
        list.insert(0, s);
        idx = 0;
      } else {
        throw SaveException('That workout was not found. Pull down to refresh.');
      }
      final keep = _play;
      _play = play;
      try {
        fn(s);
      } finally {
        _play = keep;
      }
      if (list.length < before) throw SaveException('Safety stop: nothing was saved.');
      tx.set(_ref, {'sessions': list, 'updatedAt': DateTime.now().millisecondsSinceEpoch}, SetOptions(merge: true));
      if (_replaying <= 1) _local[sessionId] = _deep(s) as Map<String, dynamic>;
      return s;
    });
  }

  Map<String, dynamic> _ex(Map<String, dynamic> s, String exId) {
    final exs = s['exercises'];
    if (exs is List) {
      for (final e in exs) {
        if (e is Map && '${e['id']}' == exId) return e as Map<String, dynamic>;
      }
    }
    throw SaveException('Exercise not found. Pull down to refresh.');
  }

  List<dynamic> _sets(Map<String, dynamic> ex) {
    final v = ex['sets'];
    if (v is List) return v;
    final l = <dynamic>[];
    ex['sets'] = l;
    return l;
  }

  Future<Map<String, dynamic>> startSession() {
    final id = _id();
    return _mutate(id, (s) {}, create: {'id': id, 'name': '', 'date': isoNow(), 'status': 'active', 'exercises': <dynamic>[]});
  }

  /// Empties today's workout (exercises and title). The workout itself stays.
  Future<Map<String, dynamic>> resetSession(String sid) {
    return _mutate(sid, (s) {
      s['exercises'] = <dynamic>[];
      s['name'] = '';
      s.remove('repeatedFromId');
    });
  }

  /// Starts a Coach workout: the same fields the web app writes (session.coach and exercise.coach).
  Future<Map<String, dynamic>> startCoachPlan(String name, Map<String, dynamic> coach, List<Map<String, dynamic>> exercises, {String? reuseId}) {
    final id = reuseId ?? _id();
    final fields = <String, dynamic>{
      'name': name,
      'coach': coach,
      'exercises': [for (final e in exercises) {'id': _id(), 'sets': <dynamic>[], 'done': false, ...e}],
    };
    return _mutate(id, (s) {
      if (reuseId != null) _refill(s, fields);
    }, create: {'id': id, 'date': isoNow(), 'status': 'active', ...fields});
  }

  /// Changes fields inside exercise.coach (kg, skipped, sets...). A null value removes the field.
  Future<Map<String, dynamic>> coachPatch(String sid, String exId, Map<String, dynamic> patch) {
    return _mutate(sid, (s) {
      final e = _ex(s, exId);
      final c = e['coach'] is Map ? e['coach'] as Map<String, dynamic> : <String, dynamic>{};
      patch.forEach((k, v) => v == null ? c.remove(k) : c[k] = v);
      e['coach'] = c;
    });
  }

  /// Gives workout exercises a Coach target (Coach mode on a workout you already have).
  Future<Map<String, dynamic>> coachAdopt(String sid, Map<String, Map<String, dynamic>> byExId, Map<String, dynamic>? sessionCoach) {
    return _mutate(sid, (s) {
      final exs = s['exercises'];
      if (exs is List) {
        for (final e in exs) {
          if (e is Map && byExId.containsKey('${e['id']}')) e['coach'] = byExId['${e['id']}'];
        }
      }
      if (sessionCoach != null && s['coach'] is! Map) s['coach'] = sessionCoach;
    });
  }

  Future<Map<String, dynamic>> addCoachExercise(String sid, String name, String muscle, Map<String, dynamic> coach) {
    return _mutate(sid, (s) {
      final exs = s['exercises'];
      final l = exs is List ? exs : <dynamic>[];
      l.add({'id': _id(), 'name': name, 'muscle': muscle.isEmpty ? null : muscle, 'sets': <dynamic>[], 'done': false, 'coach': coach});
      s['exercises'] = l;
    });
  }

  Future<Map<String, dynamic>> renameSession(String sid, String name) => _mutate(sid, (s) {
        if (s['exercises'] is! List || (s['exercises'] as List).isEmpty) s['date'] = isoNow(); // named before the first exercise: the clock starts now
        s['name'] = name;
      });

  Future<Map<String, dynamic>> addExercise(String sid, String exId, String name, String muscle, {bool cardio = false}) {
    return _mutate(sid, (s) {
      final exs = s['exercises'];
      final l = exs is List ? exs : <dynamic>[];
      l.add({'id': exId, 'name': name, 'muscle': muscle.isEmpty ? null : muscle, 'sets': <dynamic>[], 'done': false, if (cardio) ...{'kind': 'cardio', 'cardio': <dynamic>[]}});
      s['exercises'] = l;
    });
  }

  Future<Map<String, dynamic>> deleteExercise(String sid, String exId) {
    return _mutate(sid, (s) {
      _ex(s, exId);
      s['exercises'] = (s['exercises'] as List).where((e) => !(e is Map && '${e['id']}' == exId)).toList();
      _unpair(s, exId);
    });
  }

  Future<Map<String, dynamic>> addSet(String sid, String exId, String setId, double kg, int reps, {String? prType, bool warm = false}) {
    return _mutate(sid, (s) {
      final ex = _ex(s, exId);
      if (warm) {
        final w = ex['warmups'];
        final l = w is List ? w : <dynamic>[];
        l.add({'id': setId, 'weightKg': roundNice(kg), 'reps': reps, 'timestamp': isoNow()});
        ex['warmups'] = l;
      } else {
        _sets(ex).add({'id': setId, 'weightKg': roundNice(kg), 'reps': reps, 'isPR': prType != null, if (prType != null) 'prType': prType, 'timestamp': isoNow()});
      }
    });
  }

  /// Fills a workout that was already open. If it sat empty until now, its clock starts now.
  void _refill(Map<String, dynamic> s, Map<String, dynamic> fields) {
    if (s['exercises'] is! List || (s['exercises'] as List).isEmpty) s['date'] = isoNow();
    s.addAll(fields);
  }

  /// Frees the superset partner of an exercise that is going away.
  void _unpair(Map<String, dynamic> s, String exId) {
    for (final x in (s['exercises'] as List)) {
      if (x is Map && '${x['supersetWith'] ?? ''}' == exId) x.remove('supersetWith');
    }
  }

  /// "Change exercise": swaps the exercise that is already in the workout, also between strength and cardio
  /// (only while nothing is logged on it, so a set or a cardio entry is never lost).
  Future<Map<String, dynamic>> renameExercise(String sid, String exId, String name, String muscle, {bool cardio = false}) {
    return _mutate(sid, (s) {
      final ex = _ex(s, exId);
      bool has(String k) => ex[k] is List && (ex[k] as List).isNotEmpty;
      if (cardio && ex['kind'] != 'cardio') {
        if (has('sets') || has('warmups')) throw SaveException('This exercise already has sets. Add the cardio as a new exercise.');
        ex['kind'] = 'cardio';
        if (ex['cardio'] is! List) ex['cardio'] = <dynamic>[];
        ex.remove('supersetWith');
        ex.remove('coach');
        _unpair(s, exId);
      } else if (!cardio && ex['kind'] == 'cardio') {
        if (has('cardio')) throw SaveException('This exercise already has cardio logged. Add the other one as a new exercise.');
        ex.remove('kind');
        ex.remove('cardio');
      }
      ex['name'] = name;
      ex['muscle'] = muscle.isEmpty ? null : muscle;
    });
  }

  /// Pairs two exercises as a superset (both point at each other) and moves the partner right under the first.
  Future<Map<String, dynamic>> linkSuperset(String sid, String aId, String bId) {
    return _mutate(sid, (s) {
      final a = _ex(s, aId);
      final b = _ex(s, bId);
      a['supersetWith'] = bId;
      b['supersetWith'] = aId;
      final l = s['exercises'] as List;
      l.removeWhere((x) => x is Map && '${x['id']}' == bId);
      final at = l.indexWhere((x) => x is Map && '${x['id']}' == aId);
      l.insert(at + 1, b);
    });
  }

  Future<Map<String, dynamic>> unlinkSuperset(String sid, String exId) {
    return _mutate(sid, (s) {
      final a = _ex(s, exId);
      final pid = a['supersetWith'];
      a.remove('supersetWith');
      if (pid != null) {
        for (final x in (s['exercises'] as List)) {
          if (x is Map && '${x['id']}' == '$pid') x.remove('supersetWith');
        }
      }
    });
  }

  /// Moves a set between working sets and warm-ups (a warm-up is never a PR).
  Future<Map<String, dynamic>> toggleWarm(String sid, String exId, String setId) {
    return _mutate(sid, (s) {
      final ex = _ex(s, exId);
      final sets = _sets(ex);
      final w = ex['warmups'] is List ? ex['warmups'] as List : <dynamic>[];
      int i = sets.indexWhere((x) => x is Map && '${x['id']}' == setId);
      List from = sets, to = w;
      bool toWarm = true;
      if (i < 0) {
        i = w.indexWhere((x) => x is Map && '${x['id']}' == setId);
        from = w;
        to = sets;
        toWarm = false;
      }
      if (i < 0) throw SaveException('Set not found. Pull down to refresh.');
      final st = from.removeAt(i) as Map<String, dynamic>;
      if (toWarm) {
        st['isPR'] = false;
        st.remove('prType');
      }
      final ts = '${st['timestamp'] ?? ''}';
      int at = to.length;
      if (ts.isNotEmpty) {
        for (int k = 0; k < to.length; k++) {
          final t = to[k] is Map ? '${(to[k] as Map)['timestamp'] ?? ''}' : '';
          if (t.isNotEmpty && t.compareTo(ts) > 0) {
            at = k;
            break;
          }
        }
      }
      to.insert(at, st);
      ex['sets'] = sets;
      ex['warmups'] = w;
    });
  }

  /// Edits a working set or a warm-up. note: null = leave the note alone, '' = remove it.
  Future<Map<String, dynamic>> editSet(String sid, String exId, String setId, double kg, int reps, {String? note}) {
    return _mutate(sid, (s) {
      final ex = _ex(s, exId);
      for (final key in ['sets', 'warmups']) {
        final l = ex[key];
        if (l is! List) continue;
        for (final x in l) {
          if (x is Map && '${x['id']}' == setId) {
            final old = x['weightKg'], same = old is num && roundNice(old.toDouble()) == roundNice(kg) && x['reps'] == reps;
            if (!same) {
              x['weightKg'] = roundNice(kg);
              x['reps'] = reps;
            }
            // only a real change of weight or reps takes the PR badge away, not a note
            if (key == 'sets' && !same) {
              x['isPR'] = false;
              x.remove('prType');
            }
            if (note != null) {
              if (note.trim().isEmpty) {
                x.remove('note');
              } else {
                x['note'] = note.trim().length > 240 ? note.trim().substring(0, 240) : note.trim();
              }
            }
            return;
          }
        }
      }
      throw SaveException('Set not found. Pull down to refresh.');
    });
  }

  Future<Map<String, dynamic>> deleteSet(String sid, String exId, String setId) {
    return _mutate(sid, (s) {
      final ex = _ex(s, exId);
      ex['sets'] = _sets(ex).where((x) => !(x is Map && '${x['id']}' == setId)).toList();
      if (ex['warmups'] is List) {
        ex['warmups'] = (ex['warmups'] as List).where((x) => !(x is Map && '${x['id']}' == setId)).toList();
      }
    });
  }

  Future<Map<String, dynamic>> addCardio(String sid, String exId, int sec, double? km, double? incline) {
    return _mutate(sid, (s) {
      final ex = _ex(s, exId);
      final c = ex['cardio'];
      final l = c is List ? c : <dynamic>[];
      l.add({'id': _id(), 'durationSec': sec, 'distanceKm': km == null ? null : (km * 1000).round() / 1000, 'inclinePct': incline, 'timestamp': isoNow()});
      ex['cardio'] = l;
      ex['kind'] = 'cardio';
    });
  }

  Future<Map<String, dynamic>> deleteCardio(String sid, String exId, String entryId) {
    return _mutate(sid, (s) {
      final ex = _ex(s, exId);
      if (ex['cardio'] is List) {
        ex['cardio'] = (ex['cardio'] as List).where((x) => !(x is Map && '${x['id']}' == entryId)).toList();
      }
    });
  }

  Future<Map<String, dynamic>> finishSession(String sid) {
    return _mutate(sid, (s) {
      final exs = (s['exercises'] is List) ? s['exercises'] as List : <dynamic>[];
      bool hasWork(dynamic e) {
        if (e is! Map) return false;
        if (e['kind'] == 'cardio') return e['cardio'] is List && (e['cardio'] as List).isNotEmpty;
        return e['sets'] is List && (e['sets'] as List).isNotEmpty;
      }

      final kept = exs.where(hasWork).toList();
      if (kept.isEmpty) throw SaveException('Log at least one set before finishing.');
      if (kept.length != exs.length) {
        final ids = {for (final e in kept) '${(e as Map)['id']}'};
        for (final e in kept) {
          final m = e as Map;
          if (m['supersetWith'] != null && !ids.contains('${m['supersetWith']}')) m.remove('supersetWith');
        }
        s['exercises'] = kept;
      }
      s['status'] = 'done';
      s['finishedAt'] ??= isoNow();
    });
  }

  /// Runs [change] on the list that holds workout [sid]: the main document, or an older archive chunk.
  Future<void> _changeFinished(String sid, String nothing, void Function(List<dynamic> list, int idx) change) {
    return _txn<void>(_ref, (tx) async {
      final snap = await tx.get(_ref);
      if (!snap.exists) throw SaveException('Account data not found. $nothing');
      final data = snap.data() ?? <String, dynamic>{};
      bool isIt(dynamic x) => x is Map && '${x['id']}' == sid;
      final raw = data['sessions'];
      final list = raw is List ? (_deep(raw) as List<dynamic>) : <dynamic>[];
      final idx = list.indexWhere(isIt);
      final now = DateTime.now().millisecondsSinceEpoch;
      final ids = Archive.idsOf(data);
      if (idx >= 0) {
        change(list, idx);
        // a second copy in the archive would bring a deleted workout back
        if (ids.isNotEmpty && !tx.offline && !list.any(isIt)) await _dropArchived(_ref, {sid});
        tx.set(_ref, {'sessions': list, 'updatedAt': now}, SetOptions(merge: true));
        return;
      }
      for (final k in ids) {
        final ref = _ref.collection('archive').doc(k);
        final c = await tx.get(ref);
        final cr = c.data()?['sessions'];
        if (cr is! List || !cr.any(isIt)) continue;
        if (tx.offline) {
          // only this workout waits on the phone, never the whole quarter
          final cl = _deep(cr) as List<dynamic>;
          change(cl, cl.indexWhere(isIt));
          await (await Outbox.of(uid)).keep('sessions', [cr.firstWhere(isIt)], [for (final x in cl) if (isIt(x)) x]);
          return;
        }
        await FirebaseFirestore.instance.runTransaction<void>((t) async {
          final l = (await t.get(ref)).data()?['sessions'];
          final cl = l is List ? (_deep(l) as List<dynamic>) : <dynamic>[];
          final i = cl.indexWhere(isIt);
          if (i < 0) throw SaveException('That workout was not found. Pull down to refresh.');
          change(cl, i);
          t.set(ref, {'sessions': cl, 'updatedAt': now}, SetOptions(merge: true));
          t.set(_ref, {'updatedAt': now}, SetOptions(merge: true));
        }, timeout: const Duration(seconds: 15));
        return;
      }
      throw SaveException('That workout was not found. Pull down to refresh.');
    });
  }

  /// Replaces one FINISHED workout with an edited copy (History > Edit session). Everything else is untouched.
  Future<void> replaceSession(String sid, Map<String, dynamic> edited) => _changeFinished(sid, 'Nothing was saved.', (list, i) => list[i] = edited);

  /// Deletes ONE finished workout (History > Delete session, after the confirm). Never the active one.
  Future<void> deleteSession(String sid) => _changeFinished(sid, 'Nothing was deleted.', (list, i) {
        if ((list[i] as Map)['status'] == 'active') throw SaveException('Finish or reset today\u2019s workout first.');
        list.removeAt(i);
      });

  /// Starts a workout with exercises already in it (a routine or a template).
  Future<Map<String, dynamic>> startWith(String name, List<Map<String, dynamic>> exercises, {String? reuseId}) {
    final id = reuseId ?? _id();
    Map<String, dynamic> build() => {
      'name': name,
      'exercises': [
        for (final e in exercises)
          {
            'id': _id(),
            'name': e['name'],
            'muscle': (e['muscle'] == null || e['muscle'] == '') ? null : e['muscle'],
            'sets': <dynamic>[],
            'done': false,
            if (e['targetSets'] != null) 'targetSets': e['targetSets'],
            if (e['kind'] == 'cardio') ...{'kind': 'cardio', 'cardio': <dynamic>[]},
          }
      ],
    };
    return _mutate(id, (s) {
      if (reuseId != null) _refill(s, build());
    }, create: {'id': id, 'date': isoNow(), 'status': 'active', ...build()});
  }

  Future<List<dynamic>> _mutateRoutines(void Function(List<dynamic> l) fn, int expectDelta) {
    return _txn<List<dynamic>>(_ref, (tx) async {
      final snap = await tx.get(_ref);
      if (!snap.exists) throw SaveException('Account data not found. Nothing was saved.');
      final raw = (snap.data() ?? <String, dynamic>{})['routines'];
      final list = raw is List ? (_deep(raw) as List<dynamic>) : <dynamic>[];
      final before = list.length;
      fn(list);
      if (list.length != before + expectDelta) throw SaveException('Safety stop: nothing was saved.');
      tx.set(_ref, {'routines': list, 'updatedAt': DateTime.now().millisecondsSinceEpoch}, SetOptions(merge: true));
      return list;
    });
  }

  Future<List<dynamic>> saveRoutine(String name, List<Map<String, dynamic>> exercises) {
    return _mutateRoutines((l) {
      l.insert(0, {
        'id': _id(),
        'name': name,
        'exercises': [
          for (final e in exercises)
            {'name': e['name'], 'muscle': (e['muscle'] == null || e['muscle'] == '') ? null : e['muscle'], if (e['kind'] == 'cardio') 'kind': 'cardio'}
        ],
      });
    }, 1);
  }

  Future<List<dynamic>> deleteRoutine(String id) {
    return _mutateRoutines((l) => l.removeWhere((x) => x is Map && '${x['id']}' == id), -1);
  }

  /// Changes ONE setting only (for example settings.unit). Everything else in settings stays as it is.
  Future<void> setSetting(String key, dynamic value) => setSettings({key: value});

  Future<void> setSettings(Map<String, dynamic> kv) {
    return _ref.update({for (final e in kv.entries) 'settings.${e.key}': e.value, 'updatedAt': DateTime.now().millisecondsSinceEpoch}).timeout(const Duration(seconds: 3), onTimeout: () {});
  }

  // ---------- Backup, restore, erase, delete ----------
  /// Every finished workout (main list + archive chunks) and the routines, as the raw saved maps.
  Future<({List<Map<String, dynamic>> sessions, List<Map<String, dynamic>> routines})> fetchRaw() async {
    final box = (await Outbox.of(uid)).now();
    final snap = await _ref.get();
    final data = {...?snap.data()};
    for (final n in Outbox.names) {
      data[n] = box.over(n, data[n]);
    }
    final seen = {...box.deleted}; // deleted here, maybe still in the archive
    final out = <Map<String, dynamic>>[];
    void take(dynamic l) {
      if (l is! List) return;
      for (final x in l) {
        if (x is! Map) continue;
        final id = '${x['id'] ?? ''}';
        if (id.isNotEmpty && !seen.add(id)) continue;
        out.add(_deep(x) as Map<String, dynamic>);
      }
    }

    take(data['sessions']);
    final ids = data['archiveIds'] is List ? [for (final e in data['archiveIds'] as List) '$e'] : <String>[];
    for (final k in ids) {
      // A chunk that cannot be read is an error: a backup must never look complete when it is not.
      final c = await _ref.collection('archive').doc(k).get();
      take(c.data()?['sessions']);
    }
    final r = data['routines'];
    return (sessions: out, routines: [if (r is List) for (final x in r) if (x is Map) _deep(x) as Map<String, dynamic>]);
  }

  /// Adds back workouts and routines that are missing (matched by id). Never deletes or changes anything.
  Future<({int sessions, int routines})> restoreMissing(List<dynamic> sessions, List<dynamic> routines) async {
    await sendWaiting();
    final have = await fetchRaw();
    final haveS = {for (final x in have.sessions) '${x['id']}'};
    final haveR = {for (final x in have.routines) '${x['id']}'};
    final addS = <Map<String, dynamic>>[];
    for (final x in sessions) {
      if (x is! Map) continue;
      final id = '${x['id'] ?? ''}';
      if (id.isEmpty || haveS.contains(id) || x['exercises'] is! List || x['status'] == 'active') continue;
      final m = _deep(x) as Map<String, dynamic>;
      m['status'] = 'done';
      haveS.add(id);
      addS.add(m);
    }
    final addR = <Map<String, dynamic>>[];
    for (final x in routines) {
      if (x is! Map) continue;
      final id = '${x['id'] ?? ''}';
      if (id.isEmpty || haveR.contains(id)) continue;
      haveR.add(id);
      addR.add(_deep(x) as Map<String, dynamic>);
    }
    if (addS.isEmpty && addR.isEmpty) return (sessions: 0, routines: 0);
    await _txn<void>(_ref, (tx) async {
      final snap = await tx.get(_ref);
      final data = snap.data() ?? <String, dynamic>{};
      final sl = data['sessions'] is List ? (_deep(data['sessions']) as List<dynamic>) : <dynamic>[];
      final rl = data['routines'] is List ? (_deep(data['routines']) as List<dynamic>) : <dynamic>[];
      final nowS = {for (final x in sl) if (x is Map) '${x['id']}'};
      final nowR = {for (final x in rl) if (x is Map) '${x['id']}'};
      sl.addAll(addS.where((x) => !nowS.contains('${x['id']}')));
      rl.insertAll(0, addR.where((x) => !nowR.contains('${x['id']}')));
      // too much for one document: the old ones go straight to the archive
      if (!tx.offline && !_archiveDenied && Archive.sizeOf(sl) > Archive.trigger && await _split(add: addS, extra: {'routines': rl})) return;
      tx.set(_ref, {'sessions': sl, 'routines': rl, 'updatedAt': DateTime.now().millisecondsSinceEpoch}, SetOptions(merge: true));
    });
    return (sessions: addS.length, routines: addR.length);
  }

  /// Waits until every save that was started is done.
  static Future<void> idle() => _queue;

  static bool _has(dynamic x) => x is Map && x['exercises'] is List && (x['exercises'] as List).isNotEmpty;

  /// Leaves out an open workout that has nothing in it.
  static List<Map<String, dynamic>> withWork(List<dynamic> l) => [for (final x in l) if (x is Map && '${x['id'] ?? ''}'.isNotEmpty && x['exercises'] is List && (x['status'] != 'active' || _has(x))) _deep(x) as Map<String, dynamic>];

  static String _when(Map s, [dynamic set]) => '${(set is Map ? set['timestamp'] : null) ?? s['date'] ?? ''}';

  /// The same workouts, with an open one marked as finished at its last set.
  static List<Map<String, dynamic>> closed(List<dynamic> l) => [
        for (final s in withWork(l))
          if (s['status'] != 'active')
            s
          else
            {
              ...s,
              'status': 'done',
              'finishedAt': [
                _when(s),
                for (final e in s['exercises'] as List)
                  if (e is Map)
                    for (final k in const ['sets', 'warmups', 'cardio'])
                      if (e[k] is List)
                        for (final x in e[k] as List) _when(s, x),
              ].reduce((a, b) => a.compareTo(b) >= 0 ? a : b),
            },
      ];

  /// Adds a guest's workouts and routines to this account. Nothing that is already here is changed or removed.
  Future<({int sessions, int routines})> addGuest(List<dynamic> sessions, List<dynamic> routines, {bool strength = false}) async {
    final have = await fetchRaw(); // with the archive, so nothing is added twice
    final ids = {for (final x in have.sessions) '${x['id']}'};
    final mine = [for (final x in withWork(sessions)) if (ids.add('${x['id']}')) x];
    _checkBadges(mine, have.sessions, strength ? 1 : 5);
    var addedS = 0, addedR = 0;
    await _txn<void>(_ref, (tx) async {
      final data = (await tx.get(_ref)).data() ?? <String, dynamic>{};
      var sl = data['sessions'] is List ? (_deep(data['sessions']) as List<dynamic>) : <dynamic>[];
      final rl = data['routines'] is List ? (_deep(data['routines']) as List<dynamic>) : <dynamic>[];
      // Only one workout can be open. If this account has one going, the guest's open one goes to History.
      final busy = sl.any((x) => x is Map && x['status'] == 'active' && _has(x));
      final guestOpen = mine.any((x) => x['status'] == 'active');
      if (guestOpen && !busy) sl = [for (final x in sl) if (!(x is Map && x['status'] == 'active')) x]; // an empty one makes room
      final there = {for (final x in sl) if (x is Map) '${x['id']}'};
      final add = [for (final x in busy ? closed(mine) : mine) if (!there.contains('${x['id']}')) x];
      sl.addAll(add);
      final names = {for (final x in rl) if (x is Map) '${x['name'] ?? ''}'.trim().toLowerCase()};
      final rids = {for (final x in rl) if (x is Map) '${x['id']}'};
      final addR = [for (final x in routines) if (x is Map && '${x['id'] ?? ''}'.isNotEmpty && !rids.contains('${x['id']}') && names.add('${x['name'] ?? ''}'.trim().toLowerCase())) _deep(x)];
      rl.addAll(addR);
      addedS = add.length;
      addedR = addR.length;
      if (add.isEmpty && addR.isEmpty) return;
      if (!tx.offline && !_archiveDenied && Archive.sizeOf(sl) > Archive.trigger) {
        final empty = {if (guestOpen && !busy) for (final x in data['sessions'] as List? ?? const []) if (x is Map && x['status'] == 'active') '${x['id']}'};
        if (await _split(add: add, drop: empty, extra: {'routines': rl})) return;
      }
      tx.set(_ref, {'sessions': sl, 'routines': rl, 'updatedAt': DateTime.now().millisecondsSinceEpoch}, SetOptions(merge: true));
    });
    return (sessions: addedS, routines: addedR);
  }

  /// A guest starts with no history, so a guest record may not be one in this account. Those badges are taken off.
  static void _checkBadges(List<Map<String, dynamic>> guest, List<Map<String, dynamic>> account, int floor) {
    final all = <({String name, DateTime at, double kg, int reps, Map? mine})>[];
    void read(List<Map<String, dynamic>> l, bool mine) {
      for (final s in l) {
        for (final e in s['exercises'] is List ? s['exercises'] as List : const []) {
          if (e is! Map || e['sets'] is! List) continue;
          for (final x in e['sets'] as List) {
            final at = x is Map ? DateTime.tryParse(_when(s, x)) : null;
            if (at == null || x is! Map) continue;
            final kg = x['weightKg'], reps = x['reps'];
            all.add((name: '${e['name'] ?? ''}'.trim().toLowerCase(), at: at, kg: kg is num ? kg.toDouble() : 0, reps: reps is num ? reps.toInt() : 0, mine: mine ? x : null));
          }
        }
      }
    }

    read(account, false);
    read(guest, true);
    for (final g in all) {
      final x = g.mine;
      if (x == null || x['isPR'] != true) continue;
      final older = [for (final o in all) if (o.name == g.name && o.at.isBefore(g.at)) o];
      if (older.every((o) => o.mine != null)) continue; // never done in this account before: the guest's own badge stands
      final kind = prKindOf([for (final o in older) (o.kg, o.reps)], g.kg, g.reps, floor, hold: Eff.isHold(g.name));
      if (kind == null) {
        x['isPR'] = false;
        x.remove('prType');
      } else {
        x['prType'] = kind;
      }
    }
  }

  /// Erases every workout and routine. Settings and the account stay.
  Future<void> eraseAll() async {
    await idle();
    await (await Outbox.of(uid)).clear();
    final snap = await _ref.get();
    final data = snap.data() ?? <String, dynamic>{};
    final ids = data['archiveIds'] is List ? [for (final e in data['archiveIds'] as List) '$e'] : <String>[];
    for (final k in ids) {
      try {
        await _ref.collection('archive').doc(k).delete();
      } catch (_) {}
    }
    await _ref.set({'sessions': <dynamic>[], 'routines': <dynamic>[], 'archiveIds': <dynamic>[], 'updatedAt': DateTime.now().millisecondsSinceEpoch}, SetOptions(merge: true));
  }

  /// Deletes the account's data (the login itself is deleted by the caller).
  Future<void> deleteAllData() async {
    await idle();
    await (await Outbox.of(uid)).clear();
    final snap = await _ref.get();
    final data = snap.data() ?? <String, dynamic>{};
    final ids = data['archiveIds'] is List ? [for (final e in data['archiveIds'] as List) '$e'] : <String>[];
    for (final k in ids) {
      try {
        await _ref.collection('archive').doc(k).delete();
      } catch (_) {}
    }
    await _ref.delete();
  }
}
