import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'assistant_screen.dart';
import 'steps.dart';
import 'history_screen.dart';
import 'insight_screen.dart';
import 'log_screen.dart';
import 'models.dart';
import 'profile_screen.dart';
import 'progress_screen.dart';
import 'extras.dart';
import 'achievements.dart';
import 'login_screen.dart';
import 'pro.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'brief.dart';
import 'season.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'local_notif.dart';
import 'push.dart';
import 'settings_extra.dart';
import 'tour.dart';
import 'rest_timer.dart';
import 'safety.dart';
import 'rest_bubble.dart';
import 'theme.dart';
import 'widgets.dart';

class HomeShell extends StatefulWidget {
  HomeShell({super.key, required this.user});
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
  late final AnimationController slide = AnimationController(vsync: this, duration: Duration(milliseconds: 280));

  // Same motion as the web app's tab switch: old page slides out (110 ms), new page slides in (170 ms).
  static final _out = Cubic(.4, 0, 1, 1);
  static final _in = Cubic(.15, .8, .3, 1);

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
    StepsCtl.I.init().then((_) { if (mounted) setState(() {}); });
    TourCtl.goTab = go;
    super.initState();
    slide.addListener(() {
      if (!swapped && slide.value * 280 >= 110) {
        swapped = true;
        setState(() => shown = tab);
      }
    });
    _firstRun();
  }

  Future<void> _firstRun() async {
    await reload();
    if (!mounted) return;
    final d0 = data;
    Brief.uid = widget.user.uid;
    if (d0 != null) {
      Brief.pro = d0.isPro;
      Push.refresh(widget.user.uid, d0.rawDoc);
    }
    await Future<void>.delayed(Duration(milliseconds: 400));
    if (!mounted) return;
    if (!mounted) return;
    final prefs = await SharedPreferences.getInstance();
    final d = data;
    if (d != null && !(prefs.getBool('wizard_done_v1') ?? false)) {
      await prefs.setBool('wizard_done_v1', true);
      if (d.rawSettings['experienceLevel'] == null && d.done.isEmpty && !d.isGuest && mounted) {
        await Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => SetupWizard(data: d, uid: widget.user.uid, onData: setData, onReload: reload)));
      }
    }
    if (!mounted) return;
    // Only brand-new accounts (no workouts yet) are offered the tour, after setup. Everyone can replay it from Settings > Help & about.
    final dn = data;
    if (dn != null && dn.done.isEmpty && !await tourSeen() && mounted) await offerTour(context);
    if (!mounted) return;
    await askNotificationsOnce(context, uid: widget.user.uid, guest: data?.isGuest ?? false);
  }

  bool _safetyChecked = false;

  Future<void> reload() async {
    if (data == null) {
      setState(() => loading = true);
      // open at once from the copy saved on this phone, then refresh from the server
      try {
        final c = await loadUserData(widget.user.uid, FirebaseAuth.instance.currentUser?.email ?? widget.user.email ?? '', cacheOnly: true);
        if (mounted && data == null) {
          setState(() {
            data = c;
            loading = false;
          });
          _syncAwake(c);
        }
      } catch (_) {}
    }
    try {
      final d = await loadUserData(widget.user.uid, FirebaseAuth.instance.currentUser?.email ?? widget.user.email ?? '');
      if (!mounted) return;
      setState(() {
        data = d;
        error = null;
        loading = false;
      });
      _syncAwake(d);
      if (!_safetyChecked) {
        _safetyChecked = true;
        Safety.maybeDaily(widget.user.uid, d.rawSettings['autoSafetyCopy'] != false);
      }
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
    try {
      WakelockPlus.disable();
    } catch (_) {}
    slide.dispose();
    timer.dispose();
    super.dispose();
  }

  void setData(UserData d) {
    setState(() => data = d);
    _syncAwake(d);
  }

  bool _awake = false;

  // screen stays on while a workout is open
  void _syncAwake(UserData d) {
    final want = d.active != null;
    if (want == _awake) return;
    _awake = want;
    try {
      want ? WakelockPlus.enable() : WakelockPlus.disable();
    } catch (_) {}
  }

  Future<void> _openPricing(UserData cur) async {
    final r = await openPricing(context, cur, widget.user.uid, setData, reload);
    if (r == 'signup' && mounted) _linkGuest();
  }

  Future<void> _linkGuest() async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => LoginScreen(linking: true)));
    if (ok == true) {
      await FirebaseAuth.instance.currentUser?.reload();
      await reload();
    }
  }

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
            return Center(child: CircularProgressIndicator(color: gold));
          }
          if (data == null) {
            return SafeArea(
              child: Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('Could not load your data.', style: TextStyle(fontWeight: FontWeight.w700)),
                    SizedBox(height: 8),
                    Text('$error', style: TextStyle(color: dim, fontSize: 12), textAlign: TextAlign.center),
                    SizedBox(height: 16),
                    PressFx(child: FilledButton(onPressed: reload, child: Text('Try again'))),
                    PressFx(child: TextButton(onPressed: () => FirebaseAuth.instance.signOut(), child: Text('Sign out'))),
                  ]),
                ),
              ),
            );
          }
          final cur = this.data!;
          timer.sound = cur.restSound;
          timer.vibrate = cur.restVibrate;
          return Column(children: [
            ValueListenableBuilder<bool>(valueListenable: fullPage, builder: (c, full, _) => full ? SizedBox(height: MediaQuery.of(c).padding.top) : _topBar(c, cur)),
            if (SeasonCtl.active && !Pal.light && tab == 0) Garland(),
            if (cur.isGuest)
              PressFx(child: GestureDetector(
                onTap: _linkGuest,
                child: Container(
                  width: double.infinity,
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  color: gold.withOpacity(.14),
                  child: Row(children: [
                    Expanded(child: Text('Guest mode. Sign up free to sync and keep your workouts.', style: TextStyle(fontSize: 12.5, color: txt, fontWeight: FontWeight.w600))),
                    Text('SIGN UP', style: TextStyle(fontFamily: 'Oswald', fontSize: 12.5, fontWeight: FontWeight.w700, letterSpacing: 1, color: gold)),
                  ]),
                ),
              )),
            if (tab == 1 || tab == 3)
              Padding(
                padding: EdgeInsets.fromLTRB(20, 14, 20, 0),
                child: Align(alignment: Alignment.centerLeft, child: Text(tab == 1 ? 'History' : 'Progress', style: TextStyle(fontFamily: 'Oswald', fontSize: 32, fontWeight: FontWeight.w600, height: 1.1))),
              ),
            Expanded(
              child: Stack(children: [
                ClipRect(
                  child: LayoutBuilder(
                    builder: (context, box) => AnimatedBuilder(
                      animation: slide,
                      builder: (context, child) => Transform.translate(offset: Offset(_dx(box.maxWidth), 0), child: child),
                      child: IndexedStack(index: shown, children: [
                        LogScreen(data: cur, uid: widget.user.uid, onData: setData, onReload: reload, timer: timer),
                        HistoryScreen(data: cur, uid: widget.user.uid, onReload: reload, onGoLog: () => go(0)),
                        InsightScreen(data: cur, uid: widget.user.uid, onData: setData),
                        ProgressScreen(data: cur, uid: widget.user.uid, onData: setData, onStart: () => go(0), onPro: () => _openPricing(cur)),
                        ProfileScreen(data: cur, uid: widget.user.uid, onData: setData, onReload: reload),
                      ]),
                    ),
                  ),
                ),
                if (SeasonCtl.active && !Pal.light) SnowOverlay(),
                Positioned.fill(child: RestBubble(timer: timer, topInset: 70 + MediaQuery.of(context).padding.top, bottomInset: 96 + MediaQuery.of(context).padding.bottom)),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: ValueListenableBuilder<bool>(
                   valueListenable: fullPage,
                   builder: (c, full, _) => full ? SizedBox.shrink() : Container(
                    color: Pal.light ? Color(0xFFF3EDDD) : panel,
                    padding: EdgeInsets.fromLTRB(6, 6, 6, 6 + MediaQuery.of(context).padding.bottom),
                    child: Center(
                      heightFactor: 1,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: 480),
                        child: Row(children: [
                          for (int i = 0; i < _tabs.length; i++) Expanded(child: TabItem(key: TourCtl.key('tab$i'), label: _tabs[i][0], svg: _tabs[i][1], active: tab == i, onTap: () => go(i))),
                        ]),
                      ),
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
    final isPro = cur.isPro;
    void note(String m) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    }

    return Container(
      padding: EdgeInsets.fromLTRB(18, MediaQuery.of(context).padding.top + 6, 18, 4),
      decoration: BoxDecoration(color: bg, border: Border(bottom: BorderSide(color: line))),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Row(children: [
          SeasonCtl.active && !Pal.light
              ? Stack(clipBehavior: Clip.none, children: [
                  Image.asset(Pal.light ? 'assets/logo-mark-light.png' : 'assets/logo-mark.png', height: 46, errorBuilder: (_, __, ___) => SizedBox(height: 46)),
                  Positioned(left: -6, top: -8, child: SantaHat()),
                ])
              : Image.asset(Pal.light ? 'assets/logo-mark-light.png' : 'assets/logo-mark.png', height: 46, errorBuilder: (_, __, ___) => SizedBox(height: 46)),
          SizedBox(width: 12),
          PressFx(child: GestureDetector(
            onTap: () => _openPricing(cur),
            child: Container(
              height: 24,
              constraints: BoxConstraints(minWidth: 36),
              padding: EdgeInsets.symmetric(horizontal: 7),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: isPro ? gold : panel2, borderRadius: BorderRadius.circular(12), border: Border.all(color: isPro ? gold : line)),
              child: Text('PRO', style: TextStyle(fontFamily: 'Oswald', fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: .6, color: isPro ? ink : faint)),
            ),
          )),
        ]),
        Row(children: [
          HeaderBtn(key: TourCtl.key('bellBtn'), svg: svgBell, onTap: () => showBell(context, cur, () => _openPricing(cur))),
          SizedBox(width: 8),
          HeaderBtn(key: TourCtl.key('restBtn'), svg: svgClock, onTap: () => showRestPicker(context, cur.restSeconds, timer)),
          SizedBox(width: 8),
          HeaderBtn(key: TourCtl.key('assistantBtn'), svg: svgChat, accent: true, spark: true, onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AssistantScreen(data: cur, uid: widget.user.uid, onData: setData, onReload: reload, onGoTab: go)))),
        ]),
      ]),
    );
  }
}

