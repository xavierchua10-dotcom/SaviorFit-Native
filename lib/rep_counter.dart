import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// TEST ONLY: counts squats from how far the thigh tilts the phone in a pocket.
/// Nothing is saved to the log.
class RepCounterScreen extends StatefulWidget {
  const RepCounterScreen({super.key});
  @override
  State<RepCounterScreen> createState() => _RepCounterState();
}

class _RepCounterState extends State<RepCounterScreen> {
  static const _down = 45.0, _up = 20.0; // degrees away from standing

  StreamSubscription<AccelerometerEvent>? _sub;
  Timer? _timer;
  int _reps = 0, _wait = 0;
  bool _running = false, _low = false;
  List<double>? _g, _stand;
  double _tilt = 0;
  DateTime _lastRep = DateTime.fromMillisecondsSinceEpoch(0);

  void _start() {
    _stop();
    WakelockPlus.enable();
    setState(() {
      _running = true;
      _reps = 0;
      _wait = 6; // time to put the phone away and stand still
    });
    _sub = accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval).listen(_read, onError: (_) {
      _stop();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('This phone has no motion sensor')));
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _wait--);
      if (_wait <= 0) {
        t.cancel();
        _stand = _g == null ? null : List.of(_g!);
        HapticFeedback.vibrate();
        SystemSound.play(SystemSoundType.alert);
      }
    });
  }

  void _read(AccelerometerEvent e) {
    final v = [e.x, e.y, e.z];
    final g = _g;
    // smooth out shakes, keep the slow change of direction
    _g = g == null ? v : [for (var i = 0; i < 3; i++) g[i] * 0.85 + v[i] * 0.15];
    final s = _stand;
    if (s == null) return;
    final n = _g!;
    double len(List<double> a) => sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2]);
    final d = len(n) * len(s);
    if (d == 0) return;
    final cosine = ((n[0] * s[0] + n[1] * s[1] + n[2] * s[2]) / d).clamp(-1.0, 1.0);
    final tilt = acos(cosine) * 180 / pi;
    if (!_low && tilt > _down) {
      _low = true;
    } else if (_low && tilt < _up) {
      _low = false;
      final now = DateTime.now();
      if (now.difference(_lastRep).inMilliseconds > 800) {
        _lastRep = now;
        _reps++;
        HapticFeedback.heavyImpact();
        SystemSound.play(SystemSoundType.click);
      }
    }
    if (mounted) setState(() => _tilt = tilt);
  }

  void _stop() {
    _sub?.cancel();
    _timer?.cancel();
    _sub = null;
    _g = null;
    _stand = null;
    _low = false;
    _tilt = 0;
    WakelockPlus.disable();
    if (mounted) setState(() => _running = false);
  }

  @override
  void dispose() {
    _sub?.cancel();
    _timer?.cancel();
    WakelockPlus.disable();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final status = !_running
        ? 'Put the phone in your front trouser pocket. After Start you have 6 seconds, then stand still until it buzzes.'
        : _wait > 0
            ? 'Stand still… $_wait'
            : 'Squat. Tilt ${_tilt.round()}°';
    return Scaffold(
      appBar: AppBar(title: const Text('Rep counter (test)')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(children: [
            Text(status, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
            Expanded(child: Center(child: Text('$_reps', style: const TextStyle(fontFamily: 'Oswald', fontSize: 140, fontWeight: FontWeight.w700)))),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: _running
                  // hold to stop, so a touch from inside the pocket cannot end the set
                  ? OutlinedButton(onPressed: () {}, onLongPress: _stop, child: const Text('Hold to stop'))
                  : FilledButton(onPressed: _start, child: const Text('Start')),
            ),
          ]),
        ),
      ),
    );
  }
}
