import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'widgets.dart';
import 'package:flutter/services.dart';

import 'achievements.dart';
import 'ex_lib.dart';
import 'models.dart';
import 'theme.dart';
import 'tips.dart';

const _tierName = ['LOCKED', 'BRONZE', 'SILVER', 'GOLD'];
const _tierColor = [Color(0xFF565B64), Color(0xFFC7763D), Color(0xFFB8BFC8), Color(0xFFF2B134)];

const _sus = [
  'Brotha, you sure about {w}{u} on {ex}? \u{1F480}',
  '{w}{u}?? Bro thinks he’s in the Avengers \u{1FAA8}',
  'That’s not a PR, that’s a typo \u{1F62D}',
  '{w}{u} on {ex} — Hafthór Björnsson wants a word \u{1F4AA}',
  'Lifting weights or moving a small car? ({w}{u}) \u{1F697}',
  'New world record or fat-finger? \u{1F440} ({w}{u})',
];

/// PR sparkle, trophy popup, "achievement unlocked" banner and the tap-for-meaning dialogs (same as the web app).
class Celebrate {
  /// The set that just became a PR, so its PR tag can sparkle once.
  static String? freshPrId;

  static void markFresh(String id) {
    freshPrId = id;
    Timer(const Duration(milliseconds: 2500), () {
      if (freshPrId == id) freshPrId = null;
    });
  }

  /// Best estimated 1RM on this exercise before the set being added (history + what is already logged today).
  static double prevBestE1rm(UserData d, String name) {
    final key = name.trim().toLowerCase();
    var best = 0.0;
    void scan(WorkoutSession s) {
      for (final e in s.exercises) {
        if (e.cardio || e.name.trim().toLowerCase() != key) continue;
        for (final st in e.sets) {
          final v = e1rm(Eff.load(e.name, st.kg), st.reps);
          if (v > best) best = v;
        }
      }
    }

    for (final s in d.done) {
      scan(s);
    }
    final a = d.active;
    if (a != null) scan(a);
    return best;
  }

  /// A funny message when the weight is silly compared with the best so far, else null.
  static String? susJoke(UserData d, String ex, double kg, double prevBest) {
    if (prevBest <= 0 || kg < prevBest * 5) return null;
    final m = _sus[math.Random().nextInt(_sus.length)];
    return m.replaceAll('{w}', d.w(kg)).replaceAll('{u}', d.unit).replaceAll('{ex}', ex);
  }

  static String prWording(String? kind, String exName) => 'New ${kind == 'weight' ? 'weight ' : (kind == 'reps' ? 'rep ' : '')}PR on $exName!';

  // ---------- badges ----------

  static Map<String, int> tiers(UserData d) {
    try {
      return {for (final b in computeBadges(d)) b.id: b.tier};
    } catch (_) {
      return {};
    }
  }

  static List<Badge3> unlocks(UserData d, Map<String, int> before) {
    try {
      final out = [for (final b in computeBadges(d)) if (b.tier > (before[b.id] ?? 0)) b];
      out.sort((a, b) => b.tier.compareTo(a.tier));
      return out;
    } catch (_) {
      return [];
    }
  }

  // ---------- trophy popup ----------

