import 'package:cloud_firestore/cloud_firestore.dart';

double _d(dynamic v) => v is num ? v.toDouble() : 0;
int _i(dynamic v) => v is num ? v.toInt() : 0;

class SetEntry {
  SetEntry(this.kg, this.reps);
  double kg; // always stored in kg, same as the web app
  int reps;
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
  });
  final String id;
  String name;
  String muscle;
  final int? target;
  final List<SetEntry> sets;
  final bool cardio;
  final int cardioCount;
  bool get done => !cardio && target != null && target! > 0 && sets.length >= target!;

  static Exercise fromMap(Map m) {
    final isCardio = m['kind'] == 'cardio';
    final rawSets = (m['sets'] is List) ? m['sets'] as List : const [];
    return Exercise(
      id: '${m['id'] ?? m['name']}',
      name: '${m['name'] ?? 'Exercise'}',
      muscle: '${m['muscle'] ?? ''}',
      target: m['targetSets'] is num ? (m['targetSets'] as num).toInt() : null,
      sets: [
        for (final s in rawSets)
          if (s is Map) SetEntry(_d(s['weightKg']), _i(s['reps']))
      ],
      cardio: isCardio,
      cardioCount: (m['cardio'] is List) ? (m['cardio'] as List).length : 0,
    );
  }
}

class WorkoutSession {
  WorkoutSession({required this.name, required this.when, required this.active, required this.exercises});
  final String name;
  final DateTime? when;
  final bool active;
  final List<Exercise> exercises;
}

class UserData {
  UserData({required this.unit, required this.session, required this.tier, required this.sessionCount});
  final String unit; // 'kg' or 'lb'
  final WorkoutSession? session;
  final String tier;
  final int sessionCount;
}

/// READ ONLY. This never writes to Firestore, so it cannot change anything the web app saved.
Future<UserData> loadUserData(String uid) async {
  final snap = await FirebaseFirestore.instance.collection('users').doc(uid).get();
  final data = snap.data() ?? <String, dynamic>{};
  final settings = (data['settings'] is Map) ? data['settings'] as Map : const {};
  final unit = settings['unit'] == 'lb' ? 'lb' : 'kg';
  final list = (data['sessions'] is List) ? data['sessions'] as List : const [];
  Map? active;
  Map? latestDone;
  DateTime? latestT;
  for (final s in list) {
    if (s is! Map) continue;
    if (s['status'] == 'active') {
      active ??= s;
    } else {
      final t = DateTime.tryParse('${s['finishedAt'] ?? s['date'] ?? ''}');
      if (t != null && (latestT == null || t.isAfter(latestT))) {
        latestT = t;
        latestDone = s;
      }
    }
  }
  final pick = active ?? latestDone;
  WorkoutSession? ws;
  if (pick != null) {
    final exs = (pick['exercises'] is List) ? pick['exercises'] as List : const [];
    ws = WorkoutSession(
      name: '${pick['name'] ?? ''}',
      when: DateTime.tryParse('${pick['finishedAt'] ?? pick['date'] ?? ''}')?.toLocal(),
      active: active != null,
      exercises: [for (final e in exs) if (e is Map) Exercise.fromMap(e)],
    );
  }
  return UserData(unit: unit, session: ws, tier: '${data['tier'] ?? 'basic'}', sessionCount: list.length);
}
