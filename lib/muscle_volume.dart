import 'ex_lib.dart';
import 'models.dart';

/// Weekly set count per muscle, scored the same way as the web app's "Regular" profile.
const mgOrder = ['Shoulders', 'Chest', 'Biceps', 'Triceps', 'Forearms', 'Core', 'Back', 'Quads', 'Hamstrings', 'Glutes', 'Calves'];
const mgCaps = {
  'Chest': 20, 'Back': 20, 'Shoulders': 15, 'Biceps': 10, 'Triceps': 10, 'Core': 15,
  'Quads': 12, 'Hamstrings': 10, 'Glutes': 10, 'Forearms': 8, 'Calves': 10,
};
const mgIntensityCaps = {
  'Chest': 10, 'Back': 10, 'Shoulders': 8, 'Biceps': 5, 'Triceps': 5, 'Core': 8,
  'Quads': 6, 'Hamstrings': 5, 'Glutes': 5, 'Forearms': 4, 'Calves': 5,
};
const _floors = {'Biceps': 5, 'Triceps': 5, 'Quads': 6, 'Hamstrings': 5, 'Glutes': 5, 'Forearms': 4, 'Calves': 5};
const _toFine = {
  'Chest': 'Chest', 'Back': 'Back', 'Traps': 'Back', 'Shoulders': 'Shoulders', 'Shoulder/Trap': 'Shoulders',
  'Biceps': 'Biceps', 'Forearms': 'Forearms', 'Triceps': 'Triceps', 'Abs': 'Core', 'Core': 'Core',
  'Quads': 'Quads', 'Hamstrings': 'Hamstrings', 'Calves': 'Calves', 'Glutes': 'Glutes',
};
const _secondary = {
  'deadlift': ['Hamstrings', 'Glutes'],
  'sumo deadlift': ['Hamstrings'],
  'deficit deadlift': ['Hamstrings', 'Glutes'],
  'barbell romanian deadlift': ['Back'],
  'dumbbell romanian deadlift': ['Back'],
  'stiff-leg deadlift': ['Back'],
  'good morning': ['Back'],
};

class MgStat {
  MgStat(this.key, this.sets, this.cap, this.floor, {this.on = true});
  final String key;
  final int sets;
  final int cap;
  final int floor;
  final bool on; // false = switched off in Custom mode

  /// off = no sets, build = under target, good = on target, over = past the cap
  String get st => !on ? 'off' : sets > cap ? 'over' : (sets >= floor ? 'good' : (sets > 0 ? 'build' : 'off'));

  String get statusText => !on ? 'NOT TRACKED' : st == 'over'
      ? 'OVER CAP +${sets - cap}'
      : st == 'good'
          ? 'ON TARGET'
          : st == 'build'
              ? '${floor - sets} TO GO'
              : 'NOT TRAINED';
}

Map<String, MgStat> weeklyMuscleVolume(UserData data) {
  final now = DateTime.now();
  final monday = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
  final sets = <String, int>{for (final k in mgOrder) k: 0};
  final lib = <String, String>{};
  for (final l in ExLib.all) {
    lib[l.name.toLowerCase()] = l.muscle;
  }
  for (final s in data.done) {
    final w = s.when;
    if (w == null || w.isBefore(monday)) continue;
    for (final e in s.exercises) {
      final n = e.sets.length;
      if (n == 0) continue;
      final lname = e.name.trim().toLowerCase();
      final primary = _toFine[e.muscle] ?? _toFine[lib[lname] ?? ''];
      final buckets = <String>[];
      if (primary != null) {
        buckets.add(primary);
        for (final b in _secondary[lname] ?? const <String>[]) {
          if (!buckets.contains(b)) buckets.add(b);
        }
      }
      for (final b in buckets) {
        sets[b] = (sets[b] ?? 0) + n;
      }
    }
  }
  final mode = '${data.rawSettings['progressOverviewMode'] ?? 'regular'}';
  if (mode == 'intensity') {
    return {for (final k in mgOrder) k: MgStat(k, sets[k]!, mgIntensityCaps[k]!, 3)};
  }
  if (mode == 'custom') {
    final stored = data.rawSettings['customMuscleTargets'] is Map ? data.rawSettings['customMuscleTargets'] as Map : {};
    final enabled = data.rawSettings['customMuscleGroupsEnabled'] is Map ? data.rawSettings['customMuscleGroupsEnabled'] as Map : {};
    return {
      for (final k in mgOrder)
        k: () {
          final v = stored[k] is num ? (stored[k] as num).toInt() : 0;
          final cap = v > 0 ? v : mgCaps[k]!;
          return MgStat(k, sets[k]!, cap, (cap * 0.5).ceil(), on: enabled[k] != false);
        }()
    };
  }
  return {for (final k in mgOrder) k: MgStat(k, sets[k]!, mgCaps[k]!, _floors[k] ?? 10)};
}