  static Future<void> showTrophy(
    BuildContext context, {
    required String kick,
    required String title,
    String? sub,
    String? chip,
    int tier = 3,
    IconData icon = Icons.emoji_events_rounded,
    int autoMs = 4500,
  }) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close',
      barrierColor: Colors.black.withOpacity(.72),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (ctx, _, __) => _TrophyCard(kick: kick, title: title, sub: sub, chip: chip, tier: tier, icon: icon, autoMs: autoMs),
    );
  }

  // ---------- achievement banner ----------

  static OverlayEntry? _banner;

  static void showAchBanner(BuildContext context, List<Badge3> list, {VoidCallback? onView}) {
    if (list.isEmpty) return;
    try {
      _banner?.remove();
    } catch (_) {}
    _banner = null;
    final overlay = Overlay.of(context, rootOverlay: true);
    late OverlayEntry entry;
    void close() {
      try {
        entry.remove();
      } catch (_) {}
      if (_banner == entry) _banner = null;
    }

    entry = OverlayEntry(builder: (_) => _AchBanner(list: list, onClose: close, onView: onView));
    _banner = entry;
    overlay.insert(entry);
    HapticFeedback.mediumImpact();
  }

  // ---------- tap-for-meaning ----------

  static ({String title, String message, String? example})? info(UserData d, String key, {String? prType}) {
    final lb = d.unit == 'lb';
    final u = d.unit;
    if (key == 'pr') {
      final floor = prRepFloor(d);
      if (prType == 'weight') return (title: 'Weight PR', message: 'The heaviest weight you’ve lifted on this exercise${floor > 1 ? ' for at least $floor reps' : ''}. Moving up in weight counts as progress even if your reps dip.', example: null);
      if (prType == 'reps') return (title: 'Rep PR', message: 'More reps than you’ve ever done at this weight (or a heavier one). Adding reps is how you earn the next weight jump.', example: null);
      if (prType == 'e1rm') return (title: 'Strength PR', message: 'Your highest estimated 1RM yet. The weight and reps together add up to a new best, even if neither one is a record on its own.', example: null);
      return (title: 'PR = Personal Record', message: 'You earn a PR badge when you beat your own best on an exercise: a heavier weight, more reps at a weight, or a higher estimated 1RM.', example: null);
    }
    if (key == '1rm') {
      final w = lb ? 175 : 80;
      return (
        title: 'Estimated 1RM',
        message: 'The most you could lift for a single rep, worked out from the weight and reps you actually did. It puts different sets on one scale, so 80 × 10 and 90 × 6 can be compared. It’s only an estimate — you never have to lift that much.',
        example: 'Example: $w $u × 10 reps ≈ ${e1rm(w.toDouble(), 10).round()} $u estimated 1RM.'
      );
    }
    if (key == 'topset') return (title: 'Top set', message: 'The heaviest set you did in a session (if two are equal, the one with more reps). The white line and bars on the chart follow it, so you can see whether you’re progressing by adding weight.', example: null);
    if (key == 'records') return (title: 'Personal records', message: 'The sets where you beat your previous best on this exercise — a heavier weight, more reps at a weight, or a higher estimated 1RM. Newest first.', example: null);
    if (key == 'volume') {
      final vw = lb ? 135 : 60;
      final total = vw * 10 * 3;
      return (
        title: 'Volume',
        message: 'Weight × reps, added up across every set in the session. A rough measure of how much work you did — more volume over time usually means you’re getting stronger.',
        example: 'Example: 3 sets of $vw $u × 10 = $total $u.'
      );
    }
    if (key == 'mgvolume') return (title: 'Muscle volume', message: 'Counts the sets you\u2019ve done for each muscle group this week against a target. Muscles with few sets are the ones to train more; tap a muscle to focus it on the 3D body.', example: null);
    return null;
  }

  static void showInfo(BuildContext context, UserData d, String key, {String? prType}) {
    final c = info(d, key, prType: prType);
    if (c == null) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: Text(c.title, style: TextStyle(fontFamily: 'Oswald', fontWeight: FontWeight.w600)),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(c.message, style: TextStyle(color: dim, height: 1.4)),
          if (c.example != null) ...[
            SizedBox(height: 10),
            Container(
              padding: EdgeInsets.all(10),
              decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(10)),
              child: Text(c.example!, style: TextStyle(fontFamily: 'JBMono', fontSize: 12.5)),
            ),
          ],
        ]),
        actions: [PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Got it', style: TextStyle(color: gold, fontWeight: FontWeight.w700))))],
      ),
    );
  }
}

/// The little "i" next to a gym word. Tap for a plain explanation.
class InfoDot extends StatelessWidget {
  const InfoDot({super.key, required this.data, required this.term});
  final UserData data;
  final String term;
  @override
  Widget build(BuildContext context) => PressFx(child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Celebrate.showInfo(context, data, term),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 4, vertical: 3),
          child: Container(width: 15, height: 15, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: dim)), child: Text('i', style: TextStyle(fontSize: 9.5, color: dim, fontWeight: FontWeight.w700, height: 1))),
        ),
      ));
}

