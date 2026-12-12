import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

/// Exercise pictures, same photos and names as the web app.
class ExPic extends StatelessWidget {
  const ExPic({super.key, required this.name, required this.size});
  final String name;
  final double size;

  static Map<String, String> map = {};
  static Future<void> load() async {
    final s = await rootBundle.loadString('assets/exercise_img.json');
    final m = jsonDecode(s) as Map<String, dynamic>;
    map = m.map((k, v) => MapEntry(k, '$v'));
  }

  static bool has(String name) => map.containsKey(name);

  @override
  Widget build(BuildContext context) {
    final f = map[name];
    if (f == null) return const SizedBox.shrink();
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(size * .22),
        border: Border.all(color: gold.withOpacity(.5), width: 1.5),
      ),
      child: Image.asset('assets/exercise-photos/$f', fit: BoxFit.contain, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
    );
  }
}
