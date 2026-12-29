import 'dart:async';

import 'package:flutter/material.dart';

import 'theme.dart';

/// The logo cover shown when the app opens or right after logging in: the logo flies to its place in the header.
class Intro extends StatefulWidget {
  const Intro({super.key, required this.ready, required this.fromLogin, required this.onDone});

  /// Set just before signing in, so the logo starts where the login page had it.
  static bool justLoggedIn = false;

  final bool ready;
  final bool fromLogin;
  final VoidCallback onDone;
  @override
  State<Intro> createState() => _IntroState();
}

class _IntroState extends State<Intro> with TickerProviderStateMixin {
  late final AnimationController enter = AnimationController(vsync: this, duration: const Duration(milliseconds: 350), value: widget.fromLogin ? 1 : 0);
  late final AnimationController fly = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  bool _flying = false;

  @override
  void initState() {
    super.initState();
    enter.addStatusListener((_) => _go());
    fly.addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onDone();
    });
    if (!widget.fromLogin) enter.forward();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.of(context).disableAnimations) {
        widget.onDone();
      } else {
        _go();
      }
    });
  }

  @override
  void didUpdateWidget(Intro old) {
    super.didUpdateWidget(old);
    _go();
  }

  void _go() {
    if (_flying || !widget.ready || !enter.isCompleted) return;
    _flying = true;
    fly.forward();
  }

  @override
  void dispose() {
    enter.dispose();
    fly.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final top = MediaQuery.of(context).padding.top;
        final asset = Pal.light ? 'assets/logo-mark-light.png' : 'assets/logo-mark.png';
        return AnimatedBuilder(
          animation: Listenable.merge([enter, fly]),
          builder: (context, _) {
            final a = Curves.easeOutBack.transform(enter.value);
            final b = Curves.easeInOutCubic.transform(fly.value);
            final from = widget.fromLogin ? 84.0 : 70 + 50 * a;
            final h = from + (46 - from) * b;
            final y0 = widget.fromLogin ? box.maxHeight * .14 : (box.maxHeight - from) / 2;
            final y = y0 + (top + 7 - y0) * b;
            // The image is centred in this strip, then the strip narrows onto the header's left edge.
            final left = 18 * b;
            final align = Alignment(-b, 0);
            return Stack(children: [
              Positioned.fill(child: ColoredBox(color: bg.withOpacity(1 - b))),
              Positioned(
                left: left,
                right: 0,
                top: y,
                height: h,
                child: Opacity(
                  opacity: enter.value.clamp(0.0, 1.0),
                  child: Align(alignment: align, child: Image.asset(asset, height: h, errorBuilder: (_, __, ___) => const SizedBox.shrink())),
                ),
              ),
            ]);
          },
        );
      });
}
