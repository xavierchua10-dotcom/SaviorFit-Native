import 'dart:typed_data';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart' show InAppPurchasePlatform;
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:saviorfit_native/body_model.dart';
import 'package:saviorfit_native/body_stage.dart';
import 'package:saviorfit_native/body_view.dart';
import 'package:saviorfit_native/coach_ui.dart';
import 'package:saviorfit_native/content.dart';
import 'package:saviorfit_native/ex_lib.dart';
import 'package:saviorfit_native/ex_pic.dart';
import 'package:saviorfit_native/fakes.dart';
import 'package:saviorfit_native/hold_timer.dart';
import 'package:saviorfit_native/insights_tab.dart';
import 'package:saviorfit_native/log_screen.dart';
import 'package:saviorfit_native/main.dart';
import 'package:saviorfit_native/history_screen.dart';
import 'package:saviorfit_native/models.dart';
import 'package:saviorfit_native/move_body.dart';
import 'package:saviorfit_native/move_data.dart';
import 'package:saviorfit_native/pro.dart';
import 'package:saviorfit_native/pro_show.dart';
import 'package:saviorfit_native/season.dart';
import 'package:saviorfit_native/shell.dart';
import 'package:saviorfit_native/templates_screen.dart';
import 'package:saviorfit_native/theme.dart';

import 'old/body_stage.dart' as old;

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

class FakeIap extends InAppPurchasePlatform with MockPlatformInterfaceMixin {
  static String? bought;
  @override
  Stream<List<PurchaseDetails>> get purchaseStream => const Stream.empty();
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> identifiers) async => ProductDetailsResponse(notFoundIDs: [], productDetails: [
        ProductDetails(id: 'pro_monthly', title: 'Pro', description: '', price: 'RM 22.99', rawPrice: 22.99, currencyCode: 'MYR'),
        ProductDetails(id: 'pro_annual', title: 'Pro', description: '', price: 'RM 154.99', rawPrice: 154.99, currencyCode: 'MYR'),
      ]);
  @override
  Future<bool> buyNonConsumable({required PurchaseParam purchaseParam}) async {
    bought = purchaseParam.productDetails.id;
    return true;
  }

  @override
  Future<void> restorePurchases({String? applicationUserName}) async {}
}

