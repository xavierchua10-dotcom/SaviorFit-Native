import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:saviorfit_native/coach_ui.dart';
import 'package:saviorfit_native/content.dart';
import 'package:saviorfit_native/ex_lib.dart';
import 'package:saviorfit_native/ex_pic.dart';
import 'package:saviorfit_native/fakes.dart';
import 'package:saviorfit_native/hold_timer.dart';
import 'package:saviorfit_native/insights_tab.dart';
import 'package:saviorfit_native/log_screen.dart';
import 'package:saviorfit_native/main.dart';
import 'package:saviorfit_native/models.dart';
import 'package:saviorfit_native/season.dart';
import 'package:saviorfit_native/session_summary.dart';
import 'package:saviorfit_native/templates_screen.dart';
import 'package:saviorfit_native/theme.dart';

const dpr = 2.75;
final shotKey = GlobalKey();

class FakeGeo extends GeolocatorPlatform with MockPlatformInterfaceMixin {
  @override
  Future<bool> isLocationServiceEnabled() async => true;
  @override
  Future<LocationPermission> checkPermission() async => LocationPermission.whileInUse;
  @override
  Future<LocationPermission> requestPermission() async => LocationPermission.whileInUse;
  @override
  Future<Position?> getLastKnownPosition({bool forceLocationManager = false}) async => _p;
  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) async => _p;
  Position get _p => Position(longitude: 101.0, latitude: 3.0, timestamp: fakeNow(), accuracy: 5, altitude: 0, altitudeAccuracy: 0, heading: 0, headingAccuracy: 0, speed: 0, speedAccuracy: 0);
}

// ---------------------------------------------------------------- made-up data
int _n = 0;
String id(String p) => '$p${_n++}';
String iso(DateTime d) => d.toUtc().toIso8601String();
double r25(double v) => (v / 2.5).round() * 2.5;

Map<String, dynamic> ex(String name, String muscle, int target, List<(double, int)> sets, DateTime t0, {bool pr = false, String? xid}) => {
      'id': xid ?? id('e'),
      'name': name,
      'muscle': muscle,
      'targetSets': target,
      'sets': [
        for (var i = 0; i < sets.length; i++)
          {
            'id': id('s'),
            'weightKg': sets[i].$1,
            'reps': sets[i].$2,
            'timestamp': iso(t0.add(Duration(minutes: 3 * i))),
            if (pr && i == 0) 'isPR': true,
            if (pr && i == 0) 'prType': 'weight',
          }
      ],
    };

Map<String, dynamic> sess(String name, DateTime start, int mins, List<Map<String, dynamic>> exs) => {
      'id': id('w'),
      'name': name,
      'date': iso(start),
      'finishedAt': iso(start.add(Duration(minutes: mins))),
      'status': 'finished',
      'exercises': exs,
    };

