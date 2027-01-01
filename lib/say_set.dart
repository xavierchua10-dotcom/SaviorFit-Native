import 'dart:async';

import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import 'theme.dart';
import 'widgets.dart';

/// What was heard: a weight (in the app's unit, null = not said) and reps (or seconds for a hold).
typedef SaidSet = ({double? weight, int reps});

const _ones = {
  'zero': 0, 'oh': 0, 'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6, 'seven': 7, 'eight': 8, 'ate': 8, 'nine': 9, 'ten': 10, //
  'eleven': 11, 'twelve': 12, 'thirteen': 13, 'fourteen': 14, 'fifteen': 15, 'sixteen': 16, 'seventeen': 17, 'eighteen': 18, 'nineteen': 19,
};
const _tens = {'twenty': 20, 'thirty': 30, 'forty': 40, 'fourty': 40, 'fifty': 50, 'sixty': 60, 'seventy': 70, 'eighty': 80, 'ninety': 90};

/// "eighty two point five" -> 82.5. Words that are not numbers stay as they are.
List<String> _digits(List<String> w) {
  final out = <String>[];
  var i = 0;
  while (i < w.length) {
    if (!_ones.containsKey(w[i]) && !_tens.containsKey(w[i]) && w[i] != 'hundred') {
      out.add(w[i++]);
      continue;
    }
    var total = 0, cur = 0, any = false, last = ''; // last = kind of the word before: one, ten, hundred
    while (i < w.length) {
      final x = w[i];
      if (_tens.containsKey(x)) {
        if (last == 'ten' || last == 'one') break; // "eighty ten" are two numbers
        cur += _tens[x]!;
        last = 'ten';
      } else if (_ones.containsKey(x)) {
        final v = _ones[x]!;
        if (last == 'one' || (last == 'ten' && (v == 0 || v > 9))) break;
        cur += v;
        last = 'one';
      } else if (x == 'hundred') {
        if (last == 'hundred') break;
        total += (cur == 0 ? 1 : cur) * 100;
        cur = 0;
        last = 'hundred';
      } else if (x == 'and' && last == 'hundred' && i + 1 < w.length && (_tens.containsKey(w[i + 1]) || _ones.containsKey(w[i + 1]))) {
        // "one hundred and ten"
      } else {
        break;
      }
      any = true;
      i++;
    }
    var s = any ? '${total + cur}' : '';
    if (i + 1 < w.length && w[i] == 'point' && (_ones.containsKey(w[i + 1]) || RegExp(r'^\d$').hasMatch(w[i + 1]))) {
      final b = StringBuffer('$s.');
      i++;
      // "point two five" = .25, but only one digit when a rep count follows right after ("point five eight" = .5 and 8)
      final tail = <int>[];
      while (i < w.length && (_ones[w[i]] ?? int.tryParse(w[i]) ?? 99) < 10) {
        tail.add(_ones[w[i]] ?? int.parse(w[i]));
        i++;
      }
      final quarter = tail.length >= 2 && (tail[0] == 2 || tail[0] == 7) && tail[1] == 5;
      final take = quarter ? 2 : 1;
      b.writeAll(tail.take(take));
      out.add('$b');
      out.addAll([for (final t in tail.skip(take)) '$t']);
      continue;
    }
    out.add(s);
  }
  return out;
}

