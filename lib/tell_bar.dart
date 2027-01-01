import 'package:flutter/material.dart';

import 'theme.dart';
import 'widgets.dart';

/// The "Tell me what you did, or ask me..." bar. Big on the Log screen, slim above the tabs during a workout.
class TellBar extends StatelessWidget {
  TellBar({super.key, required this.text, required this.onTap, required this.onMic, this.slim = false, this.hot = false});
  final String text;
  final VoidCallback onTap;
  final VoidCallback onMic;
  final bool slim;
  final bool hot; // true when the coach is showing a next move, not the hint
  @override
  Widget build(BuildContext context) {
    final h = slim ? 46.0 : 54.0;
    return PressFx(child: GestureDetector(
      onTap: onTap,
      child: Container(
        height: h,
        padding: EdgeInsets.only(left: 14, right: 5),
        decoration: slim ? raisedDeco(h / 2) : wellDeco(h / 2),
        child: Row(children: [
          SizedBox(width: 4),
          Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: slim ? 14 : 15, fontWeight: hot ? FontWeight.w700 : FontWeight.w500, color: hot ? txt : dim))),
          SizedBox(width: 6),
          PressFx(child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onMic,
            child: Container(
              width: h - 10,
              height: h - 10,
              color: Colors.transparent,
              child: Icon(Icons.mic_none_rounded, size: slim ? 23 : 25, color: Pal.light ? Color(0xFF9A6700) : gold),
            ),
          )),
        ]),
      ),
    ));
  }
}
