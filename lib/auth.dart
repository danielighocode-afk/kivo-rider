import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'main.dart';
import 'profile.dart';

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
            MaterialPageRoute<void>(builder: (_) => const Profile()),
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

  Widget _field(TextEditingController c, String label,
          {bool hide = false, TextInputType? type}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
            controller: c,
            obscureText: hide,
            keyboardType: type,
            decoration: InputDecoration(labelText: label)),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.signUp ? 'Sign up' : 'Sign in')),
        body: ListView(padding: const EdgeInsets.all(24), children: [
          if (widget.signUp) _field(name, 'Full name'),
          if (widget.signUp)
            _field(phone, 'Phone number', type: TextInputType.phone),
          _field(email, 'Email', type: TextInputType.emailAddress),
          _field(password, 'Password', hide: true),
          FilledButton(
              onPressed: busy ? null : _submit,
              child: Text(busy
                  ? 'Please wait...'
                  : widget.signUp
                      ? 'Create account'
                      : 'Sign in')),
        ]),
      );
}
