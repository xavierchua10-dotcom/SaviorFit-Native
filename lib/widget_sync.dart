import 'dart:io';

import 'package:home_widget/home_widget.dart';

/// Feeds the Android home screen widget ("Next workout") with the title and line shown on it.
class WidgetSync {
  static String _last = '';

  static Future<void> push(String title, String sub) async {
    if (!Platform.isAndroid) return;
    final k = '$title|$sub';
    if (k == _last) return;
    _last = k;
    try {
      await HomeWidget.saveWidgetData<String>('nw_title', title);
      await HomeWidget.saveWidgetData<String>('nw_sub', sub);
      await HomeWidget.updateWidget(qualifiedAndroidName: 'com.saviorfitlogger.saviorfit_native.NextWorkoutWidget');
    } catch (_) {}
  }
}
