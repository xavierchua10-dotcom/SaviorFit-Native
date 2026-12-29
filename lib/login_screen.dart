import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'widgets.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'intro.dart';
import 'pro.dart';
import 'theme.dart';

/// Makes the users/{uid} doc once for a brand new account (same fields as the web app).
Future<void> ensureUserDoc(User u) async {
  try {
    final ref = FirebaseFirestore.instance.collection('users').doc(u.uid);
    final snap = await ref.get();
    if (snap.exists) {
      final d = snap.data() ?? <String, dynamic>{};
      // A guest who made an account keeps the guest profile, which has no email or plan yet. Add only what is missing.
      if (!u.isAnonymous && '${d['email'] ?? ''}'.isEmpty) {
        await ref.set({'email': u.email ?? '', 'updatedAt': DateTime.now().millisecondsSinceEpoch}, SetOptions(merge: true));
        if (d['subscription'] == null) {
          await ref.set({'tier': 'basic', 'subscription': {'status': 'none', 'plan': null, 'currentPeriodEnd': null, 'startedAt': null}}, SetOptions(merge: true));
        }
      }
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    if (u.isAnonymous) {
      // Guests have no email, so they only get a plain doc to save workouts in (no Pro or trial fields).
      await ref.set({'createdAt': now, 'updatedAt': now}, SetOptions(merge: true));
      return;
    }
    final isDev = (u.email ?? '').trim().toLowerCase() == devEmail;
    await ref.set({
      'email': u.email ?? '',
      'tier': 'basic',
      'isDev': isDev,
      'trialStartDate': null,
      'trialEndDate': null,
      'subscription': {'status': isDev ? 'dev' : 'none', 'plan': null, 'currentPeriodEnd': null, 'startedAt': null},
      'progressAccess': {},
      'createdAt': now,
      'updatedAt': now,
    }, SetOptions(merge: true));
  } catch (_) {}
}

String authMsg(Object e) {
  if (e is FirebaseAuthException) {
    switch (e.code) {
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
        return 'Wrong email or password.';
      case 'email-already-in-use':
        return 'That email already has an account. Log in instead.';
      case 'weak-password':
        return 'Use a password with at least 6 characters.';
      case 'invalid-email':
        return 'That email does not look right.';
      case 'network-request-failed':
        return 'No internet. Try again.';
      case 'too-many-requests':
        return 'Too many tries. Wait a bit and try again.';
      case 'admin-restricted-operation':
      case 'operation-not-allowed':
        return 'This sign-in is not turned on yet in Firebase.';
      case 'credential-already-in-use':
        return 'That account already exists. Log in with it instead.';
      case 'canceled':
      case 'web-context-canceled':
        return 'Cancelled.';
      default:
        return 'Could not continue (${e.code}).';
    }
  }
  return 'Could not continue: $e';
}

class LoginScreen extends StatefulWidget {
  /// linking: true = a guest is turning into a real account (keeps the guest data).
  LoginScreen({super.key, this.linking = false});
  final bool linking;
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final email = TextEditingController();
  final pass = TextEditingController();
  final pass2 = TextEditingController();
  bool busy = false, signup = false, forgot = false;
  String? error, info;

  @override
  void initState() {
    super.initState();
    signup = widget.linking;
  }

  Future<void> _run(Future<void> Function() f) async {
    setState(() {
      busy = true;
      error = null;
      info = null;
    });
    Intro.justLoggedIn = !widget.linking;
    try {
      await f();
      if (FirebaseAuth.instance.currentUser == null) Intro.justLoggedIn = false;
    } catch (e) {
      Intro.justLoggedIn = false;
      if (mounted) setState(() => error = authMsg(e));
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _submit() => _run(() async {
        final a = FirebaseAuth.instance;
        final em = email.text.trim();
        if (forgot) {
          if (em.isEmpty) throw FirebaseAuthException(code: 'invalid-email');
          await a.sendPasswordResetEmail(email: em);
          setState(() => info = 'Reset email sent. Check your inbox.');
          return;
        }
        if (signup) {
          if (pass.text != pass2.text) {
            setState(() => error = 'The two passwords are different.');
            return;
          }
          User u;
          final cur = a.currentUser;
          if (widget.linking && cur != null && cur.isAnonymous) {
            u = (await cur.linkWithCredential(EmailAuthProvider.credential(email: em, password: pass.text))).user!;
          } else {
            u = (await a.createUserWithEmailAndPassword(email: em, password: pass.text)).user!;
          }
          try {
            await u.sendEmailVerification();
          } catch (_) {}
          await ensureUserDoc(u);
          if (widget.linking && mounted) Navigator.of(context).pop(true);
        } else {
          await a.signInWithEmailAndPassword(email: em, password: pass.text);
          if (widget.linking && mounted) Navigator.of(context).pop(true);
        }
      });

  // The phone's own account chooser (no browser page).
  Future<void> _google() => _run(() async {
        final g = GoogleSignIn(scopes: ['email'], serverClientId: '978680753798-do7gibjom81ie9qf87a63e6f7tm17pbb.apps.googleusercontent.com');
        try {
          await g.signOut();
        } catch (_) {}
        final acc = await g.signIn();
        if (acc == null) return; // they closed the chooser
        final au = await acc.authentication;
        final gc = GoogleAuthProvider.credential(idToken: au.idToken, accessToken: au.accessToken);
        final a = FirebaseAuth.instance;
        final cur = a.currentUser;
        UserCredential cred;
        if (widget.linking && cur != null && cur.isAnonymous) {
          cred = await cur.linkWithCredential(gc);
        } else {
          cred = await a.signInWithCredential(gc);
        }
        if (cred.user != null) await ensureUserDoc(cred.user!);
        if (widget.linking && mounted) Navigator.of(context).pop(true);
      });

  Future<void> _guest() => _run(() async {
        final cred = await FirebaseAuth.instance.signInAnonymously();
        if (cred.user != null) await ensureUserDoc(cred.user!);
      });

  InputDecoration _dec(String hint) => InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: panel2,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      );

  @override
  Widget build(BuildContext context) {
    final title = forgot ? 'Reset password' : (signup ? 'Create account' : 'Log in');
    return Scaffold(
      backgroundColor: bg,
      appBar: widget.linking ? AppBar(backgroundColor: bg, elevation: 0, leading: PressFx(child: IconButton(icon: Icon(Icons.close, color: txt), onPressed: () => Navigator.pop(context)))) : null,
      body: Container(
        decoration: BoxDecoration(gradient: RadialGradient(center: Alignment(0, -0.6), radius: 1.1, colors: [Color(0x40F2B134), Color(0x00F2B134)])),
        child: SafeArea(
          child: Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: Duration(milliseconds: 450),
              curve: Curves.easeOutCubic,
              builder: (context, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 24 * (1 - v)), child: child)),
              child: SingleChildScrollView(
              padding: EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: .7, end: 1),
                  duration: Duration(milliseconds: 500),
                  curve: Curves.easeOutBack,
                  builder: (context, v, child) => Transform.scale(scale: v, child: child),
                  child: Image.asset('assets/logo-mark.png', height: 84, errorBuilder: (_, __, ___) => SizedBox.shrink()),
                ),
                SizedBox(height: 12),
                Text('SAVIORFIT', textAlign: TextAlign.center, style: TextStyle(fontFamily: 'Oswald', fontSize: 32, fontWeight: FontWeight.w700, letterSpacing: 3, color: gold)),
                SizedBox(height: 4),
                Text(widget.linking ? 'Keep your guest workouts. Make it a real account.' : 'Log your lifts. See your progress.', textAlign: TextAlign.center, style: TextStyle(color: dim)),
                SizedBox(height: 26),
                Text(title, style: TextStyle(fontFamily: 'Oswald', fontSize: 20, fontWeight: FontWeight.w600, color: txt)),
                SizedBox(height: 12),
                TextField(controller: email, keyboardType: TextInputType.emailAddress, autocorrect: false, decoration: _dec('Email')),
                if (!forgot) ...[
                  SizedBox(height: 10),
                  TextField(controller: pass, obscureText: true, decoration: _dec('Password')),
                ],
                AnimatedSize(
                  duration: Duration(milliseconds: 250),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: signup && !forgot
                      ? Padding(padding: EdgeInsets.only(top: 10), child: TextField(controller: pass2, obscureText: true, decoration: _dec('Repeat password')))
                      : SizedBox(width: double.infinity),
                ),
                if (error != null) Padding(padding: EdgeInsets.only(top: 10), child: Text(error!, style: TextStyle(color: Color(0xFFE5686B)))),
                if (info != null) Padding(padding: EdgeInsets.only(top: 10), child: Text(info!, style: TextStyle(color: ok))),
                SizedBox(height: 16),
                SizedBox(
                  height: 48,
                  child: PressFx(child: FilledButton(
                    onPressed: busy ? null : _submit,
                    style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Colors.black, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                    child: busy ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black)) : Text(forgot ? 'Send reset email' : (signup ? 'Sign up' : 'Log in'), style: TextStyle(fontWeight: FontWeight.w700)),
                  )),
                ),
                if (!forgot) ...[
                  SizedBox(height: 10),
                  SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      onPressed: busy ? null : _google,
                      icon: Text('G', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: gold)),
                      label: Text('Continue with Google', style: TextStyle(color: txt, fontWeight: FontWeight.w600)),
                      style: OutlinedButton.styleFrom(side: BorderSide(color: line), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                    ),
                  ),
                ],
                SizedBox(height: 8),
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  PressFx(child: TextButton(onPressed: busy ? null : () => setState(() { forgot = false; signup = !signup; error = null; info = null; }), child: Text(signup ? 'Have an account? Log in' : 'New here? Sign up', style: TextStyle(color: gold)))),
                  if (!signup) PressFx(child: TextButton(onPressed: busy ? null : () => setState(() { forgot = !forgot; error = null; info = null; }), child: Text(forgot ? 'Back' : 'Forgot password?', style: TextStyle(color: dim)))),
                ]),
                if (!widget.linking) ...[
                  SizedBox(height: 6),
                  Center(child: PressFx(child: TextButton(onPressed: busy ? null : _guest, child: Text('Continue as guest', style: TextStyle(color: dim, fontWeight: FontWeight.w600))))),
                  Text('Guest: try the app without an account. Sign up later and keep your data.', textAlign: TextAlign.center, style: TextStyle(color: faint, fontSize: 11.5)),
                ],
              ]),
            )),
          ),
        ),
      ),
    );
  }
}
