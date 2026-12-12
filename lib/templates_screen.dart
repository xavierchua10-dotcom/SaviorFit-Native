import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

class TplEx {
  TplEx(this.name, this.muscle, this.sets);
  final String name;
  final String muscle;
  final int? sets;
}

class Tpl {
  Tpl(this.key, this.label, this.category, this.exercises);
  final String key;
  final String label;
  final String category;
  final List<TplEx> exercises;
}

class Templates {
  static List<Tpl> all = [];
  static const categories = [
    ['beginner', 'Beginner', 'Simple full-body days to start with'],
    ['ppl', 'Push / Pull / Legs', 'Three-day split, A and B versions'],
    ['upperLower', 'Upper / Lower', 'Four days a week'],
    ['fullBody', 'Full body', 'Hit everything each session'],
    ['broSplit', 'Body-part split', 'One muscle group a day'],
    ['calisthenics', 'Calisthenics', 'Bodyweight training'],
  ];

  static Future<void> load() async {
    final s = await rootBundle.loadString('assets/templates.json');
    final l = jsonDecode(s) as List<dynamic>;
    all = [
      for (final t in l)
        Tpl('${t['key']}', '${t['label']}', '${t['category']}', [
          for (final e in (t['exercises'] as List)) TplEx('${e['n']}', '${e['m']}', e['s'] is num ? (e['s'] as num).toInt() : null)
        ])
    ];
  }
}

/// Pick a template. Returns it when tapped.
class TemplatesScreen extends StatelessWidget {
  const TemplatesScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(backgroundColor: bg, elevation: 0, title: const Text('TEMPLATES', style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: .5))),
      body: ListView(padding: const EdgeInsets.fromLTRB(14, 4, 14, 40), children: [
        for (final c in Templates.categories)
          if (Templates.all.any((t) => t.category == c[0]))
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: c[0] == 'beginner' ? gold.withOpacity(.5) : line)),
              child: ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                title: Text(c[1].toUpperCase(), style: const TextStyle(fontFamily: 'Oswald', fontWeight: FontWeight.w600, fontSize: 16)),
                subtitle: Text('${c[2]} · ${Templates.all.where((t) => t.category == c[0]).length} templates', style: const TextStyle(color: dim, fontSize: 12)),
                trailing: const Icon(Icons.chevron_right, color: dim),
                onTap: () async {
                  final t = await Navigator.of(context).push<Tpl>(MaterialPageRoute(builder: (_) => _CategoryScreen(cat: c[0], title: c[1])));
                  if (t != null && context.mounted) Navigator.of(context).pop(t);
                },
              ),
            ),
      ]),
    );
  }
}

class _CategoryScreen extends StatelessWidget {
  const _CategoryScreen({required this.cat, required this.title});
  final String cat;
  final String title;
  @override
  Widget build(BuildContext context) {
    final list = Templates.all.where((t) => t.category == cat).toList();
    return Scaffold(
      appBar: AppBar(backgroundColor: bg, elevation: 0, title: Text(title.toUpperCase(), style: const TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: .5))),
      body: ListView(padding: const EdgeInsets.fromLTRB(14, 4, 14, 40), children: [
        for (final t in list)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => Navigator.of(context).pop(t),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(t.label.toUpperCase(), style: const TextStyle(fontFamily: 'Oswald', fontWeight: FontWeight.w600, fontSize: 16))),
                    Text('${t.exercises.length} ex', style: const TextStyle(color: gold, fontFamily: 'JBMono', fontSize: 12, fontWeight: FontWeight.w700)),
                    const Icon(Icons.chevron_right, color: dim),
                  ]),
                  const SizedBox(height: 6),
                  for (final e in t.exercises) Padding(padding: const EdgeInsets.only(top: 2), child: Text('${e.name}${e.sets != null ? '  ·  ${e.sets} sets' : ''}', style: const TextStyle(color: dim, fontSize: 12))),
                ]),
              ),
            ),
          ),
      ]),
    );
  }
}
