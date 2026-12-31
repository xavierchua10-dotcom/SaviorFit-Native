import 'dart:io';

import 'package:flutter/services.dart';

/// Talks to the Android home screen widget ("Next workout"). Never throws.
class WidgetSync {
  static const _ch = MethodChannel('saviorfit/widget');
  static String _last = '';

  // part of the 'already sent' check, so the widgets get a fresh date every day
  static String _today() => DateTime.now().toString().substring(0, 10);

  static Future<void> push(String title, String sub) async {
    if (!Platform.isAndroid) return;
    final k = '$title|$sub|${_today()}';
    if (k == _last) return;
    _last = k;
    try {
      await _ch.invokeMethod('update', {'title': title, 'sub': sub});
    } catch (_) {}
  }

  static String _lastWeek = '';

  /// Workouts done this week (and the weekly goal, 0 if none) for the "This week" widget.
  static Future<void> pushWeek(int count, int goal) async {
    if (!Platform.isAndroid) return;
    final k = '$count|$goal|${_today()}';
    if (k == _lastWeek) return;
    _lastWeek = k;
    try {
      await _ch.invokeMethod('week', {'count': count, 'goal': goal});
    } catch (_) {}
  }

  /// True once after the "Tell Coach" widget opened the app.
  static Future<bool> consumeCoach() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _ch.invokeMethod<bool>('consumeCoach') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// True once after the widget's Start button opened the app.
  static Future<bool> consumeStart() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _ch.invokeMethod<bool>('consumeStart') ?? false;
    } catch (_) {
      return false;
    }
  }
}
