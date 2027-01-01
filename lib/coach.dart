import 'dart:math' as math;


import 'content.dart';
import 'ex_lib.dart';
import 'models.dart';
import 'muscle_volume.dart';
import 'repo.dart';

// ------------------------------------------------------------------ rules (copied from the web app's Coach)

final _isoRx = RegExp(r'curl|raise|extension|pushdown|fly\b|flye|crunch|calf|shrug|kickback|face pull|pull-?over|crossover|pec deck|wrist|twist|plank|assisted dip|skull|crusher', caseSensitive: false);
final _holdRx = RegExp(r'plank|hold|dead hang|wall sit|l-sit|plate pinch|planche|front lever', caseSensitive: false);
final _bwNameRx = RegExp(r'push-?ups?|pull-?ups?|chin-?ups?|\bdips?\b|plank|sit-?ups?|crunch|burpee|bodyweight|leg raise|mountain climber', caseSensitive: false);
bool coachIsIso(String n) => _isoRx.hasMatch(n);
/// A library exercise goes by the library (Plank Shoulder Taps are reps), your own one by its name.
bool coachIsHold(String n) => ExLib.all.any((e) => e.name.toLowerCase() == n.trim().toLowerCase()) ? Eff.isHold(n) : _holdRx.hasMatch(n);
bool coachIsBw(String n) => ExLib.all.any((e) => e.name.toLowerCase() == n.toLowerCase() && e.equipment == 'Bodyweight');

const coachOrder = ['Quads', 'Hamstrings', 'Glutes', 'Chest', 'Back', 'Shoulders', 'Triceps', 'Biceps', 'Calves', 'Forearms', 'Core'];

class CoachDay {
  const CoachDay(this.key, this.label, this.muscles);
  final String key;
  final String label;
  final List<String> muscles;
}

const _push = CoachDay('push', 'PUSH', ['Chest', 'Shoulders', 'Triceps']);
const _pull = CoachDay('pull', 'PULL', ['Back', 'Biceps', 'Forearms']);
const _legs = CoachDay('legs', 'LEGS', ['Quads', 'Hamstrings', 'Glutes', 'Calves']);
const _upper = CoachDay('upper', 'UPPER', ['Chest', 'Back', 'Shoulders', 'Biceps', 'Triceps']);
const _lower = CoachDay('lower', 'LOWER', ['Quads', 'Hamstrings', 'Glutes', 'Calves']);
const _full = CoachDay('full', 'FULL BODY', ['Quads', 'Chest', 'Back', 'Shoulders', 'Hamstrings', 'Triceps', 'Biceps']);

String coachLevel(UserData d) {
  final l = d.rawSettings['experienceLevel'];
  if (l == 'beginner' || l == 'intermediate' || l == 'advanced') return '$l';
  return d.done.any((s) => s.exercises.any((e) => e.sets.isNotEmpty)) ? 'intermediate' : 'beginner';
}

List<CoachDay> coachDays(UserData d) {
  final n = d.rawSettings['trainingDaysPerWeek'];
  final days = n is num ? n.toInt() : 0;
  if (d.rawSettings['experienceLevel'] == 'beginner' || (days > 0 && days <= 3)) return [_full];
  if (days == 4) return [_upper, _lower];
  return [_push, _pull, _legs];
}

