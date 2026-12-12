import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'assistant_screen.dart';
import 'history_screen.dart';
import 'insight_screen.dart';
import 'log_screen.dart';
import 'models.dart';
import 'profile_screen.dart';
import 'progress_screen.dart';
import 'rest_timer.dart';
import 'theme.dart';
import 'widgets.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.user});
  final User user;
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with SingleTickerProviderStateMixin {
  UserData? data;
  Object? error;
  bool loading = true;
  int tab = 0; // highlighted tab (changes at once, like the web app)
  int shown = 0; // page on screen (changes half way through the slide)
  int dir = 1;
  bool swapped = true;
  late final AnimationController slide = AnimationController(vsync: this, duration: const Duration(milliseconds: 280));

  // Same motion as the web app's tab switch: old page slides out (110 ms), new page slides in (170 ms).
  static const _out = Cubic(.4, 0, 1, 1);
  static const _in = Cubic(.15, .8, .3, 1);

  double _dx(double w) {
    final ms = slide.value * 280;
    if (slide.value == 0 || slide.value == 1) return 0;
    if (ms < 110) return -dir * _out.transform(ms / 110) * w;
    return dir * (1 - _in.transform((ms - 110) / 170)) * w;
  }

  void go(int i) {
    if (i == tab) return;
    dir = i > tab ? 1 : -1;
    setState(() => tab = i);
    swapped = false;
    slide.forward(from: 0);
  }
  final RestTimer timer = RestTimer();

  @override
  void initState() {
    super.initState();
    slide.addListener(() {
      if (!swapped && slide.value * 280 >= 110) {
        swapped = true;
        setState(() => shown = tab);
      }
    });
    reload();
  }

  Future<void> reload() async {
    if (data == null) setState(() => loading = true);
    try {
      final d = await loadUserData(widget.user.uid, widget.user.email ?? '');
      if (!mounted) return;
      setState(() {
        data = d;
        error = null;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = e;
        loading = false;
      });
    }
  }

  @override
  void dispose() {
    slide.dispose();
    timer.dispose();
    super.dispose();
  }

  void setData(UserData d) => setState(() => data = d);

  static const _tabs = [
    ['LOG', svgTabLog],
    ['HISTORY', svgTabHistory],
    ['INSIGHT', svgTabInsight],
    ['PROGRESS', svgTabProgress],
    ['PROFILE', svgTabProfile],
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Builder(
        builder: (context) {
          if (data == null && loading) {
            return const Center(child: CircularProgressIndicator(color: gold));
          }
          if (data == null) {
            return SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text('Could not load your data.', style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Text('$error', style: const TextStyle(color: dim, fontSize: 12), textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: reload, child: const Text('Try again')),
                    TextButton(onPressed: () => FirebaseAuth.instance.signOut(), child: const Text('Sign out')),
                  ]),
                ),
              ),
            );
          }
          final cur = this.data!;
          timer.sound = cur.restSound;
          timer.vibrate = cur.restVibrate;
          return Column(children: [
            _topBar(context, cur),
            Expanded(
              child: Stack(children: [
                ClipRect(
                  child: LayoutBuilder(
                    builder: (context, box) => AnimatedBuilder(
                      animation: slide,
                      builder: (context, child) => Transform.translate(offset: Offset(_dx(box.maxWidth), 0), child: child),
                      child: IndexedStack(index: shown, children: [
                        LogScreen(data: cur, uid: widget.user.uid, onData: setData, onReload: reload, timer: timer),
                        HistoryScreen(data: cur),
                        InsightScreen(data: cur),
                        ProgressScreen(data: cur, onStart: () => go(0)),
                        ProfileScreen(data: cur, uid: widget.user.uid, onData: setData, onReload: reload),
                      ]),
                    ),
                  ),
                ),
                // soft fade so content does not collide with the floating tab bar
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: IgnorePointer(
                    child: Container(
                      height: 128 + MediaQuery.of(context).padding.bottom,
                      decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [bg, bg.withOpacity(0)], stops: const [.55, 1])),
                    ),
                  ),
                ),
                Positioned(left: 12, right: 12, bottom: 86 + MediaQuery.of(context).padding.bottom, child: RestPill(timer: timer)),
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 8 + MediaQuery.of(context).padding.bottom,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 456),
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: panel,
                          borderRadius: BorderRadius.circular(30),
                          border: Border.all(color: line),
                          boxShadow: const [BoxShadow(color: Color(0x59000000), blurRadius: 28, offset: Offset(0, 10))],
                        ),
                        child: Row(children: [
                          for (int i = 0; i < _tabs.length; i++) Expanded(child: TabItem(label: _tabs[i][0], svg: _tabs[i][1], active: tab == i, onTap: () => go(i))),
                        ]),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          ]);
        },
      ),
    );
  }

  Widget _topBar(BuildContext context, UserData cur) {
    final isPro = cur.tier.toLowerCase().contains('pro');
    void note(String m) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    }

    return Container(
      padding: EdgeInsets.fromLTRB(18, MediaQuery.of(context).padding.top + 6, 18, 4),
      decoration: const BoxDecoration(color: bg, border: Border(bottom: BorderSide(color: line))),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Row(children: [
          Image.asset('assets/logo-mark.png', height: 46, errorBuilder: (_, __, ___) => const SizedBox(height: 46)),
          const SizedBox(width: 12),
          GestureDetector(
            onTap: () => note(isPro ? 'You are on Pro.' : 'Plans and upgrades are in the web app for now.'),
            child: Container(
              height: 24,
              constraints: const BoxConstraints(minWidth: 36),
              padding: const EdgeInsets.symmetric(horizontal: 7),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: isPro ? gold : panel2, borderRadius: BorderRadius.circular(12), border: Border.all(color: isPro ? gold : line)),
              child: Text('PRO', style: TextStyle(fontFamily: 'Oswald', fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: .6, color: isPro ? ink : faint)),
            ),
          ),
        ]),
        Row(children: [
          HeaderBtn(svg: svgBell, onTap: () => note('No notifications yet.')),
          const SizedBox(width: 8),
          HeaderBtn(svg: svgClock, onTap: () => showRestPicker(context, cur.restSeconds, timer)),
          const SizedBox(width: 8),
          HeaderBtn(svg: svgChat, accent: true, spark: true, onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AssistantScreen(data: cur)))),
        ]),
      ]),
    );
  }
}