/// The gold PR tag. When it is the set you just logged, gold dots burst out of it once.
class PrTag extends StatefulWidget {
  const PrTag({super.key, required this.setId, required this.onTap});
  final String setId;
  final VoidCallback onTap;
  @override
  State<PrTag> createState() => _PrTagState();
}

class _PrTagState extends State<PrTag> with SingleTickerProviderStateMixin {
  AnimationController? _c;

  @override
  void initState() {
    super.initState();
    if (Celebrate.freshPrId == widget.setId) {
      _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 750))..forward();
    }
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tag = PressFx(child: GestureDetector(
      onTap: widget.onTap,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(6)),
        child: Text('PR', style: TextStyle(color: Color(0xFF1A1300), fontSize: 10, fontWeight: FontWeight.w800)),
      ),
    ));
    final c = _c;
    if (c == null) return tag;
    return AnimatedBuilder(
      animation: c,
      builder: (_, child) => Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
        Transform.scale(scale: 1 + .35 * math.sin(c.value * math.pi), child: child),
        Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _BurstPainter(c.value)))),
      ]),
      child: tag,
    );
  }
}

class _BurstPainter extends CustomPainter {
  _BurstPainter(this.t);
  final double t;
  @override
  void paint(Canvas c, Size s) {
    final o = s.center(Offset.zero);
    final p = Paint()..color = gold.withOpacity((1 - t).clamp(0, 1));
    for (var i = 0; i < 8; i++) {
      final a = i / 8 * math.pi * 2;
      final r = 6 + 24 * Curves.easeOut.transform(t);
      c.drawCircle(o + Offset(math.cos(a) * r, math.sin(a) * r), 2.6 * (1 - t * .5), p);
    }
  }

  @override
  bool shouldRepaint(covariant _BurstPainter o) => o.t != t;
}

class _TrophyCard extends StatefulWidget {
  const _TrophyCard({required this.kick, required this.title, this.sub, this.chip, required this.tier, required this.icon, required this.autoMs});
  final String kick, title;
  final String? sub, chip;
  final int tier, autoMs;
  final IconData icon;
  @override
  State<_TrophyCard> createState() => _TrophyCardState();
}

