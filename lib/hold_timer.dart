import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'rest_timer.dart';
import 'theme.dart';
import 'widgets.dart';

/// The stopwatch for planks and other holds. One at a time. Only the start time is kept (on this phone), so it keeps
/// counting when the screen locks or the app closes. The start is a few seconds ahead: time to get in position.
class HoldStore {
  static const lead = 3; // 3, 2, 1, go
  static String? exId;
  static int startMs = 0;
  static bool warm = false;
  static bool _loaded = false;
  static bool sound = true, vibrate = true; // the rest timer switches in Settings
  static final rev = ValueNotifier<int>(0); // goes up when a hold starts or ends

  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final p = await SharedPreferences.getInstance();
      final id = p.getString('hold_timer_ex');
      final at = p.getInt('hold_timer_start') ?? 0;
      if (exId != null || id == null || at == 0) return;
      exId = id;
      startMs = at;
      warm = p.getBool('hold_timer_warm') ?? false;
      rev.value++;
    } catch (_) {}
  }

  static Future<void> start(String id, {bool warmUp = false}) async {
    _loaded = true;
    exId = id;
    warm = warmUp;
    startMs = DateTime.now().millisecondsSinceEpoch + lead * 1000;
    rev.value++;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('hold_timer_ex', id);
      await p.setInt('hold_timer_start', startMs);
      await p.setBool('hold_timer_warm', warmUp);
    } catch (_) {}
  }

  static Future<void> clear() async {
    exId = null;
    startMs = 0;
    rev.value++;
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove('hold_timer_ex');
      await p.remove('hold_timer_start');
      await p.remove('hold_timer_warm');
    } catch (_) {}
  }

  /// Time held. Below zero = still getting in position.
  static int msAt(DateTime now) => startMs == 0 ? 0 : now.millisecondsSinceEpoch - startMs;
}

/// Ring and clock while a hold is running, with STOP and Cancel.
class HoldClock extends StatefulWidget {
  HoldClock({super.key, required this.onStop, this.target, this.before = 'Beat', this.after = 'New best'});
  final void Function(int seconds) onStop;
  final int? target; // seconds to beat or reach
  final String before, after;
  @override
  State<HoldClock> createState() => _HoldClockState();
}

class _HoldClockState extends State<HoldClock> {
  Timer? _t;
  late int _last = HoldStore.msAt(DateTime.now());

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(Duration(milliseconds: 100), (_) => _tick());
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _buzz({bool bell = false}) {
    if (HoldStore.vibrate) HapticFeedback.heavyImpact();
    if (bell && HoldStore.sound) RestTimer.bell();
  }

  void _tick() {
    final was = _last, ms = HoldStore.msAt(DateTime.now());
    _last = ms;
    if (!mounted) return;
    // coming back to the app after a while: no late sounds
    // (the same clock can also sit behind this page: only the one in front makes a sound)
    if (ms - was < 1500 && (ModalRoute.of(context)?.isCurrent ?? true)) {
      final t = widget.target;
      if (was < 0 && ms >= 0) {
        _buzz(bell: true);
      } else if (ms < 0 && (was ~/ 1000) != (ms ~/ 1000)) {
        if (HoldStore.vibrate) HapticFeedback.selectionClick();
      } else if (t != null && was >= 0 && was ~/ 1000 <= t && ms ~/ 1000 > t) {
        _buzz(bell: true);
      }
    }
    setState(() {});
  }

  void _cancel() => HoldStore.clear();

  @override
  Widget build(BuildContext context) {
    final cancel = PressFx(child: TextButton(onPressed: _cancel, child: Text('Cancel', style: TextStyle(color: dim, fontWeight: FontWeight.w600))));
    if (_last < 0) {
      return Padding(
        padding: EdgeInsets.only(top: 14),
        child: Column(children: [
          Text('GET IN POSITION', style: TextStyle(fontFamily: 'JBMono', fontSize: 11, letterSpacing: 1.4, fontWeight: FontWeight.w700, color: dim)),
          Text('${(-_last / 1000).ceil()}', style: TextStyle(fontFamily: 'Oswald', fontSize: 72, fontWeight: FontWeight.w700, color: gold, height: 1.35)),
          cancel,
        ]),
      );
    }
    final sec = _last ~/ 1000;
    final t = widget.target ?? 0;
    final past = t > 0 && sec > t;
    final ring = t > 0 ? (_last / (t * 1000)).clamp(0.0, 1.0) : (_last % 60000) / 60000;
    return Column(children: [
      SizedBox(height: 10),
      SizedBox(
        width: 170,
        height: 170,
        child: Stack(fit: StackFit.expand, children: [
          Padding(
            padding: EdgeInsets.all(5),
            child: CircularProgressIndicator(value: ring.toDouble(), strokeWidth: 9, strokeCap: StrokeCap.round, backgroundColor: panel3, color: past ? ok : gold),
          ),
          Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(fmtMMSS(sec), style: TextStyle(fontFamily: 'Oswald', fontSize: 44, fontWeight: FontWeight.w700, color: txt, height: 1.2)),
            if (t > 0) Text(past ? '${widget.after} +${sec - t} sec' : '${widget.before} ${holdTxt(t)}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: past ? ok : dim)),
          ]),
        ]),
      ),
      SizedBox(height: 14),
      SizedBox(
        width: double.infinity,
        child: PressFx(child: FilledButton(
          onPressed: () {
            final s = HoldStore.msAt(DateTime.now()) ~/ 1000;
            HoldStore.clear();
            widget.onStop(s < 1 ? 1 : s);
          },
          style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Color(0xFF1C1500), minimumSize: Size.fromHeight(54), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.stop_rounded, size: 24),
            SizedBox(width: 6),
            Text('STOP', style: TextStyle(fontFamily: 'Oswald', fontSize: 17, fontWeight: FontWeight.w700, letterSpacing: 1.1)),
          ]),
        )),
      ),
      cancel,
    ]);
  }
}

/// -1 and +1 around the seconds box, to take off the time it took to reach the phone.
class HoldStep extends StatelessWidget {
  HoldStep({super.key, required this.ctl, required this.by, required this.onChanged});
  final TextEditingController ctl;
  final int by;
  final VoidCallback onChanged;
  @override
  Widget build(BuildContext context) => PressFx(child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          final v = (int.tryParse(ctl.text.trim()) ?? 0) + by;
          ctl.text = '${v.clamp(1, 3600)}';
          onChanged();
        },
        child: Container(
          width: 52,
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: line)),
          child: Text(by > 0 ? '+$by' : '\u2212${-by}', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: txt)),
        ),
      ));
}
