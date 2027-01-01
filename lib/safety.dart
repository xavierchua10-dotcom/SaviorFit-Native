import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'repo.dart';

/// Safety copies kept on this phone (like the web app's "Safety copies"): the last 14, one tap to add back what is missing.
class SafetyCopy {
  SafetyCopy({required this.id, required this.ts, required this.kind, required this.count, required this.sets, required this.hash, required this.ids});
  final String id;
  final int ts;
  final String kind; // daily | manual | before-restore | before-erase
  final int count, sets;
  final String hash;
  final List<String> ids;

  static const kinds = {'daily': 'Automatic', 'manual': 'Made by you', 'before-restore': 'Before a restore', 'before-erase': 'Before erasing', 'guest': 'From guest mode'};
  String get kindLabel => kinds[kind] ?? 'Automatic';

  Map<String, dynamic> toMeta() => {'id': id, 'ts': ts, 'kind': kind, 'count': count, 'sets': sets, 'hash': hash, 'ids': ids};
  static SafetyCopy fromMeta(Map m) => SafetyCopy(
        id: '${m['id']}',
        ts: (m['ts'] as num?)?.toInt() ?? 0,
        kind: '${m['kind'] ?? 'daily'}',
        count: (m['count'] as num?)?.toInt() ?? 0,
        sets: (m['sets'] as num?)?.toInt() ?? 0,
        hash: '${m['hash'] ?? ''}',
        ids: [for (final x in (m['ids'] is List ? m['ids'] as List : const [])) '$x'],
      );
}

class Safety {
  static const keep = 14;
  static String _metaKey(String uid) => 'il_safety_meta_$uid';
  static String _bodyKey(String uid, String id) => 'il_safety_body_${uid}_$id';

  static Future<List<SafetyCopy>> list(String uid) async {
    final p = await SharedPreferences.getInstance();
    final s = p.getString(_metaKey(uid));
    if (s == null) return [];
    try {
      final l = (jsonDecode(s) as List).whereType<Map>().map(SafetyCopy.fromMeta).toList();
      l.sort((a, b) => b.ts.compareTo(a.ts));
      return l;
    } catch (_) {
      return [];
    }
  }

  /// Takes a copy of everything finished plus routines. Returns null when there is nothing to copy or the last copy is identical.
  static Future<SafetyCopy?> take(String uid, String kind) async {
    try {
      final raw = await Repo(uid).fetchRaw();
      final done = raw.sessions.where((s) => s['status'] == 'done').toList();
      if (done.isEmpty && raw.routines.isEmpty) return null;
      return await store(uid, kind, done, raw.routines);
    } catch (_) {
      return null;
    }
  }

  /// Keeps these workouts as a copy on this phone. Null when the last copy is identical.
  static Future<SafetyCopy?> store(String uid, String kind, List<Map<String, dynamic>> done, List<dynamic> routines) async {
    var sets = 0;
    for (final s in done) {
      for (final e in (s['exercises'] is List ? s['exercises'] as List : const [])) {
        if (e is Map && e['sets'] is List) sets += (e['sets'] as List).length;
      }
    }
    final body = jsonEncode({'sessions': done, 'routines': routines});
    final hash = '${body.length}-${body.hashCode}';
    final cur = await list(uid);
    if (cur.isNotEmpty && cur.first.hash == hash) return null;
    final ts = DateTime.now().millisecondsSinceEpoch;
    final rec = SafetyCopy(id: '$uid:$ts', ts: ts, kind: kind, count: done.length, sets: sets, hash: hash, ids: [for (final s in done) if (s['id'] != null) '${s['id']}']);
    final p = await SharedPreferences.getInstance();
    await p.setString(_bodyKey(uid, rec.id), body);
    final next = [rec, ...cur];
    for (final d in next.skip(keep)) {
      await p.remove(_bodyKey(uid, d.id));
    }
    await p.setString(_metaKey(uid), jsonEncode([for (final r in next.take(keep)) r.toMeta()]));
    return rec;
  }

  static Future<({List<dynamic> sessions, List<dynamic> routines})?> body(String uid, SafetyCopy c) async {
    final p = await SharedPreferences.getInstance();
    final s = p.getString(_bodyKey(uid, c.id));
    if (s == null) return null;
    try {
      final j = jsonDecode(s) as Map;
      return (sessions: j['sessions'] as List? ?? [], routines: j['routines'] as List? ?? []);
    } catch (_) {
      return null;
    }
  }

  /// One automatic copy a day (when the setting is on, which is the default).
  static Future<void> maybeDaily(String uid, bool auto) async {
    if (!auto) return;
    final l = await list(uid);
    final now = DateTime.now();
    if (l.isNotEmpty) {
      final t = DateTime.fromMillisecondsSinceEpoch(l.first.ts);
      if (t.year == now.year && t.month == now.month && t.day == now.day) return;
    }
    await take(uid, 'daily');
  }
}
