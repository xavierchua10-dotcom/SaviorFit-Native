import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'ai.dart';

/// Push notifications. Same fields as the web app (users/{uid}.fcmToken), so the server sends
/// the weekly summary, plan reminders and "rest is over" pings to this phone too.
class Push {
  static bool on = false; // this phone is registered (set from the user doc)

  static DocumentReference<Map<String, dynamic>> _ref(String uid) => FirebaseFirestore.instance.collection('users').doc(uid);

  /// Returns null on success, or a short message for the person.
  static Future<String?> enable(String uid) async {
    try {
      final m = FirebaseMessaging.instance;
      final p = await m.requestPermission();
      if (p.authorizationStatus == AuthorizationStatus.denied) {
        return 'Blocked on this phone. Allow notifications for SaviorFit in your phone settings.';
      }
      final t = await m.getToken();
      if (t == null || t.isEmpty) return 'Could not get a notification address for this phone. Try again later.';
      await _ref(uid).set({'fcmToken': t, 'fcmTokenUpdatedAt': DateTime.now().millisecondsSinceEpoch}, SetOptions(merge: true));
      on = true;
      return null;
    } catch (e) {
      return 'Could not turn on notifications. Check your internet and try again.';
    }
  }

  static Future<String?> disable(String uid) async {
    try {
      await cancelRest();
      await _ref(uid).set({'fcmToken': null, 'fcmTokenUpdatedAt': 0}, SetOptions(merge: true));
      on = false;
      return null;
    } catch (_) {
      return 'Could not turn off. Try again shortly.';
    }
  }

  /// If it was turned on before, quietly keep the saved token fresh.
  static Future<void> refresh(String uid, Map<String, dynamic> doc) async {
    try {
      final cur = doc['fcmToken'];
      final at = doc['fcmTokenUpdatedAt'];
      on = cur is String && cur.isNotEmpty;
      if (!on) return;
      if (at is num && DateTime.now().millisecondsSinceEpoch - at < 6 * 3600 * 1000) return;
      final t = await FirebaseMessaging.instance.getToken();
      if (t != null && t != cur) {
        await _ref(uid).set({'fcmToken': t, 'fcmTokenUpdatedAt': DateTime.now().millisecondsSinceEpoch}, SetOptions(merge: true));
      }
    } catch (_) {}
  }

  // ---- "rest is over" ping, asked from the server so it works with the app closed ----
  static String? ex;
  static int setNo = 0;

  static Future<void> scheduleRest(int endsAtMs) async {
    if (!on) return;
    try {
      await callFn('scheduleRestPing', {'endsAt': endsAtMs, if (ex != null) 'ex': ex!.length > 40 ? ex!.substring(0, 40) : ex, if (ex != null) 'setNo': setNo});
    } catch (_) {}
  }

  static Future<void> cancelRest() async {
    if (!on) return;
    try {
      await callFn('cancelRestPing', {});
    } catch (_) {}
  }
}
