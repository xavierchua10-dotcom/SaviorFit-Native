import 'package:flutter/material.dart';

/// A new exercise card opens up and slides in, [order] places after the first new one.
class Appear extends StatefulWidget {
  const Appear({super.key, required this.animate, this.order = 0, required this.child});
  final bool animate;
  final int order;
  final Widget child;
  @override
  State<Appear> createState() => _AppearState();
}

class _AppearState extends State<Appear> with SingleTickerProviderStateMixin {
  static const _ms = 300, _gap = 140;
  late final AnimationController c;
  late final Animation<double> t;

  @override
  void initState() {
    super.initState();
    final wait = widget.animate ? (widget.order > 7 ? 7 : widget.order) * _gap : 0;
    c = AnimationController(vsync: this, duration: Duration(milliseconds: wait + _ms), value: widget.animate ? 0 : 1);
    t = CurvedAnimation(parent: c, curve: Interval(wait / (wait + _ms), 1, curve: Curves.easeOutCubic));
    if (widget.animate) c.forward();
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizeTransition(
        sizeFactor: t,
        axisAlignment: -1,
        child: FadeTransition(
          opacity: t,
          child: AnimatedBuilder(
            animation: t,
            child: widget.child,
            builder: (_, child) => Transform.translate(offset: Offset(0, 24 * (1 - t.value)), child: child),
          ),
        ),
      );
}