List<Map<String, dynamic>> history() {
  final now = fakeNow();
  final monday = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
  final out = <Map<String, dynamic>>[];
  const wob = [0.0, 2.5, 2.5, 5.0, 7.5, 7.5, 10.0, 12.5, 12.5, 15.0];
  for (var w = 0; w < 10; w++) {
    final m = monday.subtract(Duration(days: 7 * (9 - w)));
    final g = wob[w];
    final up = w > 0 && wob[w] > wob[w - 1];
    DateTime at(int d, int h, int mi) => DateTime(m.year, m.month, m.day + d, h, mi);
    void add(String n, DateTime s, int mins, List<Map<String, dynamic>> e) {
      if (s.add(Duration(minutes: mins)).isBefore(DateTime(now.year, now.month, now.day))) out.add(sess(n, s, mins, e));
    }

    var t = at(0, 18, 5);
    add('Push Day', t, 58, [
      ex('Barbell Bench Press', 'Chest', 4, [(65 + g, 8), (65 + g, 8), (62.5 + g, 9), (60 + g, 10)], t.add(Duration(minutes: 3)), pr: up),
      ex('Dumbbell Incline Bench Press', 'Chest', 3, [(r25(20 + g / 2), 10), (r25(20 + g / 2), 10), (r25(20 + g / 2), 9)], t.add(Duration(minutes: 17))),
      ex('Dumbbell Lateral Raise', 'Shoulders', 4, [for (final r in [15, 14, 13, 12]) (w == 9 ? 12.0 : 10.0, r)], t.add(Duration(minutes: 29))),
      ex('Tricep Pushdown', 'Triceps', 3, [(r25(22 + g / 2), 12), (r25(22 + g / 2), 12), (r25(22 + g / 2), 11)], t.add(Duration(minutes: 44))),
    ]);
    t = at(1, 18, 20);
    add('Pull Day', t, 62, [
      ex('Lat Pulldown', 'Back', 4, [(50 + g, 10), (50 + g, 10), (50 + g, 9), (50 + g, 8)], t.add(Duration(minutes: 3)), pr: up && w.isEven),
      ex('Barbell Row', 'Back', 4, [(55 + g, 10), (55 + g, 9), (55 + g, 9), (55 + g, 8)], t.add(Duration(minutes: 17))),
      ex('Face Pull', 'Shoulders', 3, [(20, 15), (20, 15), (20, 14)], t.add(Duration(minutes: 31))),
      ex('Barbell Bicep Curl', 'Biceps', 3, [(r25(25 + g / 3), 10), (r25(25 + g / 3), 10), (r25(25 + g / 3), 8)], t.add(Duration(minutes: 42))),
      ex('Dumbbell Hammer Curl', 'Biceps', 3, [(14, 12), (14, 11), (14, 10)], t.add(Duration(minutes: 52))),
    ]);
    t = at(2, 18, 0);
    add('Leg Day', t, 66, [
      ex('Back Squat', 'Quads', 4, [(85 + g * 1.5, 8), (85 + g * 1.5, 8), (85 + g * 1.5, 7), (80 + g * 1.5, 8)].map((e) => (r25(e.$1), e.$2)).toList(), t.add(Duration(minutes: 4)), pr: up),
      ex('Barbell Romanian Deadlift', 'Hamstrings', 3, [(r25(70 + g), 10), (r25(70 + g), 10), (r25(70 + g), 9)], t.add(Duration(minutes: 20))),
      ex('Leg Press', 'Quads', 3, [(140 + g * 2, 12), (140 + g * 2, 12), (140 + g * 2, 10)], t.add(Duration(minutes: 33))),
      ex('Seated Leg Curl', 'Hamstrings', 3, [(40, 12), (40, 12), (40, 11)], t.add(Duration(minutes: 45))),
      ex('Barbell Hip Thrust', 'Glutes', 3, [(80 + g * 2, 10), (80 + g * 2, 10), (80 + g * 2, 9)], t.add(Duration(minutes: 50))),
      ex('Plank', 'Abs', 3, [(0, 45 + w * 2), (0, 42 + w), (0, 40)], t.add(Duration(minutes: 56))),
    ]);
    t = at(3, 18, 10);
    add('Upper Body', t, 55, [
      ex('Dumbbell Shoulder Press', 'Shoulders', 4, [(r25(18 + g / 2), 10), (r25(18 + g / 2), 10), (r25(18 + g / 2), 9), (r25(18 + g / 2), 8)], t.add(Duration(minutes: 3)), pr: up && w.isOdd),
      ex('Machine Chest Fly', 'Chest', 3, [(45, 12), (45, 12), (45, 11)], t.add(Duration(minutes: 17))),
      ex('Seated Cable Row', 'Back', 3, [(50 + g, 12), (50 + g, 11), (50 + g, 10)], t.add(Duration(minutes: 28))),
      ex('Tricep Rope Pushdown', 'Triceps', 3, [(20, 15), (20, 14), (20, 12)], t.add(Duration(minutes: 40))),
      {'id': id('e'), 'name': 'Treadmill', 'kind': 'cardio', 'muscle': 'Cardio', 'sets': [], 'cardio': [{'id': id('c'), 'durationSec': 1500, 'distanceKm': 3.6}]},
    ]);
  }
  return out.reversed.toList();
}

