import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Dark / light palettes copied from the web app (:root and html[data-theme="light"]).
class Pal {
  static bool light = false;
  static bool xmas = false; // Christmas look (dark theme only)
}

Color get bg => Pal.light ? const Color(0xFFF3F0E8) : (Pal.xmas ? const Color(0xFF0B1411) : const Color(0xFF1F232B));
Color get panel => Pal.light ? const Color(0xFFFFFFFF) : (Pal.xmas ? const Color(0xFF12201A) : const Color(0xFF282D36));
Color get panel2 => Pal.light ? const Color(0xFFF1EDE4) : (Pal.xmas ? const Color(0xFF182A22) : const Color(0xFF303641));
Color get panel3 => Pal.light ? const Color(0xFFE9E4D9) : (Pal.xmas ? const Color(0xFF1F352B) : const Color(0xFF383F4B));
Color get line => Pal.light ? const Color(0xFFDCD6C8) : (Pal.xmas ? const Color(0x3D82CDA0) : const Color(0xFF434A57));
Color get txt => Pal.light ? const Color(0xFF1C1E23) : const Color(0xFFE9E6DF);
Color get dim => Pal.light ? const Color(0xFF5B616A) : const Color(0xFFAAB0B9);
Color get faint => Pal.light ? const Color(0xFF767B83) : const Color(0xFFA1A7B0);
Color get sceneBg => Pal.light ? const Color(0xFFF1EDE4) : const Color(0xFF171B21);
const gold = Color(0xFFF2B134);
const ok = Color(0xFF5FB86A);

/// 'dark' | 'light' | 'auto' (match the phone). Kept on this phone only, same as the web app.
class ThemeCtl {
  static final mode = ValueNotifier<String>('dark');

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final m = p.getString('theme_mode');
      if (m == 'light' || m == 'auto' || m == 'dark') mode.value = m!;
    } catch (_) {}
  }

  static Future<void> set(String m) async {
    mode.value = m;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('theme_mode', m);
    } catch (_) {}
  }

  static bool resolve(String m, Brightness platform) => m == 'light' || (m == 'auto' && platform == Brightness.light);
}
