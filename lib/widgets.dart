import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'ex_pic.dart';
import 'theme.dart';

/// True while a page wants the whole screen (hides the app header and bottom bar), e.g. Settings.
final ValueNotifier<bool> fullPage = ValueNotifier<bool>(false);

final goldDim = Color(0xFF7A6224);
final ink = Color(0xFF1C1500); // dark text on gold, same as the web app

/// The web app's own icons, drawn from the same SVG shapes.
class Svg extends StatelessWidget {
  Svg(this.svg, {super.key, this.size = 17, this.color});
  final String svg;
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) => SvgPicture.string(
        svg.replaceAll('currentColor', '#ffffff'),
        width: size,
        height: size,
        colorFilter: ColorFilter.mode(color ?? dim, BlendMode.srcIn),
      );
}

const svgTabLog = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3.5 9.5v5M7 6.5v11M17 6.5v11M20.5 9.5v5M7 12h10"/></svg>';
const svgTabHistory = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M5 7h14M5 12h14M5 17h8"/></svg>';
const svgTabInsight = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 2.5l8.5 4.8v9.4L12 21.5l-8.5-4.8V7.3z"/><path d="M12 12l8.5-4.7M12 12L3.5 7.3M12 12v9.5"/></svg>';
const svgTabProgress = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M6 18v-4M12 18V6M18 18v-8"/></svg>';
const svgTabProfile = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="8" r="3.8"/><path d="M4.8 19.5c.8-3.4 3.600-5 7.200-5s6.400 1.600 7.200 5"/></svg>';
const svgBell = '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M12 22c1.1 0 2-.9 2-2h-4c0 1.1.89 2 2 2zm6-6v-5c0-3.07-1.64-5.64-4.5-6.32V4c0-.83-.67-1.5-1.5-1.5s-1.5.67-1.5 1.5v.68C7.63 5.36 6 7.92 6 11v5l-2 2v1h16v-1l-2-2z"/></svg>';
const svgClock = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="13.5" r="7.5"/><path d="M12 9.5v4M9.5 2.5h5"/></svg>';
const svgChat = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M21 11.5a8.38 8.38 0 0 1-.9 3.8 8.5 8.5 0 0 1-7.6 4.7 8.38 8.38 0 0 1-3.8-.9L3 21l1.9-5.7a8.38 8.38 0 0 1-.9-3.8 8.5 8.5 0 0 1 4.7-7.6 8.38 8.38 0 0 1 3.8-.9h.5a8.48 8.48 0 0 1 8 8v.5z"/></svg>';
const svgSpark = '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M12 2l1.8 5.2L19 9l-5.2 1.8L12 16l-1.8-5.2L5 9l5.2-1.8z"/></svg>';
const svgCalendar = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="5" width="18" height="16" rx="3"/><path d="M3 10h18M8 3v4M16 3v4"/></svg>';
const svgCaret = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><path d="M6 9l6 6 6-6"/></svg>';

/// The app's button: gold for the one main action, soft for the rest.
class TileBtn extends StatelessWidget {
  const TileBtn(this.label, {super.key, required this.onTap, this.soft = false, this.card = false, this.icon, this.height = 54, this.padding = 22, this.color});
  final String label;
  final VoidCallback? onTap;
  final bool soft, card; // soft sits inside a tile, card sits on the page
  final IconData? icon;
  final double height, padding;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final quiet = soft || card;
    final fg = color ?? (quiet ? txt : inkOnGold);
    return Opacity(
      opacity: onTap == null ? .5 : 1,
      child: PressFx(child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Semantics(
          button: true,
          child: Container(
            height: height,
            padding: EdgeInsets.symmetric(horizontal: padding),
            decoration: BoxDecoration(color: card ? panel : (soft ? panel2 : gold), borderRadius: BorderRadius.circular(height / 2)),
            child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
              if (icon != null) ...[Icon(icon, size: 23, color: card ? goldTxt : fg), const SizedBox(width: 8)],
              Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1, style: TextStyle(fontSize: quiet ? 16 : 17, fontWeight: quiet ? FontWeight.w600 : FontWeight.w700, color: fg)))),
            ]),
          ),
        ),
      )),
    );
  }
}

/// A few numbers to pick from, all the same size.
class PickGrid extends StatelessWidget {
  const PickGrid({super.key, required this.items, required this.selected, required this.label, required this.onPick, this.columns = 4});
  final List<int> items;
  final int selected, columns;
  final String Function(int) label;
  final ValueChanged<int> onPick;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, b) {
        final w = (b.maxWidth - 10 * (columns - 1)) / columns;
        return Wrap(spacing: 10, runSpacing: 10, children: [
          for (final v in items)
            PressFx(child: GestureDetector(
              onTap: () => onPick(v),
              child: Container(
                width: w,
                height: 54,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: v == selected ? gold : panel2, borderRadius: BorderRadius.circular(27)),
                child: FittedBox(fit: BoxFit.scaleDown, child: Text(label(v), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: v == selected ? inkOnGold : txt))),
              ),
            )),
        ]);
      });
}