const coachFocusMeta = {
  'general': ['General fitness', 'Full body, a bit of everything', '🌟'],
  'muscle': ['Build muscle', 'Size: more sets and reps', '💪'],
  'strength': ['Build strength', 'Heavy lifts, fewer reps, longer rest', '🏋️'],
  'calisthenics': ['Calisthenics', 'Bodyweight only, no gym needed', '🤸'],
  'endurance': ['Endurance', 'Lighter weights, more reps, stamina', '🔥'],
};
const _focusWhy = {
  'general': 'Full body with a bit of everything. Easy to learn moves.',
  'strength': 'Heavy sets of 3–5 reps. Rest 2–3 minutes between sets.',
  'calisthenics': 'Bodyweight only. No gym needed.',
  'endurance': 'Lighter weights, 15 reps, short rests, then steady cardio.',
};
const _focusFull = {
  'general': ('FULL BODY', 'Full body', ['Quads', 'Chest', 'Back', 'Hamstrings', 'Shoulders', 'Core', 'Glutes']),
  'endurance': ('ENDURANCE', 'Endurance', ['Quads', 'Chest', 'Back', 'Hamstrings', 'Shoulders', 'Core', 'Glutes']),
  'calisthenics': ('BODYWEIGHT', 'Bodyweight', ['Chest', 'Back', 'Quads', 'Triceps', 'Core', 'Shoulders', 'Glutes']),
};
final _aches = {
  'Shoulder': (['Shoulders'], RegExp(r'overhead|shoulder press|military|upright row|\bdips?\b|lateral raise|front raise|arnold|handstand', caseSensitive: false), 'Skipped overhead pressing and dips for your shoulder.'),
  'Knee': (['Quads'], RegExp(r'squat|lunge|leg press|leg extension|step-?up|jump|hack|pistol|sissy|wall sit|sled', caseSensitive: false), 'Left quads out and skipped squats, lunges and jumps for your knee.'),
  'Back': (<String>[], RegExp(r'deadlift|good morning|bent[- ]?over|barbell row|back extension|hyperextension|t-bar|squat', caseSensitive: false), 'Skipped deadlifts, heavy rows and squats for your back.'),
};
const _hype = {
  'low': ['Low battery? Smart move: fewer sets, clean reps. Showing up is the win.', 'Easy does it today. Quality over grind, and it still counts.'],
  'normal': ['Warm up, then own every set. Let’s work. 🔥', 'Good plan, simple job: hit the numbers and walk out happy. 💪'],
  'fired': ['You’re fired up — use it! Make every rep count. 🔥', 'Big energy day. Go chase those numbers. 💪'],
};
final _tips = <(RegExp, String)>[
  (RegExp(r'hip thrust|glute bridge', caseSensitive: false), 'Chin tucked, ribs down, squeeze hard at the top.'),
  (RegExp(r'squat', caseSensitive: false), 'Brace first, chest up, knees track over your toes.'),
  (RegExp(r'deadlift|rdl|romanian|good morning', caseSensitive: false), 'Bar close, flat back, push the floor away.'),
  (RegExp(r'leg press', caseSensitive: false), 'Keep your lower back on the pad, don’t lock the knees.'),
  (RegExp(r'leg curl|hamstring', caseSensitive: false), 'Slow on the way back, no hips lifting off the pad.'),
  (RegExp(r'leg extension', caseSensitive: false), 'Pause at the top, lower under control.'),
  (RegExp(r'lunge|split squat|step-?up', caseSensitive: false), 'Torso tall, drive through the front heel.'),
  (RegExp(r'calf', caseSensitive: false), 'Full stretch at the bottom, pause at the top.'),
  (RegExp(r'bench|chest press|push-?up|dips?\b', caseSensitive: false), 'Shoulder blades pinched, feet planted, lower under control.'),
  (RegExp(r'fly|crossover|pec deck', caseSensitive: false), 'Soft elbows, feel the stretch, squeeze at the middle.'),
  (RegExp(r'overhead|shoulder press|military|arnold', caseSensitive: false), 'Glutes tight, ribs down, press in a straight line.'),
  (RegExp(r'lateral raise|front raise|rear delt|face pull', caseSensitive: false), 'Light and strict — lead with the elbows, no shrugging.'),
  (RegExp(r'pull-?up|chin-?up|pulldown|pull-down', caseSensitive: false), 'Chest to the bar, pull with the elbows, full stretch at the bottom.'),
  (RegExp(r'row', caseSensitive: false), 'Lead with the elbows, pause for a beat at the squeeze.'),
  (RegExp(r'shrug', caseSensitive: false), 'Straight up and down, no rolling.'),
  (RegExp(r'curl', caseSensitive: false), 'No swinging — elbows stay pinned to your sides.'),
  (RegExp(r'triceps|pushdown|skull|extension', caseSensitive: false), 'Elbows stay still, full lockout every rep.'),
  (RegExp(r'plank|crunch|sit-?up|leg raise|ab\b|abs\b', caseSensitive: false), 'Ribs down, breathe out hard on the effort.'),
];
String coachTip(String n) {
  for (final t in _tips) {
    if (t.$1.hasMatch(n)) return t.$2;
  }
  return '';
}

