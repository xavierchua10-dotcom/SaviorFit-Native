import 'package:flutter/material.dart';

import 'ai.dart';
import 'body_view.dart';
import 'cardio_view.dart';
import 'repo.dart';
import 'models.dart';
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
  late bool cardio = widget.data.rawSettings['insightView'] == 'cardio';

  void _view(bool c) {
    setState(() => cardio = c);
    widget.onData(data.copyWith(settingsPatch: {'insightView': c ? 'cardio' : 'muscle'}));
    Repo(widget.uid).setSetting('insightView', c ? 'cardio' : 'muscle').catchError((_) {});
  }

  Widget _seg() => Container(
        padding: EdgeInsets.all(3),
        decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(99), border: Border.all(color: line)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final e in [['Muscle', false], ['❤ Cardio', true]])
            GestureDetector(
              onTap: () => _view(e[1] as bool),
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                decoration: BoxDecoration(color: cardio == e[1] ? gold : Colors.transparent, borderRadius: BorderRadius.circular(99)),
                child: Text(e[0] as String, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: cardio == e[1] ? ink : dim)),
              ),
            ),
        ]),
      );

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

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final monday = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
    final sunday = monday.add(Duration(days: 6));
    const mon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    String sd(DateTime d) => '${mon[d.month - 1]} ${d.day}';
    return ListView(padding: EdgeInsets.fromLTRB(16, 16, 16, 130), children: [
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('MUSCLE VOLUME OVERVIEW', style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: .8)),
            SizedBox(height: 4),
            Text('${sd(monday)} – ${sd(sunday)} · tap a dot', style: TextStyle(fontSize: 12, color: dim)),
          ]),
        ),
        GestureDetector(
          onTap: () => _review(context),
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: panel, shape: BoxShape.circle, border: Border.all(color: gold.withValues(alpha: .5))),
            child: Center(child: Text('✦', style: TextStyle(color: gold, fontSize: 16))),
          ),
        ),
      ]),
      SizedBox(height: 10),
      Align(alignment: Alignment.centerLeft, child: _seg()),
      SizedBox(height: 12),
      if (cardio) CardioOverview(data: data, uid: widget.uid, onData: widget.onData) else ...[BodyView(data: data), CardioStrip(data: data, onTap: _cardioSheet)],
    ]);
  }
}
