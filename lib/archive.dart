import 'dart:convert';

import 'outbox.dart';

/// One Firestore document can hold 1 MB. When the history gets big, OLD finished workouts move out of users/{uid} into
/// users/{uid}/archive/{YYYY-Qn}, and users/{uid}.archiveIds lists those. Same layout and numbers as the web app
/// (js/logic/archive.js), so both apps read and write the same history. Keep the two in step.
class Archive {
  static int trigger = 600 * 1024; // start when all workouts together pass this
  static int target = 350 * 1024; // then move the oldest quarters out until the rest is under this
  static int maxChunk = 900 * 1024; // a quarter this big stays in the main document
  static const keepRecentDays = 30;

  static int sizeOf(dynamic x) {
    try {
      return jsonEncode(x, toEncodable: (o) => '$o').length;
    } catch (_) {
      return 0;
    }
  }

  static final _dateOnly = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  static DateTime? timeOf(Map s) {
    final f = s['finishedAt'];
    final v = f == null || f == '' ? s['date'] : f;
    if (v is! String) return null;
    return DateTime.tryParse(_dateOnly.hasMatch(v) ? '${v}T00:00:00Z' : v)?.toUtc();
  }

  static String quarterOf(DateTime utc) => '${utc.year}-Q${(utc.month - 1) ~/ 3 + 1}';

  /// The quarter a workout may be archived under. Null = it stays in the main document.
  static String? _keyOf(dynamic s, DateTime now) {
    if (s is! Map || s['status'] != 'done' || '${s['id'] ?? ''}'.isEmpty) return null;
    final t = timeOf(s);
    if (t == null || !t.isBefore(now.subtract(const Duration(days: keepRecentDays)))) return null;
    return quarterOf(t);
  }

  static List<String> idsOf(Map? main) => main != null && main['archiveIds'] is List ? [for (final e in main['archiveIds'] as List) '$e'] : <String>[];

  static ({List<dynamic> recent, Map<String, List<dynamic>> chunks}) partition(List<dynamic> list, List<String> existing, DateTime now) {
    now = now.toUtc();
    final total = sizeOf(list);
    final keys = [for (final s in list) _keyOf(s, now)];
    var boundary = existing.isEmpty ? '' : (existing.toList()..sort()).last; // never un-archive what is already archived
    if (total > trigger) {
      final byKey = <String, int>{};
      var left = total;
      for (var i = 0; i < list.length; i++) {
        final k = keys[i];
        if (k == null) continue;
        final b = sizeOf(list[i]);
        if (k.compareTo(boundary) > 0) {
          byKey[k] = (byKey[k] ?? 0) + b;
        } else {
          left -= b;
        }
      }
      for (final k in byKey.keys.toList()..sort()) {
        if (left <= target) break;
        left -= byKey[k]!;
        boundary = k;
      }
    }
    final recent = <dynamic>[];
    final chunks = <String, List<dynamic>>{};
    for (var i = 0; i < list.length; i++) {
      final k = keys[i];
      if (k != null && boundary.isNotEmpty && k.compareTo(boundary) <= 0) {
        (chunks[k] ??= []).add(list[i]);
      } else {
        recent.add(list[i]);
      }
    }
    for (final k in chunks.keys.toList()) {
      if (sizeOf(chunks[k]) > maxChunk) recent.addAll(chunks.remove(k)!);
    }
    for (final c in chunks.values) {
      c.sort((a, b) => '${(a as Map)['id']}'.compareTo('${(b as Map)['id']}'));
    }
    return (recent: recent, chunks: chunks);
  }

  /// Main list + archive = every workout. The main copy wins when a workout is in both.
  static List<dynamic> assemble(dynamic main, Map<String, List<dynamic>> chunks) {
    final out = <dynamic>[if (main is List) ...main];
    final seen = {for (final s in out) if (s is Map && s['id'] != null) '${s['id']}'};
    for (final k in chunks.keys.toList()..sort()) {
      for (final s in chunks[k]!) {
        if (s is Map && s['id'] != null && !seen.add('${s['id']}')) continue;
        out.add(s);
      }
    }
    return out;
  }

  /// True when nothing went missing or got doubled between the full list and the split one.
  static bool keepsAll(List<dynamic> full, List<dynamic> recent, Map<String, List<dynamic>> chunks) {
    final got = [...recent, for (final c in chunks.values) ...c];
    if (got.length != full.length) return false;
    Map<String, int> count(List<dynamic> l) {
      final m = <String, int>{};
      for (final s in l) {
        if (s is Map && s['id'] != null) m['${s['id']}'] = (m['${s['id']}'] ?? 0) + 1;
      }
      return m;
    }

    return Outbox.same(count(full), count(got));
  }
}