List<String> coachHow(String name) {
  for (final e in (Content.raw['COACH_HOW'] as List? ?? const [])) {
    final re = e[0] as Map;
    if (RegExp('${re['re']}', caseSensitive: !'${re['f']}'.contains('i')).hasMatch(name)) return [for (final s in (e[1] as List)) '$s'];
  }
  return ['Set up with good posture', 'Move slowly and under control', 'Breathe out on the effort, in on the way back'];
}

double coachRoundKg(UserData d, double kg) {
  if (d.unit == 'lb') {
    final lb = (kg * 2.2046226 / 2.5).round() * 2.5;
    return lb / 2.2046226;
  }
  return (kg * 2).round() / 2;
}

String coachSetTxt(UserData d, double? kg, int reps, bool hold) {
  if (hold) return '${reps}s';
  return (kg ?? 0) > 0 ? '${d.w(kg!)} ${d.unit} × $reps' : '$reps reps';
}

({Exercise ex, WorkoutSession sess})? _lastOf(UserData d, String name) {
  final key = name.trim().toLowerCase();
  for (final s in d.doneHereFirst) {
    for (final e in s.exercises) {
      if (e.name.trim().toLowerCase() == key && e.sets.isNotEmpty) return (ex: e, sess: s);
    }
  }
  return null;
}

/// Next target for one exercise from your last numbers (add a rep each time, add weight at the top of the range).
Map<String, dynamic> coachTarget(UserData d, String name, String energy) {
  final hold = coachIsHold(name), bw = coachIsBw(name) || _bwNameRx.hasMatch(name);
  final range = d.goal == 'strength' && coachIsIso(name) ? (8, 12) : d.repRange; // small moves are not trained for 1-5 reps
  final base = math.max(range.$1, (range.$2 * 0.6).ceil());
  final last = _lastOf(d, name);
  if (last == null) return {'hold': hold, 'bw': bw, 'isNew': true, 'kg': (bw || hold) ? 0.0 : null, 'reps': hold ? 25 : base, 'lastTxt': '', 'tag': 'New'};
  final floor = math.min(range.$1, 5);
  var pool = last.ex.sets.where((s) => s.reps >= floor).toList();
  if (pool.isEmpty) pool = last.ex.sets;
  var top = pool.first;
  for (final s in pool) {
    if (s.kg > top.kg + .001 || ((s.kg - top.kg).abs() <= .001 && s.reps > top.reps)) top = s;
  }
  final res = <String, dynamic>{'hold': hold, 'bw': bw, 'isNew': false, 'lastTxt': coachSetTxt(d, top.kg, top.reps, hold), 'here': UserData.hereIds.contains(last.sess.id), 'lastReps': top.reps, 'lastKg': top.kg};
  if (hold) return res..addAll({'kg': top.kg, 'reps': top.reps + 5, 'tag': '+5s'});
  if (!(top.kg > 0)) return res..addAll({'kg': 0.0, 'reps': top.reps + 1, 'tag': 'Add a rep'});
  final inc = d.unit == 'lb' ? (top.kg < 20 ? 2.5 : 5) / 2.2046226 : (top.kg < 20 ? 1.0 : 2.5);
  double kg;
  int reps;
  if (top.reps >= range.$2) {
    kg = top.kg + inc;
    reps = base;
    res['tag'] = 'Add weight';
  } else {
    kg = top.kg;
    reps = math.min(top.reps + 1, range.$2);
    res['tag'] = 'Add a rep';
  }
  if (energy == 'low') {
    kg *= 0.9;
    res['light'] = true;
  }
  res['kg'] = coachRoundKg(d, kg);
  res['reps'] = reps;
  return res;
}

