import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'ex_lib.dart';
import 'models.dart';
import 'rest_timer.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> _sheet(BuildContext context, Widget child) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => child,
    );

Widget _grab() => Padding(padding: EdgeInsets.only(top: 10, bottom: 6), child: Container(width: 40, height: 4, decoration: BoxDecoration(color: line, borderRadius: BorderRadius.circular(4))));

// ---------------------------------------------------------------- plate calculator

/// A three.js scene in a WebView (same 3D scenes as the web app). Bundled offline.
class Stage3DCtl {
  WebViewController? c;
  bool ready = false;
  final List<String> _pending = [];
  void run(String js) {
    if (ready && c != null) {
      c!.runJavaScript(js);
    } else {
      _pending.add(js);
    }
  }

  void _flush() {
    ready = true;
    for (final j in _pending) {
      c?.runJavaScript(j);
    }
    _pending.clear();
  }
}

class Stage3D extends StatefulWidget {
  Stage3D({super.key, required this.mode, required this.ctl});
  final String mode; // 'plate' or 'glass'
  final Stage3DCtl ctl;
  @override
  State<Stage3D> createState() => _Stage3DState();
}

class _Stage3DState extends State<Stage3D> {
  late final WebViewController c;
  @override
  void initState() {
    super.initState();
    c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Color(0x00000000))
      ..setNavigationDelegate(NavigationDelegate(onPageFinished: (_) {
        c.runJavaScript("SF.init('${widget.mode}')");
        widget.ctl._flush();
      }))
      ..loadFlutterAsset('assets/web/stage3d.html');
    widget.ctl.c = c;
  }

  @override
  void dispose() {
    widget.ctl.ready = false;
    widget.ctl.c = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => WebViewWidget(controller: c);
}

/// "Use this weight" from the plate calculator is sent here; the open add-set box picks it up.
class PlateBus {
  static final ValueNotifier<double?> pick = ValueNotifier(null);
}

Future<void> showPlateCalc(BuildContext context, {required String unit, double? startWeight, bool canUse = false}) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => _PlateCalc(unit: unit, start: startWeight, canUse: canUse),
    );

class _PlateCalc extends StatefulWidget {
  _PlateCalc({required this.unit, this.start, this.canUse = false});
  final String unit;
  final double? start;
  final bool canUse;
  @override
  State<_PlateCalc> createState() => _PlateCalcState();
}

// [weight, colour, radius, thickness]  same plates as the web app
const _plKg = [[25.0, 0xc9403a, 0.46, 0.075], [20.0, 0x2f6fd0, 0.46, 0.07], [15.0, 0xe5b92e, 0.40, 0.06], [10.0, 0x2e9e5b, 0.34, 0.05], [5.0, 0xe9e6df, 0.26, 0.04], [2.5, 0xc9403a, 0.20, 0.03], [1.25, 0xaab2ba, 0.16, 0.022]];
const _plLb = [[45.0, 0x2f6fd0, 0.46, 0.075], [35.0, 0xe5b92e, 0.41, 0.062], [25.0, 0x2e9e5b, 0.35, 0.052], [10.0, 0xe9e6df, 0.27, 0.04], [5.0, 0xc9403a, 0.21, 0.03], [2.5, 0xaab2ba, 0.16, 0.022]];

class _PlateCalcState extends State<_PlateCalc> {
  late final bool lb = widget.unit == 'lb';
  late double bar = lb ? 45 : 20;
  late double step = lb ? 5 : 2.5;
  late double target;
  final stage = Stage3DCtl();
  List<List<num>> per = [];
  double left = 0;

  List<List<num>> get list => lb ? _plLb : _plKg;
  List<double> get bars => lb ? [45, 35] : [20, 15, 10];

  @override
  void initState() {
    super.initState();
    var t = widget.start ?? 0;
    if (t < bar) t = bar + (lb ? 90 : 40);
    target = (t / step).round() * step;
    _compute();
  }

