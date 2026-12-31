import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ex_pic.dart';
import 'theme.dart';
import 'widgets.dart';

class LibEx {
  LibEx(this.name, this.muscle, this.equipment, {this.cardio = false});
  final String name;
  final String muscle;
  final String equipment;
  final bool cardio;
}

/// Cardio machines and activities. Same list as the web app. incline: shows an incline box. dist: shows a distance box.
class CardioInfo {
  const CardioInfo(this.name, this.equipment, {this.incline = false, this.dist = true, this.met = 6});
  final double met;
  final String name;
  final String equipment;
  final bool incline;
  final bool dist;
}

const cardioLibrary = [
  CardioInfo('Treadmill', 'Machine', met: 8, incline: true),
  CardioInfo('Stationary Bike', 'Machine', met: 7),
  CardioInfo('Rowing Machine', 'Machine', met: 7),
  CardioInfo('Elliptical', 'Machine', met: 5),
  CardioInfo('Stair Climber', 'Machine', met: 8, dist: false),
  CardioInfo('Running (Outdoor)', 'Outdoor', met: 9.8),
  CardioInfo('Walking', 'Outdoor', met: 3.5),
  CardioInfo('Jump Rope', 'Bodyweight', met: 11, dist: false),
  CardioInfo('Battle Ropes', 'Rope', met: 10, dist: false),
];

CardioInfo? cardioInfoFor(String name) {
  final k = name.trim().toLowerCase();
  for (final c in cardioLibrary) {
    if (c.name.toLowerCase() == k) return c;
  }
  return null;
}

class ExLib {
  static List<LibEx> all = [];
  static Future<void> load() async {
    final s = await rootBundle.loadString('assets/exercise_library.json');
    final l = jsonDecode(s) as List<dynamic>;
    all = [for (final x in l) LibEx('${x['n']}', '${x['m']}', '${x['e']}')];
    final bwSet = <String>{}, holdSet = <String>{};
    for (final x in l) {
      final k = '${x['n']}'.toLowerCase();
      if ('${x['e']}' == 'Bodyweight') bwSet.add(k);
      if (x['h'] == 1) holdSet.add(k);
    }
    Eff._bwNames = bwSet;
    Eff._holdNames = holdSet;
  }
}

/// Same rule as the web app: a bodyweight exercise counts your bodyweight plus the weight you logged.
class Eff {
  static double bw = 0;
  static Set<String> _bwNames = {};
  static Set<String> _holdNames = {};
  static bool isBw(String name) => _bwNames.contains(name.trim().toLowerCase());
  static bool isHold(String name) => _holdNames.contains(name.trim().toLowerCase());
  static double load(String name, double kg) => bw > 0 && isBw(name) ? kg + bw : kg;
}

/// Full-screen Add Exercise, like the web app: search, muscle pills, filters and a picture grid.
Future<LibEx?> pickExercise(BuildContext context, {String? type}) {
  return Navigator.of(context).push<LibEx>(MaterialPageRoute(builder: (_) => ExerciseSearchScreen(type: type)));
}

/// Same screen with "Select several": returns every exercise ticked (or the one tapped).
Future<List<LibEx>> pickExercises(BuildContext context) async {
  final r = await Navigator.of(context).push<Object>(MaterialPageRoute(builder: (_) => ExerciseSearchScreen(multi: true)));
  if (r is LibEx) return [r];
  if (r is List<LibEx>) return r;
  return [];
}

const _pillGroups = [
  ['Chest', 'Chest'],
  ['Back', 'Back,Traps'],
  ['Legs', 'Quads,Hamstrings,Glutes,Calves'],
  ['Shoulders', 'Shoulders'],
  ['Arms', 'Biceps,Triceps,Forearms'],
  ['Core', 'Abs'],
];

