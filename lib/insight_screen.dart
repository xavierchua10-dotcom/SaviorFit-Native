import 'package:flutter/material.dart';

import 'ai.dart';
import 'body_view.dart';
import 'models.dart';
import 'theme.dart';

class InsightScreen extends StatelessWidget {
  const InsightScreen({super.key, required this.data});
  final UserData data;

  Future<void> _review(BuildContext context) async {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: panel,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => FutureBuilder<Map<String, dynamic>>(
        future: callFn('weeklyReview', {}),
        builder: (ctx, snap) {
          Widget body;
          if (snap.connectionState != ConnectionState.done) {
            body = const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: gold)));
          } else if (snap.hasError) {
            body = Padding(padding: const EdgeInsets.all(24), child: Text(fnError(snap.error!), style: const TextStyle(color: dim)));
          } else {
            final r = snap.data!['review'];
            if (r is! Map || r['text'] == null) {
              body = const Padding(padding: EdgeInsets.all(24), child: Text('Nothing to review yet. Log a workout and check back.', style: TextStyle(color: dim)));
            } else {
              final st = r['stats'] is Map ? r['stats'] as Map : const {};
              Widget box(String v, String l) => Expanded(
                    child: Container(
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(12)),
                      child: Column(children: [Text(v, style: const TextStyle(fontFamily: 'JBMono', fontWeight: FontWeight.w700, fontSize: 16, color: gold)), Text(l, style: const TextStyle(color: dim, fontSize: 10, letterSpacing: .8))]),
                    ),
                  );
              final vol = st['volumeKg'] is num ? data.vol((st['volumeKg'] as num).toDouble()) : '0';
              body = Padding(
                padding: const EdgeInsets.all(18),
                child: SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${r['weekLabel'] ?? 'Weekly review'}'.toUpperCase(), style: const TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 12),
                    Row(children: [box('${st['sessions'] ?? 0}', 'SESSIONS'), box('${st['sets'] ?? 0}', 'SETS'), box(vol, 'VOLUME'), box('${st['prs'] ?? 0}', 'PRS')]),
                    const SizedBox(height: 14),
                    Text('${r['text']}', style: const TextStyle(height: 1.45)),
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
    final sunday = monday.add(const Duration(days: 6));
    const mon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    String sd(DateTime d) => '${mon[d.month - 1]} ${d.day}';
    return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 130), children: [
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('MUSCLE VOLUME OVERVIEW', style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: .8)),
            const SizedBox(height: 4),
            Text('${sd(monday)} – ${sd(sunday)} · tap a dot', style: const TextStyle(fontSize: 12, color: dim)),
          ]),
        ),
        GestureDetector(
          onTap: () => _review(context),
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: panel, shape: BoxShape.circle, border: Border.all(color: gold.withValues(alpha: .5))),
            child: const Center(child: Text('✦', style: TextStyle(color: gold, fontSize: 16))),
          ),
        ),
      ]),
      const SizedBox(height: 12),
      BodyView(data: data),
    ]);
  }
}
