import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'ex_lib.dart';
import 'models.dart';
import 'pro.dart';
import 'theme.dart';
import 'widgets.dart';

// ------------------------------------------------------------------ notification bell (computed each time, nothing stored)

class Notif {
  Notif(this.title, this.message, {this.urgent = false, this.action});
  final String title, message;
  final bool urgent;
  final String? action;
}

List<Notif> getNotifications(UserData d) {
  final out = <Notif>[];
  if (!d.isGuest && !d.isDev && !d.paidActive) {
    if (d.trialActive) {
      final left = ((d.trialEnd! - DateTime.now().millisecondsSinceEpoch) / 86400000).ceil();
      final soon = left <= 3;
      out.add(Notif(soon ? 'Trial ending soon' : 'Pro trial active', 'Your free trial has $left day${left == 1 ? '' : 's'} left.${soon ? ' Subscribe to keep Pro features when it ends.' : ' Full Pro access is unlocked until then.'}', urgent: soon, action: 'Upgrade'));
    } else if (d.trialStart != null && d.trialEnd != null) {
      out.add(Notif('Trial ended', 'Your free trial has ended and you are back on Basic. Subscribe anytime to unlock Pro again.', urgent: true, action: 'Subscribe'));
    }
  }
  final done = d.done;
  if (done.isNotEmpty) {
    final last = done.map((s) => s.when).whereType<DateTime>().fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
    if (last != null) {
      final n = DateTime.now();
      final gap = DateTime(n.year, n.month, n.day).difference(DateTime(last.year, last.month, last.day)).inDays;
      if (gap >= 2) out.add(Notif('Time for a session', 'It has been $gap days since your last workout. Ready to log one?', urgent: true));
    }
    if (!d.isGuest) {
      final from = DateTime.now().subtract(Duration(days: 7));
      var c = 0, prs = 0;
      var vol = 0.0;
      for (final s in done) {
        if (s.when == null || s.when!.isBefore(from)) continue;
        c++;
        vol += s.volumeKg;
        for (final e in s.exercises) {
          prs += e.sets.where((x) => x.isPR).length;
        }
      }
      if (c > 0) out.add(Notif('Your last 7 days', '$c session${c == 1 ? '' : 's'}${vol > 0 ? ' · ${d.vol(vol)} ${d.unit} lifted' : ''}${prs > 0 ? ' · $prs PR${prs == 1 ? '' : 's'}' : ''} 💪'));
    }
  }
  return out;
}

Future<void> showBell(BuildContext context, UserData d, VoidCallback onUpgrade) {
  final list = getNotifications(d);
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: panel,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(18, 18, 18, 22),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('NOTIFICATIONS', style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: .8, color: txt)),
          SizedBox(height: 12),
          if (list.isEmpty) Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Center(child: Text('You are all caught up.', style: TextStyle(color: dim)))),
          for (final n in list)
            Container(
              width: double.infinity,
              margin: EdgeInsets.only(bottom: 10),
              padding: EdgeInsets.all(14),
              decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(16), border: Border.all(color: n.urgent ? gold.withOpacity(.6) : line)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(n.title, style: TextStyle(fontWeight: FontWeight.w800, color: txt)),
                SizedBox(height: 4),
                Text(n.message, style: TextStyle(color: dim, height: 1.4, fontSize: 13.5)),
                if (n.action != null) Padding(padding: EdgeInsets.only(top: 10), child: PressFx(child: GestureDetector(onTap: () {
                  Navigator.pop(ctx);
                  onUpgrade();
                }, child: Text(n.action!.toUpperCase(), style: TextStyle(fontFamily: 'Oswald', fontSize: 13, letterSpacing: 1, color: gold, fontWeight: FontWeight.w700))))),
              ]),
            ),
        ]),
      ),
    ),
  );
}

// ------------------------------------------------------------------ achievements

class Badge3 {
  Badge3(this.id, this.name, this.value, this.lv, this.fmt, this.desc);
  final String id, name, desc;
  final double value;
  final List<double> lv;
  final String Function(double) fmt;
  int get tier => value >= lv[2] ? 3 : (value >= lv[1] ? 2 : (value >= lv[0] ? 1 : 0));
  double? get next => tier >= 3 ? null : lv[tier];
}

/// (medals earned, medals possible) for the Profile card.
(int, int) achSummary(UserData d) {
  final l = computeBadges(d);
  return (l.fold(0, (a, b) => a + b.tier), l.length * 3);
}