void fakePlay() {
  InAppPurchase.instance;
  InAppPurchasePlatform.instance = FakeIap();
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

List<Map<String, dynamic>> older = []; // extra workouts from before the ten weeks
List<Map<String, dynamic>> longAgo() {
  final now = fakeNow(), out = <Map<String, dynamic>>[];
  final stop = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1 + 64));
  var i = 0;
  for (var d = DateTime(2025, 8, 4, 18, 30); d.isBefore(stop); d = DateTime(d.year, d.month, d.day + (i % 3 == 0 ? 3 : 2), 18, 30)) {
    i++;
    out.add(sess(const ['Push Day', 'Pull Day', 'Leg Day'][i % 3], d, 50, [ex(const ['Barbell Bench Press', 'Barbell Row', 'Back Squat'][i % 3], const ['Chest', 'Back', 'Quads'][i % 3], 3, [(50.0 + i % 20, 10), (50.0 + i % 20, 9), (47.5, 10)], d)]));
  }
  return out;
}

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
    if (rob.existsSync()) await (FontLoader('casual')..addFont(Future.value(ByteData.sublistView(rob.readAsBytesSync())))).load();
    if (rob.existsSync()) await (FontLoader('Roboto')..addFont(Future.value(ByteData.sublistView(rob.readAsBytesSync())))).load();
    SharedPreferences.setMockInitialValues({});
    for (final f in [MoveBook.load, ExPic.load, ExLib.load, Templates.load, ThemeCtl.load, SeasonCtl.load, Content.load]) {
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

Future<void> open(WidgetTester t, {Map<String, dynamic>? active, Map<String, Object> prefs = const {}, bool fresh = false, bool out = false, bool free = false}) async {
  fakeAuth = MockFirebaseAuth(signedIn: !out, mockUser: MockUser(uid: 'sam', email: 'sam@example.com', displayName: 'Sam'));
  SharedPreferences.setMockInitialValues({'il_notif_asked_v1': true, 'mg_dot_tapped': true, 'wizard_done_v1_sam': true, 'tour_done_v1': true, ...prefs});
  fakeDb = FakeFirebaseFirestore();
  final dd = doc([if (active != null) active, if (!fresh) ...older, if (!fresh) ...history()]);
  if (fresh) {
    dd['settings'] = {'unit': 'kg', 'aiRecap': false, 'restTimerAutoStart': true};
    dd['routines'] = [];
    dd['createdAt'] = fakeNow().millisecondsSinceEpoch;
  }
  if (fresh || free) {
    dd.remove('tier');
    dd.remove('subscription');
    dd.remove('trialStartDate');
  }
  await t.runAsync(() => fakeDb.collection('users').doc('sam').set(dd));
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

const math45 = pi / 4;
class BodyProbe {
  BodyProbe(this.t);
  final WidgetTester t;
  dynamic get v => (t.state(find.byType(BodyView)) as dynamic).debugView;
  String? get sel => v.sel as String?;
  bool get card => (v.dots as List).any((d) => d.key == v.sel && d.vis == true);
  void clear() => v
    ..sel = null
    ..spot = null;
  void turn(double a) {
    v.yaw += a;
    (t.state(find.byType(BodyView)) as dynamic).debugWake();
  }

  String top(Offset p) {
    final m = v.mesh as BodyMesh, sx = v.sx as Float32List, sy = v.sy as Float32List, order = v.order as Int32List;
    for (int i = (v.visCount as int) - 1; i >= 0; i--) {
      final f = order[i] * 3;
      Offset q(int j) => Offset(sx[m.faces[f + j]], sy[m.faces[f + j]]);
      double side(Offset a, Offset b) => (b.dx - a.dx) * (p.dy - a.dy) - (b.dy - a.dy) * (p.dx - a.dx);
      final a = side(q(0), q(1)), b = side(q(1), q(2)), c = side(q(2), q(0));
      if (a <= 0 && b <= 0 && c <= 0 || a >= 0 && b >= 0 && c >= 0) return BodyMesh.zoneNames[m.tzone[f ~/ 3]];
    }
    return '';
  }

  /// the middle of each muscle that shows well from here
  List<(String, Offset)> seen() {
    final m = v.mesh as BodyMesh, box = t.getTopLeft(find.byType(CustomPaint).hitTestable().first);
    final w = t.renderObject<RenderBox>(find.descendant(of: find.byType(BodyView), matching: find.byType(CustomPaint)).first);
    final o = w.localToGlobal(Offset.zero);
    final pts = <String, List<Offset>>{};
    final sx = v.sx as Float32List, sy = v.sy as Float32List, order = v.order as Int32List, n = v.visCount as int;
    for (int i = 0; i < n; i++) {
      final tri = order[i], z = m.tzone[tri];
      if (z == 11) continue;
      var x = 0.0, y = 0.0;
      for (int j = 0; j < 3; j++) {
        x += sx[m.faces[tri * 3 + j]] / 3;
        y += sy[m.faces[tri * 3 + j]] / 3;
      }
      (pts[BodyMesh.zoneNames[z]] ??= []).add(Offset(x, y));
    }
    assert(box.dx >= 0);
    return [
      for (final e in pts.entries)
        if (e.value.length > 350)
          for (final q in [9, 7, 5])
            if (top(e.value[e.value.length * q ~/ 10]) == e.key) (e.key, o + e.value[e.value.length * q ~/ 10]),
    ];
  }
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

  Future<void> tap(WidgetTester t, Finder f, [int n = 6]) async {
    await t.tap(f.hitTestable().first, warnIfMissed: false);
    await settle(t, n);
  }

  Future<void> tour(WidgetTester t, String pre) async {
    await open(t);
    await settle(t, 14);
    await snap(t, '${pre}home');
    for (var i = 2; i < 6; i++) {
      await tap(t, find.text('Next'), 16);
      await snap(t, '${pre}home-$i');
    }
    await tap(t, find.text('History').last, 10);
    await snap(t, '${pre}history');
    InsightsCtl.seg.value = 'Body';
    await tap(t, find.text('Insights').last, 16);
    await snap(t, '${pre}body');
    InsightsCtl.seg.value = 'Strength';
    await settle(t, 12);
    await snap(t, '${pre}strength');
    await tap(t, find.text('Profile').last, 12);
    await snap(t, '${pre}profile');
    await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, -420));
    await settle(t, 6);
    await snap(t, '${pre}profile-2');
  }

  shot('dark', (t) async => tour(t, ''));

  shot('log', (t) async {
    await open(t, active: pushNow(3));
    await snap(t, 'log');
    print('CHECK before=${await savedSets(t)}');
    await tap(t, find.text('+ Add set 4'), 4);
    await tap(t, find.bySemanticsLabel('More kg'), 2);
    await tap(t, find.bySemanticsLabel('Less reps'), 2);
    await snap(t, 'log-add');
    await t.tap(find.text('Save set 4').hitTestable().first);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
    await t.pump(const Duration(milliseconds: 120));
    await t.pump(const Duration(milliseconds: 100));
    await snap(t, 'log-flash');
    await settle(t, 10);
    print('CHECK after=${await savedSets(t)}');
    await snap(t, 'log-rest');
    await tap(t, find.text('Barbell Bench Press'), 6);
    await snap(t, 'log-back');
    await tap(t, find.text('Barbell Bench Press'), 6);
    await tap(t, find.text('+ Warm-up'), 4);
    await snap(t, 'log-warm');
    await tap(t, find.text('Save warm-up'), 8);
    print('CHECK warm=${await savedSets(t)} ; back to working: ${find.text('+ Add set 5').evaluate().length}');
    await tap(t, find.text('80 kg × 9'), 8);
    await snap(t, 'set-menu');
    await t.tapAt(const Offset(150, 40));
    await settle(t, 6);
    await tap(t, find.bySemanticsLabel('Workout tools'), 8);
    await snap(t, 'tools');
    await tap(t, find.text('Rest timer'), 8);
    await snap(t, 'rest-picker');
    await t.tapAt(const Offset(150, 40));
    await settle(t, 6);
    await tap(t, find.bySemanticsLabel('Exercise options'), 8);
    await snap(t, 'ex-menu');
    await t.tapAt(const Offset(150, 40));
    await settle(t, 6);
    await tap(t, find.text('How to'), 8);
    await snap(t, 'how');
  });

  shot('finish', (t) async {
    await open(t, active: pushNow(2));
    await tap(t, find.text('Finish'), 8);
    await snap(t, 'finish-ask');
    await tap(t, find.text('Finish').last, 20);
    await snap(t, 'finish');
    await tap(t, find.text('Barbell Bench Press'), 4);
    await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, -300));
    await settle(t, 4);
    await snap(t, 'finish-open');
    await tap(t, find.text('Done'), 24);
    await snap(t, 'rest-home');
    await tap(t, find.text('Rest day'), 12);
    await snap(t, 'rest-page');
  });

  shot('login', (t) async {
    await open(t, out: true);
    await snap(t, 'login-1');
    for (var i = 2; i < 7; i++) {
      await settle(t, 13);
      await snap(t, 'login-$i');
    }
    await tap(t, find.text('Create account'), 8);
    await snap(t, 'login-form');
    await tap(t, find.text('Have an account? Log in'), 6);
    await snap(t, 'login-in');
  });

  shot('wizard', (t) async {
    await open(t, fresh: true, prefs: {'wizard_done_v1_sam': false, 'tour_done_v1': false});
    await snap(t, 'wiz-1');
    await tap(t, find.bySemanticsLabel('More'), 2);
    await tap(t, find.text('Next'), 5);
    await tap(t, find.text('Muscle size'), 3);
    await snap(t, 'wiz-2');
    await tap(t, find.text('Next'), 5);
    await tap(t, find.text('Beginner'), 3);
    await snap(t, 'wiz-3');
    await tap(t, find.text('Next'), 5);
    await tap(t, find.text('3'), 3);
    await snap(t, 'wiz-4');
    await tap(t, find.text('Next'), 14);
    await snap(t, 'wiz-5');
    await tap(t, find.text('Load this plan'), 24);
    await snap(t, 'wiz-6');
    await tap(t, find.text('Show me'), 16);
    for (var i = 1; i < 6; i++) {
      await snap(t, 'tour-$i');
      await tap(t, find.text(i == 5 ? 'Done' : 'Next'), 16);
    }
    await snap(t, 'tour-end');
  });

  shot('fresh', (t) async {
    await open(t, fresh: true);
    await settle(t, 10);
    await snap(t, 'new-home');
    await tap(t, find.text('Ask your coach'), 10);
    await snap(t, 'new-ask');
    await tap(t, find.byType(BackButton), 8);
    await tap(t, find.text('History').last, 8);
    await snap(t, 'new-history');
    InsightsCtl.seg.value = 'Body';
    await tap(t, find.text('Insights').last, 12);
    await snap(t, 'new-body');
    for (final k in ['Strength', 'Cardio', 'Steps']) {
      InsightsCtl.seg.value = k;
      await settle(t, 6);
      await snap(t, 'new-$k');
    }
    await tap(t, find.text('Profile').last, 8);
    await snap(t, 'new-profile');
    await tap(t, find.text('Log').last, 8);
    await tap(t, find.text('Browse templates'), 10);
    await snap(t, 'templates');
    await tap(t, find.text('Push Day A'), 16);
    await snap(t, 'template');
    await tap(t, find.text('Start Push Day A'), 20);
    await snap(t, 'template-on');
    await tap(t, find.text('Finish'), 8);
    await snap(t, 'no-sets');
    await tap(t, find.text('Close it'), 20);
    await snap(t, 'closed');
    await tap(t, find.text('Build your own workout'), 10);
    await snap(t, 'name');
    await tap(t, find.text('Pick exercises'), 16);
    await snap(t, 'picker');
    await tap(t, find.text('Legs'), 6);
    await snap(t, 'picker-legs');
    await tap(t, find.text('Back Squat'), 16);
    await snap(t, 'built');
  });

  shot('pages', (t) async {
    await open(t);
    await tap(t, find.text('History').last, 8);
    await tap(t, find.text('Upper Body'), 8);
    await snap(t, 'detail');
    await tap(t, find.byTooltip('Workout options'), 8);
    await snap(t, 'detail-menu');
    await t.tapAt(const Offset(150, 40));
    await settle(t, 6);
    await tap(t, find.byType(BackButton), 8);
    await tap(t, find.byWidgetPredicate((w) => w is Container && w.constraints?.maxWidth == 50 && w.constraints?.maxHeight == 50), 6);
    await snap(t, 'calendar');
    await tap(t, find.text('Profile').last, 8);
    await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, -500));
    await settle(t, 6);
    await tap(t, find.text('Achievements'), 8);
    await snap(t, 'medals');
    await tap(t, find.byType(BackButton), 8);
    await tap(t, find.text('SaviorFit Pro'), 10);
    await snap(t, 'pro');
    Navigator.of(t.element(find.byType(LogScreen, skipOffstage: false))).popUntil((r) => r.isFirst);
    await settle(t, 6);
    await tap(t, find.bySemanticsLabel('Settings'), 8);
    await snap(t, 'settings');
    for (final k in ['Account', 'Workout', 'Feedback and alerts', 'Appearance', 'Routines and brief', 'Your data', 'Help and about']) {
      await tap(t, find.text(k), 6);
      await snap(t, 'set-$k');
      await tap(t, find.byTooltip('Back'), 6);
    }
  });

  shot('more', (t) async {
    await open(t);
    await tap(t, find.text('daily challenge'), 10);
    await snap(t, 'challenge');
    await tap(t, find.text('+ 20'), 6);
    await snap(t, 'challenge-2');
    await tap(t, find.text('Mark done'), 8);
    await snap(t, 'challenge-3');
    final cd = await t.runAsync(() => fakeDb.collection('users').doc('sam').get());
    print('CHECK challenge=${(cd!.data()!['settings'] as Map)['challenge']}');
    await t.tapAt(const Offset(150, 30));
    await settle(t, 6);
    await t.tap(find.bySemanticsLabel('Add').hitTestable().first, warnIfMissed: false);
    await settle(t, 8);
    await snap(t, 'add');
    await tap(t, find.text('My routines'), 10);
    await snap(t, 'routines');
    await tap(t, find.text('Push Day'), 14);
    await snap(t, 'routine');
    Navigator.of(t.element(find.byType(LogScreen, skipOffstage: false))).popUntil((r) => r.isFirst);
    await settle(t, 6);
    await tap(t, find.text('Ask'), 10);
    await snap(t, 'ask');
    Navigator.of(t.element(find.byType(LogScreen, skipOffstage: false))).popUntil((r) => r.isFirst);
    await settle(t, 6);
    InsightsCtl.seg.value = 'Strength';
    await tap(t, find.text('Insights').last, 12);
    await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, -420));
    await settle(t, 6);
    await snap(t, 'strength-2');
    await tap(t, find.text('Tip for next time'), 5);
    await snap(t, 'strength-tip');
    await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, 900));
    await settle(t, 4);
    await tap(t, find.text('Top set'), 4);
    await t.tapAt(const Offset(200, 470));
    await settle(t, 4);
    await snap(t, 'strength-top');
    await tap(t, find.bySemanticsLabel('Chart options'), 8);
    await snap(t, 'chart-menu');
    await tap(t, find.text('Week').last, 8);
    await tap(t, find.bySemanticsLabel('Chart options'), 8);
    await tap(t, find.text('Show as bars'), 8);
    await snap(t, 'strength-bars');
    InsightsCtl.seg.value = 'Cardio';
    await settle(t, 10);
    await snap(t, 'cardio');
    await tap(t, find.text('Pace'), 4);
    await snap(t, 'cardio-pace');
    await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, -500));
    await settle(t, 4);
    await snap(t, 'cardio-2');
    await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, 700));
    await settle(t, 4);
    await tap(t, find.textContaining('This week'), 8);
    await snap(t, 'cardio-goal');
    await tap(t, find.text('120 min'), 8);
    InsightsCtl.seg.value = 'Body';
    await settle(t, 10);
    await t.tapAt(Offset(t.view.physicalSize.width / dpr * .665, 310));
    await settle(t, 6);
    await snap(t, 'body-tap');
    final d = await data(t);
    final ctx = t.element(find.byType(LogScreen, skipOffstage: false));
    final log = t.widget<LogScreen>(find.byType(LogScreen, skipOffstage: false));
    Navigator.of(ctx).push(MaterialPageRoute<void>(builder: (_) => CoachPlanScreen(data: d, uid: 'sam', onData: log.onData, timer: log.timer)));
    await settle(t, 8);
    await snap(t, 'coach-plan');
  });

  shot('free', (t) async {
    await open(t, free: true);
    InsightsCtl.seg.value = 'Strength';
    await tap(t, find.text('Insights').last, 14);
    await snap(t, 'free-strength');
    await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, -500));
    await settle(t, 5);
    await snap(t, 'free-strength-2');
    await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, 900));
    await settle(t, 4);
    await tap(t, find.text('Top set'), 12);
    await snap(t, 'free-pro');
    await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, -600));
    await settle(t, 4);
    await snap(t, 'free-pro-2');
    Navigator.of(t.element(find.byType(LogScreen, skipOffstage: false))).popUntil((r) => r.isFirst);
    await settle(t, 6);
    InsightsCtl.seg.value = 'Cardio';
    await settle(t, 10);
    await tap(t, find.bySemanticsLabel('Chart options'), 8);
    await snap(t, 'free-cardio-menu');
  });

  shot('plank', (t) async {
    await open(t, active: activeS('Core', [
      ex('Plank', 'Abs', 3, [(0, 58)], today.subtract(const Duration(minutes: 4)), xid: 'pk'),
      {'id': 'cx', 'name': 'Treadmill', 'kind': 'cardio', 'muscle': 'Cardio', 'sets': [], 'cardio': []},
    ]));
    await snap(t, 'plank');
    await tap(t, find.text('Type the time'), 6);
    await snap(t, 'plank-type');
    await tap(t, find.text('Use the clock'), 6);
    await tap(t, find.textContaining('Start set'), 40);
    await snap(t, 'plank-run');
    HoldStore.exId = null;
    HoldStore.startMs = 0;
    await settle(t, 2);
    await t.drag(find.byType(LogScreen), const Offset(0, -500));
    await settle(t, 6);
    await snap(t, 'treadmill');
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
    await settle(t, 20);
    await snap(t, 'gym');
    await tap(t, find.text('Next'), 14);
    await snap(t, 'gym-next');
    await t.tap(find.bySemanticsLabel('Add').hitTestable().first, warnIfMissed: false);
    await settle(t, 8);
    await tap(t, find.text('My gyms'), 10);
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
  shot('light-login', (t) async {
    light = true;
    ThemeCtl.mode.value = 'light';
    await open(t, out: true);
    await snap(t, 'light-login');
    light = false;
  });

  void small(WidgetTester t) {
    phone = const Size(720, 1360);
    t.view.physicalSize = phone;
    t.view.devicePixelRatio = 2;
  }

  Future<void> proPage(WidgetTester t, String pre, {bool all = true}) async {
    await open(t);
    fakePlay();
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
    await open(t, free: true);
    await tap(t, find.text('Profile').last, 8);
    for (var i = 0; i < 4 && find.text('SaviorFit Pro').hitTestable().evaluate().isEmpty; i++) {
      await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, -450));
      await settle(t, 5);
    }
    await tap(t, find.text('SaviorFit Pro'), 20);
    await snap(t, '${pre}pro-1');
    final show = find.byType(ProShow);
    Future<void> swipe(double dx) async {
      await t.drag(show, Offset(dx, 0));
      await settle(t, 20);
    }

    String at() => [for (final n in ProShow.names) if (find.descendant(of: show, matching: find.text(n.$1)).hitTestable().evaluate().isNotEmpty) n.$1].join(',');
    final seen = <String>[];
    for (var i = 0; all && i < 170; i++) {
      await t.pump(const Duration(milliseconds: 150));
      final n = at();
      if (n.isNotEmpty && (seen.isEmpty || seen.last != n)) seen.add(n);
    }
    print('CHECK auto=$seen');
    for (var i = 2; i <= 5; i++) {
      await t.tap(find.bySemanticsLabel(ProShow.names[i - 1].$1).hitTestable().first, warnIfMissed: false);
      await settle(t, 22);
      if (i == 5 || all) await snap(t, '${pre}pro-$i');
    }
    if (!all) return;
    await swipe(-220);
    print('CHECK swipe left from last=${at()}');
    await swipe(220);
    print('CHECK swipe right=${at()}');
    await t.drag(show, const Offset(0, -300));
    await settle(t, 4);
    await snap(t, '${pre}pro-down');
    await tap(t, find.text('Monthly'), 4);
    await tap(t, find.text('subscribe now'), 3);
    print('CHECK bought=${FakeIap.bought}');
    await settle(t, 2);
    await t.pump(const Duration(seconds: 21));
    await tap(t, find.text('Start 30-day free trial'), 4);
    await snap(t, '${pre}pro-confirm');
    await tap(t, find.text('Yes, start'), 10);
    await t.drag(show, const Offset(0, 500));
    await settle(t, 24);
    await snap(t, '${pre}pro-have');
    final u = await t.runAsync(() => fakeDb.collection('users').doc('sam').get());
    final dev = await t.runAsync(() => loadUserData('sam', 'xavierchua10@gmail.com'));
    Navigator.of(t.element(show)).push(MaterialPageRoute<void>(builder: (_) => PricingScreen(data: dev!, uid: 'sam', onData: (_) {}, onReload: () async {})));
    await settle(t, 16);
    await snap(t, '${pre}pro-dev');
    print('CHECK trial=${((u!.data()!['trialEndDate'] as int) - (u.data()!['trialStartDate'] as int)) / 86400000} days');
  }

  Future<void> weeks(WidgetTester t, String pre) async {
    await tap(t, find.text('History').last, 10);
    await snap(t, '${pre}weeks-closed');
    int rows() => find.byType(SessionRow).evaluate().length;
    final r0 = rows();
    final head = find.text('Last week');
    for (var i = 0; i < 6 && (head.hitTestable().evaluate().isEmpty || t.getCenter(head).dy > 420); i++) {
      await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, -140));
      await settle(t, 4);
    }
    final y0 = t.getTopLeft(head).dy;
    await t.tap(head);
    await t.pump();
    await t.pump(const Duration(milliseconds: 130));
    await snap(t, '${pre}weeks-slide');
    await settle(t, 6);
    await snap(t, '${pre}weeks-open');
    final r1 = rows();
    print('CHECK weeks header stays put=${(t.getTopLeft(head).dy - y0).abs() < 1}');
    await t.tap(head);
    await settle(t, 6);
    final r2 = rows();
    print('CHECK weeks rows closed $r0, open $r1, closed again $r2');
    // quick double tap: must end closed, not stuck half open
    await t.tap(head);
    await t.pump(const Duration(milliseconds: 90));
    await t.tap(head);
    await settle(t, 6);
    print('CHECK weeks after quick double tap ${rows()}');
    await t.tap(head);
    await settle(t, 6);
    final inside = find.descendant(of: find.ancestor(of: head, matching: find.byType(AnimatedBuilder)).first, matching: find.byType(SessionRow));
    final name = t.widget<SessionRow>(inside.first).s.id;
    await t.tap(inside.first);
    await settle(t, 10);
    print('CHECK weeks opened the right workout=${t.widget<SessionDetail>(find.byType(SessionDetail)).s.id == name}');
    Navigator.of(t.element(find.byType(SessionDetail))).pop();
    await settle(t, 8);
    print('CHECK weeks still open after back ${rows()}');
  }

  Future<void> years(WidgetTester t, String pre) async {
    older = longAgo();
    await open(t);
    if (pre == 'light-') {
      ThemeCtl.set('light');
      await settle(t, 4);
    }
    await tap(t, find.text('History').last, 10);
    List<String> card(String k) => [for (final e in find.descendant(of: find.byKey(ValueKey(k)), matching: find.byType(Text)).evaluate().take(3)) (e.widget as Text).data ?? ''];
    Future<void> to(Finder f, [double y = 300]) async {
      for (var i = 0; i < 40 && (f.evaluate().isEmpty || t.getTopLeft(f).dy > y); i++) {
        await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, -130));
        await settle(t, 2);
      }
      await settle(t, 4);
    }

    // what the saved data says
    final raw = await t.runAsync(() => fakeDb.collection('users').doc('sam').get());
    final n = <String, int>{}, kg = <String, double>{};
    for (final s in raw!.data()!['sessions'] as List) {
      if (s['status'] == 'active') continue;
      final w = DateTime.parse(s['finishedAt'] as String).toLocal();
      var v = 0.0;
      for (final e in s['exercises'] as List) {
        for (final x in (e['sets'] ?? []) as List) {
          v += (x['weightKg'] as num) * (x['reps'] as num);
        }
      }
      for (final k in ['y${w.year}', 'y${w.year}-${w.month}']) {
        n[k] = (n[k] ?? 0) + 1;
        kg[k] = (kg[k] ?? 0) + v;
      }
    }
    String want(String k) => '${n[k]} workout${n[k] == 1 ? '' : 's'}|${kg[k]!.round()}';
    String got(String k) => '${card(k)[1]}|${card(k)[2].replaceAll(',', '').replaceAll(' kg', '')}';
    await to(find.text('By year'), 420);
    await snap(t, '${pre}years-closed');
    print('CHECK years weeks listed=${find.textContaining(' to ').evaluate().length} year 2027 hidden=${find.byKey(const ValueKey('y2027')).evaluate().isEmpty}');
    for (final y in ['y2026', 'y2025']) {
      await to(find.byKey(ValueKey(y)), 500);
      print('CHECK years $y want ${want(y)} got ${got(y)} ${want(y) == got(y) ? 'OK' : 'WRONG'}');
    }
    await t.tap(find.text('2026').hitTestable().first);
    await t.pump();
    await t.pump(const Duration(milliseconds: 90));
    await snap(t, '${pre}years-slide');
    await settle(t, 5);
    await snap(t, '${pre}years-open');
    var bad = 0, seen = 0;
    for (var m = 12; m >= 1; m--) {
      if (!n.containsKey('y2026-$m')) continue;
      await to(find.byKey(ValueKey('y2026-$m')), 560);
      seen++;
      if (want('y2026-$m') != got('y2026-$m')) bad++;
    }
    print('CHECK years months of 2026 checked $seen, wrong $bad');
    await t.tap(find.byKey(const ValueKey('y2026-1')), warnIfMissed: false);
    await settle(t, 5);
    final rows = find.descendant(of: find.byKey(const ValueKey('y2026-1')), matching: find.byType(SessionRow));
    print('CHECK years january rows ${rows.evaluate().length} of ${n['y2026-1']}');
    await snap(t, '${pre}years-month');
    await to(rows.at(1), 500);
    final id0 = t.widget<SessionRow>(rows.at(1)).s.id;
    await t.tap(rows.at(1));
    await settle(t, 10);
    print('CHECK years right workout=${t.widget<SessionDetail>(find.byType(SessionDetail)).s.id == id0}');
    Navigator.of(t.element(find.byType(SessionDetail))).pop();
    await settle(t, 8);
    // calendar
    await t.fling(find.byType(Scrollable).hitTestable().first, const Offset(0, 3000), 9000);
    await settle(t, 20);
    await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, 6000));
    await settle(t, 12);
    final box = t.getCenter(find.byType(TextField).hitTestable().first), w = t.view.physicalSize.width / t.view.devicePixelRatio;
    final list = find.byType(ListView).hitTestable().first;
    final btn = Offset(t.getTopRight(list).dx - 41, box.dy);
    await t.tapAt(btn);
    await t.pump();
    await t.pump(const Duration(milliseconds: 90));
    await snap(t, '${pre}cal-slide');
    await settle(t, 5);
    await snap(t, '${pre}cal-open');
    print('CHECK cal open=${find.byType(GridView).evaluate().isNotEmpty} width $w');
    await t.tap(find.descendant(of: find.byType(GridView), matching: find.text('5')).first, warnIfMissed: false);
    await settle(t, 4);
    await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, -260));
    await settle(t, 4);
    await snap(t, '${pre}cal-day');
    await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, 900));
    await settle(t, 6);
    await t.tapAt(btn);
    await settle(t, 3);
    print('CHECK cal closed=${find.byType(GridView).evaluate().isEmpty}');
    await t.enterText(find.byType(TextField).hitTestable().first, 'row');
    await settle(t, 8);
    await to(find.text('2026'), 400);
    print('CHECK search shows weeks, no year cards=${find.text('By year').evaluate().isEmpty}');
    older = [];
  }

  shot('years', (t) async => years(t, ''));
  shot('light-years', (t) async {
    await years(t, 'light-');
    ThemeCtl.set('dark');
  });
  shot('small-years', (t) async {
    small(t);
    await years(t, 'small-');
  });
  shot('weeks', (t) async {
    await open(t);
    await weeks(t, '');
    await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, 2500));
    await settle(t, 6);
    await t.enterText(find.byType(TextField).hitTestable().first, 'squat');
    await settle(t, 8);
    await snap(t, 'weeks-search');
    await t.enterText(find.byType(TextField).hitTestable().first, '');
    await settle(t, 8);
    await t.fling(find.byType(Scrollable).hitTestable().first, const Offset(0, -900), 2500);
    await settle(t, 14);
    await snap(t, 'weeks-bottom');
  });
  shot('light-weeks', (t) async {
    await open(t);
    ThemeCtl.set('light');
    await settle(t, 4);
    await weeks(t, 'light-');
    ThemeCtl.set('dark');
  });
  shot('small-weeks', (t) async {
    small(t);
    await open(t);
    await weeks(t, 'small-');
  });
  shot('keys', (t) async {
    // the old box: a border that only exists while typing. This must fail, or the test is worth nothing.
    final f = FocusNode();
    await t.pumpWidget(MaterialApp(home: Scaffold(body: ListenableBuilder(listenable: f, builder: (_, c) => Container(height: 46, color: Colors.black, foregroundDecoration: f.hasFocus ? BoxDecoration(border: Border.all()) : null, child: c), child: TextField(focusNode: f)))));
    await t.tap(find.byType(TextField));
    await settle(t, 4);
    print('CHECK old box, one tap: keyboard ${t.testTextInput.isVisible}');
    await t.pumpWidget(const SizedBox());
    t.testTextInput.hide();
    await open(t, active: pushNow(0));
    if (find.byType(EditableText).evaluate().length < 2) await tap(t, find.text('+ Add set 1'), 5);
    final boxes = find.byType(EditableText);
    print('CHECK boxes ${boxes.evaluate().length}');
    for (final (i, v) in [(0, '77.5'), (1, '6')]) {
      FocusManager.instance.primaryFocus?.unfocus();
      await settle(t, 3);
      final before = t.testTextInput.isVisible;
      await t.tap(boxes.at(i), warnIfMissed: false);
      await settle(t, 4);
      print('CHECK new box $i, one tap: keyboard $before -> ${t.testTextInput.isVisible}');
      t.testTextInput.enterText(v);
      await settle(t, 2);
    }
    await snap(t, 'keys');
    await tap(t, find.text('Save set 1'), 10);
    print('CHECK keys saved=${await savedSets(t)}');
    await t.tap(boxes.at(0), warnIfMissed: false);
    await settle(t, 4);
    print('CHECK after saving, one tap: keyboard ${t.testTextInput.isVisible}');
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(t, 4);
    await tap(t, find.text('Finish'), 6);
    await tap(t, find.text('Finish').last, 20);
    final d = await t.runAsync(() => fakeDb.collection('users').doc('sam').get());
    final ss = (d!.data()!['sessions'] as List).where((s) => s['status'] != 'active').toList()..sort((a, b) => '${b['endedAt'] ?? b['startedAt'] ?? b['date']}'.compareTo('${a['endedAt'] ?? a['startedAt'] ?? a['date']}'));
    final m = ss.firstWhere((s) => '${s['name']}' == 'Push Day' && (s['exercises'] as List).length == 1, orElse: () => null);
    print('CHECK finished=${m == null ? 'NOT FOUND' : [for (final e in m['exercises'] as List) '${e['name']} ${[for (final x in e['sets'] as List) '${x['weightKg']}x${x['reps']}']}']}');
    await snap(t, 'keys-done');
  });
  // ---- 5 saved routines on the free plan
  Future<int> nRt(WidgetTester t) async => ((await t.runAsync(() => fakeDb.collection('users').doc('sam').get()))!.data()!['routines'] as List).length;
  Future<void> openRt(WidgetTester t, int n, {bool free = true, bool trial = false, Map<String, dynamic>? active}) async {
    await t.pumpWidget(const SizedBox());
    await open(t, free: free, active: active);
    await t.runAsync(() => fakeDb.collection('users').doc('sam').update({
          'routines': [for (var i = 1; i <= n; i++) {'id': 'q$i', 'name': 'Plan $i', 'exercises': [{'name': 'Barbell Bench Press', 'muscle': 'Chest'}, {'name': 'Back Squat', 'muscle': 'Quads'}]}],
          if (trial) 'trialStartDate': fakeNow().subtract(const Duration(days: 2)).millisecondsSinceEpoch,
          if (trial) 'trialEndDate': fakeNow().add(const Duration(days: 20)).millisecondsSinceEpoch,
        }));
    await t.runAsync(() => (t.state(find.byType(HomeShell)) as dynamic).reload() as Future<void>);
    await settle(t, 8);
  }

  Future<void> saveFromLog(WidgetTester t) async {
    await t.scrollUntilVisible(find.text('Save as routine'), 250, scrollable: find.byType(Scrollable).hitTestable().first, maxScrolls: 30);
    await settle(t, 3);
    await tap(t, find.text('Save as routine'), 6);
  }

  Future<void> saveFromHistory(WidgetTester t) async {
    if (find.byTooltip('Workout options').hitTestable().evaluate().isEmpty) {
      await tap(t, find.text('History').last, 8);
      await tap(t, find.text('Leg Day'), 10);
    }
    await tap(t, find.byTooltip('Workout options'), 6);
    await tap(t, find.text('Save as routine'), 6);
  }

  Future<String> what(WidgetTester t) async => find.textContaining('saved routines').evaluate().isNotEmpty ? 'STOPPED "${(find.textContaining('saved routines').evaluate().first.widget as Text).data}"' : find.text('Routine name').evaluate().isNotEmpty || find.byType(AlertDialog).evaluate().isNotEmpty ? 'name box' : 'nothing';

  Future<void> limit(WidgetTester t, String pre) async {
    await openRt(t, 5, active: pushNow(1));
    await saveFromLog(t);
    print('CHECK $pre 5 saved, 6th from workout: ${await what(t)}');
    await snap(t, '${pre}limit');
    await tap(t, find.text('Delete an old one'), 10);
    await snap(t, '${pre}limit-list');
  }

  shot('limit', (t) async {
    await openRt(t, 4, active: pushNow(1));
    await saveFromLog(t);
    print('CHECK 4 saved, 5th from workout: ${await what(t)}');
    await tap(t, find.text('Save').last, 10);
    print('CHECK now saved ${await nRt(t)}');
    await settle(t, 20);
    await saveFromLog(t);
    print('CHECK straight after, 6th: ${await what(t)}, saved ${await nRt(t)}');
    await t.tapAt(const Offset(150, 40));
    await settle(t, 6);
    await limit(t, '');
    await tap(t, find.text('Plan 2'), 10);
    print('CHECK workout open: start button ${find.textContaining('Start Plan').evaluate().length}');
    await tap(t, find.byType(BackButton), 8);
    await tap(t, find.byTooltip('Delete routine'), 6);
    await tap(t, find.text('Delete').last, 10);
    print('CHECK deleted one: ${await nRt(t)}, line ${find.text('4 of 5 free routines').evaluate().length}');
    await tap(t, find.byType(BackButton), 8);
    await saveFromLog(t);
    print('CHECK then: ${await what(t)}');
    await tap(t, find.text('Save').last, 10);
    print('CHECK saved ${await nRt(t)}; workout still there ${await savedSets(t)}');
  });
  shot('limit-hist', (t) async {
    await openRt(t, 4);
    await saveFromHistory(t);
    print('CHECK history 4 saved, 5th: ${await what(t)}');
    await tap(t, find.text('Save').last, 12);
    print('CHECK history now ${await nRt(t)}');
    await saveFromHistory(t);
    print('CHECK history straight after, 6th: ${await what(t)}, saved ${await nRt(t)}');
    await tap(t, find.text('Delete an old one'), 10);
    await tap(t, find.byTooltip('Delete routine'), 6);
    await tap(t, find.text('Delete').last, 12);
    print('CHECK history deleted one: ${await nRt(t)}');
    await tap(t, find.byType(BackButton), 8);
    await saveFromHistory(t);
    print('CHECK history then: ${await what(t)}');
    await tap(t, find.text('Save').last, 12);
    await saveFromHistory(t);
    await tap(t, find.text('Get unlimited routines'), 12);
    print('CHECK history Pro page: ${find.byType(PricingScreen).evaluate().length}');
    await snap(t, 'limit-pro');
  });
  shot('limit-many', (t) async {
    await openRt(t, 8, active: pushNow(1));
    await saveFromLog(t);
    print('CHECK 8 saved: ${await what(t)}, kept ${await nRt(t)}');
    await snap(t, 'limit-8');
    await tap(t, find.text('Get unlimited routines'), 12);
    print('CHECK Pro page: ${find.byType(PricingScreen).evaluate().length}');
    await openRt(t, 8);
    await t.tap(find.bySemanticsLabel('Add').hitTestable().first, warnIfMissed: false);
    await settle(t, 8);
    await tap(t, find.text('My routines'), 10);
    await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, -900));
    await settle(t, 6);
    print('CHECK list line: ${find.text('8 saved, free plan has 5').evaluate().length}');
    await snap(t, 'limit-8-list');
    await tap(t, find.text('Plan 8'), 10);
    await tap(t, find.text('Start Plan 8'), 14);
    final d = (await t.runAsync(() => fakeDb.collection('users').doc('sam').get()))!.data()!;
    print('CHECK 8th started: ${[for (final s in (d['sessions'] as List).where((s) => s['status'] == 'active')) '${s['name']} ${(s['exercises'] as List).length}']}');
  });
  shot('limit-pro-user', (t) async {
    for (final (who, trial) in [('paid', false), ('trial', true)]) {
      await openRt(t, 8, free: trial, trial: trial, active: pushNow(1));
      await saveFromLog(t);
      print('CHECK $who with 8: ${await what(t)}');
      await tap(t, find.text('Save').last, 12);
      print('CHECK $who saved ${await nRt(t)}');
      await openRt(t, 8, free: trial, trial: trial);
      await t.tap(find.bySemanticsLabel('Add').hitTestable().first, warnIfMissed: false);
      await settle(t, 8);
      await tap(t, find.text('My routines'), 10);
      await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, -900));
      await settle(t, 6);
      print('CHECK $who sees the limit line: ${find.text('Get unlimited').evaluate().length}');
    }
  });
  shot('light-limit', (t) async {
    await open(t);
    ThemeCtl.set('light');
    await limit(t, 'light-');
    ThemeCtl.set('dark');
  });
  shot('small-limit', (t) async {
    small(t);
    await limit(t, 'small-');
  });
  // ---- the cleaner 3D body
  shot('mesh', (t) async {
    final m = (await t.runAsync(BodyMesh.load))!;
    final n = <String, int>{};
    for (final z in m.tzone) {
      n[BodyMesh.zoneNames[z]] = (n[BodyMesh.zoneNames[z]] ?? 0) + 1;
    }
    print('CHECK body ${m.nV} points, ${m.nF} triangles, $n');
    await t.pumpWidget(MaterialApp(home: Row(children: [Expanded(child: BodyStage(id: 1, look: BodyLook({'Chest', 'Quads'}))), Expanded(child: old.BodyStage(id: 1, look: old.BodyLook({'Chest', 'Quads'})))])));
    await settle(t, 20);
    CustomPainter of(Type w) => (t.widget(find.descendant(of: find.byType(w), matching: find.byType(CustomPaint)).first) as CustomPaint).painter!;
    final a = of(BodyStage), b = of(old.BodyStage);
    for (var round = 0; round < 4; round++) {
      final ms = <double>[];
      for (final p in [b, a]) {
        final w = Stopwatch()..start();
        for (var i = 0; i < 60; i++) {
          final r = ui.PictureRecorder();
          p.paint(Canvas(r), const Size(390, 600));
          r.endRecording().dispose();
        }
        ms.add(w.elapsedMicroseconds / 60000);
      }
      if (round > 0) print('CHECK draw time old ${ms[0].toStringAsFixed(2)} ms, new ${ms[1].toStringAsFixed(2)} ms');
    }
  });
  Future<void> bodyTour(WidgetTester t, String pre) async {
    InsightsCtl.seg.value = 'Body';
    await open(t);
    await tap(t, find.text('Insights').last, 16);
    final stage = find.byType(BodyView).first;
    final box = t.getRect(stage);
    await snap(t, '${pre}mesh-front');
    for (final name in ['side', 'back']) {
      await t.timedDragFrom(Offset(box.left + box.width * .7, box.center.dy), const Offset(-130, 0), const Duration(milliseconds: 500));
      await settle(t, 14);
      await snap(t, '${pre}mesh-$name');
    }
    await t.tapAt(Offset(box.left + box.width * .67, box.top + box.height * .42));
    await settle(t, 8);
    await snap(t, '${pre}mesh-tap');
    // every muscle that can be seen shows its card when it is tapped, from all sides
    if (pre.isEmpty) {
      var ok = 0;
      final bad = <String>[];
      final c = BodyProbe(t);
      c.clear();
      c.turn(0);
      await settle(t, 14);
      for (var turn = 0; turn < 8; turn++) {
        print('turn $turn: ok $ok, missing ${bad.length}');
        for (final (name, at) in c.seen()) {
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 390)));
          await t.tapAt(at);
          await t.pump(const Duration(milliseconds: 50));
          await t.pump(const Duration(milliseconds: 50));
          if (c.sel == name && c.card) {
            ok++;
          } else {
            bad.add('$turn $name got ${c.sel} card ${c.card}');
          }
          c.clear();
        }
        c.turn(math45);
        await settle(t, 3);
      }
      print('CHECK cards shown $ok, missing ${bad.length}: $bad');
    }
  }

  shot('mesh-dark', (t) async => bodyTour(t, ''));
  shot('mesh-light', (t) async {
    await open(t);
    ThemeCtl.set('light');
    await bodyTour(t, 'light-');
    ThemeCtl.set('dark');
  });
  // ---- the body that does the exercise
  Future<void> howTo(WidgetTester t, String pre) async {
    await open(t, active: pushNow(1));
    await tap(t, find.text('How to'), 24);
    final st = t.state<MoveBodyState>(find.byType(MoveBody));
    print('CHECK $pre ready ${st.cam.ready}, moments ${st.cam.shapes.whereType<MoveShape>().length}, draw ${st.cam.cost.toStringAsFixed(2)} ms');
    await snap(t, '${pre}move-how');
    final y0 = st.cam.yaw, t0 = st.cam.t;
    await t.timedDrag(find.byType(MoveBody), const Offset(120, 0), const Duration(milliseconds: 400));
    await settle(t, 6);
    print('CHECK $pre spins ${(st.cam.yaw - y0).toStringAsFixed(2)}, moves ${t0.toStringAsFixed(2)} to ${st.cam.t.toStringAsFixed(2)}');
    await snap(t, '${pre}move-how2');
    await t.tapAt(const Offset(150, 40));
    await settle(t, 8);
    print('CHECK $pre closed ${find.byType(MoveBody).evaluate().isEmpty}');
  }

  shot('moves', (t) async {
    await howTo(t, '');
    // all of them: the picture is there, and the body has no broken points
    final r = await t.runAsync(() async {
      final book = await MoveBook.load();
      await MoveMesh.load();
      final b = MoveBender(MoveMesh.bytes!), bad = <String>[];
      var pics = 0, lib = 0;
      for (final e in ExPic.map.entries) {
        try {
          if ((await rootBundle.load('assets/exercise-3d/${e.value}')).lengthInBytes > 400) pics++;
        } catch (_) {
          bad.add('no picture ${e.key}');
        }
        final c = book.clip(e.key);
        if (c == null) {
          bad.add('no move ${e.key}');
          continue;
        }
        for (final i in {0, c.frames ~/ 2, c.frames - 1}) {
          final s = b.bend(Float32List.sublistView(c.bones, i * 154, (i + 1) * 154), c.hands[i * 2], c.hands[i * 2 + 1]);
          if (s.pos.any((v) => !v.isFinite || v.abs() > 2)) bad.add('broken ${e.key} at $i');
        }
      }
      for (final e in ExLib.all) {
        if (MoveBody.has(e.name)) lib++;
      }
      return 'pictures $pics, library with a move $lib of ${ExLib.all.length}, problems ${bad.length}: ${bad.take(5)}';
    });
    print('CHECK all moves: $r');
  });
  shot('moves-grid', (t) async {
    await open(t);
    Future<void> page(String file, List<(String, double)> l) async {
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(RepaintBoundary(key: shotKey, child: MaterialApp(debugShowCheckedModeBanner: false, home: Scaffold(backgroundColor: panel, body: GridView.count(crossAxisCount: 2, physics: const NeverScrollableScrollPhysics(), childAspectRatio: .92, children: [for (final e in l) MoveBody(key: ValueKey(e.$1), name: e.$1, height: 200)])))));
      await settle(t, 30);
      for (final e in l) {
        t.state<MoveBodyState>(find.byKey(ValueKey(e.$1))).freeze(e.$2);
      }
      await t.pump();
      await snap(t, file);
    }

    await page('grid1', const [('Tuck Front Lever', 0), ('Dumbbell Hammer Curl', .5), ('Side Plank', 0), ('Cable Crunch', 0), ('Leg Press', 1), ('Kettlebell Swing', .4), ('Push-ups', 1), ('Lat Pulldown', .3)]);
    await page('grid2', const [('Clamshell', 0), ('Lying Leg Raise', 0), ('Toes-to-Bar', .5), ('Barbell Row', 0), ('Smith Machine Squat', 1), ('Battle Ropes', .5), ('Stability Ball Leg Curl', .5), ('Dumbbell Goblet Squat', 1)]);
  });
  shot('light-moves', (t) async {
    light = true;
    ThemeCtl.mode.value = 'light';
    await howTo(t, 'light-');
    light = false;
  });
  shot('small-moves', (t) async {
    small(t);
    await howTo(t, 'small-');
  });
  shot('empty-finish', (t) async {
    await open(t, active: pushNow(0));
    await tap(t, find.text('Finish'), 6);
    await snap(t, 'empty-finish');
    await tap(t, find.text('Close it'), 12);
    final d = await t.runAsync(() => fakeDb.collection('users').doc('sam').get());
    print('CHECK closed: sets kept in history ${(d!.data()!['sessions'] as List).where((s) => s['status'] != 'active').length}, open exercises ${[for (final s in (d.data()!['sessions'] as List).where((s) => s['status'] == 'active')) (s['exercises'] as List).length]}');
  });
  shot('propage', (t) async => proPage(t, ''));
  shot('light-propage', (t) async {
    await open(t);
    ThemeCtl.set('light');
    await proPage(t, 'light-', all: false);
    ThemeCtl.set('dark');
  });
  shot('small-propage', (t) async {
    small(t);
    await proPage(t, 'small-', all: false);
  });

  shot('small', (t) async {
    small(t);
    await tour(t, 'small-');
  });
  shot('small-log', (t) async {
    small(t);
    await open(t, active: pushNow(2));
    await snap(t, 'small-log');
    await tap(t, find.text('+ Add set 3'), 5);
    await snap(t, 'small-add');
    await tap(t, find.text('Save set 3'), 14);
    await snap(t, 'small-rest');
  });
  shot('small-ins', (t) async {
    small(t);
    await open(t);
    InsightsCtl.seg.value = 'Cardio';
    await tap(t, find.text('Insights').last, 14);
    await snap(t, 'small-cardio');
    await tap(t, find.text('Profile').last, 10);
    await t.drag(find.byType(Scrollable).hitTestable().first, const Offset(0, -900));
    await settle(t, 6);
    await snap(t, 'small-profile-3');
  });
  shot('small-new', (t) async {
    small(t);
    await open(t, fresh: true);
    await settle(t, 10);
    await snap(t, 'small-new');
  });
  shot('small-login', (t) async {
    small(t);
    await open(t, out: true);
    await snap(t, 'small-login');
  });
}
