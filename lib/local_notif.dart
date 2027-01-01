import 'dart:io';

import 'package:flutter/material.dart';
import 'widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import 'push.dart';
import 'theme.dart';

/// Notifications made by the phone itself. The "rest is over" alert is scheduled with the phone's alarm
/// clock, so it works with the app closed and with no internet (the server ping is only the back-up).
class LocalNotif {
  static final FlutterLocalNotificationsPlugin _p = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static const int _restId = 7001;
  static const int _liveId = 7002;
  static bool _askedNow = false;

  static AndroidFlutterLocalNotificationsPlugin? get _a => _p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  static Future<void> init() async {
    if (_ready || !Platform.isAndroid) return;
    try {
      await _p.initialize(const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')));
      _ready = true;
      try {
        await _a?.deleteNotificationChannel('rest_over'); // the old silent one
      } catch (_) {}
    } catch (_) {}
  }

  static Future<bool> enabled() async {
    if (!_ready) return false;
    try {
      return await _a?.areNotificationsEnabled() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Shows the phone's "Allow notifications?" box if it has not been answered yet.
  static Future<bool> ask() async {
    if (!_ready) return false;
    try {
      return await _a?.requestNotificationsPermission() ?? false;
    } catch (_) {
      return false;
    }
  }

  // Android fixes sound and vibration per channel, so each choice in Settings has its own channel.
  static NotificationDetails _restDetails(bool sound, bool vibrate) => NotificationDetails(
    android: AndroidNotificationDetails(
      sound && vibrate ? 'rest_over_bell' : (sound ? 'rest_over_sound' : (vibrate ? 'rest_over_vibrate' : 'rest_over_quiet')),
      sound && vibrate ? 'Rest timer' : (sound ? 'Rest timer (sound only)' : (vibrate ? 'Rest timer (vibrate only)' : 'Rest timer (quiet)')),
      channelDescription: 'Tells you when your rest is over',
      sound: sound ? RawResourceAndroidNotificationSound('bell') : null,
      importance: Importance.high,
      priority: Priority.high,
      category: AndroidNotificationCategory.alarm,
      playSound: sound,
      enableVibration: vibrate,
      visibility: NotificationVisibility.public,
    ),
  );

  /// True if the phone will show the alert itself (then the server ping is not needed).
  static Future<bool> scheduleRest(int endsAtMs, {String? ex, int setNo = 0, bool sound = true, bool vibrate = true}) async {
    if (!await enabled()) {
      // Android 13+: the permission box may never have been answered; ask once per app start.
      if (_askedNow || !_ready) return false;
      _askedNow = true;
      if (!await ask()) return false;
    }
    final when = tz.TZDateTime.fromMillisecondsSinceEpoch(tz.UTC, endsAtMs + 600);
    if (!when.isAfter(tz.TZDateTime.now(tz.UTC))) return false;
    final body = ex == null || ex.isEmpty ? 'Time for your next set' : (setNo > 0 ? '$ex · set $setNo' : ex);
    Future<void> go(AndroidScheduleMode mode) => _p.zonedSchedule(
          _restId,
          'Rest over',
          body,
          when,
          _restDetails(sound, vibrate),
          androidScheduleMode: mode,
          uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        );
    var ok = false;
    try {
      await go(AndroidScheduleMode.exactAllowWhileIdle);
      ok = true;
    } on PlatformException {
      try {
        await go(AndroidScheduleMode.inexactAllowWhileIdle);
        ok = true;
      } catch (_) {}
    } catch (_) {}
    if (ok) await _live(endsAtMs, ex);
    return ok;
  }

  /// A quiet notification with a live countdown while you rest (lock screen and notification bar).
  static Future<void> _live(int endsAtMs, String? ex) async {
    try {
      final left = endsAtMs - DateTime.now().millisecondsSinceEpoch;
      if (left <= 0) return;
      await _p.show(
        _liveId,
        'Resting',
        ex == null || ex.isEmpty ? 'Next set when this reaches 0:00' : 'Next: $ex',
        NotificationDetails(
          android: AndroidNotificationDetails(
            'rest_live',
            'Rest countdown',
            channelDescription: 'Shows the time left while you rest',
            importance: Importance.low,
            priority: Priority.low,
            ongoing: true,
            autoCancel: false,
            onlyAlertOnce: true,
            playSound: false,
            enableVibration: false,
            showWhen: true,
            when: endsAtMs,
            usesChronometer: true,
            chronometerCountDown: true,
            timeoutAfter: left,
            visibility: NotificationVisibility.public,
          ),
        ),
      );
    } catch (_) {}
  }

  static const int _planId = 7100; // 7100..7113: the next 14 days of workout reminders

  static Future<void> cancelPlan() async {
    if (!_ready) return;
    for (var i = 0; i < 14; i++) {
      try {
        await _p.cancel(_planId + i);
      } catch (_) {}
    }
  }

  /// Puts one workout reminder on the phone for a future time.
  static Future<void> schedulePlan(int slot, DateTime at, String title, String body) async {
    if (!_ready || slot < 0 || slot >= 14) return;
    try {
      await _p.zonedSchedule(
        _planId + slot,
        title,
        body,
        tz.TZDateTime.fromMillisecondsSinceEpoch(tz.UTC, at.millisecondsSinceEpoch),
        const NotificationDetails(
          android: AndroidNotificationDetails('workout_reminder', 'Workout reminder', channelDescription: 'A nudge on the days you usually train'),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      );
    } catch (_) {}
  }

  /// Removes the waiting alert, and the one already in the shade.
  static Future<void> cancelRest() async {
    if (!_ready) return;
    try {
      await _p.cancel(_restId);
      await _p.cancel(_liveId);
    } catch (_) {}
  }
}

/// One-time "Turn on notifications?" box (same words as the web app).
Future<void> askNotificationsOnce(BuildContext context, {required String uid, required bool guest}) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('il_notif_asked_v1') ?? false) return;
    if (!Platform.isAndroid) return;
    if (await LocalNotif.enabled()) {
      await prefs.setBool('il_notif_asked_v1', true);
      return;
    }
    if (!context.mounted) return;
    await prefs.setBool('il_notif_asked_v1', true);
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: Text('Turn on notifications?', style: TextStyle(fontFamily: 'Figtree', fontSize: 20, fontWeight: FontWeight.w600)),
        content: Text('Get a ping when your rest timer ends, and a reminder on the days you usually train. You can change this any time in Settings.', style: TextStyle(color: dim, height: 1.4)),
        actions: [
          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Not now', style: TextStyle(color: dim)))),
          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Turn on', style: TextStyle(color: goldTxt, fontWeight: FontWeight.w700)))),
        ],
      ),
    );
    if (yes != true) return;
    await LocalNotif.ask();
    if (!guest) await Push.enable(uid);
  } catch (_) {}
}
