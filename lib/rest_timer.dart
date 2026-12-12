import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class RestTimer extends ChangeNotifier {
  DateTime? _endsAt;
  int total = 0;
  Timer? _t;

  bool get running => _endsAt != null;
  int get remaining {
    if (_endsAt == null) return 0;
    final ms = _endsAt!.difference(DateTime.now()).inMilliseconds;
    return ms <= 0 ? 0 : (ms / 1000).ceil();
  }

  double get progress => total == 0 ? 0 : 1 - remaining / total;

  void start(int seconds) {
    _t?.cancel();
    total = seconds;
    _endsAt = DateTime.now().add(Duration(seconds: seconds));
    _t = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (_endsAt != null && DateTime.now().isAfter(_endsAt!)) {
        _ring();
      }
      notifyListeners();
    });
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
    notifyListeners();
  }

  void stop() {
    _t?.cancel();
    _t = null;
    _endsAt = null;
    notifyListeners();
  }

  void _ring() {
    stop();
    HapticFeedback.heavyImpact();
    SystemSound.play(SystemSoundType.alert);
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }
}
