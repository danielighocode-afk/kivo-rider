import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'signup_ui.dart';

SupabaseClient get _db => Supabase.instance.client;

/// "Continue with Google". Opens the browser, then comes back into the app.
class GoogleButton extends StatefulWidget {
  const GoogleButton({super.key, required this.redirect, required this.next});

  /// The link that brings the browser back to this app.
  final String redirect;

  /// The screen to show once signed in.
  final Widget Function() next;

  @override
  State<GoogleButton> createState() => _GoogleButtonState();
}

class _GoogleButtonState extends State<GoogleButton> {
  StreamSubscription<AuthState>? _sub;

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _fail(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _start() async {
    await _sub?.cancel();
    _sub = _db.auth.onAuthStateChange.listen((state) {
      if (state.event != AuthChangeEvent.signedIn || !mounted) return;
      _sub?.cancel();
      Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute<void>(builder: (_) => widget.next()), (_) => false);
    }, onError: (_) => _fail('Google sign-in did not finish. Try again.'));
    try {
      await _db.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: widget.redirect,
        authScreenLaunchMode: LaunchMode.externalApplication,
        queryParams: {'prompt': 'select_account'},
      );
    } catch (_) {
      _fail('Could not open Google. Check your connection.');
    }
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        style: outlinePill,
        onPressed: _start,
        icon: Image.asset('assets/images/google_g.png', width: 22),
        label: const Text('Continue with Google'),
      );
}

/// Makes sure a Google user has the right kind of profile before going in.
class AccountGate extends StatefulWidget {
  const AccountGate({super.key, required this.role, required this.home, required this.welcome});

  final String role; // 'rider' or 'business'
  final Widget home, welcome;

  @override
  State<AccountGate> createState() => _AccountGateState();
}

class _AccountGateState extends State<AccountGate> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  String? _type, _kind, _error;
  bool _loading = true, _saving = false;

  bool get _google {
    final providers = _db.auth.currentUser?.appMetadata['providers'];
    return providers is List && providers.contains('google');
  }

  @override
  void initState() {
    super.initState();
    if (_google) {
      _name.text = widget.role == 'rider'
          ? '${_db.auth.currentUser?.userMetadata?['full_name'] ?? ''}'
          : '';
      _check();
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final kind = await _db.rpc('account_kind') as String?;
      if (mounted) setState(() => _kind = kind);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not check your account.');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    final business = widget.role == 'business';
    final phone = nigerianPhone(_phone.text);
    if (_name.text.trim().isEmpty || _address.text.trim().isEmpty || (business && _type == null)) {
      say(context, 'Fill every box');
      return;
    }
    if (phone == null) {
      say(context, 'Enter a valid phone number');
      return;
    }
    setState(() => _saving = true);
    try {
      await _db.rpc('complete_google_signup', params: {
        'p_role': widget.role,
        'p_name': _name.text.trim(),
        'p_phone': phone,
        'p_address': _address.text.trim(),
        'p_type': _type,
      });
      await _check();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Not saved. Try again.')));
      }
    }
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _leave() async {
    await _db.auth.signOut();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => widget.welcome), (_) => false);
  }

  Widget _page(List<Widget> children) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                ...children,
                TextButton(onPressed: _leave, child: const Text('Use another account')),
              ]),
            ),
          ),
        ),
      );

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Text(text,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
      );

  @override
  Widget build(BuildContext context) {
    // Email accounts already have a profile.
    if (!_google || _kind == widget.role) return widget.home;
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_error != null) {
      return _page([
        _heading(_error!),
        FilledButton(onPressed: _check, child: const Text('Try again')),
      ]);
    }
    if (_kind != null) {
      return _page([
        _heading('This Google account is already a KIVO $_kind account. '
            'Please use a different one here.'),
      ]);
    }
    final business = widget.role == 'business';
    return _page([
      _heading('Finish setting up'),
      Field(_name, business ? 'Business Name' : 'Full Name',
          business ? Icons.storefront : Icons.person),
      if (business) CategoryField(onChanged: (v) => _type = v),
      Field(_address, business ? 'Business Address' : 'Delivery Location', Icons.location_on),
      PhoneField(_phone),
      const SizedBox(height: 10),
      BlackButton(_saving ? 'Please wait...' : 'Continue', onPressed: _saving ? null : _save),
    ]);
  }
}
