import 'dart:math' as math;

import 'ex_lib.dart';
import 'models.dart';
import 'pro.dart';

/// Progression tips ("Tips & Target"): ported line by line from the web app's overloadTipForExercise.
class RepRange {
  const RepRange(this.min, this.max, this.overshoot, this.extreme, this.label);
  final int min, max, overshoot, extreme;
  final String label;
}

RepRange repRangeOf(UserData d) {
  final g = (d.rawSettings['goal'] ?? 'hypertrophy').toString();
  if (g == 'strength') return const RepRange(1, 5, 8, 15, 'strength');
  if (g == 'endurance') return const RepRange(15, 20, 25, 40, 'endurance');
  return const RepRange(8, 12, 15, 25, 'hypertrophy');
}

double e1rm(double w, int reps) {
  final r = math.max(1, reps);
  return r == 1 ? w : w * (1 + r / 30);
}

double roundNiceKg(double v) => (v * 100).round() / 100;

int prRepFloor(UserData d) => math.max(1, math.min(5, repRangeOf(d).min));

const _smallMuscles = ['Shoulders', 'Shoulder/Trap', 'Biceps', 'Triceps', 'Calves', 'Forearms', 'Traps', 'Abs'];

double stepKgFor(UserData d, double w, String? muscle) {
  var base = w >= 60 ? 2.5 : (w >= 20 ? 1.25 : 0.5);
  if (muscle != null && _smallMuscles.contains(muscle)) base = math.min(base, 1.25);
  final goal = (d.rawSettings['goal'] ?? 'hypertrophy').toString();
  final mult = goal == 'strength' ? 1.5 : (goal == 'endurance' ? 0.5 : 1.0);
  return roundNiceKg(base * mult);
}

double smallIncrementKg(UserData d, double w, String? muscle) => roundNiceKg(w + stepKgFor(d, w, muscle));

double loadScaledJumpKg(UserData d, double w, int reps, String? muscle, int repMin) {
  final e1 = e1rm(w, math.min(reps, 20));
  final raw = e1 / (1 + repMin / 30);
  final step = stepKgFor(d, w, muscle);
  final snapped = (raw / step).round() * step;
  final capped = math.min(snapped, w * 1.2);
  return roundNiceKg(math.max(capped, smallIncrementKg(d, w, muscle)));
}

({double lo, double hi}) nextWeightRangeKg(UserData d, double eff, String? muscle) {
  final step = stepKgFor(d, eff, muscle);
  final plate = d.unit == 'lb' ? 5 / 2.20462 : 2.5;
  double lo, hi;
  if (eff >= 20) {
    lo = math.max(plate, (step / plate).round() * plate);
    hi = lo + plate;
  } else {
    lo = step;
    hi = step * 2;
  }
  return (lo: roundNiceKg(eff + lo), hi: roundNiceKg(eff + hi));
}

String describeLoad(UserData d, String name, double loggedKg) {
  if (Eff.bw > 0 && Eff.isBw(name)) {
    final eff = loggedKg + Eff.bw;
    return loggedKg > 0 ? '${d.w(eff)} ${d.unit} (bodyweight + ${d.w(loggedKg)} ${d.unit})' : '${d.w(eff)} ${d.unit} (bodyweight)';
  }
  return '${d.w(loggedKg)} ${d.unit}';
}

String describeLoadRange(UserData d, String name, double lo, double hi) {
  final a = d.w(lo), b = d.w(hi);
  final rng = a == b ? a : '$a–$b';
  if (Eff.bw > 0 && Eff.isBw(name)) return 'bodyweight + $rng ${d.unit}';
  return '$rng ${d.unit}';
}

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

class _PrState {
  double bestE = 0, bestW = 0, bestQualW = 0;
  final Map<String, int> repsAt = {};
}

String _key(double w) => (w * 1000).round().toString();