/// Reads "82.5 for 8", "80 kg 8 reps", "8 reps at 80", "eighty by eight", "12 reps" or "45 seconds". Runs on the phone, no AI.
/// [unit] = the app's unit (kg or lb). Returns null when it is not clear.
SaidSet? parseSaidSet(String text, {String unit = 'kg', bool hold = false}) {
  var t = ' ${text.toLowerCase()} ';
  t = t
      .replaceAllMapped(RegExp(r'(\d)[,](\d)'), (m) => '${m[1]}.${m[2]}')
      .replaceAll(RegExp(r'[×*@]'), ' x ')
      .replaceAllMapped(RegExp(r'(\d)\s*x\s*(\d)'), (m) => '${m[1]} x ${m[2]}')
      .replaceAllMapped(RegExp(r'(\d) point (\d)'), (m) => '${m[1]}.${m[2]}')
      .replaceAllMapped(RegExp(r'(\d)\s*[:/]\s*(\d)'), (m) => hold ? '${m[1]}:${m[2]}' : '${m[1]} x ${m[2]}')
      .replaceAllMapped(RegExp(r'(\d)(x|kgs?|kilos?|lbs?|pounds?|reps?|secs?|seconds?|s)\b'), (m) => '${m[1]} ${m[2]}')
      .replaceAllMapped(RegExp(r'\bx(\d)'), (m) => 'x ${m[1]}')
      .replaceAll('-', ' ')
      .replaceAll(RegExp(r'\b(and a half)\b'), 'half')
      .replaceAll(RegExp(r'[!?;,]'), ' | ')
      .replaceAll(RegExp(r'\.(?!\d)'), ' | ');
  // a minute-and-seconds hold
  if (hold) {
    t = t.replaceAllMapped(RegExp(r'(\d+):(\d{2})'), (m) => '${int.parse(m[1]!) * 60 + int.parse(m[2]!)} seconds');
    t = t.replaceAll(RegExp(r'\b(a|one) minute'), '1 minute');
  }
  var w = _digits(t.split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList());
  // "82 half" -> 82.5
  for (int i = 1; i < w.length; i++) {
    final n = double.tryParse(w[i - 1]);
    if (w[i] == 'half' && n != null) {
      w[i - 1] = '${n + .5}';
      w.removeAt(i);
    }
  }
  if (hold) {
    for (int i = 1; i < w.length; i++) {
      final n = double.tryParse(w[i - 1]);
      if (n != null && w[i].startsWith('minute')) {
        var s = n * 60;
        for (int j = i + 1; j < w.length; j++) {
          final x = double.tryParse(w[j]);
          if (x != null) {
            s += x;
            break;
          }
        }
        return s >= 1 && s <= 3600 ? (weight: null, reps: s.round()) : null;
      }
    }
  }
  const kg = {'kg', 'kgs', 'kilo', 'kilos', 'kilogram', 'kilograms', 'k'}, lb = {'lb', 'lbs', 'pound', 'pounds'};
  const rep = {'rep', 'reps', 'repetition', 'repetitions', 'times', 'raps', 'wraps'}, sec = {'sec', 'secs', 'second', 'seconds', 's'};
  double? weight;
  int? reps;
  String? said;
  final free = <(double, int)>[]; // numbers with no word that says what they are
  for (int i = 0; i < w.length; i++) {
    final n = double.tryParse(w[i]);
    if (n == null) continue;
    final next = i + 1 < w.length ? w[i + 1] : '';
    if (kg.contains(next) || lb.contains(next)) {
      weight = n;
      said = lb.contains(next) ? 'lb' : 'kg';
    } else if (hold ? sec.contains(next) : (rep.contains(next) && !(next == 'times' && i + 2 < w.length && double.tryParse(w[i + 2]) != null))) {
      reps = n.round();
    } else {
      free.add((n, i));
    }
  }
  final f = [for (final x in free) x.$1];
  // phones often write "80 for 8" as "80 4 8"
  if (f.length == 3 && f[1] == 4 && weight == null && reps == null) f.removeAt(1);
  if (f.length == 2 && f[0] == 4 && weight != null && reps == null) f.removeAt(0);
  if (f.length == 2 && f[0] == 4 && weight == null && reps != null) f.removeAt(0);
  if (f.length == 1 && f[0] == 4 && weight != null && reps != null) f.clear();
  if (weight == null && reps == null) {
    if (f.length == 2) {
      weight = f[0];
      if (f[1] != f[1].roundToDouble()) return null;
      reps = f[1].round();
      if (hold && f[1] < 1) return null;
    } else if (f.length == 1) {
      // "eighty eight" is more likely 80 for 8 than 88 reps: ask again
      if (f[0] != f[0].roundToDouble() || (!hold && f[0] > 50)) return null;
      reps = f[0].round();
    } else {
      return null;
    }
  } else if (weight == null && f.length == 1) {
    weight = f[0];
  } else if (reps == null && f.length == 1) {
    if (f[0] != f[0].roundToDouble()) return null;
    reps = f[0].round();
  } else if (f.isNotEmpty) {
    return null;
  }
  if (reps == null || reps < 1 || reps > (hold ? 3600 : 500)) return null;
  if (weight != null) {
    if (said != null && said != unit) weight = said == 'lb' ? weight * 0.45359237 : weight / 0.45359237;
    weight = (weight * 100).round() / 100;
    if (weight < 0 || weight > 2300) return null;
  }
  return (weight: weight, reps: reps);
}

/// The little mic sheet on the workout page. Gives back the numbers after you tap "Log it", or null.
Future<SaidSet?> sayASet(BuildContext context, {required String exercise, required String unit, required bool hold, required String setName, required String example, required String Function(SaidSet) show}) => showModalBottomSheet<SaidSet>(
      context: context,
      isScrollControlled: true,
      backgroundColor: panel,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (_) => _SaySheet(exercise: exercise, unit: unit, hold: hold, setName: setName, example: example, show: show),
    );

class _SaySheet extends StatefulWidget {
  const _SaySheet({required this.exercise, required this.unit, required this.hold, required this.setName, required this.example, required this.show});
  final String exercise, unit, setName, example;
  final bool hold;
  final String Function(SaidSet) show;
  @override
  State<_SaySheet> createState() => _SaySheetState();
}

class _SaySheetState extends State<_SaySheet> with SingleTickerProviderStateMixin {
  final _stt = stt.SpeechToText();
  late final AnimationController _ear = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  String _words = '';
  SaidSet? _got;
  bool _listening = false;
  String? _problem;
  int _gen = 0;
  Timer? _settle;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void dispose() {
    _settle?.cancel();
    _gen++;
    try {
      _stt.cancel();
    } catch (_) {}
    _ear.dispose();
    super.dispose();
  }

