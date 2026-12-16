import 'dart:io';

import 'package:flutter/services.dart';

/// Talks to the Android home screen widget ("Next workout"). Never throws.
class WidgetSync {
  static const _ch = MethodChannel('saviorfit/widget');
  static String _last = '';

  static Future<void> push(String title, String sub) async {
    if (!Platform.isAndroid) return;
    final k = '$title|$sub';
    if (k == _last) return;
    _last = k;
    try {
      await _ch.invokeMethod('update', {'title': title, 'sub': sub});
    } catch (_) {}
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