Tip? overloadTip(UserData d, Exercise ex) {
  final sets = ex.sets;
  if (sets.isEmpty) return null;
  final r = repRangeOf(d);
  final bwOffset = Eff.load(ex.name, 0);
  SetEntry best = sets.first;
  for (final st in sets) {
    if (e1rm(Eff.load(ex.name, st.kg), st.reps) > e1rm(Eff.load(ex.name, best.kg), best.reps)) best = st;
  }
  final hold = Eff.isHold(ex.name);
  if (!hold) {
    final floor = prRepFloor(d);
    SetEntry? top;
    double topW = 0;
    for (final st in sets) {
      if (st.reps < floor) continue;
      final w = Eff.load(ex.name, st.kg);
      if (top == null || w > topW + 0.001 || ((w - topW).abs() <= 0.001 && st.reps > top.reps)) {
        top = st;
        topW = w;
      }
    }
    if (top != null) best = top;
  }
  final bestEff = Eff.load(ex.name, best.kg);
  final ids = {for (final s in sets) s.id};
  // Everything logged before these sets, same name.
  final key = ex.name.trim().toLowerCase();
  double prior = 0;
  final ps = _PrState();
  for (final s in d.sessions) {
    for (final e in s.exercises) {
      if (e.name.trim().toLowerCase() != key) continue;
      for (final x in e.sets) {
        if (ids.contains(x.id)) continue;
        final w = Eff.load(e.name, x.kg);
        final v = e1rm(w, x.reps);
        if (v > prior) prior = v;
        if (v > ps.bestE) ps.bestE = v;
        if (w > ps.bestW) ps.bestW = w;
        if (x.reps >= prRepFloor(d) && w > ps.bestQualW) ps.bestQualW = w;
        final k = _key(w);
        if (!((ps.repsAt[k] ?? 0) >= x.reps)) ps.repsAt[k] = x.reps;
      }
    }
  }
  final thisE1 = e1rm(bestEff, best.reps);
  var regressed = false;
  var weightBump = false;
  if (prior > 0) {
    if (hold) {
      regressed = thisE1 < prior - 0.001;
    } else {
      final priorTopW = ps.bestQualW > 0 ? ps.bestQualW : ps.bestW;
      if (bestEff > priorTopW + 0.001) {
        regressed = false;
        weightBump = priorTopW > 0;
      } else if ((bestEff - priorTopW).abs() <= 0.001) {
        regressed = best.reps < (ps.repsAt[_key(bestEff)] ?? 0);
      } else {
        regressed = thisE1 < prior - 0.001;
      }
    }
  }
  final rm = '${r.min}–${r.max}';
  final bl = describeLoad(d, ex.name, best.kg);
  String headline, target, detail;
  if (regressed) {
    headline = 'Match your recent best';
    target = 'Maintain $bl until you match your recent best';
    detail = 'Top set here was $bl × ${best.reps}, below your recent best on ${ex.name}. Aim to match that number before chasing a new PR.';
  } else if (best.reps > r.overshoot) {
    final big = roundNiceKg(loadScaledJumpKg(d, bestEff, best.reps, ex.muscle, r.min) - bwOffset);
    headline = 'Weight is too light — jump up';
    target = 'Target: ${describeLoad(d, ex.name, big)} next session, aim to land in $rm reps';
    detail = 'You hit ${best.reps} reps at $bl — well past the $rm ${r.label} range, so this weight is too light. Based on that effort, jump up to about ${describeLoad(d, ex.name, big)} next session — scaled to your current strength — and aim to land back in the $rm range.' +
        (best.reps > r.extreme ? ' That’s a lot of reps for one set — the jump above is capped to stay realistic rather than trust the math past the point it means anything, so double check the numbers if that rep count wasn’t intentional.' : '');
  } else if (best.reps >= r.max) {
    final nr = nextWeightRangeKg(d, bestEff, ex.muscle);
    final txt = describeLoadRange(d, ex.name, roundNiceKg(nr.lo - bwOffset), roundNiceKg(nr.hi - bwOffset));
    headline = 'Add weight next time';
    target = 'Target: $txt next session, aim for $rm reps';
    detail = 'You hit ${best.reps} reps at $bl — the top of the $rm ${r.label} range. Bump the weight to $txt next session and reset toward the $rm rep range.';
  } else if (best.reps < r.min) {
    headline = 'Build up to ${r.min} reps';
    target = 'Maintain $bl, aim for $rm reps';
    detail = weightBump
        ? 'New top weight: $bl × ${best.reps}. Stay at $bl and add reps each session — from ${best.reps} up to at least ${r.min}, then toward ${r.max}, before adding weight again.'
        : 'Top set was ${best.reps} reps at $bl — below the $rm ${r.label} range. Keep the same weight next session and aim to reach at least ${r.min} reps. If it still feels too heavy to get there, drop the weight slightly and build back up within $rm.';
  } else {
    headline = 'Add a rep next time';
    target = 'Maintain $bl, aim for ${best.reps + 1} reps';
    detail = 'Top set: $bl × ${best.reps}. Keep the same weight and aim for ${best.reps + 1} reps next session — once you reach ${r.max}, it’s time to add weight.';
  }
  return Tip(headline, target, detail);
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