  Future<void> _listen() async {
    final gen = ++_gen;
    _settle?.cancel();
    setState(() {
      _words = '';
      _got = null;
      _problem = null;
      _listening = true;
    });
    if (!WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations) _ear.repeat(reverse: true);
    var ready = false;
    try {
      ready = await _stt.initialize();
    } catch (_) {}
    if (!mounted || gen != _gen) return;
    // the phone keeps one listener for the whole app: make sure it is this sheet
    _stt.statusListener = (s) {
      if ((s == 'done' || s == 'notListening') && mounted) _end(_gen);
    };
    _stt.errorListener = (_) {
      if (mounted) _end(_gen);
    };
    if (!ready) {
      _stop('Allow the microphone for SaviorFit in your phone settings, then try again.');
      return;
    }
    try {
      await _stt.listen(
        onResult: (r) {
          if (!mounted || gen != _gen) return;
          setState(() => _words = r.recognizedWords);
          _settle?.cancel();
          if (r.finalResult) return _end(gen);
          // both numbers are in and nothing new for a moment: no need to wait for the phone to give up listening
          final p = parseSaidSet(_words, unit: widget.unit, hold: widget.hold);
          if (p != null && (p.weight != null || widget.hold)) _settle = Timer(const Duration(milliseconds: 1400), () => _end(gen));
        },
        listenFor: const Duration(seconds: 15),
        pauseFor: const Duration(seconds: 4),
        listenOptions: stt.SpeechListenOptions(partialResults: true, listenMode: stt.ListenMode.dictation, cancelOnError: true),
      );
    } catch (_) {
      if (mounted && gen == _gen) _stop('Could not start listening. Try again.');
    }
  }

  void _stop(String? why) {
    _ear.stop();
    setState(() {
      _listening = false;
      _problem = why;
    });
  }

  /// Done listening: read the words once.
  void _end(int gen) {
    if (!mounted || gen != _gen || !_listening) return;
    _settle?.cancel();
    final p = parseSaidSet(_words, unit: widget.unit, hold: widget.hold);
    _got = p;
    _stop(p != null ? null : (_words.trim().isEmpty ? 'I did not hear anything.' : 'I heard “${_words.trim()}”. I need the ${widget.hold ? 'seconds' : 'weight and the reps'}.'));
    try {
      _stt.cancel();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final got = _got;
    final again = TileBtn(got == null ? 'Try again' : 'Say again', soft: true, onTap: _listen, padding: 20);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: double.infinity,
            child: _listening
                ? Column(mainAxisSize: MainAxisSize.min, children: [
                    AnimatedBuilder(
                      animation: _ear,
                      builder: (_, c) => Container(
                        margin: const EdgeInsets.all(8),
                        decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: gold.withValues(alpha: .18), spreadRadius: 14 * Curves.easeInOut.transform(_ear.value))]),
                        child: c,
                      ),
                      child: Container(width: 84, height: 84, decoration: const BoxDecoration(color: gold, shape: BoxShape.circle), child: const Icon(Icons.mic_none_rounded, size: 38, color: inkOnGold)),
                    ),
                    const SizedBox(height: 14),
                    Text('Listening', style: disp(26)),
                    const SizedBox(height: 6),
                    Text(
                      _words.trim().isEmpty ? (widget.hold ? 'Say the seconds.\nLike “${widget.example}”' : 'Say the weight, then the reps.\nLike “${widget.example}”') : '“${_words.trim()}”',
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 16, height: 1.4, color: _words.trim().isEmpty ? dim : txt),
                    ),
                    const SizedBox(height: 8),
                  ])
                : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (got != null) ...[
                      Text('I heard “${_words.trim()}”', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15.5, color: dim)),
                      const SizedBox(height: 4),
                      FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(widget.show(got), maxLines: 1, style: disp(40, h: 1.2))),
                      const SizedBox(height: 2),
                      Text('${widget.exercise}, ${widget.setName.toLowerCase()}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15.5, color: dim)),
                      const SizedBox(height: 18),
                      Row(children: [again, const SizedBox(width: 10), Expanded(child: TileBtn('Log it', onTap: () => Navigator.pop(context, got)))]),
                    ] else ...[
                      Text('Say it once more', style: disp(26)),
                      const SizedBox(height: 6),
                      Text('${_problem ?? ''}\nLike “${widget.example}”', style: TextStyle(fontSize: 15.5, height: 1.45, color: dim)),
                      const SizedBox(height: 18),
                      Row(children: [Expanded(child: TileBtn('Close', soft: true, onTap: () => Navigator.pop(context))), const SizedBox(width: 10), Expanded(child: TileBtn('Try again', onTap: _listen))]),
                    ],
                  ]),
          ),
        ),
      ),
    );
  }
}
