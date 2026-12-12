import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'content.dart';
import 'theme.dart';
import 'widgets.dart';

const _tabIcon = {'log': '🏋️', 'history': '📅', 'insight': '📊', 'progress': '📈', 'profile': '👤'};
const _tabName = {'log': 'LOG', 'history': 'HISTORY', 'insight': 'INSIGHT', 'progress': 'PROGRESS', 'profile': 'PROFILE'};

Future<bool> tourSeen() async => (await SharedPreferences.getInstance()).getBool('tour_done_v1') ?? false;
Future<void> tourMarkSeen() async => (await SharedPreferences.getInstance()).setBool('tour_done_v1', true);

/// Guided tour: the same steps as the web app, one card each. Swipe or tap Next.
Future<void> showTour(BuildContext context) async {
  await Navigator.of(context).push(PageRouteBuilder(opaque: false, barrierColor: Colors.black87, pageBuilder: (_, __, ___) => TourScreen()));
  await tourMarkSeen();
}

class TourScreen extends StatefulWidget {
  TourScreen({super.key});
  @override
  State<TourScreen> createState() => _TourState();
}

class _TourState extends State<TourScreen> {
  final pc = PageController();
  int i = 0;
  late final steps = [for (final s in Content.list('TOUR_STEPS')) s];

  @override
  void dispose() {
    pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (steps.isEmpty) return Scaffold(backgroundColor: Colors.transparent, body: Center(child: TextButton(onPressed: () => Navigator.pop(context), child: Text('Close'))));
    final last = i == steps.length - 1;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Center(
          child: Container(
            margin: EdgeInsets.all(22),
            padding: EdgeInsets.fromLTRB(20, 18, 20, 16),
            constraints: BoxConstraints(maxWidth: 440, maxHeight: 520),
            decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(24), border: Border.all(color: gold.withOpacity(.5))),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Text('STEP ${i + 1} OF ${steps.length}', style: TextStyle(fontFamily: 'JBMono', fontSize: 11, letterSpacing: 1.3, color: faint, fontWeight: FontWeight.w700)),
                Spacer(),
                GestureDetector(onTap: () => Navigator.pop(context), child: Text('Skip tour', style: TextStyle(color: dim, fontWeight: FontWeight.w600))),
              ]),
              SizedBox(height: 14),
              SizedBox(
                height: 270,
                child: PageView.builder(
                  controller: pc,
                  itemCount: steps.length,
                  onPageChanged: (v) => setState(() => i = v),
                  itemBuilder: (_, k) {
                    final s = steps[k];
                    final tab = '${s['tab'] ?? ''}';
                    return SingleChildScrollView(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Container(
                          padding: EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(99), border: Border.all(color: line)),
                          child: Text('${_tabIcon[tab] ?? '✦'}  ${_tabName[tab] ?? tab.toUpperCase()} TAB', style: TextStyle(fontFamily: 'JBMono', fontSize: 10.5, color: gold, fontWeight: FontWeight.w700, letterSpacing: .8)),
                        ),
                        SizedBox(height: 14),
                        Text('${s['title']}', style: TextStyle(fontFamily: 'Oswald', fontSize: 26, fontWeight: FontWeight.w700, color: txt, height: 1.1)),
                        SizedBox(height: 10),
                        Text('${s['text']}', style: TextStyle(fontSize: 15, height: 1.5, color: dim)),
                      ]),
                    );
                  },
                ),
              ),
              SizedBox(height: 10),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (int k = 0; k < steps.length; k++) Container(width: k == i ? 14 : 5, height: 5, margin: EdgeInsets.symmetric(horizontal: 2), decoration: BoxDecoration(color: k == i ? gold : line, borderRadius: BorderRadius.circular(9))),
              ]),
              SizedBox(height: 14),
              Row(children: [
                if (i > 0) Expanded(child: OutlinedButton(onPressed: () => pc.previousPage(duration: Duration(milliseconds: 250), curve: Curves.easeOut), style: OutlinedButton.styleFrom(minimumSize: Size.fromHeight(46), side: BorderSide(color: line), foregroundColor: txt), child: Text('Back'))),
                if (i > 0) SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: () => last ? Navigator.pop(context) : pc.nextPage(duration: Duration(milliseconds: 250), curve: Curves.easeOut),
                    style: FilledButton.styleFrom(minimumSize: Size.fromHeight(46), backgroundColor: gold, foregroundColor: ink),
                    child: Text(last ? 'Done' : 'Next', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Help: how-to steps for exercises and the app FAQ, from the web app.
class HelpScreen extends StatefulWidget {
  HelpScreen({super.key});
  @override
  State<HelpScreen> createState() => _HelpState();
}

class _HelpState extends State<HelpScreen> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final faq = Content.list('APP_FAQ');
    final lq = q.toLowerCase();
    final howto = {...Content.map('HOWTO'), ...Content.map('HOWTO_CARDIO')};
    final faqHit = [for (final f in faq) if (lq.isEmpty || '${f['answer']}'.toLowerCase().contains(lq) || [for (final k in (f['keywords'] as List? ?? const [])) '$k'].any((k) => k.contains(lq) || lq.contains(k))) f];
    final howHit = lq.isEmpty ? <String>[] : [for (final k in howto.keys) if (k.toLowerCase().contains(lq)) k];
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(backgroundColor: bg, elevation: 0, title: Text('Help', style: TextStyle(fontFamily: 'Oswald', fontWeight: FontWeight.w600, color: txt)), iconTheme: IconThemeData(color: txt)),
      body: ListView(padding: EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
        TextField(
          onChanged: (v) => setState(() => q = v.trim()),
          decoration: InputDecoration(hintText: 'Search help or an exercise', prefixIcon: Icon(Icons.search, color: dim), filled: true, fillColor: panel2, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none)),
        ),
        SizedBox(height: 14),
        for (final k in howHit)
          Container(
            margin: EdgeInsets.only(bottom: 10),
            padding: EdgeInsets.all(14),
            decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(k, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: txt)),
              SizedBox(height: 8),
              for (final e in [for (final s in ((howto[k] as Map)['steps'] as List? ?? const [])) '$s'].asMap().entries) Padding(padding: EdgeInsets.only(bottom: 6), child: Text('${e.key + 1}. ${e.value}', style: TextStyle(color: dim, height: 1.4))),
              if ((howto[k] as Map)['start'] != null) Padding(padding: EdgeInsets.only(top: 4), child: Text('Start: ${(howto[k] as Map)['start']}', style: TextStyle(color: txt, height: 1.4))),
              if ((howto[k] as Map)['avoid'] != null) Padding(padding: EdgeInsets.only(top: 4), child: Text('Avoid: ${(howto[k] as Map)['avoid']}', style: TextStyle(color: gold, height: 1.4))),
            ]),
          ),
        for (final f in faqHit)
          Container(
            margin: EdgeInsets.only(bottom: 10),
            padding: EdgeInsets.all(14),
            decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(((f['keywords'] as List?)?.isNotEmpty ?? false) ? '${(f['keywords'] as List).first}'.toUpperCase() : 'TIP', style: TextStyle(fontFamily: 'JBMono', fontSize: 10.5, color: gold, letterSpacing: 1, fontWeight: FontWeight.w700)),
              SizedBox(height: 6),
              Text('${f['answer']}', style: TextStyle(color: txt, height: 1.45)),
            ]),
          ),
        if (faqHit.isEmpty && howHit.isEmpty) Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Nothing found. Try another word.', style: TextStyle(color: dim)))),
      ]),
    );
  }
}