class HeaderBtn extends StatelessWidget {
  HeaderBtn({super.key, required this.svg, required this.onTap, this.accent = false, this.spark = false});
  final String svg;
  final VoidCallback onTap;
  final bool accent;
  final bool spark;
  @override
  Widget build(BuildContext context) {
    final fg = accent ? ink : dim;
    return PressFx(child: GestureDetector(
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
    ));
  }
}

/// One tab button: icon pops when it becomes active, and squeezes while a finger is down (like the web app).
class TabItem extends StatefulWidget {
  TabItem({super.key, required this.label, required this.svg, required this.active, required this.onTap});
  final String label;
  final String svg;
  final bool active;
  final VoidCallback onTap;
  @override
  State<TabItem> createState() => _TabItemState();
}

class _TabItemState extends State<TabItem> with SingleTickerProviderStateMixin {
  late final AnimationController pop = AnimationController(vsync: this, duration: Duration(milliseconds: 450), value: 1);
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
    final c = widget.active ? (Pal.light ? Color(0xFF2A2418) : txt) : faint;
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
          curve: pressed ? Curves.easeOut : Cubic(.3, 1.7, .5, 1),
          child: Padding(
            padding: EdgeInsets.fromLTRB(2, 2, 2, 2),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              AnimatedBuilder(
                animation: curved,
                builder: (context, child) => Transform.translate(offset: Offset(0, _dy.transform(curved.value)), child: Transform.scale(scale: _sc.transform(curved.value), child: child)),
                child: AnimatedContainer(
                  duration: Duration(milliseconds: 220),
                  padding: EdgeInsets.symmetric(horizontal: 18, vertical: 5),
                  decoration: BoxDecoration(color: widget.active ? (Pal.light ? Color(0xFFF2D98C) : gold.withOpacity(.28)) : Colors.transparent, borderRadius: BorderRadius.circular(16)),
                  child: Svg(widget.svg, size: 19, color: c),
                ),
              ),
              SizedBox(height: 3),
              Text(widget.label[0] + widget.label.substring(1).toLowerCase(), style: TextStyle(fontSize: 11.5, fontWeight: widget.active ? FontWeight.w700 : FontWeight.w500, color: widget.active ? txt : faint)),
            ]),
          ),
        ),
      ),
    );
  }
}

