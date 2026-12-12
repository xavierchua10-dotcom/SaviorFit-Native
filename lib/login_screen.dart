import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'theme.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final email = TextEditingController();
  final pass = TextEditingController();
  bool busy = false;
  String? error;

  Future<void> signIn() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(email: email.text.trim(), password: pass.text);
    } on FirebaseAuthException catch (e) {
      setState(() => error = e.code == 'invalid-credential' || e.code == 'wrong-password' || e.code == 'user-not-found'
          ? 'Wrong email or password.'
          : 'Could not sign in (${e.code}).');
    } catch (e) {
      setState(() => error = 'Could not sign in: $e');
    }
    if (mounted) setState(() => busy = false);
  }

  InputDecoration _dec(String hint) => InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: panel2,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(center: Alignment(0, -0.6), radius: 1.1, colors: [Color(0x40F2B134), Color(0x00F2B134)]),
        ),
        child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Image.asset('assets/logo-mark.png', height: 84, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
              const SizedBox(height: 12),
              const Text('SAVIORFIT', textAlign: TextAlign.center, style: TextStyle(fontFamily: 'Oswald', fontSize: 32, fontWeight: FontWeight.w700, letterSpacing: 3, color: gold)),
              const SizedBox(height: 4),
              const Text('Native test', textAlign: TextAlign.center, style: TextStyle(color: dim)),
              const SizedBox(height: 28),
              TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: _dec('Email')),
              const SizedBox(height: 10),
              TextField(controller: pass, obscureText: true, decoration: _dec('Password')),
              if (error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(error!, style: const TextStyle(color: Color(0xFFE5686B)))),
              const SizedBox(height: 16),
              SizedBox(
                height: 48,
                child: FilledButton(
                  onPressed: busy ? null : signIn,
                  style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Colors.black, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                  child: busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black)) : const Text('Sign in', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(height: 14),
              const Text('Use the email and password of your SaviorFit account. Google sign-in comes later.', textAlign: TextAlign.center, style: TextStyle(color: dim, fontSize: 12)),
            ]),
          ),
        ),
      ),
      ),
    );
  }
}
