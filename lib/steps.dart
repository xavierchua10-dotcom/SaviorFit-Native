import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Step counting from the phone's own step sensor (the native side keeps the per-day totals).
class StepsCtl extends ChangeNotifier {
  StepsCtl._();
  static final StepsCtl I = StepsCtl._();
  static const _ch = MethodChannel('saviorfit/steps');

  bool supported = false, granted = false, enabled = false;
  bool _inited = false, _busy = false;
  int today = 0;
  int goal = 8000;
  Map<String, int> history = {};

  static String key(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> init() async {
    if (_inited || !Platform.isAndroid) return;
    _inited = true;
    try {
      final p = await SharedPreferences.getInstance();
      enabled = p.getBool('steps_on') ?? false;
      goal = p.getInt('steps_goal') ?? 8000;
      supported = await _ch.invokeMethod<bool>('supported') ?? false;
      granted = await _ch.invokeMethod<bool>('permission') ?? false;
      notifyListeners();
      if (enabled && granted) {
        await refresh();
        await _ch.invokeMethod('schedule');
      }
    } catch (_) {}
  }

  /// Asks for the "Physical activity" permission, then starts counting.
  Future<bool> turnOn() async {
    try {
      var g = granted;
      if (!g) g = await _ch.invokeMethod<bool>('request') ?? false;
      granted = g;
      if (g) {
        enabled = true;
        final p = await SharedPreferences.getInstance();
        await p.setBool('steps_on', true);
        await refresh();
        await _ch.invokeMethod('schedule');
      }
      notifyListeners();
      return g;
    } catch (_) {
      return false;
    }
  }

  Future<void> turnOff() async {
    enabled = false;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool('steps_on', false);
      await _ch.invokeMethod('cancel');
    } catch (_) {}
    notifyListeners();
  }

  Future<void> setGoal(int g) async {
    goal = g;
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt('steps_goal', g);
    } catch (_) {}
  }

  Future<void> refresh() async {
    if (!Platform.isAndroid || !enabled || !granted || _busy) return;
    _busy = true;
    try {
      final r = await _ch.invokeMethod<Map>('read');
      if (r != null) {
        today = (r['today'] as num?)?.toInt() ?? today;
        final h = <String, int>{};
        final raw = r['history'];
        if (raw is Map) {
          raw.forEach((k, v) {
            if (v is num) h['$k'] = v.toInt();
          });
        }
        history = h;
        history[key(DateTime.now())] = today;
        notifyListeners();
      }
    } catch (_) {}
    _busy = false;
  }

  /// Steps for the last [n] days, oldest first (the last one is today).
  List<({DateTime day, int steps})> lastDays(int n) {
    final t = DateTime.now();
    return [
      for (var i = n - 1; i >= 0; i--)
        (day: DateTime(t.year, t.month, t.day - i), steps: history[key(DateTime(t.year, t.month, t.day - i))] ?? 0),
    ];
  }
}
