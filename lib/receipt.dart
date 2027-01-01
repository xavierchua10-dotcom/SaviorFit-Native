import 'dart:typed_data';

import 'package:flutter/material.dart' show BuildContext, ScaffoldMessenger, SnackBar, Text;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import 'ex_lib.dart';
import 'models.dart';

/// One set as plain text (the PDF fonts have no × sign).
String _set(UserData d, String name, SetEntry x) => Eff.isHold(name) ? holdSet(x.kg, x.reps, d.unit).replaceAll('\u00d7', 'x') : '${d.w(x.kg)} ${d.unit} x ${x.reps}';

String _clock(DateTime? d) {
  if (d == null) return '';
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
}

String _ascii(String s) => s.replaceAll('×', 'x').replaceAll('’', '\'').replaceAll('–', '-').replaceAll('—', '-').replaceAll('·', '-');

String _cardio(UserData d, CardioEntry c) {
  final mi = d.unit == 'lb';
  return [
    '${c.sec ~/ 60}:${(c.sec % 60).toString().padLeft(2, '0')} min',
    if (c.km != null && c.km! > 0) '${((c.km! * (mi ? 0.621371 : 1)) * 100).round() / 100} ${mi ? 'mi' : 'km'}',
    if (c.incline != null && c.incline! > 0) '${c.incline!.toStringAsFixed(c.incline! == c.incline!.roundToDouble() ? 0 : 1)}% incline',
  ].join(' - ');
}

/// The session from before this one that has the same exercise (for the Pro "vs last time" lines).
Exercise? _before(UserData d, WorkoutSession s, String name) {
  WorkoutSession? best;
  for (final x in d.done) {
    if (x.id == s.id || x.when == null || s.when == null || !x.when!.isBefore(s.when!)) continue;
    if (!x.exercises.any((e) => e.name == name && e.sets.isNotEmpty)) continue;
    if (best == null || x.when!.isAfter(best.when!)) best = x;
  }
  if (best == null) return null;
  return best.exercises.firstWhere((e) => e.name == name && e.sets.isNotEmpty);
}

