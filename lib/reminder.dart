import 'local_notif.dart';
import 'models.dart';

/// The workout reminder: made by the phone itself, no server. It plans the next 14 days and is
/// re-planned whenever the workouts or the settings change.
class Reminder {
  static String _last = '';
  static Future<void> _queue = Future.value();

  // one change to the phone's reminders at a time
  static Future<void> _run(Future<void> Function() job) => _queue = _queue.then((_) => job()).catchError((_) {});

  static List<DateTime> _starts(UserData d, int days) {
    final from = DateTime.now().subtract(Duration(days: days));
    final out = <DateTime>[];
    for (final s in d.done) {
      final t = s.started ?? s.when;
      if (t != null && t.isAfter(from)) out.add(t);
    }
    out.sort((a, b) => b.compareTo(a));
    return out;
  }

  /// Weekdays trained on at least 2 different dates in the last 6 weeks.
  static Set<int> _days(UserData d) {
    final dates = <int, Set<String>>{};
    for (final t in _starts(d, 42)) {
      (dates[t.weekday] ??= <String>{}).add('${t.year}-${t.month}-${t.day}');
    }
    return {for (final e in dates.entries) if (e.value.length >= 2) e.key};
  }

  static bool hasHabit(UserData d) => _days(d).isNotEmpty;

  /// Minutes after midnight: the chosen time, else 1 hour before the usual start, else 9:00.
  static int minutes(UserData d) {
    final own = d.rawSettings['workoutReminderAt'];
    if (own is num && own >= 0 && own < 1440) return own.toInt();
    if (!hasHabit(d)) return 9 * 60;
    final m = [for (final t in _starts(d, 90).take(20)) t.hour * 60 + t.minute]..sort();
    if (m.isEmpty) return 9 * 60;
    final at = m[m.length ~/ 2] - 60;
    return at < 0 ? 0 : at - at % 5;
  }

  static String _clock(int m) {
    final h = m ~/ 60;
    return '${h % 12 == 0 ? 12 : h % 12}:${(m % 60).toString().padLeft(2, '0')} ${h < 12 ? 'AM' : 'PM'}';
  }

  static String label(UserData d) => d.rawSettings['workoutReminderAt'] is num ? _clock(minutes(d)) : 'Auto \u00b7 ${_clock(minutes(d))}';

  static String _title(UserData d, int weekday) {
    for (final s in d.done) {
      final t = s.started ?? s.when;
      if (t == null || t.weekday != weekday) continue;
      var n = s.name.replaceFirst(RegExp(r'^TODAY:\s*', caseSensitive: false), '').trim();
      if (n.isEmpty || n.length > 24) continue;
      if (n == n.toUpperCase()) n = n[0] + n.substring(1).toLowerCase();
      return n.toLowerCase().contains('day') ? n : '$n day';
    }
    return 'Workout day';
  }

  static Future<void> cancel() {
    _last = '';
    return _run(LocalNotif.cancelPlan);
  }

  static Future<void> sync(UserData d, {bool force = false}) async {
    if (d.rawSettings['workoutReminder'] == false) return cancel();
    final now = DateTime.now();
    final at = minutes(d);
    final days = _days(d);
    bool today(DateTime? t) => t != null && t.year == now.year && t.month == now.month && t.day == now.day;
    // an open workout only counts once it has an exercise in it
    final trainedToday = (d.active?.exercises.isNotEmpty ?? false) || d.done.any((s) => today(s.started ?? s.when));
    final usualTime = days.isNotEmpty && d.rawSettings['workoutReminderAt'] is! num;
    final plan = <(DateTime, String, String)>[];
    for (var i = 0; i < 14; i++) {
      final when = DateTime(now.year, now.month, now.day + i, at ~/ 60, at % 60);
      if (!when.isAfter(now) || (i == 0 && trainedToday)) continue;
      if (days.isEmpty) {
        // not enough history yet: at most every other day
        if (DateTime.utc(when.year, when.month, when.day).difference(DateTime.utc(2027)).inDays % 2 != 0) continue;
        plan.add((when, 'Workout day', 'Ready for a workout today?'));
      } else {
        if (!days.contains(when.weekday)) continue;
        plan.add((when, _title(d, when.weekday), usualTime ? 'Your usual gym time is in 1 hour.' : 'Time for your workout.'));
      }
    }
    final sig = [for (final p in plan) '${p.$1.millisecondsSinceEpoch}|${p.$2}|${p.$3}'].join(';');
    if (!force && sig == _last) return;
    _last = sig;
    await _run(() async {
      await LocalNotif.cancelPlan();
      for (var i = 0; i < plan.length; i++) {
        await LocalNotif.schedulePlan(i, plan[i].$1, plan[i].$2, plan[i].$3);
      }
    });
  }
}
