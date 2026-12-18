import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

/// Exercise pictures, same photos and names as the web app.
class ExPic extends StatelessWidget {
  ExPic({super.key, required this.name, required this.size});
  final String name;
  final double size;

  static Map<String, String> map = {};
  static Future<void> load() async {
    final s = await rootBundle.loadString('assets/exercise_img.json');
    final m = jsonDecode(s) as Map<String, dynamic>;
    map = m.map((k, v) => MapEntry(k, '$v'));
  }

  /// Cardio has no photos, so it gets an icon tile of the same size and frame.
  static const _cardio = <String, IconData>{
    'treadmill': Icons.directions_run,
    'stationary bike': Icons.pedal_bike,
    'rowing machine': Icons.rowing,
    'elliptical': Icons.all_inclusive,
    'stair climber': Icons.stairs,
    'running (outdoor)': Icons.directions_run,
    'walking': Icons.directions_walk,
    'jump rope': Icons.swap_vert,
    'battle ropes': Icons.waves,
  };

  static bool has(String name) => map.containsKey(name) || _cardio.containsKey(name.trim().toLowerCase());
  static bool isPhoto(String name) => map.containsKey(name);

  @override
  Widget build(BuildContext context) {
    final f = map[name];
    if (f == null) {
      final ic = _cardio[name.trim().toLowerCase()];
      if (ic == null) return SizedBox.shrink();
      return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: panel2,
          borderRadius: BorderRadius.circular(size * .22),
          border: Border.all(color: gold.withOpacity(.5), width: 1.5),
        ),
        child: Icon(ic, size: size * .54, color: gold),
      );
    }
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(size * .22),
        border: Border.all(color: gold.withOpacity(.5), width: 1.5),
      ),
      child: Image.asset('assets/exercise-photos/$f', fit: BoxFit.contain, errorBuilder: (_, __, ___) => SizedBox.shrink()),
    );
  }
}