Map<String, dynamic> doc(List<Map<String, dynamic>> sessions) => {
      'email': 'sam@example.com',
      'displayName': 'Sam',
      'name': 'Sam',
      'tier': 'pro',
      'createdAt': fakeNow().subtract(Duration(days: 90)).millisecondsSinceEpoch,
      'subscription': {'plan': 'annual', 'status': 'active', 'currentPeriodEnd': fakeNow().add(Duration(days: 300)).millisecondsSinceEpoch},
      'trialStartDate': 1,
      'sessions': sessions,
      'settings': {
        'unit': 'kg',
        'goal': 'hypertrophy',
        'experienceLevel': 'intermediate',
        'trainingDaysPerWeek': 4,
        'deloadSnoozeUntil': fakeNow().add(Duration(days: 30)).millisecondsSinceEpoch,
        'aiRecap': false,
        'restTimerAutoStart': true,
        'bodyweightKg': 74,
      },
      'routines': [
        {
          'id': 'r1',
          'name': 'Push Day',
          'exercises': [
            {'name': 'Barbell Bench Press', 'muscle': 'Chest'},
            {'name': 'Dumbbell Incline Bench Press', 'muscle': 'Chest'},
            {'name': 'Dumbbell Lateral Raise', 'muscle': 'Shoulders'},
            {'name': 'Tricep Pushdown', 'muscle': 'Triceps'},
          ]
        },
      ],
    };

Map<String, dynamic> activeS(String name, List<Map<String, dynamic>> exs) => {'id': 'act', 'name': name, 'date': iso(fakeNow().subtract(Duration(minutes: 24))), 'status': 'active', 'exercises': exs};

// ---------------------------------------------------------------- helpers
bool _ready = false;
bool light = false;
Size phone = const Size(1080, 2090);
Future<void> prepare(WidgetTester t) async {
  final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  m.allMessagesHandler = (channel, handler, message) {
    if (handler != null) return handler(message);
    if (channel.startsWith('flutter/')) return null;
    if (channel.contains('pigeon')) return Future.value(const StandardMessageCodec().encodeMessage(<Object?>[null]));
    return Future.value(const StandardMethodCodec().encodeSuccessEnvelope(null));
  };
  GeolocatorPlatform.instance = FakeGeo();
  t.view.physicalSize = phone;
  ThemeCtl.mode.value = light ? 'light' : 'dark';
  t.view.devicePixelRatio = dpr;
  t.view.padding = const FakeViewPadding(top: 30 * dpr);
  t.view.viewPadding = const FakeViewPadding(top: 30 * dpr);
  await t.runAsync(() async {
    if (_ready) return;
    _ready = true;
    final man = json.decode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final f in man) {
      final l = FontLoader(f['family'] as String);
      for (final a in f['fonts'] as List) {
        l.addFont(rootBundle.load(a['asset'] as String));
      }
      await l.load();
    }
    final emo = File('/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf');
    if (emo.existsSync()) await (FontLoader('NotoColorEmoji')..addFont(Future.value(ByteData.sublistView(emo.readAsBytesSync())))).load();
    final sym = File('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf');
    if (sym.existsSync()) await (FontLoader('DejaVuSans')..addFont(Future.value(ByteData.sublistView(sym.readAsBytesSync())))).load();
    final rob = File('/tmp/Roboto-Regular.ttf');
    if (rob.existsSync()) await (FontLoader('Roboto')..addFont(Future.value(ByteData.sublistView(rob.readAsBytesSync())))).load();
    SharedPreferences.setMockInitialValues({});
    for (final f in [ExPic.load, ExLib.load, Templates.load, ThemeCtl.load, SeasonCtl.load, Content.load]) {
      try {
        await f();
      } catch (e) {
        print('load: $e');
      }
    }
  });
}