class _TrophyCardState extends State<_TrophyCard> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();
  Timer? _t;

  @override
  void initState() {
    super.initState();
    HapticFeedback.mediumImpact();
    _t = Timer(Duration(milliseconds: widget.autoMs), () {
      if (mounted) Navigator.of(context).maybePop();
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final col = _tierColor[widget.tier.clamp(0, 3)];
    return Center(
      child: Material(
        color: Colors.transparent,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: .6, end: 1),
          duration: const Duration(milliseconds: 650),
          curve: Curves.elasticOut,
          builder: (_, v, child) => Transform.scale(scale: v, child: child),
          child: Container(
            width: math.min(330, MediaQuery.of(context).size.width - 48),
            padding: EdgeInsets.fromLTRB(24, 18, 24, 24),
            decoration: BoxDecoration(
              color: panel,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: col.withOpacity(.55)),
              boxShadow: [BoxShadow(color: col.withOpacity(.3), blurRadius: 40, spreadRadius: 2)],
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Align(
                alignment: Alignment.centerRight,
                child: PressFx(child: GestureDetector(onTap: () => Navigator.of(context).maybePop(), child: Padding(padding: EdgeInsets.all(4), child: Icon(Icons.close, size: 22, color: dim)))),
              ),
              SizedBox(
                height: 150,
                width: 200,
                child: AnimatedBuilder(
                  animation: _c,
                  builder: (_, __) => CustomPaint(
                    painter: _RaysPainter(_c.value, col),
                    child: Center(
                      child: Container(
                        width: 104,
                        height: 104,
                        decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [col.withOpacity(.35), col.withOpacity(.08)]), border: Border.all(color: col, width: 2.5)),
                        child: Icon(widget.icon, size: 62, color: col),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(height: 6),
              Text(widget.kick, style: TextStyle(fontFamily: 'JBMono', fontSize: 12, letterSpacing: 3, fontWeight: FontWeight.w700, color: col)),
              SizedBox(height: 8),
              Text(widget.title, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Oswald', fontSize: 30, fontWeight: FontWeight.w700, height: 1.1)),
              if (widget.sub != null) ...[SizedBox(height: 8), Text(widget.sub!, textAlign: TextAlign.center, style: TextStyle(color: dim, fontSize: 15, height: 1.3))],
              if (widget.chip != null) ...[
                SizedBox(height: 14),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(color: col.withOpacity(.14), borderRadius: BorderRadius.circular(20), border: Border.all(color: col.withOpacity(.5))),
                  child: Text(widget.chip!, style: TextStyle(fontFamily: 'JBMono', fontSize: 12, fontWeight: FontWeight.w700, color: col, letterSpacing: .8)),
                ),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

class _RaysPainter extends CustomPainter {
  _RaysPainter(this.t, this.col);
  final double t;
  final Color col;
  @override
  void paint(Canvas c, Size s) {
    final o = s.center(Offset.zero);
    final p = Paint()
      ..color = col.withOpacity(.28)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 16; i++) {
      final a = (i / 16 + t) * math.pi * 2;
      final r1 = 62.0, r2 = i.isEven ? 84.0 : 72.0;
      c.drawLine(o + Offset(math.cos(a) * r1, math.sin(a) * r1), o + Offset(math.cos(a) * r2, math.sin(a) * r2), p);
    }
    final sp = Paint()..color = col.withOpacity(.9);
    for (var i = 0; i < 6; i++) {
      final a = (i / 6 - t * 1.5) * math.pi * 2;
      final tw = .5 + .5 * math.sin((t * 6 + i) * math.pi * 2);
      c.drawCircle(o + Offset(math.cos(a) * 92, math.sin(a) * 66), 1.5 + 2 * tw, sp);
    }
  }

  @override
  bool shouldRepaint(covariant _RaysPainter o) => o.t != t;
}

class _AchBanner extends StatefulWidget {
  const _AchBanner({required this.list, required this.onClose, this.onView});
  final List<Badge3> list;
  final VoidCallback onClose;
  final VoidCallback? onView;
  @override
  State<_AchBanner> createState() => _AchBannerState();
}

class _AchBannerState extends State<_AchBanner> {
  bool _in = false;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _in = true);
    });
    _t = Timer(const Duration(milliseconds: 6500), widget.onClose);
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.list.first;
    final more = widget.list.length - 1;
    final col = _tierColor[b.tier.clamp(0, 3)];
    final tn = _tierName[b.tier.clamp(0, 3)];
    final need = b.lv[(b.tier - 1).clamp(0, 2)];
    return Positioned(
      top: MediaQuery.of(context).padding.top + 8,
      left: 12,
      right: 12,
      child: AnimatedSlide(
        offset: _in ? Offset.zero : Offset(0, -1.6),
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutBack,
        child: Material(
          color: Colors.transparent,
          child: PressFx(child: GestureDetector(
            onTap: () {
              widget.onClose();
              widget.onView?.call();
            },
            child: Container(
              padding: EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [col.withOpacity(.28), panel]),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: col.withOpacity(.7)),
                boxShadow: [BoxShadow(color: Colors.black.withOpacity(.4), blurRadius: 20, offset: Offset(0, 8))],
              ),
              child: Row(children: [
                Container(width: 46, height: 46, decoration: BoxDecoration(shape: BoxShape.circle, color: col.withOpacity(.18), border: Border.all(color: col, width: 2)), child: Icon(Icons.military_tech_rounded, color: col, size: 28)),
                SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text('ACHIEVEMENT UNLOCKED${more > 0 ? '  +$more MORE' : ''}', style: TextStyle(fontFamily: 'JBMono', fontSize: 10, letterSpacing: 1.4, fontWeight: FontWeight.w700, color: col)),
                    SizedBox(height: 2),
                    Text('${b.name} · ${tn[0]}${tn.substring(1).toLowerCase()}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w600)),
                    Text(b.desc.replaceAll('{n}', b.fmt(need)), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: dim)),
                  ]),
                ),
                SizedBox(width: 8),
                Text('VIEW', style: TextStyle(fontFamily: 'JBMono', fontSize: 11, fontWeight: FontWeight.w700, color: col, letterSpacing: 1)),
              ]),
            ),
          )),
        ),
      ),
    );
  }
}
