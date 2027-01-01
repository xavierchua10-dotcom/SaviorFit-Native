import 'dart:math' as math;

import 'coach.dart';
import 'ex_lib.dart';
import 'models.dart';
import 'pro.dart';
import 'repo.dart' show roundNice;

/// Progression tips ("Tips & Target").
class RepRange {
  const RepRange(this.min, this.max, this.overshoot, this.extreme, this.label);
  final int min, max, overshoot, extreme;
  final String label;
}

RepRange repRangeOf(UserData d) => repRangeBy('${d.rawSettings['goal'] ?? 'hypertrophy'}');

double e1rm(double w, int reps) {
  final r = math.max(1, reps);
  return r == 1 ? w : w * (1 + r / 30);
}

int prRepFloor(UserData d) => math.max(1, math.min(5, repRangeOf(d).min));

const _smallMuscles = ['Shoulders', 'Shoulder/Trap', 'Biceps', 'Triceps', 'Calves', 'Forearms', 'Traps', 'Abs'];

class Tip {
  Tip(this.headline, this.target, this.detail);
  final String headline;
  final String target;
  final String detail;
}

/// The most recent finished session that logged this exercise (with sets).
Exercise? mostRecentEntry(UserData d, String name) {
  final t = name.trim().toLowerCase();
  final done = [...d.done]..sort((a, b) => (b.when ?? DateTime(1970)).compareTo(a.when ?? DateTime(1970)));
  for (final s in done) {
    for (final e in s.exercises) {
      if (e.name.trim().toLowerCase() == t && e.sets.isNotEmpty) return e;
    }
  }
  return null;
}

/// The rep range of a goal. [iso]: curls, raises and other small moves are never trained for 1-5 heavy reps.
RepRange repRangeBy(String goal, {bool iso = false}) {
  if (goal == 'strength' && !iso) return const RepRange(1, 5, 8, 15, 'strength');
  if (goal == 'endurance') return const RepRange(15, 20, 25, 40, 'endurance');
  return const RepRange(8, 12, 15, 25, 'hypertrophy');
}