Future<void> settle(WidgetTester t, [int n = 14]) async {
  for (var i = 0; i < n; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
    await t.pump(const Duration(milliseconds: 150));
  }
}

Future<void> snap(WidgetTester t, String name) async {
  await t.runAsync(() async {
    final b = shotKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: phone.width < 1000 ? 2 : 1.6);
    final d = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory('out').createSync();
    File('out/$name.png').writeAsBytesSync(d!.buffer.asUint8List());
    print('saved $name ${img.width}x${img.height}');
  });
}

Future<void> open(WidgetTester t, {Map<String, dynamic>? active, Map<String, Object> prefs = const {}}) async {
  SharedPreferences.setMockInitialValues({'il_notif_asked_v1': true, 'mg_dot_tapped': true, 'wizard_done_v1_sam': true, ...prefs});
  fakeDb = FakeFirebaseFirestore();
  await t.runAsync(() => fakeDb.collection('users').doc('sam').set(doc([if (active != null) active, ...history()])));
  await t.pumpWidget(RepaintBoundary(key: shotKey, child: const SaviorFitApp()));
  await settle(t, 24);
}

void shot(String name, Future<void> Function(WidgetTester t) body) {
  testWidgets(name, (t) async {
    debugDisableShadows = false;
    try {
      await prepare(t);
      await body(t);
    } catch (e, st) {
      print('FAIL $name: $e\n${st.toString().split('\n').take(8).join('\n')}');
      try {
        await snap(t, '$name-fail');
      } catch (_) {}
    }
    for (var i = 0; i < 20; i++) {
      final x = t.takeException();
      if (x == null) break;
      print('note $name: ${'$x'.split('\n').take(3).join(' | ')}');
    }
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 70));
    debugDisableShadows = true;
  });
}

Future<UserData> data(WidgetTester t) async => (await t.runAsync(() => loadUserData('sam', 'sam@example.com')))!;


List<String> problems = [];
Future<List> savedSets(WidgetTester t) async {
  final d = await t.runAsync(() => fakeDb.collection('users').doc('sam').get());
  final a = (d!.data()!['sessions'] as List).firstWhere((s) => s['status'] == 'active');
  return [for (final e in a['exercises'] as List) for (final s in [...(e['sets'] as List? ?? []), ...(e['warmupSets'] as List? ?? e['warmups'] as List? ?? [])]) '${e['name']}: ${s['weightKg']} x ${s['reps']}'];
}

