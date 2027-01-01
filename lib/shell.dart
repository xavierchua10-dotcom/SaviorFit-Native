import 'reminder.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'assistant_screen.dart';
import 'coach.dart';
import 'tell_bar.dart';
import 'steps.dart';
import 'history_screen.dart';
import 'add_sheet.dart';
import 'insights_tab.dart';
import 'profile_hero.dart';
import 'log_screen.dart';
import 'models.dart';
import 'profile_screen.dart';
import 'achievements.dart';
import 'login_screen.dart';
import 'pro.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'brief.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'local_notif.dart';
import 'guest_carry.dart';
import 'hold_timer.dart';
import 'push.dart';
import 'repo.dart';
import 'settings_extra.dart';
import 'tour.dart';
import 'rest_clock.dart';
import 'rest_timer.dart';
import 'safety.dart';
import 'theme.dart';
import 'widget_sync.dart';
import 'widgets.dart';

class HomeShell extends StatefulWidget {
  HomeShell({super.key, required this.user});
  final User user;
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with TickerProviderStateMixin, WidgetsBindingObserver {
  UserData? data;
  Object? error;
  bool loading = true;
  int tab = 0; // highlighted tab (changes at once, like the web app)
  int shown = 0; // page on screen (changes half way through the slide)
  int dir = 1;
  bool swapped = true;
  late final AnimationController slide = AnimationController(vsync: this, duration: Duration(milliseconds: 280));

  // Same motion as the web app's tab switch: old page slides out (110 ms), new page slides in (170 ms).
  late final AnimationController rise = AnimationController(vsync: this, duration: Duration(milliseconds: RiseScope.ms), value: 1);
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
  final logKey = GlobalKey<LogScreenState>();

  /// The assistant still talks about five pages; Insight and Progress now share the Insights tab.
  void _goFromAssistant(int page) {
    if (page == 2) InsightsCtl.seg.value = 'Body';
    if (page == 3) InsightsCtl.seg.value = 'Strength';
    go(const [0, 1, 2, 2, 3][page.clamp(0, 4).toInt()]);
  }

  /// Opens the Tell Coach page. [mic] starts listening straight away.
  /// The slim chat bar shows during a workout, but hides while the keyboard is open (so it never covers what you type).
  bool _showPill(UserData cur) => tab == 0 && cur.active != null && cur.active!.exercises.isNotEmpty && View.of(context).viewInsets.bottom == 0;

  /// Resting during a workout on the Log tab: the rest bar sits on the tab bar (the clock on top is for the other tabs).
  bool _restHere(UserData cur) => _showPill(cur) && timer.running;

  bool _coachOpen = false;
  Future<void> _openCoach(UserData cur, {bool mic = false}) async {
    final latest = data ?? cur;
    _coachOpen = true;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => AssistantScreen(data: latest, uid: widget.user.uid, onData: setData, onReload: reload, onGoTab: _goFromAssistant, startMic: mic)));
    _coachOpen = false;
  }

  /// Taps on the home screen widgets. Read here because the Log home page is not on screen during a workout.
  Future<void> _widgetTaps() async {
    final cur = data;
    if (cur == null) return;
    // Start, while a workout is already open: just show that workout, and do not keep the tap for later.
    if ((cur.active?.exercises.isNotEmpty ?? false) && await WidgetSync.consumeStart() && mounted) go(0);
    if (!await WidgetSync.consumeCoach() || !mounted || _coachOpen) return;
    _openCoach(cur, mic: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _widgetTaps();
    Repo(widget.user.uid).sendWaiting();
    _tidy();
  }

  DateTime? _tidied;

  /// Once a day is enough: moves very old workouts to the archive when the history gets too big for one document.
  void _tidy() {
    final t = _tidied;
    if (data == null || (t != null && DateTime.now().difference(t) < Duration(hours: 20))) return;
    _tidied = DateTime.now();
    unawaited(Repo(widget.user.uid).tidy());
  }

  Timer? _sender; // sends workouts saved with no internet, as soon as there is a connection again

  /// Text in the slim bar during a workout: the coach's next move when a plan is running, else the hint.
  ({String text, bool hot}) _pillText(UserData cur) {
    const hint = 'Tell me a set, or ask me\u2026';
    final s = cur.active;
    if (s == null || coachExercises(s).isEmpty) return (text: hint, hot: false);
    final c = coachCurrent(s);
    if (c == null) return (text: 'Coach: all moves done. Finish when ready.', hot: true);
    final m = c.coach!;
    final sets = (m['sets'] is num) ? (m['sets'] as num).toInt() : 3;
    final reps = (m['reps'] is num) ? (m['reps'] as num).toInt() : 0;
    final kg = (m['kg'] is num) ? (m['kg'] as num).toDouble() : 0.0;
    final hold = m['hold'] == true;
    final bits = <String>[if (reps > 0) '$sets \u00d7 $reps${hold ? 's' : ''}', if (kg > 0) '${cur.w(kg)} ${cur.unit}'];
    return (text: 'Next: ${c.name}${bits.isEmpty ? '' : ' \u00b7 ${bits.join(', ')}'}', hot: true);
  }

  void _openAdd(UserData cur) {
    void onLog(void Function(LogScreenState log) act) {
      go(0);
      final log = logKey.currentState;
      if (log != null) act(log);
    }

    showAddSheet(
      context,
      data: cur,
      onBuild: () => onLog((l) => l.menuBuild()),
      onRoutine: (r) => onLog((l) => l.menuStartRoutine(r)),
      onRoutines: () => onLog((l) => l.menuRoutines()),
      onTemplates: () => onLog((l) => l.menuTemplates()),
      onCardio: () => onLog((l) => l.menuCardio()),
    );
  }

  @override
  void initState() {
    StepsCtl.I.init().then((_) { if (mounted) setState(() {}); });
    TourCtl.goTab = go;
    super.initState();
    Brief.use(widget.user.uid);
    WidgetsBinding.instance.addObserver(this);
    Repo(widget.user.uid).sendWaiting();
    _sender = Timer.periodic(Duration(seconds: 30), (_) => Repo(widget.user.uid).sendWaiting());
    slide.addListener(() {
      if (!swapped && slide.value * 280 >= 110) {
        swapped = true;
        setState(() => shown = tab);
        rise.forward(from: 0);
      }
    });
    _firstRun();
  }

  Future<void> _firstRun() async {
    if (widget.user.isAnonymous) await ensureUserDoc(widget.user);
    await reload();
    if (!mounted) return;
    _widgetTaps();
    final d0 = data;
    if (d0 != null) {
      Push.refresh(widget.user.uid, d0.rawDoc);
      if (!widget.user.isAnonymous && '${d0.rawDoc['email'] ?? ''}'.isEmpty) unawaited(ensureUserDoc(widget.user));
      unawaited(PlayBilling.watch(askPlay: !d0.paidActive && !d0.isDev, onPro: () async {
        if (mounted) await reload();
      }));
    }
    _tidy();
    await GuestCarry.ready();
    await Future<void>.delayed(Duration(milliseconds: 400));
    if (!mounted) return;
    if (data != null && !widget.user.isAnonymous) await GuestCarry.offer(context, widget.user.uid, strength: data!.goal == 'strength', reload: reload);
    if (!mounted) return;
    await _offerWizard();
    if (!mounted) return;
    // Only brand-new accounts (no workouts yet) are offered the tour, after setup. Everyone can replay it from Settings > Help & about.
    final dn = data;
    if (dn != null && dn.done.isEmpty && !await tourSeen() && mounted) await offerTour(context);
    if (!mounted) return;
    await askNotificationsOnce(context, uid: widget.user.uid, guest: data?.isGuest ?? false);
    final dr = data;
    if (dr != null) Reminder.sync(dr, force: true);
  }

  /// The setup wizard, once per account (a guest gets it after signing up).
  Future<void> _offerWizard() async {
    final d = data;
    if (d == null || d.isGuest || d.rawSettings['experienceLevel'] != null || d.done.isNotEmpty) return;
    final key = 'wizard_done_v1_${widget.user.uid}';
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(key) ?? false) return;
    await prefs.setBool(key, true);
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => SetupWizard(data: d, uid: widget.user.uid, onData: setData, onReload: reload)));
  }

  bool _safetyChecked = false;
  bool _markedActive = false;

  /// Same two fields the web app writes, so the "Still here?" nudge never goes to someone who uses this app.
  Future<void> _markActive() async {
    if (_markedActive) return;
    _markedActive = true;
    try {
      await FirebaseFirestore.instance.collection('users').doc(widget.user.uid).update({'lastActiveAt': DateTime.now().millisecondsSinceEpoch, 'inactivityPushSentAt': null});
    } catch (_) {
      _markedActive = false;
    }
  }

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
          Brief.pro = c.isPro;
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
      Brief.pro = d.isPro;
      _syncAwake(d);
      Reminder.sync(d);
      _markActive();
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
    WidgetsBinding.instance.removeObserver(this);
    _sender?.cancel();
    try {
      WakelockPlus.disable();
    } catch (_) {}
    slide.dispose();
    rise.dispose();
    timer.dispose();
    super.dispose();
  }

  void setData(UserData d) {
    setState(() => data = d);
    Brief.pro = d.isPro;
    _syncAwake(d);
    Reminder.sync(d);
  }

  bool _awake = false;

  // screen stays on while a workout is open (an empty one does not count)
  void _syncAwake(UserData d) {
    final want = d.active?.exercises.isNotEmpty ?? false;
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
    if (ok == true && mounted) {
      await FirebaseAuth.instance.currentUser?.reload();
      await reload();
      if (mounted) await _offerWizard();
    }
  }

  static const _tabs = [
    ['LOG', svgTabLog],
    ['HISTORY', svgTabHistory],
    ['INSIGHTS', svgTabProgress],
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
                    PressFx(child: TextButton(onPressed: () => confirmLogOut(context), child: Text('Sign out'))),
                  ]),
                ),
              ),
            );
          }
          final cur = this.data!;
          timer.sound = cur.restSound;
          timer.vibrate = cur.restVibrate;
          HoldStore.sound = cur.restSound;
          HoldStore.vibrate = cur.restVibrate;
          timer.alerts = cur.rawDoc['fcmTokenUpdatedAt'] != 0; // 0 = switched off on purpose in Settings
          return DecoratedBox(decoration: pageDeco(), child: Column(children: [
            ValueListenableBuilder<bool>(valueListenable: fullPage, builder: (c, full, _) => full ? SizedBox(height: MediaQuery.of(c).padding.top) : _topBar(c, cur)),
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
            Expanded(
              child: Stack(children: [
                ClipRect(
                  child: LayoutBuilder(
                    builder: (context, box) => AnimatedBuilder(
                      animation: slide,
                      builder: (context, child) => Transform.translate(offset: Offset(_dx(box.maxWidth), 0), child: child),
                      child: RiseScope(animation: rise, child: IndexedStack(index: shown, children: [
                        LogScreen(key: logKey, data: cur, uid: widget.user.uid, onData: setData, onReload: reload, timer: timer, onTell: (mic) => _openCoach(cur, mic: mic)),
                        HistoryScreen(data: cur, uid: widget.user.uid, onReload: reload, onGoLog: () => go(0)),
                        InsightsTab(data: cur, uid: widget.user.uid, onData: setData, onStart: () => go(0), onPro: () => _openPricing(cur)),
                        ProfileScreen(data: cur, uid: widget.user.uid, onData: setData, onReload: reload, onPro: () => _openPricing(cur), onBell: () => showBell(context, data ?? cur, () => _openPricing(data ?? cur))),
                      ])),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: ValueListenableBuilder<bool>(
                   valueListenable: fullPage,
                   builder: (c, full, _) => full ? SizedBox.shrink() : AnimatedBuilder(
                    animation: timer,
                    builder: (context, _) => Column(mainAxisSize: MainAxisSize.min, children: [
                    if (_showPill(cur) && !_restHere(cur))
                      Padding(
                        padding: EdgeInsets.fromLTRB(14, 0, 14, 10),
                        child: Center(
                          heightFactor: 1,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: 480),
                            child: KeyedSubtree(key: TourCtl.key('tellPill'), child: TellBar(slim: true, hot: _pillText(cur).hot, text: _pillText(cur).text, onTap: () => _openCoach(cur), onMic: () => _openCoach(cur, mic: true))),
                          ),
                        ),
                      ),
                    if (_restHere(cur)) RestDock(timer: timer, next: _pillText(cur).hot ? _pillText(cur).text : null, onTell: () => _openCoach(cur), onMic: () => _openCoach(cur, mic: true)),
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: Pal.light ? [Color(0xFFFFFDF8), Color(0xFFF1E9D7)] : [Color(0xFF2B323D), Color(0xFF1B2027)]),
                        border: Border(top: BorderSide(color: Pal.light ? Color(0xFFE2D9C3) : Color(0x17FFFFFF))),
                        boxShadow: [BoxShadow(color: Colors.black.withOpacity(Pal.light ? .06 : .30), blurRadius: 14, offset: Offset(0, -5))],
                      ),
                      padding: EdgeInsets.fromLTRB(6, 6, 6, 6 + MediaQuery.of(context).padding.bottom),
                      child: Center(
                        heightFactor: 1,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: 480),
                          child: Row(children: [
                            for (int i = 0; i < _tabs.length; i++) ...[
                              if (i == 2) Expanded(child: Center(child: AddButton(key: TourCtl.key('addBtn'), onTap: () => _openAdd(cur)))),
                              Expanded(child: TabItem(key: TourCtl.key('tab$i'), label: _tabs[i][0], svg: _tabs[i][1], active: tab == i, onTap: () => go(i))),
                            ],
                          ]),
                        ),
                      ),
                    ),
                   ]),
                  ),
                  ),
                ),
              ]),
            ),
          ]));
        },
      ),
    );
  }

  /// Logo (or the page title) on the left, week streak on the right. Everything else moved into the + button and Profile.
  Widget _topBar(BuildContext context, UserData cur) {
    final title = const [null, 'History', 'Insights', 'Profile'][tab];
    return Container(
      padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 8, 12, 4),
      child: SizedBox(
        height: 48,
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          title == null
              ? Image.asset(Pal.light ? 'assets/logo-mark-light.png' : 'assets/logo-mark.png', height: 46, errorBuilder: (_, __, ___) => SizedBox(height: 46))
              : Text(title, style: disp(32)),
          AnimatedBuilder(
            animation: timer,
            builder: (context, _) => Row(children: [
              StreakPill(weeks: profileStats(cur).streak, onTap: () => go(3), compact: timer.running || timer.justDone),
              SizedBox(width: 4),
              if (_restHere(cur))
                HeaderBtn(key: TourCtl.key('restBtn'), svg: svgClock, onTap: () => showRestPicker(context, cur.restSeconds, timer))
              else
              RestClock(
                timer: timer,
                idle: HeaderBtn(key: TourCtl.key('restBtn'), svg: svgClock, onTap: () => showRestPicker(context, cur.restSeconds, timer)),
              ),
            ]),
          ),
        ]),
      ),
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
        width: 44,
        height: 44,
        color: Colors.transparent,
        child: Stack(alignment: Alignment.center, children: [
          Svg(svg, size: 23, color: fg),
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
    final c = widget.active ? (Pal.light ? Color(0xFF9A6700) : gold) : dim;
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
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 4),
                  child: Svg(widget.svg, size: 23, color: c),
                ),
              ),
              SizedBox(height: 3),
              Text(widget.label[0] + widget.label.substring(1).toLowerCase(), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: c)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Rest time during a workout, sitting right on the tab bar: time, what is next, +15 s, skip and the mic.