Map<String, dynamic> _focusAdjust(UserData d, Map<String, dynamic> t, String focus, String energy, int i, String name) {
  if (focus == 'strength' && coachIsIso(name)) return t..['rest'] = 90;
  if (focus == 'strength') {
    t['rest'] = 150;
  } else if (focus == 'endurance') {
    t['rest'] = 45;
  } else if (focus == 'calisthenics') {
    t['rest'] = 60;
  }
  if (t['hold'] == true || t['bw'] == true || (focus != 'strength' && focus != 'endurance')) return t;
  final reps = focus == 'strength' ? (i < 2 ? 3 : 5) : 15;
  final lk = (t['lastKg'] as num?)?.toDouble() ?? 0, lr = (t['lastReps'] as int?) ?? 0;
  if (t['isNew'] == true || !(lk > 0) || !(lr > 0)) {
    t['reps'] = focus == 'strength' ? 5 : 15;
  } else {
    final e1 = lk * (1 + lr / 30);
    var kg = e1 / (1 + reps / 30) * (focus == 'strength' ? 0.95 : 0.8);
    if (energy == 'low') kg *= 0.9;
    t['kg'] = coachRoundKg(d, kg);
    t['reps'] = reps;
  }
  t['tag'] = focus == 'strength' ? 'Heavy' : 'Light + reps';
  return t;
}

int _focusSets(String focus, String energy, int i, bool adv, String name) {
  if (focus == 'strength' && coachIsIso(name)) return energy == 'low' ? 2 : 3;
  if (focus == 'strength') return energy == 'low' ? 3 : (i < 2 ? 5 : 4);
  if (focus == 'endurance') return energy == 'low' ? 2 : 3;
  if (focus == 'calisthenics') return energy == 'low' ? 2 : (i < 2 ? 4 : 3);
  if (focus == 'general') return energy == 'low' ? 2 : 3;
  return energy == 'low' ? 2 : (((energy == 'fired' || adv) && i == 0) ? 4 : 3);
}

String _pattern(String n) => n.toLowerCase().replaceAll(RegExp(r'\([^)]*\)'), ' ').replaceAllMapped(RegExp(r'\b(front|back|goblet|zercher|hack|safety[- ]bar) squat'), (m) => 'squat').replaceAllMapped(RegExp(r'\b(romanian|stiff[- ]legged?|sumo|trap[- ]bar) deadlift'), (m) => 'deadlift').replaceAll('glute bridge', 'hip thrust').replaceAll(RegExp(r'\b(barbell|dumbbell|machine|cable|smith|ez-bar|kettlebell)\b'), '').replaceAll(RegExp(r'\s+'), ' ').trim();

final _easySkip = RegExp(r'skull ?crusher|behind[- ]the[- ]neck|upright row|good morning|snatch|clean\b|jerk|deficit|pistol|nordic', caseSensitive: false);
final _caliAdv = RegExp(r'planche|front lever|muscle-up|dragon flag|handstand|archer|clap|ring |shrimp|pistol|toes-to-bar|windshield|copenhagen|box jump|sissy|weighted|l-sit|hollow|nordic|burpee|jump', caseSensitive: false);
const _caliBasic = ['Push-ups', 'Inverted Row', 'Pull-ups', 'Bench Dips', 'Bodyweight Squat', 'Bodyweight Lunges', 'Glute Bridge', 'Plank', 'Pike Push-ups', 'Chin-ups', 'Dips', 'Crunches', 'Dead Hang'];
final _strongRx = RegExp(r'squat|bench press|deadlift|overhead press|shoulder press|row\b|pull-?up|chin-?up|hip thrust|dip|lunge', caseSensitive: false);
const _eqRank = {'Machine': 0, 'Dumbbell': 0, 'Cable': 2, 'Bodyweight': 3, 'Barbell': 5};

List<String> _libKeys(String m) => m == 'Back' ? ['Back', 'Traps'] : (m == 'Core' ? ['Abs'] : [m]);

class CoachItem {
  CoachItem(this.name, this.muscle, this.sets, this.t);
  String name;
  String muscle;
  int sets;
  Map<String, dynamic> t; // target fields
  Map<String, dynamic> toCoach() => {
        'sets': sets,
        'reps': t['reps'],
        'kg': t['kg'],
        'hold': t['hold'] == true,
        'bw': t['bw'] == true,
        'isNew': t['isNew'] == true,
        'tag': t['tag'] ?? '',
        'light': t['light'] == true,
        'lastTxt': t['lastTxt'] ?? '',
        'here': t['here'] == true,
        'lastReps': t['lastReps'] ?? 0,
        'rest': t['rest'] ?? 0,
      };
}

