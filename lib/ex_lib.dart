import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ex_pic.dart';
import 'theme.dart';

class LibEx {
  LibEx(this.name, this.muscle, this.equipment, {this.cardio = false});
  final String name;
  final String muscle;
  final String equipment;
  final bool cardio;
}

/// Cardio machines and activities. Same list as the web app. incline: shows an incline box. dist: shows a distance box.
class CardioInfo {
  const CardioInfo(this.name, this.equipment, {this.incline = false, this.dist = true});
  final String name;
  final String equipment;
  final bool incline;
  final bool dist;
}

const cardioLibrary = [
  CardioInfo('Treadmill', 'Machine', incline: true),
  CardioInfo('Stationary Bike', 'Machine'),
  CardioInfo('Rowing Machine', 'Machine'),
  CardioInfo('Elliptical', 'Machine'),
  CardioInfo('Stair Climber', 'Machine', dist: false),
  CardioInfo('Running (Outdoor)', 'Outdoor'),
  CardioInfo('Walking', 'Outdoor'),
  CardioInfo('Jump Rope', 'Bodyweight', dist: false),
  CardioInfo('Battle Ropes', 'Rope', dist: false),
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
  }
}

/// Bottom sheet: search the same exercise library as the web app. Returns the chosen exercise.
Future<LibEx?> pickExercise(BuildContext context) {
  return showModalBottomSheet<LibEx>(
    context: context,
    isScrollControlled: true,
    backgroundColor: panel,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (ctx) => const _Picker(),
  );
}

class _Picker extends StatefulWidget {
  const _Picker();
  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final ql = q.trim().toLowerCase();
    final cardioMatches = [
      for (final c in cardioLibrary)
        if (ql.isEmpty || c.name.toLowerCase().contains(ql) || 'cardio'.contains(ql) || c.equipment.toLowerCase().contains(ql)) LibEx(c.name, 'Cardio', c.equipment, cardio: true)
    ];
    final matches = ExLib.all.where((e) => ql.isEmpty || e.name.toLowerCase().contains(ql) || e.muscle.toLowerCase().contains(ql) || e.equipment.toLowerCase().contains(ql)).take(80).toList();
    final exact = ExLib.all.any((e) => e.name.toLowerCase() == ql) || cardioLibrary.any((e) => e.name.toLowerCase() == ql);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * .8,
        child: Column(children: [
          const SizedBox(height: 10),
          Container(width: 40, height: 4, decoration: BoxDecoration(color: line, borderRadius: BorderRadius.circular(4))),
          Padding(
            padding: const EdgeInsets.all(14),
            child: TextField(
              autofocus: false,
              onChanged: (v) => setState(() => q = v),
              decoration: InputDecoration(
                hintText: 'Search exercises',
                prefixIcon: const Icon(Icons.search, color: dim),
                filled: true,
                fillColor: panel2,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              ),
            ),
          ),
          Expanded(
            child: ListView(children: [
              if (ql.isNotEmpty && !exact)
                ListTile(
                  leading: const Icon(Icons.add_circle_outline, color: gold),
                  title: Text('Add "${q.trim()}" as a custom exercise'),
                  onTap: () => Navigator.pop(context, LibEx(q.trim(), '', '')),
                ),
              for (final e in [...cardioMatches, ...matches])
                ListTile(
                  leading: e.cardio ? const SizedBox(width: 44, height: 44, child: Icon(Icons.favorite_border, color: gold)) : (ExPic.has(e.name) ? ExPic(name: e.name, size: 44) : const SizedBox(width: 44, height: 44)),
                  title: Text(e.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  subtitle: Text('${e.muscle} · ${e.equipment}', style: const TextStyle(color: dim, fontSize: 12)),
                  onTap: () => Navigator.pop(context, e),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}
