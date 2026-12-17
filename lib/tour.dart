import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'content.dart';
import 'insights_tab.dart';
import 'theme.dart';
import 'widgets.dart';

const _tabIcon = {'log': '🏋️', 'history': '📅', 'insight': '📊', 'progress': '📈', 'profile': '👤'};
const _tabName = {'log': 'LOG', 'history': 'HISTORY', 'insight': 'INSIGHTS', 'progress': 'INSIGHTS', 'profile': 'PROFILE'};

Future<bool> tourSeen() async => (await SharedPreferences.getInstance()).getBool('tour_done_v1') ?? false;
Future<void> tourMarkSeen() async => (await SharedPreferences.getInstance()).setBool('tour_done_v1', true);

/// Lets the tour find buttons on screen and move around the app.
class TourCtl {
  static final Map<String, GlobalKey> _keys = {};
  static GlobalKey key(String name) => _keys.putIfAbsent(name, () => GlobalKey(debugLabel: 'tour_$name'));
  static void Function(int)? goTab;
  static void Function(bool open, String? sub)? settings;
}

// PWA tour step title -> where it points in the native app: [keys to try, tab, settings page ('' = none, null = settings hub)]
const _where = <String, List<Object?>>{
  'Pick a template': [['addBtn'], 0, ''],
  'Add an exercise': [['addEx'], 0, ''],
  'Plate calculator': [['plates2'], 0, ''],
  'Rest timer': [['restBtn'], 0, ''],
  'Today': [['challenge'], 0, ''],
  'Log Assistant': [['assistantBtn'], 0, ''],
  'Notifications': [['bellRow'], 3, null],
  'History': [['tab1'], 1, ''],
  'Insight': [['tab2'], 2, ''],
  'Progress': [['tab2'], 2, ''],
  'Achievements': [['achCard'], 3, null],
  'Rest Day Mode': [['restDayCard'], 3, null],
  'Bodyweight & goal': [['bwRow'], 3, 'work'],
  'Units': [['unitsRow'], 3, 'work'],
  'Card colour': [['cardColorRow'], 3, 'look'],
  'Backup & restore': [['backupRow'], 3, 'data'],
};

/// New accounts get a choice first: start the tour or skip it.
Future<void> offerTour(BuildContext context) async {
  final go = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => Dialog(
      backgroundColor: panel,
      insetPadding: EdgeInsets.symmetric(horizontal: 28),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: Padding(
        padding: EdgeInsets.fromLTRB(24, 26, 24, 20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 58, height: 58, decoration: BoxDecoration(shape: BoxShape.circle, color: gold.withOpacity(.2)), child: Icon(Icons.explore_outlined, color: gold, size: 30)),
          SizedBox(height: 14),
          Text('Take a quick tour?', textAlign: TextAlign.center, style: TextStyle(fontFamily: 'Oswald', fontSize: 24, fontWeight: FontWeight.w700, color: txt)),
          SizedBox(height: 8),
          Text('A one-minute walkthrough of Log, History, Insights and Profile. You can replay it any time from Settings \u203a Help & about.', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, height: 1.45, color: dim)),
          SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (final t in ['~1 MIN', 'SKIP ANYTIME'])
              Container(margin: EdgeInsets.symmetric(horizontal: 4), padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(99)), child: Text(t, style: TextStyle(fontFamily: 'JBMono', fontSize: 10.5, letterSpacing: 1, color: faint, fontWeight: FontWeight.w700))),
          ]),
          SizedBox(height: 18),
          PressFx(child: GestureDetector(
            onTap: () => Navigator.pop(ctx, true),
            child: Container(width: double.infinity, padding: EdgeInsets.symmetric(vertical: 14), decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(16)), child: Text('Start tour', textAlign: TextAlign.center, style: TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 15))),
          )),
          SizedBox(height: 4),
          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Skip for now', style: TextStyle(color: dim, fontWeight: FontWeight.w600)))),
        ]),
      ),
    ),
  );
  if (go == true && context.mounted) {
    await showTour(context);
  } else {
    await tourMarkSeen();
  }
}

/// Guided tour: dims the screen, rings the real button and points a small card at it.
Future<void> showTour(BuildContext context) async {
  TourCtl.settings?.call(false, null);
  TourCtl.goTab?.call(0);
  await Future.delayed(const Duration(milliseconds: 300));
  if (!context.mounted) return;
  await Navigator.of(context).push(PageRouteBuilder(opaque: false, barrierColor: Colors.transparent, transitionDuration: Duration(milliseconds: 150), pageBuilder: (_, __, ___) => TourScreen()));
  TourCtl.settings?.call(false, null);
  TourCtl.goTab?.call(0);
  await tourMarkSeen();
}

class TourScreen extends StatefulWidget {
  TourScreen({super.key});
  @override
  State<TourScreen> createState() => _TourState();
}

class _TourState extends State<TourScreen> {
  late final steps = [
    for (final s in Content.list('TOUR_STEPS'))
      if (_where.containsKey('${s['title']}') && _onScreen('${s['title']}')) s
  ];

