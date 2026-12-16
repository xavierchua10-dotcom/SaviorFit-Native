import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ai.dart';
import 'body_view.dart';
import 'cardio_view.dart';
import 'repo.dart';
import 'celebrate.dart';
import 'models.dart';
import 'muscle_volume.dart';
import 'theme.dart';
import 'widgets.dart';

class InsightScreen extends StatefulWidget {
  InsightScreen({super.key, required this.data, required this.uid, required this.onData});
  final UserData data;
  final String uid;
  final void Function(UserData) onData;
  @override
  State<InsightScreen> createState() => _InsightState();
}

class _InsightState extends State<InsightScreen> {
  UserData get data => widget.data;

  void _cardioSheet() => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: panel,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
        builder: (ctx) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * .9),
            child: SingleChildScrollView(padding: EdgeInsets.fromLTRB(16, 16, 16, 24), child: CardioOverview(data: data, uid: widget.uid, onData: widget.onData)),
          ),
        ),
      );

  Future<void> _review(BuildContext context) async {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => FutureBuilder<Map<String, dynamic>>(
        future: callFn('weeklyReview', {}),
        builder: (ctx, snap) {
          Widget body;
          if (snap.connectionState != ConnectionState.done) {
            body = Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: gold)));
          } else if (snap.hasError) {
            body = Padding(padding: EdgeInsets.all(24), child: Text(fnError(snap.error!), style: TextStyle(color: dim)));
          } else {
            final r = snap.data!['review'];
            if (r is! Map || r['text'] == null) {
              body = Padding(padding: EdgeInsets.all(24), child: Text('Nothing to review yet. Log a workout and check back.', style: TextStyle(color: dim)));
            } else {
              final st = r['stats'] is Map ? r['stats'] as Map : {};
              Widget box(String v, String l) => Expanded(
                    child: Container(
                      margin: EdgeInsets.only(right: 6),
                      padding: EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(12)),
                      child: Column(children: [Text(v, style: TextStyle(fontFamily: 'JBMono', fontWeight: FontWeight.w700, fontSize: 16, color: gold)), Text(l, style: TextStyle(color: dim, fontSize: 10, letterSpacing: .8))]),
                    ),
                  );
              final vol = st['volumeKg'] is num ? data.vol((st['volumeKg'] as num).toDouble()) : '0';
              body = Padding(
                padding: EdgeInsets.all(18),
                child: SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${r['weekLabel'] ?? 'Weekly review'}'.toUpperCase(), style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w600)),
                    SizedBox(height: 12),
                    Row(children: [box('${st['sessions'] ?? 0}', 'SESSIONS'), box('${st['sets'] ?? 0}', 'SETS'), box(vol, 'VOLUME'), box('${st['prs'] ?? 0}', 'PRS')]),
                    SizedBox(height: 14),
                    Text('${r['text']}', style: TextStyle(height: 1.45)),
                  ]),
                ),
              );
            }
          }
          return SafeArea(child: ConstrainedBox(constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * .8), child: body));
        },
      ),
    );
  }

  Future<void> _mgSettings() async {
    String mode = '${data.rawSettings['progressOverviewMode'] ?? 'regular'}';
    final stored = data.rawSettings['customMuscleTargets'] is Map ? data.rawSettings['customMuscleTargets'] as Map : {};
    final enabled = data.rawSettings['customMuscleGroupsEnabled'] is Map ? data.rawSettings['customMuscleGroupsEnabled'] as Map : {};
    final ctl = {for (final k in mgOrder) k: TextEditingController(text: '${(stored[k] is num && (stored[k] as num) > 0) ? (stored[k] as num).toInt() : mgCaps[k]}')};
    final on = {for (final k in mgOrder) k: enabled[k] != false};
    const desc = {
      'regular': 'Standard \u2014 more exercises and sets spread through the week. Fits a typical push/pull/legs or upper/lower split.',
      'intensity': 'Advanced \u2014 very few sets, each pushed close to failure, with more recovery before that muscle is hit again.',
      'custom': 'Your own weekly set target per muscle. Switch a muscle off to hide it.',
    };
    String? err;
    final res = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * .88),
              child: ListView(shrinkWrap: true, padding: EdgeInsets.fromLTRB(18, 18, 18, 18), children: [
                Text('VOLUME SETTINGS', style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w600)),
                SizedBox(height: 12),
                Seg(options: ['Regular', 'Intensity', 'Custom'], selected: mode == 'intensity' ? 1 : (mode == 'custom' ? 2 : 0), onChanged: (i) => set(() => mode = i == 1 ? 'intensity' : (i == 2 ? 'custom' : 'regular'))),
                SizedBox(height: 10),
                Text(desc[mode]!, style: TextStyle(color: dim, fontSize: 12.5, height: 1.4)),
                if (mode == 'custom') ...[
                  SizedBox(height: 10),
                  for (final k in mgOrder)
                    Row(children: [
                      Switch(value: on[k]!, activeColor: gold, onChanged: (v) => set(() => on[k] = v)),
                      Expanded(child: Text(k, style: TextStyle(fontWeight: FontWeight.w600, color: on[k]! ? txt : faint))),
                      SizedBox(
                        width: 70,
                        child: TextField(controller: ctl[k], enabled: on[k]!, keyboardType: TextInputType.number, textAlign: TextAlign.center, decoration: InputDecoration(isDense: true, suffixText: 'sets')),
                      ),
                    ]),
                ],
                if (err != null) Padding(padding: EdgeInsets.only(top: 8), child: Text(err!, style: TextStyle(color: Color(0xFFE5686B), fontSize: 12.5))),
                SizedBox(height: 14),
                PressFx(child: FilledButton(
                  onPressed: () {
                    if (mode == 'custom') {
                      for (final k in mgOrder) {
                        final v = int.tryParse(ctl[k]!.text.trim());
                        if (on[k]! && (v == null || v < 1 || v > 99)) return set(() => err = 'Enter a number 1\u201399 for every muscle that is on.');
                      }
                      if (on.values.every((v) => !v)) return set(() => err = 'Keep at least one muscle on.');
                    }
                    Navigator.pop(ctx, true);
                  },
                  style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Color(0xFF1C1500), minimumSize: Size.fromHeight(46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                  child: Text(mode == 'custom' ? 'Save' : 'Apply', style: TextStyle(fontWeight: FontWeight.w800)),
                )),
              ]),
            ),
          ),
        ),
      ),
    );
    if (res != true || !mounted) return;
    final kv = <String, dynamic>{'progressOverviewMode': mode};
    if (mode == 'custom') {
      kv['customMuscleTargets'] = {for (final k in mgOrder) k: int.tryParse(ctl[k]!.text.trim()) ?? mgCaps[k]};
      kv['customMuscleGroupsEnabled'] = {for (final k in mgOrder) k: on[k]!};
    }
    widget.onData(data.copyWith(settingsPatch: kv));
    try {
      await Repo(widget.uid).setSettings(kv);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save. Check your internet.')));
    }
  }

  bool _hintSeen = true;
  bool _reviewNew = false;

  @override
  void initState() {
    super.initState();
    _loadFlags();
  }

  String get _weekKey {
    final now = DateTime.now();
    final m = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
    return '${m.year}-${m.month}-${m.day}';
  }

  Future<void> _loadFlags() async {
    try {
      final p = await SharedPreferences.getInstance();
      final seen = p.getBool('mg_dot_tapped') ?? false;
      final wk = p.getString('wr_seen_week');
      if (mounted) setState(() {
        _hintSeen = seen;
        _reviewNew = data.done.isNotEmpty && wk != _weekKey;
      });
    } catch (_) {}
  }

  Future<void> _markReview() async {
    setState(() => _reviewNew = false);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('wr_seen_week', _weekKey);
    } catch (_) {}
  }

  void _infoDialog() => Celebrate.showInfo(context, data, 'mgvolume');
  void _oldInfoDialog() => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: panel,
          title: Text('Muscle volume'),
          content: Text('Counts the sets you\u2019ve done for each muscle group this week against a target. Muscles with few sets are the ones to train more; tap a muscle to focus it on the 3D body.', style: TextStyle(color: dim, height: 1.4)),
          actions: [PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Got it')))],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final monday = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
    final sunday = monday.add(Duration(days: 6));
    const mon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    String sd(DateTime d) => '${d.day} ${mon[d.month - 1]}';
    final mode = '${data.rawSettings['progressOverviewMode'] ?? 'regular'}';
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 96),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text('MUSCLE VOLUME OVERVIEW', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: .8))),
                SizedBox(width: 6),
                PressFx(child: GestureDetector(
                  onTap: _infoDialog,
                  child: Container(width: 15, height: 15, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: dim)), child: Text('i', style: TextStyle(fontFamily: 'JBMono', fontSize: 9, fontWeight: FontWeight.w700, color: dim, height: 1))),
                )),
              ]),
              SizedBox(height: 5),
              Text.rich(TextSpan(style: TextStyle(fontSize: 12, color: dim), children: [
                TextSpan(text: '${sd(monday)} \u2013 ${sd(sunday)}', style: TextStyle(fontWeight: FontWeight.w600, color: txt)),
                if (mode != 'regular') TextSpan(text: ' \u00b7 ${mode == 'intensity' ? 'Intensity' : 'Custom'}'),
                if (!_hintSeen) TextSpan(text: ' \u00b7 tap a dot', style: TextStyle(color: gold)),
              ])),
            ]),
          ),
          SizedBox(width: 8),
          PressFx(child: GestureDetector(
            onTap: () {
              _markReview();
              _review(context);
            },
            child: Stack(clipBehavior: Clip.none, children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: Color(0x1FF5A623), borderRadius: BorderRadius.circular(10), border: Border.all(color: Color(0x8CF5A623))),
                child: Text('\u2726', style: TextStyle(color: Color(0xFFF5A623), fontSize: 13, height: 1)),
              ),
              if (_reviewNew) Positioned(top: -2, right: -2, child: Container(width: 8, height: 8, decoration: BoxDecoration(color: Color(0xFF2FD4B4), shape: BoxShape.circle, border: Border.all(color: bg, width: 2)))),
            ]),
          )),
          SizedBox(width: 8),
          PressFx(child: GestureDetector(
            onTap: _mgSettings,
            child: Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(color: Color(0x14FFFFFF), borderRadius: BorderRadius.circular(10), border: Border.all(color: line)),
              child: Icon(Icons.tune, size: 15, color: dim),
            ),
          )),
        ]),
        SizedBox(height: 10),
        Expanded(child: BodyView(data: data, expand: true, onDotTap: () async {
          if (_hintSeen) return;
          setState(() => _hintSeen = true);
          try {
            final p = await SharedPreferences.getInstance();
            await p.setBool('mg_dot_tapped', true);
          } catch (_) {}
        }, footer: CardioStrip(data: data, onTap: _cardioSheet))),
      ]),
    );
  }
}