/// One line in a bottom sheet.
class SheetRow extends StatelessWidget {
  const SheetRow({super.key, required this.icon, required this.title, required this.onTap, this.sub, this.trailing, this.danger = false, this.last = false});
  final IconData icon;
  final String title;
  final String? sub;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger, last;
  @override
  Widget build(BuildContext context) {
    final red = Pal.light ? const Color(0xFFB93A30) : const Color(0xFFF0776E);
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 62),
        decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: line))),
        child: Row(children: [
          Icon(icon, size: 24, color: danger ? red : dim),
          const SizedBox(width: 14),
          Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: danger ? red : txt)),
              if (sub != null) Text(sub!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: dim)),
            ]),
          ),
          if (trailing != null) trailing!,
        ]),
      ),
    );
  }
}

/// One line in a list on a page: picture, name, a quiet line under it.
class ListRow extends StatelessWidget {
  const ListRow({super.key, this.pic, this.icon, required this.title, this.sub = '', this.onTap, this.trailing, this.last = false});
  final String? pic; // exercise picture
  final IconData? icon;
  final String title, sub;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool last;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 66),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: line))),
          child: Row(children: [
            if (pic != null && ExPic.has(pic!)) ...[ExPic(name: pic!, size: 50), const SizedBox(width: 14)],
            if (icon != null) ...[Icon(icon, size: 24, color: dim), const SizedBox(width: 14)],
            Expanded(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, height: 1.3, fontWeight: FontWeight.w600, color: txt)),
                if (sub.isNotEmpty) Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, height: 1.35, color: dim)),
              ]),
            ),
            if (trailing != null) trailing! else if (onTap != null) Icon(Icons.chevron_right_rounded, size: 24, color: dim),
          ]),
        ),
      );
}

/// An empty page that says what to do next.
class EmptyPage extends StatelessWidget {
  const EmptyPage({super.key, required this.icon, required this.title, required this.text, this.button, this.onTap, this.top = 64});
  final IconData icon;
  final String title, text;
  final String? button;
  final VoidCallback? onTap;
  final double top;
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, top, 20, 20),
        child: Column(children: [
          Container(width: 84, height: 84, decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(30)), child: Icon(icon, size: 38, color: goldTxt)),
          const SizedBox(height: 20),
          Text(title, textAlign: TextAlign.center, style: disp(27, h: 1.2)),
          const SizedBox(height: 8),
          ConstrainedBox(constraints: const BoxConstraints(maxWidth: 290), child: Text(text, textAlign: TextAlign.center, style: TextStyle(fontSize: 16, height: 1.45, color: dim))),
          if (button != null) ...[const SizedBox(height: 24), TileBtn(button!, onTap: onTap)],
        ]),
      );
}

/// Section title used on every page: plain small caps (the web app dropped the gold bar and line).
class SectionTitle extends StatelessWidget {
  SectionTitle(this.text, {super.key, this.top = 22});
  final String text;
  final double top;
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(top: top, bottom: 10, left: 4),
        child: Text(text, style: TextStyle(fontSize: 18.5, fontWeight: FontWeight.w700, color: txt, height: 1.2)),
      );
}

/// Dashed rounded border (the web app's "dashed" buttons).
class DashedBorderPainter extends CustomPainter {
  DashedBorderPainter({required this.color, this.radius = 16, this.width = 1});
  final Color color;
  final double radius;
  final double width;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    for (final m in path.computeMetrics()) {
      double d = 0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + 5), paint);
        d += 9;
      }
    }
  }

  @override
  bool shouldRepaint(covariant DashedBorderPainter old) => old.color != color || old.radius != radius || old.width != width;
}

/// A card of settings rows (web app: .settings-group).
class SettingsGroup extends StatelessWidget {
  SettingsGroup({super.key, required this.rows});
  final List<Widget> rows;
  @override
  Widget build(BuildContext context) => Container(
        margin: EdgeInsets.only(bottom: 16),
        padding: EdgeInsets.symmetric(horizontal: 18, vertical: 4),
        decoration: cardDeco(26),
        child: Column(children: [
          for (int i = 0; i < rows.length; i++) Container(decoration: BoxDecoration(border: i == 0 ? null : Border(top: BorderSide(color: line))), child: rows[i]),
        ]),
      );
}

class SettingsRow extends StatelessWidget {
  SettingsRow({super.key, required this.label, this.sub, this.value, this.trailing});
  final String label;
  final String? sub;
  final String? value;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.symmetric(vertical: 14),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: txt)),
              if (sub != null) Padding(padding: EdgeInsets.only(top: 4), child: Text(sub!, style: TextStyle(fontSize: 14, color: dim, height: 1.35))),
              if (value != null) Padding(padding: EdgeInsets.only(top: 7), child: Text(value!, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: goldTxt))),
            ]),
          ),
          if (trailing != null) ...[SizedBox(width: 12), trailing!],
        ]),
      );
}

