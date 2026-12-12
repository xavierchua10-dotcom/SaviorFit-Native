import 'dart:convert';

import 'package:flutter/services.dart';

/// Text data copied from the web app (tips, tour, FAQ, how-to steps, badge icons, games).
class Content {
  static Map<String, dynamic> raw = {};
  static Future<void> load() async {
    raw = jsonDecode(await rootBundle.loadString('assets/content.json')) as Map<String, dynamic>;
  }

  static List<Map<String, dynamic>> list(String k) => [for (final e in (raw[k] as List? ?? const [])) if (e is Map) Map<String, dynamic>.from(e)];
  static Map<String, dynamic> map(String k) => Map<String, dynamic>.from((raw[k] as Map?) ?? const {});
}