class CoachPlan {
  CoachPlan({required this.title, required this.label, required this.est, required this.items, required this.why, required this.notes, required this.hype, required this.energy, required this.focus, required this.totalSets});
  final String title, label, hype, energy, focus;
  final int est, totalSets;
  final List<CoachItem> items;
  final List<String> why, notes;
}

class CoachOpts {
  CoachOpts({this.focus = 'muscle', this.day = 'auto', this.energy = 'normal', this.time = 45, this.ache = 'none', this.optIdx = 0});
  String focus, day, energy, ache;
  int time, optIdx;
}

String coachDefaultFocus(UserData d) {
  final g = d.rawSettings['goal'];
  return g == 'strength' ? 'strength' : (g == 'endurance' ? 'endurance' : 'muscle');
}

/// Which days fit today, best first: what is behind this week, what was trained yesterday.
List<({CoachDay day, double score})> coachDayOptions(UserData d) {
  final vol = weeklyMuscleVolume(d);
  final yd = DateTime.now().subtract(Duration(days: 1));
  final ydMuscles = <String>{};
  for (final s in d.done) {
    final w = s.when;
    if (w == null || w.year != yd.year || w.month != yd.month || w.day != yd.day) continue;
    for (final e in s.exercises) {
      if (e.sets.isNotEmpty) ydMuscles.add(_fine(e.muscle));
    }
  }
  final has = d.done.any((s) => s.exercises.any((e) => e.sets.isNotEmpty));
  final days = coachDays(d);
  final out = <({CoachDay day, double score})>[];
  for (int i = 0; i < days.length; i++) {
    var gap = 0.0, hit = 0;
    for (final m in days[i].muscles) {
      final st = vol[m];
      if (st != null && st.sets < st.floor) gap += math.min(st.floor - st.sets, 8);
      if (ydMuscles.contains(m)) hit++;
    }
    out.add((day: days[i], score: has ? gap - hit * 6 : (3 - i).toDouble()));
  }
  out.sort((a, b) => b.score.compareTo(a.score));
  return out;
}

String _fine(String m) => m == 'Abs' ? 'Core' : (m == 'Traps' ? 'Back' : m);

