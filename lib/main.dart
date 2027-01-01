import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth.dart';
import 'google.dart';
import 'home.dart';
import 'motion.dart';
import 'offline.dart';

const purple = Color(0xFF8C5CCC);
const navy = Color(0xFF1C1C1E);
const background = Color(0xFFFFFFFF);
const orange = Color(0xFFF26A4B);
const amber = Color(0xFFF59E0B);
const blue = Color(0xFF8C5CCC);

SupabaseClient get db => Supabase.instance.client;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: 'https://uvthabqiyvyalpqaucfw.supabase.co',
    publishableKey: 'sb_publishable_IUKqANJC7nZ0U5q7sUZI2w_uoAjjXsz',
  );
  runApp(MaterialApp(
    title: 'KIVO Rider',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      fontFamily: 'Jakarta',
      // Plain whites and greys, with no purple tint. Buttons stay purple.
      colorScheme: ColorScheme.fromSeed(seedColor: purple, primary: purple).copyWith(
        surface: Colors.white,
        onSurface: const Color(0xFF1C1C1E),
        onSurfaceVariant: const Color(0xFF6B6B6F),
        surfaceTint: Colors.transparent,
        surfaceContainerLowest: Colors.white,
        surfaceContainerLow: Colors.white,
        surfaceContainer: Colors.white,
        surfaceContainerHigh: Colors.white,
        surfaceContainerHighest: const Color(0xFFF0F1F1),
        secondaryContainer: const Color(0xFFF0F1F1),
        onSecondaryContainer: const Color(0xFF1C1C1E),
        outline: const Color(0xFFB9BABD),
        outlineVariant: const Color(0xFFE3E4E5),
      ),
      scaffoldBackgroundColor: background,
      pageTransitionsTheme: const PageTransitionsTheme(
          builders: {TargetPlatform.android: SlideFade()}),
      appBarTheme: const AppBarTheme(
          backgroundColor: background, foregroundColor: navy, centerTitle: true),
      filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)))),
      inputDecorationTheme: const InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
              borderRadius: BorderRadius.all(Radius.circular(16)))),
    ),
    builder: (context, child) => OfflineGate(child: child!),
    home: const Splash(),
  ));
}

/// ₦15,000.00: commas at every thousand, with kobo.
String naira(num amount) {
  final parts = amount.toStringAsFixed(2).split('.');
  return '₦${parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',')}.${parts[1]}';
}

void toast(BuildContext context, String text) => ScaffoldMessenger.of(context)
    .showSnackBar(SnackBar(content: Text(text)));

Widget riderGate() =>
    const AccountGate(role: 'rider', home: Shell(), welcome: Welcome());

class Splash extends StatefulWidget {
  const Splash({super.key});
  @override
  State<Splash> createState() => _SplashState();
}

class _SplashState extends State<Splash> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 3), () {
      if (!mounted) return;
      Navigator.pushReplacement(
          context,
          MaterialPageRoute<void>(
              builder: (_) => db.auth.currentSession == null
                  ? const Welcome()
                  : riderGate()));
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Stack(fit: StackFit.expand, children: [
          Image.asset('assets/images/splash.jpg', fit: BoxFit.cover),
          SafeArea(
            child: Column(children: [
              const SizedBox(height: 56),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Image.asset('assets/images/logo.png',
                    height: 70, color: Colors.white),
                const Text('IVO',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 52,
                        fontWeight: FontWeight.w800)),
              ]),
              const Text('Rider\n\nRide. Deliver. Earn.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white, fontSize: 20)),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.fromLTRB(80, 0, 80, 32),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(seconds: 3),
                  builder: (_, v, __) => LinearProgressIndicator(
                      value: v,
                      color: Colors.white,
                      backgroundColor: Colors.white30),
                ),
              ),
            ]),
          ),
        ]),
      );
}

class Welcome extends StatelessWidget {
  const Welcome({super.key});

  void _open(BuildContext context, bool signUp) => Navigator.push(context,
      MaterialPageRoute<void>(builder: (_) => AuthScreen(signUp: signUp)));

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Column(children: [
          Expanded(
            child: ClipRRect(
              borderRadius:
                  const BorderRadius.vertical(bottom: Radius.circular(36)),
              child: Image.asset('assets/images/welcome.jpg',
                  fit: BoxFit.cover,
                  width: double.infinity,
                  alignment: Alignment.topCenter),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
              child: Column(children: [
                const Text('Welcome to\nKIVO Rider',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: navy,
                        fontSize: 28,
                        fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                const Text('Deliver more. Earn more.'),
                const SizedBox(height: 24),
                FilledButton(
                    onPressed: () => _open(context, true),
                    child: const Text('Get Started  →')),
                TextButton(
                    onPressed: () => _open(context, false),
                    child: const Text('Sign In')),
              ]),
            ),
          ),
        ]),
      );
}