/// The next target. The same rule as IL_LOGIC.nextTarget in the web app (js/logic/calc.js): change both together.
/// [prior] = everything logged before these sets. [hold]: reps are seconds. [bodyweight] 0 = not set.
Tip? nextTarget({
  required List<({double kg, int reps})> sets,
  required List<({double kg, int reps})> prior,
  required bool hold,
  required bool bwMove,
  required double bodyweight,
  required String goal,
  required bool iso,
  required String muscle,
  required String unit,
}) {
  if (sets.isEmpty) return null;
  final u = ' $unit', lb = unit == 'lb', plate = lb ? 5 / 2.20462 : 2.5;
  String fmt(double kg) => fmtW(kg, unit);
  ({double kg, int reps})? top;
  void heavier(({double kg, int reps}) s) {
    final t = top;
    if (t == null || s.kg > t.kg + 0.001 || ((s.kg - t.kg).abs() <= 0.001 && s.reps > t.reps)) top = s;
  }

  if (hold) {
    // the heaviest hold that was a real one (10 seconds), then the longest
    final pool = [for (final s in sets) if (s.reps >= 10) s];
    (pool.isEmpty ? sets : pool).forEach(heavier);
    final t = top!;
    var was = 0;
    for (final s in prior) {
      if (s.kg >= t.kg - 0.001 && s.reps > was) was = s.reps;
    }
    final held = holdSet(t.kg, t.reps, unit);
    if (t.reps < was) return Tip('Match your best hold', 'Aim for ${holdTxt(was)} next session', 'You held $held, below your best of ${holdTxt(was)}. Get back to that first, then go longer.');
    if (t.reps >= 120) return Tip('Make it harder', 'Add a little weight or pick a harder version, and hold 30–45 sec', 'You held $held. Past 2 minutes, a harder hold builds more strength than a longer one.');
    return Tip('Hold it longer', 'Aim for ${holdTxt(t.reps + 5)} next session', 'You held $held. Add 5 seconds at a time and keep your form tight.');
  }

  if (goal == 'strength' && iso) goal = 'hypertrophy';
  final r = repRangeBy(goal), rm = '${r.min}–${r.max}', floor = math.min(5, r.min);
  final bw = bwMove && bodyweight > 0 ? bodyweight : 0.0;
  // The top set is the heaviest real working set (ties: most reps). None: the strongest one.
  for (final s in sets) {
    if (s.reps >= floor) heavier(s);
  }
  if (top == null) {
    for (final s in sets) {
      final t = top;
      final d = t == null ? 1.0 : e1rm(s.kg + bw, s.reps) - e1rm(t.kg + bw, t.reps);
      if (d > 0.001 || (d > -0.001 && s.reps > t!.reps)) top = s;
    }
  }
  final kg = top!.kg, reps = top!.reps;

  // No weight on it: the next step is reps, then something harder. Never a jump worked out from your bodyweight.
  if (kg <= 0) {
    var was = 0;
    for (final s in prior) {
      if (s.kg <= 0 && s.reps > was) was = s.reps;
    }
    final how = bwMove ? ' with just your bodyweight' : ' with no weight logged';
    if (reps < was) return Tip('Match your recent best', 'Aim for $was reps', 'Top set here was $reps reps, below your best of $was. Get back to that before pushing further.');
    if (reps < r.min) return Tip('Build up to ${r.min} reps', 'Aim for ${reps + 1} reps', 'You did $reps$how. Add a rep at a time until you reach ${r.min}.');
    if (reps < r.max) return Tip('Add a rep next time', 'Aim for ${reps + 1} reps', 'You did $reps reps$how. Once you reach ${r.max}, make it harder.');
    return Tip('Make it harder', 'Aim for ${reps + 2} reps, or add ${bwMove ? '${fmt(plate)}–${fmt(plate * 2)}$u' : 'a little weight'}',
        'You did $reps reps$how, ${reps > r.max ? 'past' : 'the top of'} the $rm ${r.label} range. A harder version of the move works too.');
  }

  String say(double k) => bw <= 0 ? '${fmt(k)}$u' : '${fmt(k + bw)}$u${k > 0 ? ' (bodyweight + ${fmt(k)}$u)' : ' (bodyweight)'}';
  final eff = kg + bw, bl = say(kg);
  // What the next weight can be. Real plates: 2.5 kg / 5 lb from 20 kg up, small steps below.
  var base = eff >= 60 ? 2.5 : (eff >= 20 ? 1.25 : 0.5);
  if (_smallMuscles.contains(muscle)) base = math.min(base, 1.25);
  final step = base * (goal == 'strength' ? 1.5 : (goal == 'endurance' ? 0.5 : 1.0));
  final g = bwMove || eff >= 20 ? plate : (lb ? 2.5 / 2.20462 : 0.5);
  final lo = bwMove ? plate * (goal == 'strength' ? 2 : 1) : math.max(g, (step / g).round() * g);
  String span(double a, double b) {
    final x = fmt(roundNice(a)), y = fmt(roundNice(b));
    return '${bwMove ? 'bodyweight + ' : ''}${x == y ? x : '$x–$y'}$u';
  }

  Tip out;
  if (reps > r.overshoot) {
    String to;
    if (bwMove) {
      to = span(kg + plate * 2, kg + plate * 4);
    } else {
      // worked back from the estimated 1RM, never more than 20% up, never less than the normal step
      final raw = e1rm(kg, math.min(reps, 20)) / (1 + r.min / 30), cap = kg * 1.2;
      var v = (raw / g).round() * g;
      if (v > cap + 0.001) v = (cap / g + 1e-6).floor() * g;
      to = '${fmt(roundNice(math.max(v, kg + lo)))}$u';
    }
    out = Tip('Weight is too light — jump up', 'Target: $to next session, aim to land in $rm reps',
        'You hit $reps reps at $bl — well past the $rm ${r.label} range, so this weight is too light. Jump up to about $to next session and aim to land back in the $rm range.${reps > r.extreme ? ' That’s a lot of reps for one set, so double check the numbers if that wasn’t intentional.' : ''}');
  } else if (reps >= r.max) {
    final nx = span(kg + lo, kg + lo + g);
    out = Tip('Add weight next time', 'Target: $nx next session, aim for $rm reps',
        'You hit $reps reps at $bl — the top of the $rm ${r.label} range. Bump the weight to $nx next session and reset toward the $rm rep range.');
  } else if (reps < r.min) {
    out = Tip('Build up to ${r.min} reps', 'Maintain $bl, aim for $rm reps',
        'Top set was $reps reps at $bl — below the $rm ${r.label} range. Keep the same weight next session and aim to reach at least ${r.min} reps. If it still feels too heavy to get there, drop the weight slightly and build back up within $rm.');
  } else {
    out = Tip('Add a rep next time', 'Maintain $bl, aim for ${reps + 1} reps',
        'Top set: $bl × $reps. Keep the same weight and aim for ${reps + 1} reps next session — once you reach ${r.max}, it’s time to add weight.');
  }

  // Against what you did before. Moving up in weight is progress, also with fewer reps (same idea as the PR rules).
  var topW = -1.0, anyW = -1.0, bestE = 0.0, atW = 0;
  for (final s in prior) {
    if (s.kg > anyW) anyW = s.kg;
    if (s.reps >= floor && s.kg > topW) topW = s.kg;
    bestE = math.max(bestE, e1rm(s.kg + bw, s.reps));
  }
  if (topW < 0) topW = anyW;
  if (topW < 0) return out;
  for (final s in prior) {
    if ((s.kg - topW).abs() <= 0.001 && s.reps > atW) atW = s.reps;
  }
  final best = '${say(topW)} × $atW';
  if (kg > topW + 0.001) {
    if (reps < r.min) return Tip(out.headline, out.target, 'New top weight: $bl × $reps. Stay at $bl and add reps each session — from $reps up to at least ${r.min}, then toward ${r.max}, before adding weight again.');
  } else if (kg >= topW - 0.001) {
    if (reps < atW) return Tip('Match your recent best', 'Aim for $best', 'Top set here was $bl × $reps, below your best of $best. Match that before you add weight.');
  } else if (e1rm(eff, reps) < bestE - 0.001) {
    // lighter than before: staying here can't match the old best, so the next step counts from today's weight
    return Tip('Work back up', out.target, 'Top set here was $bl × $reps, below your best of $best. ${out.detail}');
  }
  return out;
}

