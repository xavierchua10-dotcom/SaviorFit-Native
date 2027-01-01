import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Dark / light palettes copied from the web app (:root and html[data-theme="light"]).
class Pal {
  static bool light = false;
  static bool xmas = false; // Christmas look (dark theme only)
}

Color get bg => Pal.light ? const Color(0xFFFBF7EE) : (Pal.xmas ? const Color(0xFF0B1411) : const Color(0xFF1F232B));
Color get panel => Pal.light ? const Color(0xFFEFE9DA) : (Pal.xmas ? const Color(0xFF12201A) : const Color(0xFF282D36));
Color get panel2 => Pal.light ? const Color(0xFFFFFDF8) : (Pal.xmas ? const Color(0xFF182A22) : const Color(0xFF303641));
Color get panel3 => Pal.light ? const Color(0xFFE4DCC6) : (Pal.xmas ? const Color(0xFF1F352B) : const Color(0xFF383F4B));
Color get line => Pal.light ? const Color(0xFFD9D1BC) : (Pal.xmas ? const Color(0x3D82CDA0) : const Color(0xFF434A57));
Color get txt => Pal.light ? const Color(0xFF1C1E23) : const Color(0xFFE9E6DF);
Color get dim => Pal.light ? const Color(0xFF5B616A) : const Color(0xFFAAB0B9);
Color get faint => Pal.light ? const Color(0xFF767B83) : const Color(0xFFA1A7B0);
Color get sceneBg => Pal.light ? const Color(0xFFEFE9DA) : const Color(0xFF171B21);
const gold = Color(0xFFF2B134);
const ok = Color(0xFF5FB86A);

// ---------------------------------------------------------------- New look: light from above, real depth.
// Nothing here has a big blur, so it stays smooth on small phones.
const inkOnGold = Color(0xFF1C1810);

/// The page: a soft light at the top that fades down.
BoxDecoration pageDeco() => BoxDecoration(
      gradient: RadialGradient(
        center: const Alignment(0, -1),
        radius: 1.35,
        colors: Pal.light ? const [Color(0xFFFFFEFB), Color(0xFFFBF7EE), Color(0xFFF3ECDC)] : const [Color(0xFF303947), Color(0xFF1D222B), Color(0xFF15191F)],
        stops: const [0, .58, 1],
      ),
    );

List<BoxShadow> _drop(double y, double blur, double a) => [BoxShadow(color: Pal.light ? Color.fromRGBO(112, 84, 30, a * .38) : Color.fromRGBO(0, 0, 0, a), blurRadius: blur, offset: Offset(0, y))];
Color get _edge => Pal.light ? const Color(0xCCFFFFFF) : const Color(0x14FFFFFF);

/// A card that sits on the page.
BoxDecoration cardDeco([double r = 22]) => BoxDecoration(
      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: Pal.light ? const [Color(0xFFFFFDF8), Color(0xFFF4EDDD)] : const [Color(0xFF2F3743), Color(0xFF20262E)]),
      borderRadius: BorderRadius.circular(r),
      border: Border.all(color: _edge),
      boxShadow: _drop(8, 14, .34),
    );

/// A plain button you can press: lighter on top, a hard edge under it.
BoxDecoration raisedDeco([double r = 16]) => BoxDecoration(
      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: Pal.light ? const [Color(0xFFFFFFFF), Color(0xFFEFE7D4)] : const [Color(0xFF3C4552), Color(0xFF2A313B)]),
      borderRadius: BorderRadius.circular(r),
      border: Border.all(color: Pal.light ? const Color(0xFFE2D9C3) : const Color(0x1FFFFFFF)),
      boxShadow: [BoxShadow(color: Pal.light ? const Color(0xFFD2C6A8) : const Color(0xFF0E1115), offset: const Offset(0, 3)), ..._drop(7, 10, .32)],
    );

/// The one gold button on a screen.
BoxDecoration goldDeco([double r = 18]) => BoxDecoration(
      gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFD070), Color(0xFFF0A927)]),
      borderRadius: BorderRadius.circular(r),
      border: Border.all(color: const Color(0x80FFF0C4)),
      boxShadow: [const BoxShadow(color: Color(0xFF9C660A), offset: Offset(0, 3)), BoxShadow(color: const Color(0xFFF2B134).withOpacity(Pal.light ? .30 : .22), blurRadius: 14, offset: const Offset(0, 8))],
    );

/// A box sunk into the card (numbers, search, switches).
BoxDecoration wellDeco([double r = 18]) => BoxDecoration(
      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: Pal.light ? const [Color(0xFFDDD3BB), Color(0xFFEBE3D0), Color(0xFFEFE8D7)] : const [Color(0xFF0B0E12), Color(0xFF13171C), Color(0xFF181D24)], stops: const [0, .28, 1]),
      borderRadius: BorderRadius.circular(r),
      border: Border.all(color: Pal.light ? const Color(0x80FFFFFF) : const Color(0x12FFFFFF)),
    );

/// The big gold card (Home, finished workout).
BoxDecoration heroDeco([double r = 28]) => BoxDecoration(
      gradient: const RadialGradient(center: Alignment(.48, -.36), radius: 1.05, colors: [Color(0xFFFFE08F), Color(0xFFF7BC45), Color(0xFFE39F20)], stops: [0, .5, 1]),
      borderRadius: BorderRadius.circular(r),
      boxShadow: [BoxShadow(color: const Color(0xFFF2B134).withOpacity(.20), blurRadius: 18, offset: const Offset(0, 10)), ..._drop(8, 14, .38)],
    );

Gradient get barGold => const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFD170), Color(0xFFE59E1D)]);
Gradient get barGrey => LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: Pal.light ? const [Color(0xFFC9BFA6), Color(0xFFB0A586)] : const [Color(0xFF6B778A), Color(0xFF465060)]);

TextStyle disp(double size, {Color? color, FontWeight w = FontWeight.w600, double h = 1.12}) => TextStyle(fontFamily: 'Oswald', fontSize: size, fontWeight: w, height: h, color: color ?? txt);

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
