import 'package:flutter/material.dart';

const ink = Color(0xFF141414);
const lilac = Color(0xFFF3F0FB);
const _line = Color(0xFFC9C9CF);
const categories = ['Restaurant', 'Supermarket', 'Pharmacy', 'Online vendor', 'Other'];

void say(BuildContext c, String t) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(t)));

/// '0703 123 4567' or '703 123 4567' becomes +2347031234567; null if invalid.
String? nigerianPhone(String v) {
  var d = v.replaceAll(RegExp(r'\D'), '');
  if (d.startsWith('234')) d = d.substring(3);
  if (d.startsWith('0')) d = d.substring(1);
  return d.length == 10 ? '+234$d' : null;
}

OutlineInputBorder _border(Color c) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(30), borderSide: BorderSide(color: c));

InputDecoration pill(String hint, IconData icon, {Widget? prefix, Widget? suffix}) =>
    InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: Colors.white,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      prefixIcon: prefix ?? Icon(icon, color: ink),
      suffixIcon: suffix,
      enabledBorder: _border(_line),
      border: _border(_line),
      focusedBorder: _border(ink),
    );

class Field extends StatelessWidget {
  const Field(this.controller, this.hint, this.icon, {super.key, this.type});
  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final TextInputType? type;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
            controller: controller,
            keyboardType: type,
            textInputAction: TextInputAction.next,
            decoration: pill(hint, icon)),
      );
}

class PhoneField extends StatelessWidget {
  const PhoneField(this.controller, {super.key});
  final TextEditingController controller;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: controller,
          keyboardType: TextInputType.phone,
          decoration: pill('Phone Number', Icons.phone,
              prefix: InkWell(
                onTap: () => say(context, 'Only Nigerian numbers for now.'),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 14),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.phone, color: ink),
                    SizedBox(width: 12),
                    _Flag(),
                    SizedBox(width: 6),
                    Text('+234'),
                    Icon(Icons.keyboard_arrow_down, size: 18),
                  ]),
                ),
              )),
        ),
      );
}

class _Flag extends StatelessWidget {
  const _Flag();
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (final c in const [Color(0xFF008751), Colors.white, Color(0xFF008751)])
          Container(width: 7, height: 15, color: c),
      ]);
}

class CategoryField extends StatelessWidget {
  const CategoryField({super.key, required this.onChanged, this.value});
  final String? value;
  final ValueChanged<String?> onChanged;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: DropdownButtonFormField<String>(
          value: value,
          isExpanded: true,
          icon: const Icon(Icons.keyboard_arrow_down),
          hint: const Text('Business Category'),
          decoration: pill('', Icons.grid_view_rounded),
          items: [for (final t in categories) DropdownMenuItem(value: t, child: Text(t))],
          onChanged: onChanged,
        ),
      );
}

final outlinePill = OutlinedButton.styleFrom(
    foregroundColor: ink,
    backgroundColor: Colors.white,
    minimumSize: const Size.fromHeight(50),
    side: const BorderSide(color: _line),
    shape: const StadiumBorder(),
    textStyle: const TextStyle(fontFamily: 'Jakarta', fontSize: 15, fontWeight: FontWeight.w700));

class BlackButton extends StatelessWidget {
  const BlackButton(this.label, {super.key, required this.onPressed});
  final String label;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => FilledButton(
        style: FilledButton.styleFrom(
            backgroundColor: ink,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(52),
            shape: const StadiumBorder()),
        onPressed: onPressed,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(label),
          const SizedBox(width: 10),
          const Icon(Icons.arrow_forward, size: 20),
        ]),
      );
}

/// Artwork on top, white rounded card below. [fields] drop in after the email tap.
class SignUpLayout extends StatefulWidget {
  const SignUpLayout({
    super.key,
    required this.art,
    required this.google,
    required this.fields,
    required this.onSubmit,
    required this.onSwitch,
    this.signIn = false,
  });
  final bool signIn;
  final String art;
  final Widget google;
  final List<Widget> fields;
  final Future<void> Function() onSubmit;
  final VoidCallback onSwitch;
  @override
  State<SignUpLayout> createState() => _SignUpLayoutState();
}

class _SignUpLayoutState extends State<SignUpLayout> {
  bool open = false, busy = false;

  Future<void> submit() async {
    if (!open) return setState(() => open = true);
    setState(() => busy = true);
    await widget.onSubmit();
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: lilac,
      body: LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            // The picture takes whatever room the card leaves, so it sits
            // lower and larger when the card is short.
            child: IntrinsicHeight(
              child: Column(children: [
                Expanded(
                  child: SafeArea(
                    bottom: false,
                    child: SizedBox(
                      height: 150,
                      child: Stack(fit: StackFit.expand, children: [
                        Image.asset(widget.art,
                            fit: BoxFit.contain, alignment: Alignment.bottomCenter),
                        if (Navigator.canPop(context))
                          const Align(
                              alignment: Alignment.topLeft, child: BackButton(color: ink)),
                      ]),
                    ),
                  ),
                ),
              Container(
                width: double.infinity,
                padding: EdgeInsets.fromLTRB(
                    24, 24, 24, 14 + MediaQuery.paddingOf(context).bottom),
                decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
                child: Column(children: [
                  widget.google,
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    style: outlinePill,
                    onPressed: () => say(context, 'Apple sign-in is coming soon.'),
                    icon: const Icon(Icons.apple),
                    label: const Text('Continue with Apple'),
                  ),
                  const _Or(),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeOut,
                    alignment: Alignment.topCenter,
                    child: open
                        ? Column(children: widget.fields)
                        : Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: OutlinedButton.icon(
                              style: outlinePill,
                              onPressed: submit,
                              icon: const Icon(Icons.mail_outline),
                              label: const FittedBox(
                                  child: Text('Continue with Email and Password')),
                            ),
                          ),
                  ),
                  BlackButton(busy ? 'Please wait...' : widget.signIn ? 'Sign In' : 'Sign Up',
                      onPressed: busy ? null : submit),
                  const SizedBox(height: 6),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Flexible(
                        child: Text(widget.signIn
                            ? "Don't have an account?"
                            : 'Already have an account?')),
                    TextButton(
                        onPressed: widget.onSwitch,
                        child: Text(widget.signIn ? 'Sign Up' : 'Sign In',
                            style: const TextStyle(color: Color(0xFF5C347C)))),
                  ]),
                ]),
              ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _Or extends StatelessWidget {
  const _Or();
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(children: [
          const Expanded(child: Divider()),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
            decoration: BoxDecoration(
                color: const Color(0xFFD35400), borderRadius: BorderRadius.circular(20)),
            child: const Text('or', style: TextStyle(color: Colors.white)),
          ),
          const Expanded(child: Divider()),
        ]),
      );
}

class PasswordField extends StatefulWidget {
  const PasswordField(this.controller, {super.key, this.hint = 'Create Password'});
  final String hint;
  final TextEditingController controller;
  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool hidden = true;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: widget.controller,
          obscureText: hidden,
          decoration: pill(widget.hint, Icons.lock,
              suffix: IconButton(
                tooltip: hidden ? 'Show password' : 'Hide password',
                icon: Icon(hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                onPressed: () => setState(() => hidden = !hidden),
              )),
        ),
      );
}