/// Small gold-outlined action button (web app: .sr-action).
class SrAction extends StatelessWidget {
  SrAction(this.text, {super.key, required this.onTap, this.danger = false});
  final String text;
  final VoidCallback? onTap;
  final bool danger;
  @override
  Widget build(BuildContext context) => PressFx(child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 40,
          alignment: Alignment.center,
          padding: EdgeInsets.symmetric(horizontal: 15),
          decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(20)),
          child: Text(text, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: danger ? (Pal.light ? Color(0xFFB93A30) : Color(0xFFF0776E)) : txt)),
        ),
      ));
}

/// Pill switch with a gold thumb that slides (web app: .seg).
class Seg extends StatelessWidget {
  Seg({super.key, required this.options, required this.selected, required this.onChanged});
  final List<String> options;
  final int selected;
  final void Function(int) onChanged;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(3),
      decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(14)),
      child: LayoutBuilder(builder: (context, box) {
        final fill = box.hasBoundedWidth && box.maxWidth.isFinite;
        Widget item(int i) {
          final on = i == selected;
          final t = AnimatedContainer(
            duration: Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment: Alignment.center,
            height: 38,
            padding: EdgeInsets.symmetric(horizontal: 13),
            decoration: BoxDecoration(color: on ? panel : Colors.transparent, borderRadius: BorderRadius.circular(11)),
            child: FittedBox(fit: BoxFit.scaleDown, child: Text(options[i], maxLines: 1, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: on ? txt : dim))),
          );
          final g = PressFx(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => onChanged(i), child: t));
          return fill ? Expanded(child: g) : g;
        }
        return Row(mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min, children: [for (int i = 0; i < options.length; i++) item(i)]);
      }),
    );
  }
}

/// Press feedback for every tappable thing: sinks a little while pressed, then bounces back.
/// Only watches pointers (never takes the tap), so the wrapped button keeps working as before.
class PressFx extends StatefulWidget {
  PressFx({super.key, required this.child});
  final Widget child;
  @override
  State<PressFx> createState() => _PressFxState();
}

class _PressFxState extends State<PressFx> {
  bool _down = false;
  int _t0 = 0;
  Offset _p0 = Offset.zero;
  int _gen = 0;
  double _to = .94;

  void _press(PointerDownEvent e) {
    _gen++;
    _t0 = DateTime.now().millisecondsSinceEpoch;
    _p0 = e.position;
    final sz = context.size;
    _to = sz == null ? .94 : (sz.width > 260 ? .975 : (sz.width > 120 ? .955 : .93));
    if (!_down) setState(() => _down = true);
  }

  void _release() {
    if (!_down) return;
    final g = ++_gen;
    final held = DateTime.now().millisecondsSinceEpoch - _t0;
    final wait = held >= 90 ? 0 : 90 - held;
    Future.delayed(Duration(milliseconds: wait), () {
      if (mounted && g == _gen) setState(() => _down = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _press,
      onPointerMove: (e) {
        if (_down && (e.position - _p0).distance > 12) {
          _gen++;
          setState(() => _down = false);
        }
      },
      onPointerUp: (_) => _release(),
      onPointerCancel: (_) {
        _gen++;
        if (_down) setState(() => _down = false);
      },
      child: AnimatedScale(
        scale: _down ? _to : 1.0,
        duration: Duration(milliseconds: _down ? 90 : 240),
        curve: _down ? Curves.easeOut : Curves.easeOutBack,
        child: widget.child,
      ),
    );
  }
}

/// Lets the cards of a tab float up one after another when the tab opens.
class RiseScope extends InheritedWidget {
  RiseScope({super.key, required this.animation, required super.child});
  final Animation<double> animation;
  static const int ms = 485; // 260 ms each, 45 ms apart
  @override
  bool updateShouldNotify(RiseScope old) => animation != old.animation;
}

class Rise extends StatelessWidget {
  Rise(this.index, {super.key, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<RiseScope>();
    if (scope == null || MediaQuery.of(context).disableAnimations) return child;
    return AnimatedBuilder(
      animation: scope.animation,
      child: child,
      builder: (_, child) {
        final start = (index > 5 ? 5 : index) * 45;
        final t = Cubic(.15, .8, .3, 1).transform(((scope.animation.value * RiseScope.ms - start) / 260).clamp(0.0, 1.0));
        return Opacity(opacity: t.clamp(0.0, 1.0), child: Transform.translate(offset: Offset(0, 18 * (1 - t)), child: child));
      },
    );
  }
}

/// Wraps each card of a list in [Rise]; plain spacers are left as they are.
List<Widget> rising(List<Widget> children) {
  var i = 0;
  return [for (final w in children) w is SizedBox ? w : Rise(i++, child: w)];
}
