import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'local_notif.dart';
import 'push.dart';
import 'theme.dart';

class RestTimer extends ChangeNotifier {
  DateTime? _endsAt;
  int total = 0;
  bool sound = true;
  bool vibrate = true;
  bool alerts = true; // false when Notifications is switched off in Settings
  Timer? _t;
  Timer? _doneT;
  DateTime? _finishedAt;
  bool _localOk = false;

  /// True for a few seconds after a rest runs out (the top bar shows a green GO).
  bool get justDone => _finishedAt != null && DateTime.now().difference(_finishedAt!).inMilliseconds < 3000;

  bool get running => _endsAt != null;
  int get endsAtMs => _endsAt?.millisecondsSinceEpoch ?? 0;
  int get remaining {
    if (_endsAt == null) return 0;
    final ms = _endsAt!.difference(DateTime.now()).inMilliseconds;
    return ms <= 0 ? 0 : (ms / 1000).ceil();
  }

  double get progress => total == 0 ? 0 : 1 - remaining / total;

  void start(int seconds) {
    _t?.cancel();
    _doneT?.cancel();
    _finishedAt = null;
    _localOk = false;
    total = seconds;
    _endsAt = DateTime.now().add(Duration(seconds: seconds));
    _t = Timer.periodic(Duration(milliseconds: 250), (_) {
      if (_endsAt != null && DateTime.now().isAfter(_endsAt!)) {
        _ring();
      }
      notifyListeners();
    });
    _alert();
    notifyListeners();
  }

  void add(int seconds) {
    if (_endsAt == null) return;
    _endsAt = _endsAt!.add(Duration(seconds: seconds));
    total += seconds;
    if (remaining <= 0) {
      stop();
      return;
    }
    _alert();
    notifyListeners();
  }

  // The phone's own alarm first; the server ping only if the phone can't do it.
  Future<void> _alert() async {
    final at = endsAtMs;
    if (!alerts) {
      _localOk = false;
      return;
    }
    final ok = await LocalNotif.scheduleRest(at, ex: Push.ex, setNo: Push.setNo, sound: sound, vibrate: vibrate);
    if (_endsAt == null && ok) {
      LocalNotif.cancelRest(); // stopped while the alert was being set
      return;
    }
    _localOk = ok;
    if (!ok && _endsAt != null && endsAtMs == at) Push.scheduleRest(at);
  }

  void stop() {
    if (_endsAt != null) {
      Push.cancelRest();
      LocalNotif.cancelRest();
    }
    _t?.cancel();
    _t = null;
    _endsAt = null;
    notifyListeners();
  }

  static AudioPlayer? _bell;

  /// Our own bell sound. It uses the notification volume, so a silent phone stays silent.
  Future<void> _playBell() async {
    try {
      final b = _bell ??= AudioPlayer();
      await b.setAudioContext(AudioContext(
        android: AudioContextAndroid(usageType: AndroidUsageType.notification, contentType: AndroidContentType.sonification, audioFocus: AndroidAudioFocus.gainTransientMayDuck),
        iOS: AudioContextIOS(),
      ));
      await b.stop();
      await b.play(AssetSource('sounds/bell.wav'));
    } catch (_) {}
  }

  void _ring() {
    final late = DateTime.now().difference(_endsAt!).inSeconds;
    final state = WidgetsBinding.instance.lifecycleState;
    final front = state == null || state == AppLifecycleState.resumed;
    if (!front && _localOk) {
      // In the background the phone's own alert is the alert: do not remove it.
      _t?.cancel();
      _t = null;
      _endsAt = null;
      notifyListeners();
      return;
    }
    stop();
    if (late > 10) return; // came back long after the rest ended: no late chime
    _finishedAt = DateTime.now();
    _doneT?.cancel();
    _doneT = Timer(Duration(milliseconds: 3100), notifyListeners);
    notifyListeners();
    if (vibrate) HapticFeedback.heavyImpact();
    if (sound) _playBell();
  }

  @override
  void dispose() {
    _t?.cancel();
    _doneT?.cancel();
    super.dispose();
  }
}

String fmtMMSS(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

/// The rest timer picker (opened from the clock button in the header).
Future<void> showRestPicker(BuildContext context, int defaultSecs, RestTimer timer) async {
  final secs = await showModalBottomSheet<int>(
    context: context,
    backgroundColor: panel,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: EdgeInsets.all(18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('REST TIMER', style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w600)),
          SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final v in [30, 45, 60, 90, 120, 150, 180, 240])
              ActionChip(
                backgroundColor: panel2,
                side: BorderSide(color: v == defaultSecs ? gold : line),
                label: Text(fmtMMSS(v), style: TextStyle(fontFamily: 'JBMono', fontWeight: FontWeight.w700)),
                onPressed: () => Navigator.pop(ctx, v),
              ),
          ]),
        ]),
      ),
    ),
  );
  if (secs != null) timer.start(secs);
}