const _muscleImg = {
  'Chest': 'chest', 'Back': 'back', 'Quads': 'quads', 'Abs': 'abs', 'Shoulders': 'shoulders', 'Glutes': 'glutes', 'Triceps': 'triceps',
  'Biceps': 'biceps', 'Hamstrings': 'hamstrings', 'Forearms': 'forearms', 'Traps': 'traps', 'Calves': 'calves',
};

class ExerciseSearchScreen extends StatefulWidget {
  ExerciseSearchScreen({super.key, this.multi = false, this.type});
  final bool multi;
  final String? type; // open already filtered, e.g. 'cardio'
  @override
  State<ExerciseSearchScreen> createState() => _ExerciseSearchState();
}

/// Short forms, plurals and common typos people type. Same list as the web app.
const _searchAliases = {
  'dumbell': 'dumbbell', 'dumbells': 'dumbbell', 'dumbbells': 'dumbbell', 'barbel': 'barbell', 'barbels': 'barbell', 'barbells': 'barbell',
  'ohp': 'shoulder', 'rdl': 'romanian', 'db': 'dumbbell', 'bb': 'barbell', 'dl': 'deadlift', 'sldl': 'stiff-leg', 'sdl': 'sumo', 'bss': 'bulgarian', 'cgbp': 'close',
  'flys': 'fly', 'flyes': 'fly', 'pushups': 'push-ups', 'pullups': 'pull-ups', 'ezbar': 'ez-bar',
  'curls': 'curl', 'presses': 'press', 'rows': 'row', 'raises': 'raise', 'extensions': 'extension', 'lunges': 'lunge', 'squats': 'squat',
  'shrugs': 'shrug', 'kickbacks': 'kickback', 'pushdowns': 'pushdown', 'thrusts': 'thrust', 'twists': 'twist',
};

/// True when every word typed is in the exercise's name, muscle or equipment, in any order. Short forms only look at
/// the name, so 'ohp' finds shoulder presses and not every shoulder exercise.
bool searchHit(String query, String name, String rest) {
  final h = name.toLowerCase(), o = rest.toLowerCase();
  for (final w in query.trim().toLowerCase().split(RegExp(r'\s+'))) {
    if (w.isNotEmpty && !h.contains(w) && !h.contains(_searchAliases[w] ?? w) && !o.contains(w)) return false;
  }
  return true;
}

class _ExerciseSearchState extends State<ExerciseSearchScreen> {
  final ctl = TextEditingController();
  String q = '';
  String pill = ''; // '' = All, else the pill label
  bool panelOpen = false;
  bool multiOn = false;
  final List<LibEx> picks = [];
  final Set<String> fTypes = {}, fMuscles = {}, fEquip = {};

  @override
  void initState() {
    super.initState();
    if (widget.type != null) fTypes.add(widget.type!);
  }

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  List<String> _pillMuscles() {
    for (final g in _pillGroups) {
      if (g[0] == pill) return g[1].split(',');
    }
    return const [];
  }

  bool get _filtered => fTypes.isNotEmpty || fMuscles.isNotEmpty || fEquip.isNotEmpty;

  bool _isCal(LibEx e) => e.equipment == 'Bodyweight';

  List<LibEx> _strength() {
    final pm = _pillMuscles();
    final showStrength = fTypes.isEmpty || fTypes.contains('strength') || fTypes.contains('calisthenics');
    if (!showStrength) return [];
    final calOnly = fTypes.contains('calisthenics') && !fTypes.contains('strength');
    return ExLib.all.where((e) {
      if (pm.isNotEmpty && !pm.contains(e.muscle)) return false;
      if (fMuscles.isNotEmpty && !fMuscles.contains(e.muscle)) return false;
      if (fEquip.isNotEmpty && !fEquip.contains(e.equipment)) return false;
      if (calOnly && !_isCal(e)) return false;
      if (!searchHit(q, e.name, '${e.muscle} ${e.equipment}')) return false;
      return true;
    }).toList();
  }