class RestPill extends StatelessWidget {
  RestPill({super.key, required this.timer});
  final RestTimer timer;
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: timer,
      builder: (context, _) {
        if (!timer.running) return SizedBox.shrink();
        final r = timer.remaining;
        return Container(
          padding: EdgeInsets.fromLTRB(16, 6, 6, 6),
          decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(26), border: Border.all(color: gold.withOpacity(.6))),
          child: Row(children: [
            PressFx(child: GestureDetector(
              onTap: () => showHourglass(context, timer),
              child: Row(children: [
                Icon(Icons.hourglass_bottom, color: gold, size: 20),
                SizedBox(width: 10),
                Text('${r ~/ 60}:${(r % 60).toString().padLeft(2, '0')}', style: TextStyle(fontFamily: 'JBMono', fontWeight: FontWeight.w700, fontSize: 20, color: gold)),
              ]),
            )),
            Spacer(),
            PressFx(child: TextButton(onPressed: () => timer.add(15), child: Text('+15s', style: TextStyle(color: txt, fontWeight: FontWeight.w700)))),
            PressFx(child: TextButton(onPressed: timer.stop, child: Text('Skip', style: TextStyle(color: dim, fontWeight: FontWeight.w700)))),
          ]),
        );
      },
    );
  }
}