CoachPlan coachBuild(UserData d, CoachOpts o) {
  final energy = o.energy, time = o.time;
  final ache = _aches.containsKey(o.ache) ? o.ache : 'none';
  final avoid = ache != 'none' ? _aches[ache]!.$2 : null;
  final skipM = ache != 'none' ? _aches[ache]!.$1 : const <String>[];
  final focus = coachFocusMeta.containsKey(o.focus) ? o.focus : 'muscle';
  var n = time >= 60 ? 6 : (time >= 45 ? 5 : 3);
  if (focus == 'strength') n = time >= 60 ? 4 : (time >= 45 ? 3 : 2);
  final fullBody = _focusFull.containsKey(focus);
  final opts = coachDayOptions(d);
  final vol = weeklyMuscleVolume(d);
  CoachDay day = opts[((o.optIdx % opts.length) + opts.length) % opts.length].day;
  if (o.day != 'auto') {
    for (final x in [_push, _pull, _legs, _upper, _lower, _full]) {
      if (x.key == o.day) day = x;
    }
  }
  var muscles = day.muscles.toList();
  var title = day.label;
  var label = day.label[0] + day.label.substring(1).toLowerCase();
  if (focus == 'strength') {
    title = 'STRENGTH $title';
    label = 'Strength ${label.toLowerCase()}';
  }
  if (fullBody) {
    final fb = _focusFull[focus]!;
    final rot = ((o.optIdx) * 2) % fb.$3.length;
    muscles = [...fb.$3.sublist(rot), ...fb.$3.sublist(0, rot)];
    title = fb.$1;
    label = fb.$2;
  }
  muscles = muscles.where((m) => !skipM.contains(m) && (m != 'Forearms' || time >= 60)).toList();
  if (!fullBody) {
    int gapOf(String m) {
      final st = vol[m];
      return st == null ? 0 : math.max(0, st.floor - st.sets);
    }

    muscles.sort((a, b) {
      final c = gapOf(b).compareTo(gapOf(a));
      return c != 0 ? c : coachOrder.indexOf(a).compareTo(coachOrder.indexOf(b));
    });
    if (muscles.contains('Forearms')) muscles = [...muscles.where((m) => m != 'Forearms'), 'Forearms'];
  }
  final lvl = coachLevel(d);
  var easy = lvl == 'beginner';
  final adv = lvl == 'advanced';
  if (focus == 'general' || focus == 'endurance') easy = true;
  final hist = <String, int>{};
  for (final s in d.done) {
    for (final e in s.exercises) {
      if (e.sets.isNotEmpty && !e.cardio) hist[e.name.toLowerCase()] = (hist[e.name.toLowerCase()] ?? 0) + 1;
    }
  }
  final avoided = [for (final a in (d.rawSettings['coachAvoid'] is List ? d.rawSettings['coachAvoid'] as List : const [])) '$a'.toLowerCase()];
  List<LibEx> pool(String m) {
    final keys = _libKeys(m);
    final raw = <(LibEx, int)>[];
    for (int i = 0; i < ExLib.all.length; i++) {
      final it = ExLib.all[i];
      if (!keys.contains(it.muscle)) continue;
      if (avoid != null && avoid.hasMatch(it.name)) continue;
      if (avoided.contains(it.name.toLowerCase())) continue;
      if (RegExp('carry', caseSensitive: false).hasMatch(it.name)) continue;
      if (easy && _easySkip.hasMatch(it.name)) continue;
      raw.add((it, i));
    }
    int rank(LibEx e) => _eqRank[e.equipment] ?? 4;
    raw.sort((a, b) {
      final na = hist[a.$1.name.toLowerCase()] ?? 0, nb = hist[b.$1.name.toLowerCase()] ?? 0;
      var c = nb.compareTo(na);
      if (c != 0) return c;
      c = easy ? rank(a.$1).compareTo(rank(b.$1)) : (adv ? rank(b.$1).compareTo(rank(a.$1)) : 0);
      return c != 0 ? c : a.$2.compareTo(b.$2);
    });
    var list = [for (final r in raw) r.$1];
    if (focus == 'calisthenics') {
      list = list.where((it) => it.equipment == 'Bodyweight' && (lvl == 'advanced' || !_caliAdv.hasMatch(it.name))).toList();
      if (lvl == 'beginner') {
        int bi(LibEx it) {
          final k = _caliBasic.indexOf(it.name);
          return k < 0 ? 99 : k;
        }

        list.sort((a, b) => bi(a).compareTo(bi(b)));
      }
    } else if (focus == 'strength') {
      int r(LibEx it) {
        final c = _strongRx.hasMatch(it.name), bb = it.equipment == 'Barbell';
        return lvl == 'beginner' ? (c && bb ? 1 : (c ? 0 : 2)) : (c && bb ? 0 : (c ? 1 : 2));
      }

      list.sort((a, b) => r(a).compareTo(r(b)));
    }
    return list;
  }

  final pools = {for (final m in muscles) m: pool(m)};
  final picks = <({String name, String muscle})>[];
  var guard = 0;
  while (picks.length < n && guard++ < 40) {
    var added = false;
    for (final m in muscles) {
      if (picks.length >= n) break;
      final p = pools[m]!;
      while (p.isNotEmpty) {
        final it = p.removeAt(0);
        if (picks.any((x) => x.name.toLowerCase() == it.name.toLowerCase() || _pattern(x.name) == _pattern(it.name))) continue;
        picks.add((name: it.name, muscle: it.muscle));
        added = true;
        break;
      }
    }
    if (!added) break;
  }
  picks.sort((a, b) {
    int k(String m) {
      final i = coachOrder.indexOf(_fine(m));
      return i < 0 ? 99 : i;
    }

    return k(a.muscle).compareTo(k(b.muscle));
  });
  var totalSets = 0;
  final items = <CoachItem>[];
  for (int i = 0; i < picks.length; i++) {
    final p = picks[i];
    final t = _focusAdjust(d, coachTarget(d, p.name, energy), focus, energy, i, p.name);
    final sets = _focusSets(focus, energy, i, adv, p.name);
    totalSets += sets;
    items.add(CoachItem(p.name, p.muscle, sets, t));
  }
  final per = focus == 'strength' ? 3 : (focus == 'endurance' ? 2 : 2.5);
  final est = math.max(15, (((totalSets * per) + (items.isEmpty ? 0 : 5)) / 5).round() * 5);
  final why = <String>[];
  final hasHist = d.done.any((s) => s.exercises.any((e) => e.sets.isNotEmpty));
  if (_focusWhy[focus] != null) why.add(_focusWhy[focus]!);
  if (!hasHist) {
    why.add('New here: simple moves and light weights. We learn your numbers as we go.');
  } else {
    final behind = [for (final m in muscles) if (vol[m] != null && vol[m]!.sets < vol[m]!.floor) vol[m]!]..sort((a, b) => (b.floor - b.sets).compareTo(a.floor - a.sets));
    if (behind.isNotEmpty) why.add(behind.take(2).map((b) => '${b.key} ${b.sets}/${b.cap}').join(' and ') + ' sets this week — still short.');
  }
  if (why.isEmpty || why.length == 1 && _focusWhy[focus] != null && hasHist) why.add(hasHist ? 'A balanced day to keep the week on track.' : 'First one — keeping it simple and clean.');
  final notes = <String>[];
  if (ache != 'none') notes.add(_aches[ache]!.$3);
  if (energy == 'low') notes.add('Low energy: fewer sets and about 10% lighter.');
  final hp = _hype[energy] ?? _hype['normal']!;
  final doy = DateTime.now().difference(DateTime(DateTime.now().year, 1, 0)).inDays;
  return CoachPlan(title: 'TODAY: $title', label: label, est: est, items: items, why: why.take(3).toList(), notes: notes, hype: hp[(doy + items.length) % hp.length], energy: energy, focus: focus, totalSets: totalSets);
}