/// The next target for one exercise of a finished workout, from what was logged up to that workout.
Tip? overloadTip(UserData d, Exercise ex) {
  final ids = {for (final s in ex.sets) s.id}, key = ex.name.trim().toLowerCase();
  WorkoutSession? own;
  for (final s in d.sessions) {
    if (s.exercises.any((e) => identical(e, ex) || e.sets.any((x) => ids.contains(x.id)))) {
      own = s;
      break;
    }
  }
  final at = own?.when;
  return nextTarget(
    sets: [for (final x in ex.sets) (kg: x.kg, reps: x.reps)],
    prior: [
      for (final s in d.sessions)
        if (own == null || identical(s, own) || (!s.active && (at == null || s.when == null || !s.when!.isAfter(at))))
          for (final e in s.exercises)
            if (e.name.trim().toLowerCase() == key)
              for (final x in e.sets)
                if (!ids.contains(x.id)) (kg: x.kg, reps: x.reps),
    ],
    hold: Eff.isHold(ex.name),
    bwMove: Eff.isBw(ex.name),
    bodyweight: Eff.bw,
    goal: '${d.rawSettings['goal'] ?? 'hypertrophy'}',
    iso: coachIsIso(ex.name),
    muscle: ex.muscle,
    unit: d.unit,
  );
}

/// The short "try" line under Last best on the Log card (Pro only, before the first working set).
String? tryLine(UserData d, Exercise ex, SetEntry? lastBest) {
  if (!d.isPro || ex.sets.isNotEmpty) return null;
  if (Eff.isHold(ex.name) || lastBest == null || lastBest.kg <= 0) return null;
  final entry = mostRecentEntry(d, ex.name);
  final tip = entry == null ? null : overloadTip(d, entry);
  if (tip == null || tip.target.isEmpty) return null;
  return tip.target.replaceFirst(RegExp(r'^Target:\s*'), '').replaceFirst(RegExp(r'\s+next session'), '');
}
