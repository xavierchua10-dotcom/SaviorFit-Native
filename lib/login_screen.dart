import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'widgets.dart';
import 'body_stage.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'guest_carry.dart';
import 'pro.dart';
import 'repo.dart';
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

/// The phone's own Google account chooser. Null = they closed it.
Future<AuthCredential?> googleCredential() async {
  final g = GoogleSignIn(scopes: ['email'], serverClientId: '978680753798-do7gibjom81ie9qf87a63e6f7tm17pbb.apps.googleusercontent.com');
  try {
    await g.signOut();
  } catch (_) {}
  final acc = await g.signIn();
  if (acc == null) return null;
  final au = await acc.authentication;
  return GoogleAuthProvider.credential(idToken: au.idToken, accessToken: au.accessToken);
}

String authMsg(Object e) {
  if (e is SaveException) return e.message;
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
  bool form = false; // false = the first page with the 3D body
  int day = 0;
  String? error, info;

  @override
  void initState() {
    super.initState();
    signup = widget.linking;
    form = widget.linking;
  }

  Future<void> _run(Future<void> Function() f) async {
    setState(() {
      busy = true;
      error = null;
      info = null;
    });
    try {
      await f();
    } catch (e) {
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
          await GuestCarry.signIn(() => a.signInWithEmailAndPassword(email: em, password: pass.text));
          _leave();
        }
      });

  /// A guest is now in another account: close this page and anything of the guest's behind it.
  void _leave() {
    if (widget.linking && mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  // The phone's own account chooser (no browser page).
  Future<void> _google() => _run(() async {
        final gc = await googleCredential();
        if (gc == null) return; // they closed the chooser
        final a = FirebaseAuth.instance;
        final cur = a.currentUser;
        UserCredential cred;
        if (widget.linking && cur != null && cur.isAnonymous) {
          try {
            cred = await cur.linkWithCredential(gc);
          } on FirebaseAuthException catch (e) {
            if (e.code != 'credential-already-in-use' && e.code != 'email-already-in-use') rethrow;
            // this Google account already has a SaviorFit account: log in to it, and bring the guest workouts
            cred = await GuestCarry.signIn(() => a.signInWithCredential(e.credential ?? gc));
            _leave();
            if (cred.user != null) await ensureUserDoc(cred.user!);
            return;
          }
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

  void _open(bool up) => setState(() {
        form = true;
        signup = up;
        forgot = false;
        error = null;
        info = null;
      });

  void _back() => setState(() {
        error = null;
        info = null;
        if (forgot) {
          forgot = false;
        } else {
          FocusManager.instance.primaryFocus?.unfocus();
          form = false;
        }
      });

  Widget _box(TextEditingController c, String hint, {bool hide = false, TextInputType? keys, Iterable<String>? fill}) => Padding(
        padding: EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: c,
          obscureText: hide,
          keyboardType: keys,
          autocorrect: false,
          enableSuggestions: !hide,
          autofillHints: fill,
          style: TextStyle(fontSize: 16, color: txt),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: dim),
            filled: true,
            fillColor: panel,
            contentPadding: EdgeInsets.symmetric(horizontal: 18, vertical: 18),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: gold, width: 1.6)),
          ),
        ),
      );

  static const _days = [('Push day', 'Chest, shoulders, triceps'), ('Pull day', 'Back and biceps'), ('Leg day', 'Quads, hamstrings, glutes, calves')];
  static const _reel = [
    BodyLook({'Chest', 'Shoulders', 'Triceps'}, z: 1.62, f: .72, yaw: -.3),
    BodyLook({'Back', 'Biceps'}, z: 1.62, f: .71, yaw: 3.35),
    BodyLook({'Quads', 'Hamstrings', 'Glutes', 'Calves'}, z: 1.48, f: .29, yaw: .45),
  ];

  Widget _msgs() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (error != null) Padding(padding: EdgeInsets.fromLTRB(4, 4, 4, 10), child: Text(error!, style: TextStyle(fontSize: 15, color: Pal.light ? Color(0xFFB93A30) : Color(0xFFF0776E)))),
        if (info != null) Padding(padding: EdgeInsets.fromLTRB(4, 4, 4, 10), child: Text(info!, style: TextStyle(fontSize: 15, color: okTxt))),
      ]);

  /// The first page: the body shows a push day, a pull day and a leg day, one after the other.
  Widget _welcome(BuildContext context) => SafeArea(
        child: Column(children: [
          Expanded(
            child: LayoutBuilder(builder: (context, box) {
              final h = box.maxHeight;
              return Stack(children: [
                Positioned(left: 0, right: 0, top: 0, bottom: 96, child: BodyStage(id: 'login', reel: _reel, fill: .9, onStep: (i) => WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted && day != i) setState(() => day = i);
                    }))),
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [bg, bg.withValues(alpha: 0), bg.withValues(alpha: 0), bg],
                          stops: [(128 / h).clamp(0.0, .5), (230 / h).clamp(0.1, .8), (1 - 96 / h).clamp(.5, .98), 1],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(left: 16, top: 14, child: Image.asset(Pal.light ? 'assets/logo-mark-light.png' : 'assets/logo-mark.png', width: 64, errorBuilder: (_, __, ___) => SizedBox.shrink())),
                Positioned(
                  left: 20,
                  right: 20,
                  bottom: 6,
                  child: IgnorePointer(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      AnimatedSwitcher(
                        duration: Duration(milliseconds: 220),
                        layoutBuilder: (c, p) => Stack(alignment: Alignment.centerLeft, children: [...p, if (c != null) c]),
                        child: FittedBox(
                          key: ValueKey(day),
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text.rich(
                            TextSpan(children: [TextSpan(text: _days[day].$1, style: TextStyle(fontWeight: FontWeight.w700, color: goldTxt)), TextSpan(text: '   ${_days[day].$2}', style: TextStyle(fontSize: 15, color: dim))]),
                            maxLines: 1,
                            style: TextStyle(fontSize: 17),
                          ),
                        ),
                      ),
                      SizedBox(height: 8),
                      FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text('Log your lifts.\nSee your progress.', style: TextStyle(fontSize: 36, height: 1.1, letterSpacing: -.3, fontWeight: FontWeight.w700, color: txt))),
                    ]),
                  ),
                ),
              ]);
            }),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _msgs(),
              TileBtn('Create account', onTap: busy ? null : () => _open(true)),
              SizedBox(height: 10),
              TileBtn('Continue with Google', card: true, onTap: busy ? null : _google),
              SizedBox(height: 4),
              Row(children: [
                Expanded(child: TextButton(onPressed: busy ? null : () => _open(false), child: Padding(padding: EdgeInsets.symmetric(vertical: 6), child: Text('Log in', style: TextStyle(color: txt))))),
                Expanded(child: TextButton(onPressed: busy ? null : _guest, child: Padding(padding: EdgeInsets.symmetric(vertical: 6), child: Text('Continue as guest', style: TextStyle(color: txt))))),
              ]),
            ]),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    if (!form) return Scaffold(body: Stack(children: [Positioned.fill(child: _welcome(context)), if (busy) Positioned(top: MediaQuery.of(context).padding.top, left: 0, right: 0, child: LinearProgressIndicator(minHeight: 3, color: gold, backgroundColor: Colors.transparent))]));
    final title = forgot ? 'Reset password' : (signup ? 'Create account' : 'Log in');
    final line = forgot
        ? 'We email you a link to pick a new one.'
        : widget.linking
            ? (signup ? 'Your guest workouts come with you.' : 'Log in and bring your guest workouts with you.')
            : (signup ? 'Your workouts are saved and come back on any phone.' : 'Welcome back.');
    return PopScope(
      canPop: widget.linking && !forgot,
      onPopInvokedWithResult: (did, _) {
        if (!did) _back();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(title), leading: IconButton(tooltip: 'Back', icon: Icon(widget.linking && !forgot ? Icons.close_rounded : Icons.arrow_back_rounded, color: txt), onPressed: () => widget.linking && !forgot ? Navigator.pop(context) : _back())),
        body: SafeArea(
          child: Column(children: [
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: AutofillGroup(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Padding(padding: EdgeInsets.fromLTRB(4, 0, 4, 18), child: Text(line, style: TextStyle(fontSize: 16, height: 1.4, color: dim))),
                    _box(email, 'Email', keys: TextInputType.emailAddress, fill: [AutofillHints.email]),
                    if (!forgot) _box(pass, 'Password', hide: true, fill: [signup ? AutofillHints.newPassword : AutofillHints.password]),
                    if (signup && !forgot) _box(pass2, 'Repeat password', hide: true, fill: [AutofillHints.newPassword]),
                    _msgs(),
                    if (!signup && !forgot)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          style: TextButton.styleFrom(padding: EdgeInsets.symmetric(horizontal: 4)),
                          onPressed: busy
                              ? null
                              : () => setState(() {
                                    forgot = true;
                                    error = null;
                                    info = null;
                                  }),
                          child: Text('Forgot password?'),
                        ),
                      ),
                  ]),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                TileBtn(busy ? 'One moment\u2026' : (forgot ? 'Send reset email' : title), onTap: busy ? null : _submit),
                if (widget.linking && !forgot) ...[SizedBox(height: 10), TileBtn('Continue with Google', card: true, onTap: busy ? null : _google)],
                if (!forgot) TextButton(onPressed: busy ? null : () => _open(!signup), child: Text(signup ? 'Have an account? Log in' : 'New here? Create account', style: TextStyle(color: txt))),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