class RestDock extends StatelessWidget {
  RestDock({super.key, required this.timer, required this.onTell, required this.onMic, this.next});
  final RestTimer timer;
  final String? next;
  final VoidCallback onTell, onMic;
  @override
  Widget build(BuildContext context) {
    final r = timer.remaining;
    final frac = timer.total == 0 ? 0.0 : (r / timer.total).clamp(0.0, 1.0);
    Widget btn(String t, VoidCallback f) => PressFx(child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: f,
          child: Container(height: 48, padding: EdgeInsets.symmetric(horizontal: 11), alignment: Alignment.center, child: Text(t, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: txt))),
        ));
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: Pal.light ? [Color(0xFFFFFFFF), Color(0xFFF4EBD6)] : [Color(0xFF3C4552), Color(0xFF2D343F)]),
        boxShadow: [
          BoxShadow(color: Pal.light ? Color(0xFFF4EBD6) : Color(0xFF2D343F), offset: Offset(0, 1.5)), // no hairline gap above the tabs
          BoxShadow(color: Colors.black.withOpacity(Pal.light ? .08 : .34), blurRadius: 14, offset: Offset(0, -6)),
        ],
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        FractionallySizedBox(widthFactor: frac, child: Container(height: 4, color: gold)),
        Padding(
          padding: EdgeInsets.fromLTRB(20, 2, 10, 4),
          child: Row(children: [
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => showRestPopover(context, timer),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                    Text('Rest', style: TextStyle(fontSize: 14.5, color: dim)),
                    SizedBox(width: 10),
                    Text(fmtMMSS(r), style: disp(next == null ? 29 : 25, h: 1.25).copyWith(fontFeatures: [FontFeature.tabularFigures()])),
                  ]),
                  if (next != null)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onTell,
                      child: Padding(padding: EdgeInsets.only(bottom: 4), child: Text(next!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: dim))),
                    ),
                ]),
              ),
            ),
            btn('+15 s', () => timer.add(15)),
            btn('Skip', timer.stop),
            PressFx(child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onMic,
              child: SizedBox(width: 44, height: 48, child: Icon(Icons.mic_none_rounded, size: 24, color: Pal.light ? Color(0xFF9A6700) : gold, semanticLabel: 'Tell me a set')),
            )),
          ]),
        ),
      ]),
    );
  }
}