  List<LibEx> _cardio() {
    if (pill.isNotEmpty || fMuscles.isNotEmpty) return [];
    if (fTypes.isNotEmpty && !fTypes.contains('cardio')) return [];
    return [
      for (final c in cardioLibrary)
        if ((fEquip.isEmpty || fEquip.contains(c.equipment)) && searchHit(q, c.name, 'cardio ${c.equipment}'))
          LibEx(c.name, 'Cardio', c.equipment, cardio: true)
    ];
  }

  Widget _pic(LibEx e) {
    if (ExPic.has(e.name)) return ExPic(name: e.name, size: 84);
    final m = _muscleImg[e.muscle];
    return Container(
      width: 84,
      height: 84,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: gold.withOpacity(.35), width: 1.5)),
      child: e.cardio || m == null ? Icon(Icons.directions_run, color: gold, size: 34) : Image.asset('assets/muscles/$m.png', fit: BoxFit.cover, errorBuilder: (_, __, ___) => SizedBox.shrink()),
    );
  }

  int _pickAt(LibEx e) => picks.indexWhere((x) => x.name == e.name);

  Widget _item(LibEx e) => PressFx(child: GestureDetector(
        onTap: () {
          if (!multiOn) return Navigator.pop(context, e);
          setState(() {
            final i = _pickAt(e);
            if (i >= 0) {
              picks.removeAt(i);
            } else {
              picks.add(e);
            }
          });
        },
        child: Container(
          padding: EdgeInsets.all(10),
          decoration: BoxDecoration(color: _pickAt(e) >= 0 ? gold.withOpacity(.14) : panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: _pickAt(e) >= 0 ? gold : line, width: _pickAt(e) >= 0 ? 2 : 1)),
          child: Column(children: [
            _pic(e),
            SizedBox(height: 8),
            Expanded(child: Text(e.name, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, height: 1.2, color: txt))),
            SizedBox(height: 4),
            Container(
              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: panel3, borderRadius: BorderRadius.circular(10)),
              child: Text(e.equipment, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: dim)),
            ),
          ]),
        ),
      ));

  Widget _grid(List<LibEx> l) => GridView.count(
        shrinkWrap: true,
        physics: NeverScrollableScrollPhysics(),
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: .86,
        children: [for (final e in l) _item(e)],
      );

  Widget _head(String t, int n) => Padding(
        padding: EdgeInsets.fromLTRB(2, 16, 2, 8),
        child: Row(children: [
          Text(t.toUpperCase(), style: TextStyle(fontFamily: 'Oswald', fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 1.2, color: dim)),
          Spacer(),
          Text('$n', style: TextStyle(fontFamily: 'JBMono', fontSize: 11, color: faint)),
        ]),
      );

  Widget _chip(String t, bool on, VoidCallback f) => PressFx(child: GestureDetector(
        onTap: f,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(color: on ? gold : panel, borderRadius: BorderRadius.circular(99), border: Border.all(color: on ? gold : line)),
          child: Text(t, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: on ? Color(0xFF1C1500) : dim)),
        ),
      ));

  Widget _filterPanel() {
    final muscles = ExLib.all.map((e) => e.muscle).toSet().toList()..sort();
    final equip = {...ExLib.all.map((e) => e.equipment), ...cardioLibrary.map((c) => c.equipment)}.toList()..sort();
    Widget group(String t, List<String> items, Set<String> sel, {Map<String, String>? labels, bool guide = false}) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: EdgeInsets.only(top: 10, bottom: 6),
            child: Row(children: [
              Text(t, style: TextStyle(fontFamily: 'JBMono', fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1.2, color: faint)),
              if (guide) ...[
                SizedBox(width: 8),
                PressFx(child: GestureDetector(
                  onTap: () => showEquipmentGuide(context),
                  child: Container(width: 20, height: 20, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: gold.withOpacity(.6))), child: Text('?', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: gold, height: 1))),
                )),
              ],
            ]),
          ),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final i in items) _chip(labels?[i] ?? i, sel.contains(i), () => setState(() => sel.contains(i) ? sel.remove(i) : sel.add(i)))
          ]),
        ]);
    return Container(
      margin: EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: EdgeInsets.fromLTRB(14, 4, 14, 14),
      decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        group('TYPE', ['strength', 'cardio', 'calisthenics'], fTypes, labels: {'strength': 'Strength', 'cardio': 'Cardio', 'calisthenics': 'Calisthenics'}),
        group('MUSCLE', muscles, fMuscles),
        group('EQUIPMENT', equip, fEquip, guide: true),
        if (_filtered)
          Padding(
            padding: EdgeInsets.only(top: 10),
            child: PressFx(child: GestureDetector(
              onTap: () => setState(() {
                fTypes.clear();
                fMuscles.clear();
                fEquip.clear();
              }),
              child: Text('Clear filters', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: gold)),
            )),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ql = q.trim().toLowerCase();
    final strength = _strength();
    final cardio = _cardio();
    final total = ExLib.all.length + cardioLibrary.length;
    final exact = ExLib.all.any((e) => e.name.toLowerCase() == ql) || cardioLibrary.any((e) => e.name.toLowerCase() == ql);
    final body = <Widget>[];
    if (ql.isNotEmpty && !exact) {
      body.add(PressFx(child: GestureDetector(
        onTap: () {
          final c = LibEx(q.trim(), '', '');
          if (!multiOn) return Navigator.pop(context, c);
          setState(() {
            if (_pickAt(c) < 0) picks.add(c);
            ctl.clear();
            q = '';
          });
        },
        child: Container(
          margin: EdgeInsets.only(top: 6, bottom: 4),
          padding: EdgeInsets.all(14),
          decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(14), border: Border.all(color: goldDim)),
          child: Row(children: [
            Icon(Icons.add_circle_outline, color: gold),
            SizedBox(width: 10),
            Expanded(child: Text('Use “${q.trim()}”', style: TextStyle(fontWeight: FontWeight.w600, color: txt))),
          ]),
        ),
      )));
    }
    final flat = ql.isNotEmpty || pill.isNotEmpty || _filtered;
    if (flat) {
      final all = [...strength, ...cardio];
      if (all.isEmpty) body.add(Padding(padding: EdgeInsets.all(30), child: Center(child: Text('No exercise found', style: TextStyle(color: dim)))));
      if (all.isNotEmpty) {
        body.add(_head('${all.length} exercises', all.length));
        body.add(_grid(all));
      }
    } else {
      final groups = <String, List<LibEx>>{};
      for (final e in strength) {
        groups.putIfAbsent(e.muscle, () => []).add(e);
      }
      for (final m in ['Chest', 'Back', 'Shoulders', 'Biceps', 'Triceps', 'Forearms', 'Quads', 'Hamstrings', 'Glutes', 'Calves', 'Abs', 'Traps']) {
        final l = groups[m];
        if (l == null || l.isEmpty) continue;
        body.add(_head(m, l.length));
        body.add(_grid(l));
      }
      if (cardio.isNotEmpty) {
        body.add(_head('Cardio', cardio.length));
        body.add(_grid(cardio));
      }
    }
    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: EdgeInsets.fromLTRB(6, 8, 12, 8),
            child: Row(children: [
              PressFx(child: IconButton(onPressed: () => Navigator.pop(context), icon: Icon(Icons.arrow_back, color: txt))),
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: TextField(
                    controller: ctl,
                    onChanged: (v) => setState(() => q = v),
                    style: TextStyle(color: txt),
                    decoration: InputDecoration(
                      hintText: 'Search exercises',
                      hintStyle: TextStyle(color: faint),
                      prefixIcon: Icon(Icons.search, color: dim),
                      suffixIcon: q.isEmpty ? null : PressFx(child: IconButton(icon: Icon(Icons.close, color: dim, size: 18), onPressed: () => setState(() {
                            ctl.clear();
                            q = '';
                          }))),
                      filled: true,
                      fillColor: panel2,
                      contentPadding: EdgeInsets.zero,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                    ),
                  ),
                ),
              ),
              if (widget.multi) ...[
                SizedBox(width: 8),
                PressFx(child: GestureDetector(
                  onTap: () => setState(() {
                    multiOn = !multiOn;
                    if (!multiOn) picks.clear();
                  }),
                  child: Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(color: multiOn ? gold.withOpacity(.18) : panel2, borderRadius: BorderRadius.circular(14), border: Border.all(color: multiOn ? gold : line)),
                    child: Icon(Icons.checklist, color: multiOn ? gold : dim, size: 21),
                  ),
                )),
              ],
              SizedBox(width: 8),
              PressFx(child: GestureDetector(
                onTap: () => setState(() => panelOpen = !panelOpen),
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(color: panelOpen || _filtered ? gold.withOpacity(.18) : panel2, borderRadius: BorderRadius.circular(14), border: Border.all(color: panelOpen || _filtered ? gold : line)),
                  child: Icon(Icons.tune, color: panelOpen || _filtered ? gold : dim, size: 20),
                ),
              )),
            ]),
          ),
          SizedBox(
            height: 46,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: 16),
              children: [
                _pillBtn('All', total, pill.isEmpty),
                for (final g in _pillGroups)
                  _pillBtn(g[0], ExLib.all.where((e) => g[1].split(',').contains(e.muscle)).length, pill == g[0]),
              ],
            ),
          ),
          if (panelOpen) Flexible(flex: 0, child: SingleChildScrollView(child: _filterPanel())),
          Expanded(
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.fromLTRB(16, 0, 16, 30),
              children: body,
            ),
          ),
          if (multiOn && picks.isNotEmpty)
            Container(
              padding: EdgeInsets.fromLTRB(16, 10, 16, 12),
              decoration: BoxDecoration(color: panel, border: Border(top: BorderSide(color: line))),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: PressFx(child: FilledButton(
                  onPressed: () => Navigator.pop(context, List<LibEx>.from(picks)),
                  style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Color(0xFF1C1500), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                  child: Text('ADD ${picks.length} EXERCISE${picks.length == 1 ? '' : 'S'}', style: TextStyle(fontFamily: 'Oswald', fontWeight: FontWeight.w700, letterSpacing: .8, fontSize: 15)),
                )),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _pillBtn(String t, int n, bool on) => Padding(
        padding: EdgeInsets.only(right: 8, bottom: 6, top: 2),
        child: PressFx(child: GestureDetector(
          onTap: () => setState(() => pill = on ? '' : (t == 'All' ? '' : t)),
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: on ? gold : panel, borderRadius: BorderRadius.circular(99), border: Border.all(color: on ? gold : line)),
            child: Row(children: [
              Text(t, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: on ? Color(0xFF1C1500) : dim)),
              SizedBox(width: 6),
              Text('$n', style: TextStyle(fontSize: 11, color: (on ? Color(0xFF1C1500) : dim).withOpacity(.7))),
            ]),
          ),
        )),
      );
}


/// "What does each equipment type look like?" reference picture (same image as the web app).
Future<void> showEquipmentGuide(BuildContext context) => showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: panel,
        insetPadding: EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: EdgeInsets.fromLTRB(18, 14, 8, 6),
            child: Row(children: [
              Expanded(child: Text('EQUIPMENT GUIDE', style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: .6, color: txt))),
              PressFx(child: IconButton(onPressed: () => Navigator.pop(ctx), icon: Icon(Icons.close, color: dim))),
            ]),
          ),
          Flexible(
            child: SingleChildScrollView(
              child: Padding(
                padding: EdgeInsets.fromLTRB(14, 0, 14, 16),
                child: ClipRRect(borderRadius: BorderRadius.circular(12), child: InteractiveViewer(child: Image.asset('assets/equipment-guide.jpg', fit: BoxFit.contain))),
              ),
            ),
          ),
        ]),
      ),
    );
