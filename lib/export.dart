import 'dart:convert';
import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

import 'ex_lib.dart';
import 'models.dart';

String _cell(dynamic v, {bool text = false}) {
  if (v == null) return '';
  var s = '$v';
  if (text && RegExp(r'^[=+\-@\t\r]').hasMatch(s)) s = "'$s";
  if (RegExp(r'[",\r\n]').hasMatch(s)) s = '"${s.replaceAll('"', '""')}"';
  return s;
}

String _day(DateTime? d) => d == null ? '' : '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
String _time(DateTime? d) => d == null ? '' : '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Same columns as the web app's spreadsheet export. Finished workouts only.
Future<bool> exportCsv(UserData data) async {
  final head = ['Date', 'Time', 'Workout', 'Exercise', 'Muscle', 'Set', 'Type', 'Weight (${data.unit})', 'Reps', 'Seconds', 'Distance (km)', 'Incline (%)', 'PR', 'Note'];
  final rows = <String>[head.map((c) => _cell(c)).join(',')];
  var n = 0;
  final list = data.done.reversed.toList(); // oldest first
  for (final s in list) {
    for (final e in s.exercises) {
      List<dynamic> base(dynamic no, String type) => [_day(s.when), _time(s.when), s.title, e.name, e.muscle, no, type];
      String line(List<dynamic> r) => [for (int k = 0; k < r.length; k++) _cell(r[k], text: k == 2 || k == 3 || k == 4 || k == 13)].join(',');
      if (e.cardio) {
        for (int i = 0; i < e.cardioList.length; i++) {
          final c = e.cardioList[i];
          rows.add(line([...base(i + 1, 'Cardio'), '', '', c.sec, c.km == null ? '' : (c.km! * 1000).round() / 1000, c.incline ?? '', '', '']));
          n++;
        }
        continue;
      }
      final hold = Eff.isHold(e.name); // planks and other holds: the number is seconds, not reps
      for (int i = 0; i < e.warmups.length; i++) {
        final x = e.warmups[i];
        rows.add(line([...base('W${i + 1}', 'Warm-up'), (x.kg * data.factor * 100).round() / 100, hold ? '' : x.reps, hold ? x.reps : '', '', '', '', x.note ?? '']));
        n++;
      }
      for (int i = 0; i < e.sets.length; i++) {
        final x = e.sets[i];
        rows.add(line([...base(i + 1, 'Working'), (x.kg * data.factor * 100).round() / 100, hold ? '' : x.reps, hold ? x.reps : '', '', '', x.isPR ? 'Yes' : '', x.note ?? '']));
        n++;
      }
    }
  }
  if (n == 0) return false;
  final csv = '\u{FEFF}${rows.join('\r\n')}\r\n';
  final name = 'saviorfit-workouts-${_day(DateTime.now())}.csv';
  await Share.shareXFiles([XFile.fromData(Uint8List.fromList(utf8.encode(csv)), mimeType: 'text/csv', name: name)], fileNameOverrides: [name]);
  return true;
}

/// Plain text summary of one workout, to paste into any chat.
Future<void> shareWorkout(UserData data, WorkoutSession s) async {
  final b = StringBuffer('${s.title} · ${fmtDate(s.when)}\n');
  b.writeln('${s.setCount} sets · ${data.vol(s.volumeKg)} ${data.unit}\n');
  for (final e in s.exercises) {
    if (e.cardio) {
      b.writeln(e.name);
      for (final c in e.cardioList) {
        b.writeln('  ${c.sec ~/ 60}:${(c.sec % 60).toString().padLeft(2, '0')} min${c.km != null && c.km! > 0 ? ' · ${((c.km! * (data.unit == 'lb' ? 0.621371 : 1)) * 100).round() / 100} ${data.unit == 'lb' ? 'mi' : 'km'}' : ''}');
      }
      continue;
    }
    if (e.sets.isEmpty) continue;
    b.writeln(e.name);
    for (final x in e.sets) {
      b.writeln('  ${Eff.isHold(e.name) ? holdSet(x.kg, x.reps, data.unit) : '${data.w(x.kg)} ${data.unit} × ${x.reps}'}${x.isPR ? '  PR' : ''}');
    }
  }
  b.write('\nLogged with SaviorFit');
  await Share.share(b.toString());
}
