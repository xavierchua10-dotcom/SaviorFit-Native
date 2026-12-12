import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'models.dart';
import 'theme.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.data, required this.onReload});
  final UserData data;
  final VoidCallback onReload;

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
          row('Units', data.unit.toUpperCase()),
        ]),
      ),
      const SizedBox(height: 16),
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