/// Pick another exercise for the same muscle that is not already in the plan.
void coachSwap(UserData d, CoachPlan plan, int idx, CoachOpts o) {
  final it = plan.items[idx];
  final keys = _libKeys(_fine(it.muscle));
  final ache = o.ache;
  final avoid = _aches.containsKey(ache) ? _aches[ache]!.$2 : null;
  final used = plan.items.map((e) => _pattern(e.name)).toSet();
  final lvl = coachLevel(d);
  final easy = lvl == 'beginner' || plan.focus == 'general' || plan.focus == 'endurance';
  final avoided = [for (final a in (d.rawSettings['coachAvoid'] is List ? d.rawSettings['coachAvoid'] as List : const [])) '$a'.toLowerCase()];
  bool ok(LibEx e) =>
      keys.contains(e.muscle) &&
      !used.contains(_pattern(e.name)) &&
      (avoid == null || !avoid.hasMatch(e.name)) &&
      !avoided.contains(e.name.toLowerCase()) &&
      !RegExp('carry', caseSensitive: false).hasMatch(e.name) &&
      !(easy && _easySkip.hasMatch(e.name)) &&
      (plan.focus != 'calisthenics' || (e.equipment == 'Bodyweight' && (lvl == 'advanced' || !_caliAdv.hasMatch(e.name))));
  final cands = ExLib.all.where(ok).toList();
  if (cands.isEmpty) return;
  final c = cands[math.Random().nextInt(math.min(cands.length, 6))];
  final t = _focusAdjust(d, coachTarget(d, c.name, plan.energy), plan.focus, plan.energy, idx, c.name);
  plan.items[idx] = CoachItem(c.name, c.muscle, it.sets, t);
}

Map<String, dynamic> coachSessionMeta(CoachPlan p) => {
      'v': 1,
      'title': p.title,
      'label': p.label,
      'why': p.why,
      'est': p.est,
      'plannedSets': p.totalSets,
      'plannedEx': p.items.length,
      'energy': p.energy,
      'hype': p.hype,
      'focus': p.focus,
      'blocks': <dynamic>[],
      'cardioAsked': true,
    };

