import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'google.dart';
import 'main.dart';
import 'signup_ui.dart';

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
  final location = TextEditingController();
  bool busy = false;

  Future<void> _submit() async {
    final mobile = nigerianPhone(phone.text);
    if (email.text.trim().isEmpty ||
        password.text.length < 6 ||
        (widget.signUp &&
            (name.text.trim().isEmpty || location.text.trim().isEmpty))) {
      toast(context, 'Fill every box. Password needs 6 or more characters.');
      return;
    }
    if (widget.signUp && mobile == null) {
      toast(context, 'Enter a valid phone number.');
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
                  'phone': mobile,
                  'delivery_location': location.text.trim()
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
  Widget build(BuildContext context) => widget.signUp
      ? SignUpLayout(
          art: 'assets/images/signup_rider.png',
          google: const GoogleButton(
              redirect: 'com.kivo.rider://login-callback', next: riderGate),
          fields: [
            Field(name, 'Full Name', Icons.person),
            Field(email, 'Email Address', Icons.mail,
                type: TextInputType.emailAddress),
            PhoneField(phone),
            Field(location, 'Delivery Location', Icons.location_on),
            PasswordField(password),
          ],
          onSubmit: _submit,
          onSignIn: () => Navigator.pushReplacement(
              context,
              MaterialPageRoute<void>(
                  builder: (_) => const AuthScreen(signUp: false))),
        )
      : Scaffold(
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
              const Text('Welcome back',
                  style: TextStyle(
                      color: navy, fontSize: 26, fontWeight: FontWeight.w800)),
              const SizedBox(height: 20),
              _field(email, 'Email', Icons.mail_outline,
                  type: TextInputType.emailAddress),
              _field(password, 'Password', Icons.lock_outline, hide: true),
              const SizedBox(height: 8),
              FilledButton(
                  onPressed: busy ? null : _submit,
                  child: Text(busy ? 'Please wait...' : 'Sign In  →')),
              const SizedBox(height: 12),
              const GoogleButton(
                  redirect: 'com.kivo.rider://login-callback', next: riderGate),
              TextButton(
                  onPressed: () => Navigator.pushReplacement(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) => const AuthScreen(signUp: true))),
                  child: const Text('Create a new account')),
            ]),
          ),
        ]),
      );
}