  /// Steps for buttons inside a workout are left out when none is open, so the count does not jump.
  static bool _onScreen(String title) {
    if (title != 'Add an exercise' && title != 'Plate calculator') return true;
    final keys = _where[title]![0] as List;
    return keys.any((k) => TourCtl.key('$k').currentContext != null);
  }
  int i = 0;
  int total = 0;
  Rect? hole;
  bool ready = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    total = steps.length;
    WidgetsBinding.instance.addPostFrameCallback((_) => _show(0, 1));
  }

  BuildContext? _find(List keys) {
    for (final k in keys) {
      final c = TourCtl.key('$k').currentContext;
      if (c != null && c.findRenderObject() is RenderBox && (c.findRenderObject() as RenderBox).attached) return c;
    }
    return null;
  }

  /// Move to step [k]. If its button is not on screen, skip to the next one in the same direction.
  Future<void> _show(int k, int dir) async {
    if (_busy) return;
    _busy = true;
    var n = k;
    while (n >= 0 && n < steps.length) {
      final w = _where['${steps[n]['title']}']!;
      final keys = w[0] as List;
      final tab = w[1] as int;
      final sp = w[2] as String?;
      if (mounted) setState(() => ready = false);
      if (steps[n]['title'] == 'Insight') InsightsCtl.seg.value = 'Body';
      if (steps[n]['title'] == 'Progress') InsightsCtl.seg.value = 'Strength';
      if (tab == 3) {
        TourCtl.goTab?.call(3);
        await Future.delayed(const Duration(milliseconds: 380));
        TourCtl.settings?.call(sp != null, sp);
      } else {
        TourCtl.settings?.call(false, null);
        TourCtl.goTab?.call(tab);
      }
      await Future.delayed(const Duration(milliseconds: 420));
      if (!mounted) return;
      final c = _find(keys);
      if (c != null) {
        try {
          await Scrollable.ensureVisible(c, alignment: .4, duration: const Duration(milliseconds: 200));
        } catch (_) {}
        await Future.delayed(const Duration(milliseconds: 120));
        if (!mounted) return;
        final box = c.findRenderObject() as RenderBox;
        final off = box.localToGlobal(Offset.zero);
        setState(() {
          i = n;
          hole = (off & box.size).inflate(6);
          ready = true;
        });
        _busy = false;
        return;
      }
      n += dir;
    }
    _busy = false;
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final h = hole;
    final step = steps.isEmpty ? null : steps[i.clamp(0, steps.length - 1)];
    final last = i >= steps.length - 1;
    final below = h == null ? true : h.center.dy < size.height * .5;
    const cardW = 330.0;
    final left = ((size.width - cardW) / 2).clamp(12.0, 999.0);
    final ax = h == null ? size.width / 2 : h.center.dx.clamp(left + 28, left + cardW - 28);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {},
            child: TweenAnimationBuilder<Rect?>(
              tween: RectTween(begin: h, end: h),
              duration: const Duration(milliseconds: 220),
              builder: (_, r, __) => CustomPaint(painter: _SpotPainter(ready ? (r ?? h) : null)),
            ),
          ),
        ),
        if (ready && h != null && step != null)
          Positioned(
            left: left,
            width: cardW,
            top: below ? h.bottom + 14 : null,
            bottom: below ? null : size.height - h.top + 14,
            child: Stack(clipBehavior: Clip.none, children: [
              Container(
                padding: EdgeInsets.fromLTRB(18, 14, 18, 14),
                decoration: BoxDecoration(color: Pal.light ? Color(0xFFFBF7EE) : panel, borderRadius: BorderRadius.circular(22)),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('STEP ${i + 1} OF $total', style: TextStyle(fontFamily: 'JBMono', fontSize: 11, letterSpacing: 1.3, color: faint, fontWeight: FontWeight.w700)),
                  SizedBox(height: 4),
                  Text('${step['title']}', style: TextStyle(fontFamily: 'Oswald', fontSize: 22, fontWeight: FontWeight.w700, color: txt, height: 1.15)),
                  SizedBox(height: 6),
                  Text('${step['text']}', style: TextStyle(fontSize: 14, height: 1.45, color: dim)),
                  SizedBox(height: 14),
                  Row(children: [
                    PressFx(child: GestureDetector(onTap: () => Navigator.pop(context), child: Padding(padding: EdgeInsets.symmetric(vertical: 8, horizontal: 2), child: Text('Skip tour', style: TextStyle(color: dim, fontWeight: FontWeight.w600))))),
                    Spacer(),
                    if (i > 0)
                      PressFx(child: GestureDetector(onTap: () => _show(i - 1, -1), child: Padding(padding: EdgeInsets.symmetric(vertical: 8, horizontal: 12), child: Text('Back', style: TextStyle(color: txt, fontWeight: FontWeight.w700))))),
                    PressFx(child: GestureDetector(
                      onTap: () => last ? Navigator.pop(context) : _show(i + 1, 1),
                      child: Container(
                        padding: EdgeInsets.symmetric(horizontal: 22, vertical: 10),
                        decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(14)),
                        child: Text(last ? 'Done' : 'Next', style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
                      ),
                    )),
                  ]),
                ]),
              ),
              Positioned(
                left: ax - left - 8,
                top: below ? -7 : null,
                bottom: below ? null : -7,
                child: Transform.rotate(angle: .785398, child: Container(width: 16, height: 16, color: Pal.light ? Color(0xFFFBF7EE) : panel)),
              ),
            ]),
          ),
      ]),
    );
  }
}

class _SpotPainter extends CustomPainter {
  _SpotPainter(this.hole);
  final Rect? hole;
  @override
  void paint(Canvas c, Size s) {
    final full = Path()..addRect(Offset.zero & s);
    final dim = Paint()..color = Color(0xB8140F06);
    final h = hole;
    if (h == null) {
      c.drawPath(full, dim);
      return;
    }
    final rr = RRect.fromRectAndRadius(h, Radius.circular(math.min(18, h.shortestSide / 2)));
    c.drawPath(Path.combine(PathOperation.difference, full, Path()..addRRect(rr)), dim);
    c.drawRRect(rr, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.5..color = gold);
    c.drawRRect(rr.inflate(4), Paint()..style = PaintingStyle.stroke..strokeWidth = 4..color = gold.withOpacity(.25));
  }

  @override
  bool shouldRepaint(covariant _SpotPainter o) => o.hole != hole;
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
            decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(22)),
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
            decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(22)),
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
