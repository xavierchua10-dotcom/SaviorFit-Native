import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'export.dart';
import 'models.dart';
import 'repo.dart';
import 'theme.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.data, required this.uid, required this.onData, required this.onReload});
  final UserData data;
  final String uid;
  final void Function(UserData) onData;
  final VoidCallback onReload;
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool busy = false;
  UserData get data => widget.data;
  VoidCallback get onReload => widget.onReload;

  Future<void> _save(String key, dynamic value, UserData next) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await Repo(widget.uid).setSetting(key, value);
      widget.onData(next);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not save. Check your internet.')));
      }
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final name = data.email.contains('@') ? data.email.split('@').first : 'You';
    Widget row(String a, String b) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(a, style: const TextStyle(color: dim)),
            Text(b, style: const TextStyle(fontWeight: FontWeight.w700)),
          ]),
        );
    return ListView(padding: const EdgeInsets.fromLTRB(14, 16, 14, 130), children: [
      const Text('PROFILE', style: TextStyle(fontFamily: 'Oswald', fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: 1)),
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
        child: Row(children: [
          CircleAvatar(radius: 26, backgroundColor: gold, child: Text(name.isEmpty ? '?' : name[0].toUpperCase(), style: const TextStyle(color: Colors.black, fontSize: 22, fontWeight: FontWeight.w800))),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              Text(data.email, style: const TextStyle(color: dim, fontSize: 12), overflow: TextOverflow.ellipsis),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
        child: Column(children: [
          row('Workouts', '${data.done.length}'),
          row('Plan', data.tier.toUpperCase()),
        ]),
      ),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('SETTINGS', style: TextStyle(color: dim, fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            const Text('Units', style: TextStyle(fontWeight: FontWeight.w600)),
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [ButtonSegment(value: 'kg', label: Text('kg')), ButtonSegment(value: 'lb', label: Text('lb'))],
              selected: {data.unit},
              onSelectionChanged: busy ? null : (v) => _save('unit', v.first, data.copyWith(unit: v.first)),
            ),
          ]),
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            const Text('Rest timer', style: TextStyle(fontWeight: FontWeight.w600)),
            Row(children: [
              IconButton(
                onPressed: busy || data.restSeconds <= 15 ? null : () => _save('restTimerDefaultSeconds', data.restSeconds - 15, data.copyWith(restSeconds: data.restSeconds - 15)),
                icon: const Icon(Icons.remove_circle_outline, color: dim),
              ),
              SizedBox(width: 48, child: Text('${data.restSeconds ~/ 60}:${(data.restSeconds % 60).toString().padLeft(2, '0')}', textAlign: TextAlign.center, style: const TextStyle(fontFamily: 'JBMono', fontWeight: FontWeight.w700, color: gold))),
              IconButton(
                onPressed: busy || data.restSeconds >= 600 ? null : () => _save('restTimerDefaultSeconds', data.restSeconds + 15, data.copyWith(restSeconds: data.restSeconds + 15)),
                icon: const Icon(Icons.add_circle_outline, color: dim),
              ),
            ]),
          ]),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            const Text('Start rest after each set', style: TextStyle(fontWeight: FontWeight.w600)),
            Switch(
              value: data.restAuto,
              activeColor: gold,
              onChanged: busy ? null : (v) => _save('restTimerAutoStart', v, data.copyWith(restAuto: v)),
            ),
          ]),
        ]),
      ),
      const SizedBox(height: 16),
      OutlinedButton(
        onPressed: () async {
          final ok = await exportCsv(data);
          if (!ok && context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No finished workouts to export yet.')));
        },
        style: OutlinedButton.styleFrom(foregroundColor: gold, side: BorderSide(color: gold.withOpacity(.5)), minimumSize: const Size.fromHeight(46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
        child: const Text('Export workouts (CSV)'),
      ),
      const SizedBox(height: 8),
      OutlinedButton(
        onPressed: onReload,
        style: OutlinedButton.styleFrom(foregroundColor: gold, side: BorderSide(color: gold.withOpacity(.5)), minimumSize: const Size.fromHeight(46), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
        child: const Text('Refresh data'),
      ),
      const SizedBox(height: 8),
      TextButton(onPressed: () => FirebaseAuth.instance.signOut(), child: const Text('Sign out', style: TextStyle(color: dim))),
    ]);
  }
}
