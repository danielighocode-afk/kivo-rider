import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'google.dart';
import 'main.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.signUp});
  final bool signUp;
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final name = TextEditingController();
  final phone = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  bool busy = false;

  Future<void> _submit() async {
    if (email.text.trim().isEmpty ||
        password.text.length < 6 ||
        (widget.signUp &&
            (name.text.trim().isEmpty || phone.text.trim().isEmpty))) {
      toast(context, 'Fill every box. Password needs 6 or more characters.');
      return;
    }
    setState(() => busy = true);
    try {
      final result = widget.signUp
          ? await db.auth.signUp(
              email: email.text.trim(),
              password: password.text,
              data: {
                  'role': 'rider',
                  'name': name.text.trim(),
                  'phone': phone.text.trim()
                })
          : await db.auth.signInWithPassword(
              email: email.text.trim(), password: password.text);
      if (!mounted) return;
      if (result.session == null) {
        toast(context, 'Check your email to confirm, then sign in.');
      } else {
        Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute<void>(builder: (_) => riderGate()),
            (_) => false);
      }
    } on AuthException catch (e) {
      if (mounted) toast(context, e.message);
    } catch (_) {
      if (mounted) toast(context, 'No connection. Try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _field(TextEditingController c, String label, IconData icon,
          {bool hide = false, TextInputType? type}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
            controller: c,
            obscureText: hide,
            keyboardType: type,
            decoration: InputDecoration(
                labelText: label, prefixIcon: Icon(icon, color: purple))),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        body: ListView(padding: EdgeInsets.zero, children: [
          Stack(children: [
            ClipRRect(
              borderRadius:
                  const BorderRadius.vertical(bottom: Radius.circular(36)),
              child: Image.asset('assets/images/welcome.jpg',
                  height: 280,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  alignment: const Alignment(0, -0.4)),
            ),
            const SafeArea(child: BackButton(color: navy)),
          ]),
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(children: [
              Text(widget.signUp ? 'Create your account' : 'Welcome back',
                  style: const TextStyle(
                      color: navy, fontSize: 26, fontWeight: FontWeight.w800)),
              const SizedBox(height: 20),
              if (widget.signUp)
                _field(name, 'Full name', Icons.person_outline),
              if (widget.signUp)
                _field(phone, 'Phone number', Icons.phone_outlined,
                    type: TextInputType.phone),
              _field(email, 'Email', Icons.mail_outline,
                  type: TextInputType.emailAddress),
              _field(password, 'Password', Icons.lock_outline, hide: true),
              const SizedBox(height: 8),
              FilledButton(
                  onPressed: busy ? null : _submit,
                  child: Text(busy
                      ? 'Please wait...'
                      : widget.signUp
                          ? 'Create account  →'
                          : 'Sign In  →')),
              const GoogleButton(
                  redirect: 'com.kivo.rider://login-callback', next: riderGate),
              TextButton(
                  onPressed: () => Navigator.pushReplacement(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) =>
                              AuthScreen(signUp: !widget.signUp))),
                  child: Text(widget.signUp
                      ? 'I already have an account'
                      : 'Create a new account')),
            ]),
          ),
        ]),
      );
}
