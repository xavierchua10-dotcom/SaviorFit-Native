import 'dart:convert';

import 'package:flutter/material.dart';
import 'widgets.dart';
import 'body_stage.dart';
import 'hero_tile.dart';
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

/// Pick a template: all of them in one list. Tap one to see it, then start it. Returns the one you start.
class TemplatesScreen extends StatelessWidget {
  TemplatesScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Templates')),
      body: ListView(padding: EdgeInsets.fromLTRB(16, 0, 16, 40), children: [
        for (final c in Templates.categories)
          if (Templates.all.any((t) => t.category == c[0])) ...[
            SectionTitle(c[1], top: 20),
            Transform.translate(offset: Offset(0, -6), child: Padding(padding: EdgeInsets.only(left: 4), child: Text(c[2], style: TextStyle(fontSize: 15, color: dim)))),
            for (final t in Templates.all.where((t) => t.category == c[0]))
              ListRow(
                pic: t.exercises.isEmpty ? null : t.exercises.first.name,
                title: t.label,
                sub: '${t.exercises.length} exercises, ${muscleWords([for (final e in t.exercises) e.muscle]).toLowerCase()}',
                onTap: () => showTemplate(context, t, () => Navigator.of(context).pop(t)),
              ),
          ],
      ]),
    );
  }
}

/// One template with the muscles it trains. [onStart] runs after this page closes.
Future<void> showTemplate(BuildContext context, Tpl t, VoidCallback onStart) async {
  final go = await Navigator.of(context).push<bool>(MaterialPageRoute(
    builder: (ctx) => Scaffold(
      appBar: AppBar(title: Text(t.label)),
      body: Column(children: [
        Expanded(
          child: ListView(padding: EdgeInsets.fromLTRB(16, 0, 16, 20), children: [
            SizedBox(height: 250, child: BodyStage(id: t.key, look: lookOf([for (final e in t.exercises) (e.muscle, e.sets ?? 3)]), fill: .92)),
            SizedBox(height: 12),
            for (final e in t.exercises) ListRow(pic: e.name, title: e.name, sub: [if (e.sets != null) '${e.sets} sets', e.muscle.toLowerCase()].join(', ')),
          ]),
        ),
        SafeArea(top: false, child: Padding(padding: EdgeInsets.fromLTRB(16, 10, 16, 14), child: SizedBox(width: double.infinity, child: TileBtn('Start ${t.label}', onTap: () => Navigator.pop(ctx, true))))),
      ]),
    ),
  ));
  if (go == true && context.mounted) onStart();
}
