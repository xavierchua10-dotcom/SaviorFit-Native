# Only for the preview run: sample data instead of the cloud, so no account is made or touched.
def sub(path, a, b):
    s = open(path).read()
    assert a in s, (path, a)
    open(path, 'w').write(s.replace(a, b, 1))

sub('lib/shell.dart', "import 'add_sheet.dart';\n", "import 'add_sheet.dart';\nimport 'demo_data.dart';\n")
s = open('lib/shell.dart').read()
a = s.index('  Future<void> _firstRun() async {')
b = s.index('  bool _safetyChecked = false;')
s = s[:a] + '  Future<void> _firstRun() async => reload();\n\n' + s[b:]
a = s.index('  Future<void> reload() async {')
b = s.index('  @override\n  void dispose() {')
s = s[:a] + '  Future<void> reload() async {\n    setState(() {\n      data = demoData();\n      loading = false;\n    });\n  }\n\n' + s[b:]
open('lib/shell.dart', 'w').write(s)
sub('lib/profile_hero.dart', 'FirebaseAuth.instance.currentUser?.email ?? d.email', 'd.email')

sub('lib/pro.dart', 'FirebaseAuth.instance.currentUser?.isAnonymous ?? false', 'false')

open('lib/demo_data.dart', 'w').write(r"""
import 'models.dart';

bool demoOpenWorkout = false;

Map<String, dynamic> _ex(String id, String name, String muscle, double kg, int reps) => {
      'id': id, 'name': name, 'muscle': muscle,
      'sets': [for (var i = 0; i < 3; i++) {'id': '$id-$i', 'weightKg': kg, 'reps': reps}],
    };

UserData demoData() {
  final now = DateTime.now();
  Map<String, dynamic> session(String id, int ago, String name, List<Map<String, dynamic>> ex, {String status = 'done'}) =>
      {'id': id, 'name': name, 'date': now.subtract(Duration(days: ago)).toIso8601String(), 'status': status, 'exercises': ex};
  final maps = <Map<String, dynamic>>[
    if (demoOpenWorkout) session('open', 0, 'Push Day', [_ex('o1', 'Barbell Bench Press', 'Chest', 60, 8)], status: 'active'),
    for (var w = 0; w < 5; w++) ...[
      session('p$w', 5 + w * 7, 'Push Day', [_ex('a$w', 'Barbell Bench Press', 'Chest', 60.0 - w * 2.5, 8), _ex('b$w', 'Barbell Shoulder Press', 'Shoulders', 30, 10)]),
      session('l$w', 3 + w * 7, 'Leg Day', [_ex('c$w', 'Back Squat', 'Quads', 90.0 - w * 2.5, 6)]),
    ],
  ];
  return UserData(
    unit: 'kg',
    tier: 'free',
    email: 'lifter@example.com',
    sessions: [for (final m in maps) WorkoutSession.fromMap(m)],
    routines: parseRoutines([
      {'id': 'r1', 'name': 'Push Day', 'exercises': [{'name': 'Barbell Bench Press', 'muscle': 'Chest'}, {'name': 'Barbell Shoulder Press', 'muscle': 'Shoulders'}]},
      {'id': 'r2', 'name': 'Leg Day', 'exercises': [{'name': 'Back Squat', 'muscle': 'Quads'}]},
    ]),
    rawSettings: const {'bodyweightKg': 70},
  );
}
""")
