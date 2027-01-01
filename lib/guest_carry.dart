import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'gyms.dart';
import 'repo.dart';
import 'safety.dart';
import 'theme.dart';
import 'widgets.dart';

/// A guest who logs in to an account they already have: their guest workouts come along.
/// They are written to this phone BEFORE the login changes, and stay there until the account has them.
class GuestCarry {
  static const _key = 'guest_carry_v1';
  static Completer<void>? _switching;

  /// Done once a login that is being switched has finished (so nothing is asked on top of the login page).
  static Future<void> ready() => _switching?.future ?? Future.value();

  /// Runs [login]. For a guest, the guest workouts are kept on the phone first; if that fails, nobody is logged in.
  static Future<UserCredential> signIn(Future<UserCredential> Function() login) async {
    final guest = FirebaseAuth.instance.currentUser;
    if (guest == null || !guest.isAnonymous) return login();
    final done = _switching = Completer<void>();
    try {
      final p = await SharedPreferences.getInstance();
      final kept = await _pack(guest.uid);
      kept == null ? await p.remove(_key) : await p.setString(_key, jsonEncode(kept));
      try {
        final r = await login();
        if (kept != null) await p.setString(_key, jsonEncode({...kept, 'to': r.user?.uid}));
        return r;
      } catch (_) {
        // wrong password and so on: still the same guest, with everything in place
        if (FirebaseAuth.instance.currentUser?.uid == guest.uid) await p.remove(_key);
        rethrow;
      }
    } finally {
      done.complete();
    }
  }

  static Future<Map<String, dynamic>?> _pack(String uid) async {
    try {
      await Repo.idle(); // a set saved a moment ago must be in
      final raw = await Repo(uid).fetchRaw().timeout(const Duration(seconds: 15));
      final sessions = Repo.withWork(raw.sessions);
      if (sessions.isEmpty && raw.routines.isEmpty) return null;
      await GymStore.load();
      return {
        'from': uid,
        'sessions': sessions,
        'routines': raw.routines,
        'gyms': [for (final g in GymStore.list.value) g.toJson()],
        'gymSpots': await GymPlaces.export(),
      };
    } catch (_) {
      throw SaveException('Could not read your guest workouts, so you are not logged in yet. Check your internet and try again.');
    }
  }

  static String _n(int n, String one) => '$n $one${n == 1 ? '' : 's'}';

  /// Asks once whether to add them. Closing the box without an answer asks again next time the app opens.
  static Future<void> offer(BuildContext context, String uid, {required bool strength, required Future<void> Function() reload}) async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key);
    if (raw == null) return;
    Map j;
    List<dynamic> ss, rr;
    try {
      j = jsonDecode(raw) as Map;
      ss = j['sessions'] as List;
      rr = j['routines'] as List;
    } catch (_) {
      await p.remove(_key);
      return;
    }
    if (j['from'] == uid) {
      await p.remove(_key); // the guest became this account, so everything is already here
      return;
    }
    if (j['to'] != null && j['to'] != uid) return; // meant for another account
    if (!context.mounted) return;
    final what = [if (ss.isNotEmpty) _n(ss.length, 'workout'), if (rr.isNotEmpty) _n(rr.length, 'routine')].join(' and ');
    final yes = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: Text('Add your guest workouts?'),
        content: Text('You saved $what as a guest. Add them to this account? What is already here stays exactly as it is.', style: TextStyle(fontSize: 13, color: dim, height: 1.4)),
        actions: [
          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('No'))),
          PressFx(child: TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Add them'))),
        ],
      ),
    );
    if (yes == null) return;
    String msg;
    try {
      if (yes) {
        await Safety.take(uid, 'before-restore');
        final r = await Repo(uid).addGuest(ss, rr, strength: strength);
        await p.remove(_key);
        await GymStore.restore(j['gyms']);
        await GymPlaces.restore(j['gymSpots']);
        await reload();
        msg = r.sessions + r.routines == 0 ? 'Your guest workouts were already here.' : 'Added ${[if (r.sessions > 0) _n(r.sessions, 'workout'), if (r.routines > 0) _n(r.routines, 'routine')].join(' and ')}.';
      } else {
        // a wrong tap must not lose them either
        await Safety.store(uid, 'guest', Repo.closed(ss), rr);
        await p.remove(_key);
        msg = 'Not added. They are in Backup & restore on this phone if you change your mind.';
      }
    } catch (_) {
      msg = 'Could not do that now. The app will ask again next time you open it.';
    }
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}
