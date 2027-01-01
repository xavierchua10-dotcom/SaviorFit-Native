import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Changes made with no internet, kept on this phone until they reach the cloud.
/// Only the workouts and routines that changed are kept (by id), never the whole list, so sending them later
/// cannot wipe out something logged on another device in the meantime.
class Outbox {
  Outbox._(this.uid, this.lists);
  final String uid;

  /// 'sessions' / 'routines' -> id -> the new copy, or null when it was deleted.
  final Map<String, Map<String, dynamic>> lists;

  static const names = ['sessions', 'routines'];
  static final Map<String, Outbox> _open = {};
  static String _key(String uid) => 'outbox_v1_$uid';

  bool get isEmpty => lists.values.every((m) => m.isEmpty);

  static Future<Outbox> of(String uid) async {
    final o = _open[uid];
    if (o != null) return o;
    final p = await SharedPreferences.getInstance();
    final lists = {for (final n in names) n: <String, dynamic>{}};
    final raw = p.getString(_key(uid));
    if (raw != null) {
      try {
        final j = jsonDecode(raw) as Map;
        for (final n in names) {
          if (j[n] is Map) (j[n] as Map).forEach((k, v) => lists[n]!['$k'] = v);
        }
      } catch (_) {}
    }
    return _open.putIfAbsent(uid, () => Outbox._(uid, lists));
  }

  static dynamic _copy(dynamic v) {
    if (v is Map) return <String, dynamic>{for (final e in v.entries) '${e.key}': _copy(e.value)};
    if (v is List) return <dynamic>[for (final x in v) _copy(x)];
    return v;
  }

  static bool same(dynamic a, dynamic b) {
    if (identical(a, b)) return true;
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      for (final k in a.keys) {
        if (!b.containsKey(k) || !same(a[k], b[k])) return false;
      }
      return true;
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!same(a[i], b[i])) return false;
      }
      return true;
    }
    return a == b;
  }

  /// A still picture of what is waiting now. Take it BEFORE reading the cloud: if the changes are sent while the
  /// read is on its way, they are still shown.
  Outbox now() => Outbox._(uid, {for (final e in lists.entries) e.key: {...e.value}});

  /// The list from the cloud (or this phone's copy) with the waiting changes on top.
  List<dynamic> over(String name, dynamic list) {
    final out = <dynamic>[if (list is List) ...list];
    final mine = lists[name]!;
    if (mine.isEmpty) return out;
    final add = <dynamic>[];
    mine.forEach((id, v) {
      final i = out.indexWhere((x) => x is Map && '${x['id']}' == id);
      if (v == null) {
        if (i >= 0) out.removeAt(i);
      } else if (i >= 0) {
        out[i] = _copy(v);
      } else {
        add.add(_copy(v));
      }
    });
    return [...add.reversed, ...out];
  }

  /// Remembers what is different between [before] and [after].
  Future<void> keep(String name, List<dynamic> before, List<dynamic> after) async {
    final was = {for (final x in before) if (x is Map && x['id'] != null) '${x['id']}': x};
    final now = <String>{};
    final mine = lists[name]!;
    for (final x in after) {
      if (x is! Map || x['id'] == null) continue;
      final id = '${x['id']}';
      now.add(id);
      if (!same(was[id], x)) mine[id] = _copy(x);
    }
    for (final id in was.keys) {
      if (!now.contains(id)) mine[id] = null;
    }
    await _write();
  }

  /// The workouts deleted here that the cloud does not know about yet.
  Set<String> get deleted => {for (final e in lists['sessions']!.entries) if (e.value == null) e.key};

  /// Everything arrived. [keep]: deletes that still have to be done in the archive.
  Future<void> clear({Set<String> keep = const {}}) async {
    if (isEmpty) return;
    for (final n in names) {
      lists[n]!.removeWhere((id, v) => !(n == 'sessions' && v == null && keep.contains(id)));
    }
    await _write();
  }

  Future<void> _write() async {
    final p = await SharedPreferences.getInstance();
    if (isEmpty) {
      await p.remove(_key(uid));
    } else {
      await p.setString(_key(uid), jsonEncode(lists, toEncodable: (o) => '$o'));
    }
  }
}
