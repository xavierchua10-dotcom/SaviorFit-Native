import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Dark / light palettes copied from the web app (:root and html[data-theme="light"]).
class Pal {
  static bool light = false;
  static bool xmas = false; // Christmas look (dark theme only)
}

Color get bg => Pal.light ? const Color(0xFFF3F2EF) : const Color(0xFF101114);
Color get panel => Pal.light ? const Color(0xFFFFFFFF) : const Color(0xFF1B1D22); // a tile on the page, a sheet
Color get panel2 => Pal.light ? const Color(0xFFE8E6E0) : const Color(0xFF282B32); // a button or box inside a tile
Color get panel3 => Pal.light ? const Color(0xFFDAD7CF) : const Color(0xFF363A43);
Color get line => Pal.light ? const Color(0xFFDCDAD3) : const Color(0xFF2C2F37);
Color get txt => Pal.light ? const Color(0xFF17181B) : const Color(0xFFF5F5F6);
Color get dim => Pal.light ? const Color(0xFF5D626B) : const Color(0xFFA6ABB5);
Color get faint => dim;
Color get sceneBg => bg;
const gold = Color(0xFFFFBF3F);
Color get goldTxt => Pal.light ? const Color(0xFF8F5F00) : gold; // gold words and icons, readable in light mode too
const ok = Color(0xFF2F8F57); // a filled tick
Color get okTxt => Pal.light ? const Color(0xFF237A43) : const Color(0xFF5FC47C);
const good = Color(0xFF3DC273);
const blue = Color(0xFF57C7E0);

/// Blue for words and numbers: darker on the light theme so it stays easy to read.
Color get blueTxt => Pal.light ? const Color(0xFF1B7F98) : blue;

// ---------------------------------------------------------------- Tiles: flat rounded blocks, one gold button, big plain words.
const inkOnGold = Color(0xFF1A1405);

BoxDecoration pageDeco() => BoxDecoration(color: bg);

/// A tile on the page.
BoxDecoration cardDeco([double r = 26]) => BoxDecoration(color: panel, borderRadius: BorderRadius.circular(r >= 18 ? 26 : r));

/// A quiet button or box inside a tile or a sheet.
BoxDecoration raisedDeco([double r = 20]) => BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(r));

/// The one gold button on a screen.
BoxDecoration goldDeco([double r = 27]) => BoxDecoration(color: gold, borderRadius: BorderRadius.circular(r < 24 ? 30 : r));

/// A box you type or look something up in.
BoxDecoration wellDeco([double r = 18]) => BoxDecoration(color: panel, borderRadius: BorderRadius.circular(r));

/// The big tile (Home, finished workout).
BoxDecoration heroDeco([double r = 26]) => BoxDecoration(color: panel, borderRadius: BorderRadius.circular(r));

Gradient get barGold => const LinearGradient(colors: [gold, gold]);
Gradient get barGrey => LinearGradient(colors: [panel2, panel2]);

TextStyle disp(double size, {Color? color, FontWeight w = FontWeight.w700, double h = 1.12}) => TextStyle(fontFamily: 'Figtree', fontSize: size * .9, fontWeight: w, height: h, letterSpacing: -.2, color: color ?? txt);

/// Names saved in capitals ("PUSH DAY") are shown in normal letters ("Push day").
String calm(String s) {
  final t = s.trim();
  if (t.length < 4 || t != t.toUpperCase() || t == t.toLowerCase()) return s;
  return t[0] + t.substring(1).toLowerCase();
}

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
