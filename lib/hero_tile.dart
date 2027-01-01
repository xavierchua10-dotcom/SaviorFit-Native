import 'package:flutter/material.dart';

import 'body_model.dart';
import 'body_stage.dart';
import 'theme.dart';

const _legs = {'Quads', 'Hamstrings', 'Glutes', 'Calves'};
const _arms = {'Biceps', 'Triceps', 'Forearms'};

/// "Legs, chest and arms" from the muscles of the exercises, in the order they come.
String muscleWords(Iterable<String> muscles) {
  final g = <String>[];
  for (final m in muscles) {
    if (m.trim().isEmpty || m == 'Cardio') continue;
    final w = _legs.contains(m) ? 'legs' : (_arms.contains(m) ? 'arms' : (m == 'Traps' ? 'back' : (m == 'Shoulder/Trap' ? 'shoulders' : m.toLowerCase())));
    if (!g.contains(w)) g.add(w);
  }
  if (g.isEmpty) return '';
  final t = g.length == 1 ? g.first : '${g.sublist(0, g.length - 1).join(', ')} and ${g.last}';
  return t[0].toUpperCase() + t.substring(1);
}

/// The view of the 3D body for a list of (muscle, how many sets).
BodyLook lookOf(Iterable<(String, num)> ex) {
  final c = <String, num>{};
  for (final e in ex) {
    c[e.$1] = (c[e.$1] ?? 0) + e.$2;
  }
  return BodyLook.of(c);
}

final Set<String> everyMuscle = {
  for (final z in BodyMesh.zoneNames)
    if (z != 'none') z
};

/// The big tile on Home: words on the left, the 3D body on the right, buttons under them.
class HeroTile extends StatelessWidget {
  const HeroTile({super.key, required this.id, required this.height, required this.tag, required this.title, required this.look, required this.buttons, this.text = '', this.more = '', this.lit = bodyAmber, this.two = false, this.icon});
  final Object id;
  final double height;
  final String tag, title, text, more;
  final BodyLook look;
  final List<double> lit;
  final Widget buttons;
  final bool two; // two buttons on top of each other
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      clipBehavior: Clip.antiAlias,
      decoration: heroDeco(),
      child: LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth, ww = w * (two ? .56 : .54);
        return Stack(children: [
          Positioned(left: 0, right: 0, top: 0, bottom: two ? 64 : 0, child: BodyStage(id: id, look: look, lit: lit, x: two ? .54 : .46, foot: 76)),
          Positioned(left: 0, right: 0, top: 0, bottom: two ? 64 : 0, child: BodyFade(color: panel, bottomTo: two ? 110 : 128)),
          Positioned(
            left: 20,
            top: 18,
            width: ww,
            bottom: two ? 150 : 84,
            child: IgnorePointer(
              child: SingleChildScrollView(
                physics: const NeverScrollableScrollPhysics(),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    if (icon != null) ...[Icon(icon, size: 17, color: goldTxt), const SizedBox(width: 5)],
                    SizedBox(width: w * .46 - (icon == null ? 0 : 22), child: Text(tag, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, color: dim))),
                  ]),
                  const SizedBox(height: 2),
                  two ? FitTitle(title, width: ww, max: 30, lines: 2) : FitTitle(title, width: ww),
                  const SizedBox(height: 8),
                  if (text.isNotEmpty) SizedBox(width: w * .46, child: Text(text, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, height: 1.4, color: txt))),
                  if (more.isNotEmpty) SizedBox(width: w * .46, child: Text(more, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, height: 1.4, color: dim))),
                ]),
              ),
            ),
          ),
          Positioned(left: 16, right: 16, bottom: 16, child: buttons),
        ]);
      }),
    );
  }
}

/// The workout name as big as it fits. Never breaks a word.
class FitTitle extends StatelessWidget {
  const FitTitle(this.text, {super.key, required this.width, this.max = 36, this.lines = 3});
  final String text;
  final double width, max;
  final int lines; // most lines it may take
  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final words = text.trim().split(RegExp(r'\s+'));
    TextStyle st(double s) => TextStyle(fontFamily: 'Figtree', fontSize: s, fontWeight: FontWeight.w700, height: 1.1, letterSpacing: -.3, color: txt);
    var size = max;
    for (; size > 20; size -= 1) {
      var ok = true;
      for (final w in words) {
        final t = TextPainter(text: TextSpan(text: w, style: st(size)), textDirection: TextDirection.ltr, textScaler: scaler)..layout();
        if (t.width > width) ok = false;
        t.dispose();
        if (!ok) break;
      }
      if (!ok) continue;
      final t = TextPainter(text: TextSpan(text: text, style: st(size)), textDirection: TextDirection.ltr, textScaler: scaler)..layout(maxWidth: width);
      final n = t.computeLineMetrics().length;
      t.dispose();
      if (n <= (size > 31 ? 2 : lines)) break;
    }
    return Text(text, maxLines: 3, overflow: TextOverflow.ellipsis, style: st(size));
  }
}
