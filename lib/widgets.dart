import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'theme.dart';

const faint = Color(0xFFA1A7B0);
const goldDim = Color(0xFF7A6224);
const ink = Color(0xFF1C1500); // dark text on gold, same as the web app

/// The web app's own icons, drawn from the same SVG shapes.
class Svg extends StatelessWidget {
  const Svg(this.svg, {super.key, this.size = 17, this.color = dim});
  final String svg;
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => SvgPicture.string(
        svg.replaceAll('currentColor', '#ffffff'),
        width: size,
        height: size,
        colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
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

/// Section title used on every page: gold bar on the left, gold line fading out to the right.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.top = 20});
  final String text;
  final double top;
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(top: top, bottom: 10),
        child: IntrinsicHeight(
          child: Row(children: [
            Container(width: 3, decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(2))),
            const SizedBox(width: 7),
            Text(text.toUpperCase(), style: const TextStyle(fontFamily: 'Oswald', fontSize: 12.5, fontWeight: FontWeight.w600, letterSpacing: 2.0, color: Color(0xFFAAB0B8), height: 1)),
            const SizedBox(width: 10),
            Expanded(child: Container(height: 1, decoration: BoxDecoration(gradient: LinearGradient(colors: [gold.withOpacity(.35), gold.withOpacity(0)])))),
          ]),
        ),
      );
}

/// Dashed rounded border (the web app's "dashed" buttons).
class DashedBorderPainter extends CustomPainter {
  DashedBorderPainter({required this.color, this.radius = 16});
  final Color color;
  final double radius;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final m in path.computeMetrics()) {
      double d = 0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + 5), paint);
        d += 9;
      }
    }
  }

  @override
  bool shouldRepaint(covariant DashedBorderPainter old) => old.color != color || old.radius != radius;
}

/// A card of settings rows (web app: .settings-group).
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, required this.rows});
  final List<Widget> rows;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
        child: Column(children: [
          for (int i = 0; i < rows.length; i++) Container(decoration: BoxDecoration(border: i == 0 ? null : const Border(top: BorderSide(color: line))), child: rows[i]),
        ]),
      );
}

class SettingsRow extends StatelessWidget {
  const SettingsRow({super.key, required this.label, this.sub, this.value, this.trailing});
  final String label;
  final String? sub;
  final String? value;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFFE9E6DF))),
              if (sub != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(sub!, style: const TextStyle(fontSize: 11.5, color: faint, height: 1.4))),
              if (value != null) Padding(padding: const EdgeInsets.only(top: 7), child: Text(value!, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: gold, letterSpacing: .24))),
            ]),
          ),
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
        ]),
      );
}

/// Small gold-outlined action button (web app: .sr-action).
class SrAction extends StatelessWidget {
  const SrAction(this.text, {super.key, required this.onTap, this.danger = false});
  final String text;
  final VoidCallback? onTap;
  final bool danger;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(12), border: Border.all(color: danger ? const Color(0xFF4A2321) : line)),
          child: Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: danger ? const Color(0xFFC1443C) : gold)),
        ),
      );
}

/// Pill switch with a gold thumb that slides (web app: .seg).
class Seg extends StatelessWidget {
  const Seg({super.key, required this.options, required this.selected, required this.onChanged});
  final List<String> options;
  final int selected;
  final void Function(int) onChanged;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(999)),
      child: IntrinsicHeight(
        child: Stack(children: [
          Positioned.fill(
            child: LayoutBuilder(builder: (context, box) {
              final w = box.maxWidth / options.length;
              return Stack(children: [
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  left: w * selected,
                  width: w,
                  top: 0,
                  bottom: 0,
                  child: Container(decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(999))),
                ),
              ]);
            }),
          ),
          Row(mainAxisSize: MainAxisSize.min, children: [
            for (int i = 0; i < options.length; i++)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  child: Text(options[i], style: TextStyle(fontFamily: 'JBMono', fontSize: 12, fontWeight: FontWeight.w700, color: i == selected ? ink : faint)),
                ),
              ),
          ]),
        ]),
      ),
    );
  }
}