List<Badge3> computeBadges(UserData d) {
  final done = d.done;
  var prs = 0, reps = 0;
  var total = 0.0, heavy = 0.0;
  final names = <String>{};
  final weeks = <int>{};
  double km = 0;
  for (final s in done) {
    total += s.volumeKg;
    if (s.when != null) {
      final w = s.when!;
      weeks.add(DateTime(w.year, w.month, w.day).subtract(Duration(days: w.weekday - 1)).millisecondsSinceEpoch ~/ 86400000);
    }
    for (final e in s.exercises) {
      if (e.sets.isNotEmpty) names.add(e.name.toLowerCase());
      for (final x in e.cardioList) {
        km += x.km ?? 0;
      }
      final hold = Eff.isHold(e.name);
      for (final x in e.sets) {
        if (x.isPR) prs++;
        if (!hold) reps += x.reps; // seconds are not reps
        heavy = math.max(heavy, x.kg);
      }
    }
  }
  final now = DateTime.now();
  var wk = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1)).millisecondsSinceEpoch ~/ 86400000;
  if (!weeks.contains(wk)) wk -= 7;
  var streak = 0;
  while (weeks.contains(wk)) {
    streak++;
    wk -= 7;
  }
  final lb = d.unit == 'lb';
  String kgF(double kg) {
    final v = lb ? kg * 2.2046226 : kg;
    return v >= 1000 ? '${(v / 1000).toStringAsFixed(v >= 100000 ? 0 : 1)}k ${d.unit}' : '${v.round()} ${d.unit}';
  }

  String nf(double n) => n >= 1000 ? '${(n / 1000).toStringAsFixed(n % 1000 == 0 ? 0 : 1)}k' : '${n.round()}';
  final gp = d.rawSettings['gameStats'];
  var plays = 0;
  if (gp is Map) {
    for (final v in gp.values) {
      if (v is Map && v['plays'] is num) plays += (v['plays'] as num).toInt();
    }
  }
  final mi = lb;
  return [
    Badge3('workouts', 'Workouts', done.length.toDouble(), [10, 50, 100], nf, 'Finish {n} workouts'),
    Badge3('streak', 'Week streak', streak.toDouble(), [2, 6, 12], nf, 'Train {n} weeks in a row'),
    Badge3('prs', 'Record breaker', prs.toDouble(), [5, 25, 100], nf, 'Beat your own record {n} times'),
    Badge3('volume', 'Total lifted', total, [10000, 100000, 500000], kgF, 'Lift {n} in total'),
    Badge3('heavy', 'Heavy club', heavy, [60, 100, 140], kgF, 'Lift {n} in a single set'),
    Badge3('cardio', 'Cardio distance', mi ? km * .621371 : km, [50, 250, 1000], (n) => '${n.round()} ${mi ? 'mi' : 'km'}', 'Cover {n} of cardio distance'),
    Badge3('variety', 'Explorer', names.length.toDouble(), [10, 30, 60], nf, 'Try {n} different exercises'),
    Badge3('reps', 'Rep machine', reps.toDouble(), [1000, 5000, 25000], nf, 'Log {n} reps in total'),
    Badge3('gamer', 'Gamer', plays.toDouble(), [5, 25, 100], nf, 'Play {n} Rest Day Mode rounds'),
  ];
}

const _tierCol = [Color(0xFF555B66), Color(0xFFC98A52), Color(0xFFC4CAD3), Color(0xFFF2B134)];
const _tierName = ['LOCKED', 'BRONZE', 'SILVER', 'GOLD'];
const _icon = {'workouts': Icons.fitness_center, 'streak': Icons.local_fire_department, 'prs': Icons.emoji_events, 'volume': Icons.scale, 'heavy': Icons.bolt, 'cardio': Icons.directions_run, 'variety': Icons.explore, 'reps': Icons.repeat, 'gamer': Icons.sports_esports};

class AchievementsScreen extends StatelessWidget {
  AchievementsScreen({super.key, required this.data});
  final UserData data;
  @override
  Widget build(BuildContext context) {
    final list = computeBadges(data);
    final got = list.where((b) => b.tier > 0).length;
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(backgroundColor: bg, elevation: 0, iconTheme: IconThemeData(color: txt), title: Text('Achievements', style: TextStyle(fontFamily: 'Oswald', fontWeight: FontWeight.w600, color: txt))),
      body: ListView(padding: EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
        Text('$got of ${list.length} unlocked', style: TextStyle(color: dim, fontFamily: 'JBMono', fontSize: 12)),
        SizedBox(height: 12),
        for (final b in list)
          Container(
            margin: EdgeInsets.only(bottom: 10),
            padding: EdgeInsets.all(14),
            decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(18), border: Border.all(color: b.tier > 0 ? _tierCol[b.tier].withOpacity(.6) : line)),
            child: Row(children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(shape: BoxShape.circle, color: _tierCol[b.tier].withOpacity(b.tier > 0 ? .18 : .1), border: Border.all(color: _tierCol[b.tier], width: 2.5)),
                child: Icon(_icon[b.id] ?? Icons.star, color: _tierCol[b.tier], size: 26),
              ),
              SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(b.name, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: txt))),
                  Text(_tierName[b.tier], style: TextStyle(fontFamily: 'JBMono', fontSize: 10, letterSpacing: 1, fontWeight: FontWeight.w700, color: _tierCol[b.tier])),
                ]),
                SizedBox(height: 2),
                Text(b.desc.replaceAll('{n}', b.fmt(b.next ?? b.lv[2])), style: TextStyle(fontSize: 12.5, color: dim)),
                SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(value: b.next == null ? 1 : (b.value / b.next!).clamp(0, 1).toDouble(), minHeight: 5, backgroundColor: line, valueColor: AlwaysStoppedAnimation(_tierCol[math.min(3, b.tier + 1)])),
                ),
                SizedBox(height: 3),
                Text(b.next == null ? 'Max level' : '${b.fmt(b.value)} / ${b.fmt(b.next!)}', style: TextStyle(fontFamily: 'JBMono', fontSize: 10.5, color: faint)),
              ])),
            ]),
          ),
      ]),
    );
  }
}