void main() {
  final today = fakeNow();
  Map<String, dynamic> pushNow([int n = 3]) {
    final t0 = today.subtract(const Duration(minutes: 20));
    return activeS('Push Day', [
      ex('Barbell Bench Press', 'Chest', 4, [(82.5, 8), (82.5, 8), (80.0, 9)].take(n).toList(), t0, pr: n > 0),
      ex('Dumbbell Incline Bench Press', 'Chest', 3, [], t0),
      ex('Dumbbell Lateral Raise', 'Shoulders', 4, [], t0),
      ex('Tricep Pushdown', 'Triceps', 3, [], t0),
    ]);
  }

  Future<void> tour(WidgetTester t, String pre) async {
    await open(t);
    await snap(t, '${pre}home');
    await t.tap(find.textContaining('Show next').hitTestable().first);
    await settle(t, 4);
    await snap(t, '${pre}home-2');
    await t.tap(find.textContaining('Show next').hitTestable().first);
    await settle(t, 4);
    await snap(t, '${pre}home-3');
    await t.tap(find.text('History').last);
    await settle(t, 10);
    await snap(t, '${pre}history');
    InsightsCtl.seg.value = 'Body';
    await t.tap(find.text('Insights').last);
    await settle(t, 16);
    await snap(t, '${pre}body');
    await t.timedDragFrom(Offset(t.view.physicalSize.width / t.view.devicePixelRatio * .7, t.view.physicalSize.height / t.view.devicePixelRatio * .5), const Offset(-170, 0), const Duration(milliseconds: 600));
    await settle(t, 6);
    await snap(t, '${pre}body-spun');
    InsightsCtl.seg.value = 'Strength';
    await settle(t, 12);
    await snap(t, '${pre}strength');
    await t.tap(find.text('Profile').last);
    await settle(t, 12);
    await snap(t, '${pre}profile');
    await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, -420));
    await settle(t, 6);
    await snap(t, '${pre}profile-2');
  }

  shot('dark', (t) async => tour(t, ''));

  shot('log', (t) async {
    await open(t, active: pushNow(3));
    await snap(t, 'log');
    final before = await savedSets(t);
    await t.tap(find.bySemanticsLabel('More kg').hitTestable().first);
    await settle(t, 2);
    await t.tap(find.bySemanticsLabel('Less reps').hitTestable().first);
    await settle(t, 2);
    await t.tap(find.text('Log set 4').hitTestable().first);
    await settle(t, 10);
    final after = await savedSets(t);
    print('CHECK before=$before');
    print('CHECK after=$after');
    await snap(t, 'log-rest');
    await t.tap(find.text('Barbell Bench Press').hitTestable().first);
    await settle(t, 6);
    await t.drag(find.byType(LogScreen), const Offset(0, -160));
    await settle(t, 6);
    await t.tap(find.text('Add warm-up').hitTestable().first, warnIfMissed: false);
    await settle(t, 3);
    await snap(t, 'log-warm');
    await t.tap(find.text('Log warm-up').hitTestable().first);
    await settle(t, 8);
    print('CHECK warm=${await savedSets(t)} ; back to working: ${find.text('Log set 5').evaluate().length}');
    await t.drag(find.byType(LogScreen), const Offset(0, -500));
    await settle(t, 6);
    await snap(t, 'log-down');
    await t.tap(find.text('Dumbbell Lateral Raise').hitTestable().first, warnIfMissed: false);
    await settle(t, 8);
    await snap(t, 'log-other');
  });

  shot('rest', (t) async {
    await open(t, active: pushNow(1));
    await t.tap(find.text('Log set 2').hitTestable().first);
    await settle(t, 12);
    await snap(t, 'rest');
    print('CHECK rest sets=${await savedSets(t)}');
    await t.tap(find.text('+15 s').hitTestable().first);
    await settle(t, 3);
    await snap(t, 'rest-15');
    await t.tap(find.text('Skip').hitTestable().first);
    await settle(t, 6);
    await snap(t, 'rest-skip');
  });

  shot('pages', (t) async {
    await open(t);
    await t.tap(find.text('History').last);
    await settle(t, 8);
    await t.tap(find.text('See every set').hitTestable().first);
    await settle(t, 8);
    await snap(t, 'detail');
    Navigator.of(t.element(find.text('Dumbbell Shoulder Press'.toUpperCase()).first)).pop();
    await settle(t, 6);
    await t.tap(find.byWidgetPredicate((w) => w is Container && w.constraints?.maxWidth == 50 && w.constraints?.maxHeight == 50).hitTestable().first);
    await settle(t, 6);
    await snap(t, 'calendar');
    await t.tap(find.text('Profile').last);
    await settle(t, 8);
    await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, -500));
    await settle(t, 6);
    await t.tap(find.text('Settings').hitTestable().first);
    await settle(t, 8);
    await snap(t, 'settings');
    InsightsCtl.seg.value = 'Cardio';
    final d = await data(t);
    final ctx = t.element(find.byType(LogScreen, skipOffstage: false));
    final log = t.widget<LogScreen>(find.byType(LogScreen, skipOffstage: false));
    Navigator.of(ctx).push(MaterialPageRoute<void>(builder: (_) => CoachPlanScreen(data: d, uid: 'sam', onData: log.onData, timer: log.timer)));
    await settle(t, 8);
    await snap(t, 'coach-plan');
  });

  shot('insights2', (t) async {
    await open(t);
    InsightsCtl.seg.value = 'Strength';
    await t.tap(find.text('Insights').last);
    await settle(t, 12);
    await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, -420));
    await settle(t, 6);
    await snap(t, 'strength-2');
    InsightsCtl.seg.value = 'Cardio';
    await settle(t, 10);
    await snap(t, 'cardio');
    InsightsCtl.seg.value = 'Body';
    await settle(t, 10);
    await t.tapAt(Offset(t.view.physicalSize.width / dpr * .665, 310));
    await settle(t, 6);
    await snap(t, 'body-tap');
  });

  shot('start', (t) async {
    await open(t);
    await t.tap(find.text('Start').hitTestable().first);
    await settle(t, 16);
    await snap(t, 'started');
  });

  shot('plank', (t) async {
    await open(t, active: activeS('Core', [
      ex('Plank', 'Abs', 3, [(0, 58)], today.subtract(const Duration(minutes: 4)), xid: 'pk'),
      ex('Hanging Leg Raise', 'Abs', 3, [], today),
    ]));
    await snap(t, 'plank');
    await t.tap(find.textContaining('Start set').hitTestable().first);
    await settle(t, 50);
    await snap(t, 'plank-run');
    HoldStore.exId = null;
    HoldStore.startMs = 0;
  });

  shot('sheets', (t) async {
    await open(t);
    await t.tap(find.bySemanticsLabel('Add').hitTestable().first, warnIfMissed: false);
    await settle(t, 8);
    await snap(t, 'add');
    await t.tapAt(const Offset(150, 40));
    await settle(t, 6);
    final d = await data(t);
    final ctx = t.element(find.byType(LogScreen));
    showSessionSummary(ctx, d, d.done.firstWhere((s) => s.title == 'Push Day'));
    await settle(t, 10);
    await snap(t, 'summary');
  });

  shot('calendar', (t) async {
    await open(t);
    await t.tap(find.text('History').last);
    await settle(t, 8);
    await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, -700));
    await settle(t, 6);
    await snap(t, 'history-2');
  });

  shot('gym', (t) async {
    await open(t, prefs: {
      'sf_gyms_v1_sam': jsonEncode([{'name': 'Iron Yard Gym', 'lat': 3.0, 'lng': 101.0}]),
    });
    final d = await data(t);
    final p = await SharedPreferences.getInstance();
    final ids = [for (final s in d.done.reversed) s.id];
    await t.runAsync(() => p.setString('sf_places_v1_sam', jsonEncode([{'lat': 3.0, 'lng': 101.0, 'visits': ids.length, 'session': ids.last, 'ids': ids}])));
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(t, 16);
    await snap(t, 'gym');
    await t.tap(find.text('My gyms').hitTestable().first);
    await settle(t, 8);
    await snap(t, 'gym-sheet');
  });

  shot('light', (t) async {
    light = true;
    ThemeCtl.mode.value = 'light';
    await tour(t, 'light-');
  });
  shot('light-log', (t) async {
    light = true;
    ThemeCtl.mode.value = 'light';
    await open(t, active: pushNow(3));
    await snap(t, 'light-log');
    light = false;
  });

  shot('small', (t) async {
    phone = const Size(720, 1360);
    t.view.physicalSize = phone;
    t.view.devicePixelRatio = 2;
    await tour(t, 'small-');
  });
  shot('small-log', (t) async {
    phone = const Size(720, 1360);
    t.view.physicalSize = phone;
    t.view.devicePixelRatio = 2;
    await open(t, active: pushNow(3));
    await snap(t, 'small-log');
  });
}