Future<void> printSessionPdf(BuildContext context, UserData d, WorkoutSession s, {required bool pro}) async {
  try {
    final doc = pw.Document();
    final u = d.unit.toUpperCase();
    final mono = pw.Font.courier(), monoB = pw.Font.courierBold();
    final sans = pw.Font.helvetica(), sansB = pw.Font.helveticaBold();
    final gold = PdfColor.fromInt(0xFFB8860B);
    if (!pro) {
      pw.Widget row(String a, String b, {bool bold = false}) => pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            pw.Text(_ascii(a), style: pw.TextStyle(font: bold ? monoB : mono, fontSize: 10)),
            pw.Text(_ascii(b), style: pw.TextStyle(font: bold ? monoB : mono, fontSize: 10)),
          ]);
      final line = pw.Padding(padding: pw.EdgeInsets.symmetric(vertical: 6), child: pw.Text('-' * 42, style: pw.TextStyle(font: mono, fontSize: 9)));
      doc.addPage(pw.MultiPage(
        pageFormat: PdfPageFormat(300, 842, marginAll: 22),
        build: (ctx) => [
          pw.Center(child: pw.Text('SAVIORFIT LOGGER', style: pw.TextStyle(font: monoB, fontSize: 15))),
          pw.Center(child: pw.Text('workout receipt', style: pw.TextStyle(font: mono, fontSize: 9))),
          line,
          pw.Text(_ascii(s.name.trim().isEmpty ? 'Untitled session' : s.name.trim()), style: pw.TextStyle(font: monoB, fontSize: 12)),
          row(fmtDate(s.when), _clock(s.when)),
          line,
          for (final e in s.exercises) ...[
            pw.SizedBox(height: 4),
            pw.Text(_ascii(e.name + (e.muscle.isNotEmpty ? ' (${e.muscle})' : '')), style: pw.TextStyle(font: monoB, fontSize: 10)),
            for (int i = 0; i < e.sets.length; i++) row('${i + 1}. ${_set(d, e.name, e.sets[i])}', e.sets[i].isPR ? 'PR' : ''),
            for (int i = 0; i < e.cardioList.length; i++) row('${i + 1}. ${_cardio(d, e.cardioList[i])}', ''),
          ],
          line,
          row('Exercises', '${s.exercises.length}'),
          row('Sets', '${s.setCount}'),
          row('Total volume', '${d.vol(s.volumeKg)} ${d.unit}'),
          line,
          pw.Center(child: pw.Text('Thanks for the work.', style: pw.TextStyle(font: mono, fontSize: 9))),
          pw.Center(child: pw.Text('Logged with SaviorFit Logger', style: pw.TextStyle(font: mono, fontSize: 9))),
        ],
      ));
    } else {
      final prs = s.exercises.fold<int>(0, (a, e) => a + e.sets.where((x) => x.isPR).length);
      pw.Widget tile(String v, String l) => pw.Expanded(
            child: pw.Container(
              margin: pw.EdgeInsets.only(right: 6),
              padding: pw.EdgeInsets.symmetric(vertical: 10, horizontal: 8),
              decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400), borderRadius: pw.BorderRadius.circular(8)),
              child: pw.Column(children: [
                pw.Text(_ascii(v), style: pw.TextStyle(font: sansB, fontSize: 17)),
                pw.SizedBox(height: 2),
                pw.Text(l, style: pw.TextStyle(font: sans, fontSize: 8, color: PdfColors.grey700)),
              ]),
            ),
          );
      doc.addPage(pw.MultiPage(
        pageFormat: PdfPageFormat.a4.copyWith(marginLeft: 36, marginRight: 36, marginTop: 36, marginBottom: 36),
        build: (ctx) => [
          pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            pw.Text('SAVIORFIT LOGGER', style: pw.TextStyle(font: sansB, fontSize: 11, color: gold)),
            pw.Text('${fmtDate(s.when)}  ${_clock(s.when)}', style: pw.TextStyle(font: sans, fontSize: 10, color: PdfColors.grey700)),
          ]),
          pw.SizedBox(height: 8),
          pw.Text(_ascii(s.name.trim().isEmpty ? 'Untitled session' : s.name.trim()), style: pw.TextStyle(font: sansB, fontSize: 24)),
          pw.SizedBox(height: 12),
          pw.Row(children: [tile('${s.exercises.length}', 'EXERCISES'), tile('${s.setCount}', 'SETS'), tile('${d.vol(s.volumeKg)} ${d.unit}', 'VOLUME'), tile('$prs', 'RECORDS')]),
          pw.SizedBox(height: 14),
          for (final e in s.exercises) ...[
            pw.Container(
              margin: pw.EdgeInsets.only(bottom: 10),
              padding: pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey300), borderRadius: pw.BorderRadius.circular(8)),
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text(_ascii(e.name) + (e.muscle.isNotEmpty ? '   ${_ascii(e.muscle)}' : ''), style: pw.TextStyle(font: sansB, fontSize: 12)),
                pw.SizedBox(height: 4),
                for (int i = 0; i < e.sets.length; i++)
                  pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                    pw.Text('${i + 1}.   ${Eff.isHold(e.name) ? _set(d, e.name, e.sets[i]) : '${d.w(e.sets[i].kg)} $u  x  ${e.sets[i].reps}'}', style: pw.TextStyle(font: sans, fontSize: 10.5)),
                    pw.Text(e.sets[i].isPR ? 'PR' : '', style: pw.TextStyle(font: sansB, fontSize: 10, color: gold)),
                  ]),
                for (int i = 0; i < e.cardioList.length; i++) pw.Text('${i + 1}.   ${_cardio(d, e.cardioList[i])}', style: pw.TextStyle(font: sans, fontSize: 10.5)),
                if (!e.cardio && e.sets.isNotEmpty)
                  () {
                    final prev = _before(d, s, e.name);
                    final top = e.sets.reduce((a, b) => (a.kg * (1 + a.reps / 30)) >= (b.kg * (1 + b.reps / 30)) ? a : b);
                    String tip;
                    if (prev != null && Eff.isHold(e.name)) {
                      final now = e.sets.map((x) => x.reps).reduce((a, b) => a > b ? a : b), was = prev.sets.map((x) => x.reps).reduce((a, b) => a > b ? a : b);
                      tip = now > was
                          ? 'Longer than last time (${holdTxt(was)} -> ${holdTxt(now)}). Try 5 more seconds next time.'
                          : now < was
                              ? 'A bit shorter than last time (${holdTxt(was)}). Fine on an off day - aim to match it next session.'
                              : 'Same as last time (${holdTxt(was)}). Try 5 more seconds next time.';
                    } else if (prev == null) {
                      tip = 'First time logged - this is your baseline for next time.';
                    } else {
                      final pt = prev.sets.reduce((a, b) => (a.kg * (1 + a.reps / 30)) >= (b.kg * (1 + b.reps / 30)) ? a : b);
                      final dv = top.kg * top.reps - pt.kg * pt.reps;
                      tip = dv > 0
                          ? 'Up from last time (${d.w(pt.kg)} x ${pt.reps} -> ${d.w(top.kg)} x ${top.reps}). Keep the form and try one more rep next time.'
                          : dv < 0
                              ? 'A bit below last time (${d.w(pt.kg)} x ${pt.reps}). Fine on an off day - aim to match it next session.'
                              : 'Same as last time (${d.w(pt.kg)} x ${pt.reps}). Add a rep or a small weight jump next time.';
                    }
                    return pw.Padding(padding: pw.EdgeInsets.only(top: 6), child: pw.Text(_ascii(tip), style: pw.TextStyle(font: sans, fontSize: 9, color: PdfColors.grey700)));
                  }(),
              ]),
            ),
          ],
          pw.SizedBox(height: 6),
          pw.Center(child: pw.Text('Logged with SaviorFit Logger', style: pw.TextStyle(font: sans, fontSize: 9, color: PdfColors.grey600))),
        ],
      ));
    }
    final Uint8List bytes = await doc.save();
    final name = 'saviorfit-${s.when == null ? 'workout' : '${s.when!.year}-${s.when!.month.toString().padLeft(2, '0')}-${s.when!.day.toString().padLeft(2, '0')}'}${pro ? '-pro' : ''}.pdf';
    await Share.shareXFiles([XFile.fromData(bytes, mimeType: 'application/pdf', name: name)], fileNameOverrides: [name]);
  } catch (_) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not make the PDF.')));
  }
}