/// First coached exercise that still needs sets.
/// The coach follows you: it starts from the exercise you logged last and looks forward,
/// then comes back to anything left over. Exercises added after the guide started count too.
Exercise? coachCurrent(WorkoutSession s) {
  final l = s.exercises;
  if (!l.any((e) => e.coach != null)) return null;
  var from = 0;
  DateTime? newest;
  for (var i = 0; i < l.length; i++) {
    for (final x in l[i].sets) {
      final t = x.ts;
      if (t != null && (newest == null || t.isAfter(newest))) {
        newest = t;
        from = i;
      }
    }
  }
  for (var k = 0; k < l.length; k++) {
    final e = l[(from + k) % l.length];
    if (e.cardio || e.coach?['skipped'] == true) continue;
    final planned = e.coach?['sets'];
    final n = planned is num ? planned.toInt() : (e.target ?? 3);
    if (e.sets.length < n) return e.coach?['reps'] != null ? e : _guided(e, n);
  }
  return null;
}

/// A simple target for an exercise the guide has no plan for: repeat what you just did.
Exercise _guided(Exercise e, int n) {
  final last = e.sets.isEmpty ? null : e.sets.last;
  return Exercise(
    id: e.id,
    name: e.name,
    muscle: e.muscle,
    target: e.target,
    sets: e.sets,
    cardio: e.cardio,
    cardioCount: e.cardioCount,
    warmups: e.warmups,
    cardioList: e.cardioList,
    supersetWith: e.supersetWith,
    coach: <String, dynamic>{'auto': true, 'sets': n, 'reps': last?.reps ?? 8, 'kg': last?.kg, ...?e.coach},
  );
}

List<Exercise> coachExercises(WorkoutSession s) => [for (final e in s.exercises) if (e.coach != null) e];

/// Adds a Coach target to every strength exercise that has none, from your last numbers.
Future<UserData?> coachAdoptSession(UserData d, Repo repo) async {
  final s = d.active;
  if (s == null) return null;
  final by = <String, Map<String, dynamic>>{};
  for (final e in s.exercises) {
    if (e.coach != null || e.cardio) continue;
    final t = coachTarget(d, e.name, 'normal');
    final c = <String, dynamic>{
      'sets': math.max(e.target ?? 3, e.sets.length),
      'reps': t['reps'],
      'kg': t['kg'],
      'hold': t['hold'] == true,
      'bw': t['bw'] == true,
      'isNew': t['isNew'] == true,
      'tag': t['tag'] ?? '',
      'light': false,
      'lastTxt': t['lastTxt'] ?? '',
      'here': t['here'] == true,
      'lastReps': t['lastReps'] ?? 0,
    };
    if (e.sets.isNotEmpty) {
      final ls = e.sets.last;
      c['pre'] = e.sets.length;
      c['tag'] = 'Same again';
      c['reps'] = ls.reps > 0 ? ls.reps : c['reps'];
      c['kg'] = (c['hold'] == true || c['bw'] == true) ? 0.0 : (ls.kg > 0 ? ls.kg : c['kg']);
    }
    by[e.id] = c;
  }
  if (by.isEmpty && s.coach != null) return d;
  final total = by.values.fold<int>(0, (a, c) => a + (c['sets'] as int));
  final name = s.name.trim().isEmpty ? 'Workout' : s.name.trim();
  final meta = <String, dynamic>{
    'v': 1,
    'adopted': true,
    'label': name,
    'why': ['Your $name: ${by.length} move${by.length == 1 ? '' : 's'}.', 'Targets come from what you lifted last time.'],
    'est': math.max(15, ((total * 2.5 + 5) / 5).round() * 5),
    'plannedSets': total,
    'plannedEx': by.length,
    'energy': 'normal',
    'hype': _hype['normal']![by.length % 2],
  };
  final m = await repo.coachAdopt(s.id, by, meta);
  return d.withSession(WorkoutSession.fromMap(m));
}