class HeaderBtn extends StatelessWidget {
  const HeaderBtn({super.key, required this.svg, required this.onTap, this.accent = false, this.spark = false});
  final String svg;
  final VoidCallback onTap;
  final bool accent;
  final bool spark;
  @override
  Widget build(BuildContext context) {
    final fg = accent ? ink : dim;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(color: accent ? gold : panel2, borderRadius: BorderRadius.circular(12), border: Border.all(color: accent ? gold : line)),
        child: Stack(alignment: Alignment.center, children: [
          Svg(svg, size: 17, color: fg),
          if (spark) Positioned(top: 2, right: 2, child: Svg(svgSpark, size: 9, color: ink)),
        ]),
      ),
    );
  }
}

/// One tab button: icon pops when it becomes active, and squeezes while a finger is down (like the web app).
class TabItem extends StatefulWidget {
  const TabItem({super.key, required this.label, required this.svg, required this.active, required this.onTap});
  final String label;
  final String svg;
  final bool active;
  final VoidCallback onTap;
  @override
  State<TabItem> createState() => _TabItemState();
}

class _TabItemState extends State<TabItem> with SingleTickerProviderStateMixin {
  late final AnimationController pop = AnimationController(vsync: this, duration: const Duration(milliseconds: 450), value: 1);
  bool pressed = false;

  static final _dy = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0.0, end: -6.0), weight: 35),
    TweenSequenceItem(tween: Tween(begin: -6.0, end: 1.0), weight: 35),
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 30),
  ]);
  static final _sc = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.18), weight: 35),
    TweenSequenceItem(tween: Tween(begin: 1.18, end: 1.0), weight: 35),
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 30),
  ]);

  @override
  void didUpdateWidget(covariant TabItem old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) pop.forward(from: 0);
  }

  @override
  void dispose() {
    pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.active ? gold : faint;
    final curved = CurvedAnimation(parent: pop, curve: Curves.easeOut);
    return Listener(
      onPointerDown: (_) => setState(() => pressed = true),
      onPointerUp: (_) => setState(() => pressed = false),
      onPointerCancel: (_) => setState(() => pressed = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: pressed ? .92 : 1,
          duration: Duration(milliseconds: pressed ? 70 : 240),
          curve: pressed ? Curves.easeOut : const Cubic(.3, 1.7, .5, 1),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(2, 8, 2, 6),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              AnimatedBuilder(
                animation: curved,
                builder: (context, child) => Transform.translate(offset: Offset(0, _dy.transform(curved.value)), child: Transform.scale(scale: _sc.transform(curved.value), child: child)),
                child: Svg(widget.svg, size: 17, color: c),
              ),
              const SizedBox(height: 3),
              Text(widget.label, style: TextStyle(fontFamily: 'Oswald', fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: .55, color: c)),
            ]),
          ),
        ),
      ),
    );
  }
}

class RestPill extends StatelessWidget {
  const RestPill({super.key, required this.timer});
  final RestTimer timer;
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: timer,
      builder: (context, _) {
        if (!timer.running) return const SizedBox.shrink();
        final r = timer.remaining;
        return Container(
          padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
          decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(26), border: Border.all(color: gold.withOpacity(.6))),
          child: Row(children: [
            const Icon(Icons.timer_outlined, color: gold, size: 20),
            const SizedBox(width: 10),
            Text('${r ~/ 60}:${(r % 60).toString().padLeft(2, '0')}', style: const TextStyle(fontFamily: 'JBMono', fontWeight: FontWeight.w700, fontSize: 20, color: gold)),
            const Spacer(),
            TextButton(onPressed: () => timer.add(15), child: const Text('+15s', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700))),
            TextButton(onPressed: timer.stop, child: const Text('Skip', style: TextStyle(color: dim, fontWeight: FontWeight.w700))),
          ]),
        );
      },
    );
  }
}
