import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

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

const svgTabLog = '<svg viewBox="0 0 24 24" fill="currentColor"><rect x="1" y="4" width="4" height="16" rx="1.3"/><rect x="19" y="4" width="4" height="16" rx="1.3"/><rect x="5" y="10.4" width="14" height="3.2" rx="1"/></svg>';
const svgTabHistory = '<svg viewBox="0 0 24 24" fill="currentColor"><rect x="3" y="5" width="18" height="3" rx="1"/><rect x="3" y="10.5" width="18" height="3" rx="1"/><rect x="3" y="16" width="12" height="3" rx="1"/></svg>';
const svgTabInsight = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 2.5l8.5 4.8v9.4L12 21.5l-8.5-4.8V7.3z"/><path d="M12 12l8.5-4.7M12 12L3.5 7.3M12 12v9.5"/></svg>';
const svgTabProgress = '<svg viewBox="0 0 24 24" fill="currentColor"><rect x="3" y="14" width="4" height="7" rx="1"/><rect x="10" y="9" width="4" height="12" rx="1"/><rect x="17" y="3" width="4" height="18" rx="1"/></svg>';
const svgTabProfile = '<svg viewBox="0 0 24 24" fill="currentColor"><circle cx="12" cy="8" r="4.2"/><path d="M4 21c0-4.4 3.6-7.5 8-7.5s8 3.1 8 7.5z"/></svg>';
const svgBell = '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M12 22c1.1 0 2-.9 2-2h-4c0 1.1.89 2 2 2zm6-6v-5c0-3.07-1.64-5.64-4.5-6.32V4c0-.83-.67-1.5-1.5-1.5s-1.5.67-1.5 1.5v.68C7.63 5.36 6 7.92 6 11v5l-2 2v1h16v-1l-2-2z"/></svg>';
const svgClock = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="13" r="8"/><polyline points="12 9 12 13 15 15"/><line x1="9" y1="2" x2="15" y2="2"/></svg>';
const svgChat = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M21 11.5a8.38 8.38 0 0 1-.9 3.8 8.5 8.5 0 0 1-7.6 4.7 8.38 8.38 0 0 1-3.8-.9L3 21l1.9-5.7a8.38 8.38 0 0 1-.9-3.8 8.5 8.5 0 0 1 4.7-7.6 8.38 8.38 0 0 1 3.8-.9h.5a8.48 8.48 0 0 1 8 8v.5z"/></svg>';
const svgSpark = '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M12 2l1.8 5.2L19 9l-5.2 1.8L12 16l-1.8-5.2L5 9l5.2-1.8z"/></svg>';
const svgCalendar = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="5" width="18" height="16" rx="3"/><path d="M3 10h18M8 3v4M16 3v4"/></svg>';
const svgCaret = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><path d="M6 9l6 6 6-6"/></svg>';

/// Section title used on every page: plain small caps (the web app dropped the gold bar and line).
class SectionTitle extends StatelessWidget {
  SectionTitle(this.text, {super.key, this.top = 22});
  final String text;
  final double top;
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(top: top, bottom: 10, left: 2),
        child: Text(text.toUpperCase(), style: TextStyle(fontFamily: 'Oswald', fontSize: 12.5, fontWeight: FontWeight.w600, letterSpacing: 1.75, color: dim, height: 1)),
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
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(22)),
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
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: txt)),
              if (sub != null) Padding(padding: EdgeInsets.only(top: 4), child: Text(sub!, style: TextStyle(fontSize: 11.5, color: faint, height: 1.4))),
              if (value != null) Padding(padding: EdgeInsets.only(top: 7), child: Text(value!, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: gold, letterSpacing: .24))),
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
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(12), border: Border.all(color: danger ? Color(0xFF4A2321) : line)),
          child: Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: danger ? Color(0xFFC1443C) : gold)),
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
      decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(999)),
      child: LayoutBuilder(builder: (context, box) {
        final fill = box.hasBoundedWidth && box.maxWidth.isFinite;
        Widget item(int i) {
          final on = i == selected;
          final t = AnimatedContainer(
            duration: Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment: Alignment.center,
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(color: on ? gold : Colors.transparent, borderRadius: BorderRadius.circular(999)),
            child: Text(options[i], maxLines: 1, style: TextStyle(fontFamily: 'JBMono', fontSize: 12, fontWeight: FontWeight.w700, color: on ? ink : faint)),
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
  static const int ms = 770; // 420 ms each, 70 ms apart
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
        final start = (index > 5 ? 5 : index) * 70;
        final t = Cubic(.15, .8, .3, 1).transform(((scope.animation.value * RiseScope.ms - start) / 420).clamp(0.0, 1.0));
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