  String _n(num v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  void _compute() {
    var rest = (target - bar) / 2;
    final res = <List<num>>[];
    for (final p in list) {
      while (rest >= p[0].toDouble() - 1e-6 && res.length < 12) {
        res.add(p);
        rest -= p[0].toDouble();
      }
    }
    per = res;
    left = (rest * 2 * 100).round() / 100;
    stage.run('SF.setPlates(${per.map((p) => '[${p[2]},${p[3]},${p[1].toInt()}]').toList()})');
  }

  void _set(void Function() f) => setState(() {
        f();
        _compute();
      });

  @override
  Widget build(BuildContext context) {
    final u = widget.unit.toUpperCase();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(18, 0, 18, 18),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Center(child: _grab()),
          Text('PLATE CALCULATOR', style: TextStyle(fontFamily: 'Oswald', fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 1.6, color: txt)),
          SizedBox(height: 6),
          SizedBox(height: 210, width: double.infinity, child: Stage3D(mode: 'plate', ctl: stage)),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _round(Icons.remove, () => _set(() => target = (target - step).clamp(bar, 1000).toDouble())),
            SizedBox(width: 18),
            Column(children: [
              Text(_n(target), style: TextStyle(fontFamily: 'Oswald', fontSize: 40, fontWeight: FontWeight.w700, color: gold, height: 1)),
              Text(u, style: TextStyle(fontFamily: 'JBMono', fontSize: 11, color: dim)),
            ]),
            SizedBox(width: 18),
            _round(Icons.add, () => _set(() => target += step)),
          ]),
          SizedBox(height: 12),
          PressFx(child: GestureDetector(
            onTap: () => _set(() {
              final i = bars.indexOf(bar);
              bar = bars[(i + 1) % bars.length];
              if (target < bar) target = bar;
            }),
            child: Text('PER SIDE · BAR ${_n(bar)} $u ↻', style: TextStyle(fontFamily: 'JBMono', fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1, color: dim)),
          )),
          SizedBox(height: 8),
          if (per.isEmpty)
            Text('Just the bar', style: TextStyle(color: dim))
          else
            Wrap(spacing: 6, runSpacing: 6, alignment: WrapAlignment.center, children: [
              for (final p in per)
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: Color(0xFF000000 | p[1].toInt()), borderRadius: BorderRadius.circular(8)),
                  child: Text(_n(p[0]), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: (p[1].toInt() == 0xe9e6df || p[1].toInt() == 0xe5b92e || p[1].toInt() == 0xaab2ba) ? Color(0xFF14161A) : Colors.white)),
                ),
            ]),
          if (left > .001) Padding(padding: EdgeInsets.only(top: 6), child: Text('Closest load — ${_n(left)} ${widget.unit} short with these plates', style: TextStyle(fontSize: 12, color: dim))),
          if (widget.canUse) ...[
            SizedBox(height: 12),
            PressFx(child: GestureDetector(
              onTap: () {
                PlateBus.pick.value = target;
                Navigator.pop(context);
              },
              child: Container(
                width: double.infinity,
                padding: EdgeInsets.symmetric(vertical: 14),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(14)),
                child: Text('USE THIS WEIGHT', style: TextStyle(fontFamily: 'Oswald', fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 1.4, color: ink)),
              ),
            )),
          ],
        ]),
      ),
    );
  }

  Widget _round(IconData i, VoidCallback f) => PressFx(child: GestureDetector(
        onTap: f,
        child: Container(width: 46, height: 46, decoration: BoxDecoration(color: panel2, shape: BoxShape.circle), child: Icon(i, color: txt)),
      ));
}

/// Full-screen 3D hourglass for the rest timer.
Future<void> showHourglass(BuildContext context, RestTimer timer) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (_) => _Hourglass(timer: timer),
    );

class _Hourglass extends StatefulWidget {
  _Hourglass({required this.timer});
  final RestTimer timer;
  @override
  State<_Hourglass> createState() => _HourglassState();
}

class _HourglassState extends State<_Hourglass> {
  final stage = Stage3DCtl();
  @override
  void initState() {
    super.initState();
    widget.timer.addListener(_changed);
    _push();
  }

  void _push() => stage.run('SF.setTimer(${widget.timer.endsAtMs}, ${widget.timer.total * 1000})');

