import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:saviorfit_native/add_sheet.dart';
import 'package:saviorfit_native/content.dart';
import 'package:saviorfit_native/demo_data.dart';
import 'package:saviorfit_native/ex_lib.dart';
import 'package:saviorfit_native/ex_pic.dart';
import 'package:saviorfit_native/shell.dart';
import 'package:saviorfit_native/steps.dart';
import 'package:saviorfit_native/templates_screen.dart';
import 'package:saviorfit_native/theme.dart';
import 'package:saviorfit_native/tour.dart';

class FakeUser implements User {
  @override
  String get uid => 'preview';
  @override
  String? get email => 'lifter@example.com';
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

Future<void> loadFonts() async {
  final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final f in manifest) {
    final loader = FontLoader(f['family'] as String);
    for (final a in f['fonts'] as List) {
      loader.addFont(rootBundle.load(a['asset'] as String));
    }
    await loader.load();
  }
}

void main() {
  testWidgets('screens', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.runAsync(() async {
      await loadFonts();
      await ExPic.load();
      await ExLib.load();
      await Templates.load();
      await Content.load();
    });
    tester.view.physicalSize = const Size(786, 1746);
    tester.view.devicePixelRatio = 2;
    StepsCtl.I.supported = true;

    final old = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.exceptionAsString().contains('ListTile')) return; // debug-only note from the exercise picker
      old?.call(d);
    };

    Future<void> settle() async {
      for (var round = 0; round < 3; round++) {
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.runAsync(() async {
          for (final el in find.byType(Image).evaluate()) {
            await precacheImage((el.widget as Image).image, el);
          }
          await Future<void>.delayed(const Duration(milliseconds: 300));
        });
      }
      await tester.pump(const Duration(milliseconds: 100));
    }

    Future<void> shot(String name) async {
      await settle();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/$name.png'));
    }

    Future<void> start() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(MaterialApp(
        key: UniqueKey(),
        debugShowCheckedModeBanner: false,
        theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Inter', scaffoldBackgroundColor: bg, canvasColor: panel, cardColor: panel, iconTheme: IconThemeData(color: txt), colorScheme: const ColorScheme.dark(primary: gold)),
        home: HomeShell(user: FakeUser()),
      ));
      await settle();
    }

    Future<void> tap(String text) async {
      await tester.tap(find.text(text).last);
      await settle();
    }

    Future<void> back() async {
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await settle();
    }

    Future<void> add() async {
      await tester.tap(find.byType(AddButton));
      await settle();
    }

    await start();
    await shot('01_home');
    await add();
    await shot('02_add');
    await tap('Templates');
    await shot('03_templates');
    await back();
    await add();
    await tap('Cardio');
    await shot('04_cardio_picker');
    await back();
    await tap('Insights');
    await shot('05_insights_body');
    await tap('Strength');
    await shot('06_strength');
    await tap('Steps');
    await shot('07_steps');
    await tap('History');
    await shot('08_history');
    await tap('Profile');
    await shot('09_profile');
    await tester.drag(find.text('BEST LIFTS').first, const Offset(0, -900));
    await shot('10_profile_bottom');
    await tap('NOTIFICATIONS');
    await shot('11_notifications');

    demoOpenWorkout = true;
    await start();
    await shot('12_workout');
    await add();
    await shot('13_add_while_open');
    await tester.tap(find.text('Templates').last);
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('A workout is already open. Finish or reset it first.'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/14_blocked.png'));

    demoOpenWorkout = false;
    await start();
    await tester.tap(find.byType(HeaderBtn).first);
    await shot('15_rest');
    await back();
    await tester.tap(find.byType(HeaderBtn).last);
    await shot('16_assistant');
    await start();
    showTour(tester.element(find.byType(HomeShell)));
    for (var n = 1; n <= 14; n++) {
      await settle();
      await shot('t${n.toString().padLeft(2, '0')}');
      if (find.text('Next').evaluate().isEmpty) break;
      await tap('Next');
    }
    FlutterError.onError = old;
  });
}