  void _changed() {
    if (!widget.timer.running) {
      if (mounted) Navigator.of(context).maybePop();
      return;
    }
    _push();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.timer.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.timer;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(18, 0, 18, 18),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Center(child: _grab()),
          Text('RESTING', style: TextStyle(fontFamily: 'JBMono', fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 2, color: gold)),
          SizedBox(height: 4),
          SizedBox(height: 280, width: double.infinity, child: Stage3D(mode: 'glass', ctl: stage)),
          Text(fmtMMSS(t.remaining), style: TextStyle(fontFamily: 'JBMono', fontSize: 40, fontWeight: FontWeight.w700, color: txt)),
          SizedBox(height: 12),
          Row(children: [
            Expanded(child: PressFx(child: OutlinedButton(onPressed: () => t.add(-15), style: OutlinedButton.styleFrom(minimumSize: Size.fromHeight(48), side: BorderSide(color: line), foregroundColor: txt), child: Text('− 15s')))),
            SizedBox(width: 8),
            Expanded(child: PressFx(child: OutlinedButton(onPressed: () => t.add(15), style: OutlinedButton.styleFrom(minimumSize: Size.fromHeight(48), side: BorderSide(color: line), foregroundColor: txt), child: Text('+ 15s')))),
            SizedBox(width: 8),
            Expanded(child: PressFx(child: FilledButton(onPressed: t.stop, style: FilledButton.styleFrom(minimumSize: Size.fromHeight(48), backgroundColor: gold, foregroundColor: ink), child: Text('Skip', style: TextStyle(fontWeight: FontWeight.w800))))),
          ]),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------- stretch

const stretchFor = {'Legs': 'hamstring', 'Back': 'child', 'Chest': 'chest-clasp', 'Shoulders': 'shoulder-cross', 'Arms': 'triceps', 'Core': 'seated-twist'};
const _stretchName = {
  'hamstring': 'Hamstring stretch',
  'child': 'Child’s pose',
  'chest-clasp': 'Chest opener',
  'shoulder-cross': 'Cross-body shoulder stretch',
  'triceps': 'Triceps stretch',
  'seated-twist': 'Seated twist',
};

Future<void> showStretch(BuildContext context, String key) => _sheet(
      context,
      SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(18, 0, 18, 22),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Center(child: _grab()),
            SizedBox(height: 6),
            ClipRRect(borderRadius: BorderRadius.circular(18), child: Container(color: Colors.white, width: 200, height: 200, child: Image.asset('assets/stretch/$key.webp', fit: BoxFit.contain, errorBuilder: (_, __, ___) => SizedBox.shrink()))),
            SizedBox(height: 14),
            Text((_stretchName[key] ?? 'Stretch').toUpperCase(), style: TextStyle(fontFamily: 'Oswald', fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: 1, color: txt)),
            SizedBox(height: 6),
            Text('Hold 30 seconds, breathe slowly. Repeat on the other side.', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: dim, height: 1.4)),
          ]),
        ),
      ),
    );

/// Small barbell icon button that opens the plate calculator.
class PlateButton extends StatelessWidget {
  PlateButton({super.key, required this.unit, this.start, this.canUse = false});
  final String unit;
  final double? start;
  final bool canUse;
  @override
  Widget build(BuildContext context) => PressFx(child: GestureDetector(
        onTap: () => showPlateCalc(context, unit: unit, startWeight: start, canUse: canUse),
        child: Container(
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: line)),
          child: CustomPaint(size: Size(18, 14), painter: _BarbellIcon(dim)),
        ),
      ));
}

class _BarbellIcon extends CustomPainter {
  _BarbellIcon(this.c);
  final Color c;
  @override
  void paint(Canvas cv, Size s) {
    final p = Paint()..color = c;
    final w = s.width, h = s.height;
    RRect r(double x, double y, double ww, double hh) => RRect.fromRectAndRadius(Rect.fromLTWH(x, y, ww, hh), Radius.circular(1));
    cv.drawRRect(r(0, h * .25, w * .125, h * .5), p);
    cv.drawRRect(r(w * .17, 0, w * .125, h), p);
    cv.drawRRect(r(w * .33, h * .42, w * .34, h * .16), p);
    cv.drawRRect(r(w * .71, 0, w * .125, h), p);
    cv.drawRRect(r(w * .875, h * .25, w * .125, h * .5), p);
  }

  @override
  bool shouldRepaint(covariant _BarbellIcon o) => o.c != c;
}
