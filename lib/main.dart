import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth.dart';
import 'profile.dart';

const purple = Color(0xFF5B21E6);
const navy = Color(0xFF12102A);
const background = Color(0xFFF8F7FC);
const orange = Color(0xFFF59E0B);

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
      colorScheme: ColorScheme.fromSeed(seedColor: purple, primary: purple),
      scaffoldBackgroundColor: background,
      appBarTheme: const AppBarTheme(
          backgroundColor: background, foregroundColor: navy, centerTitle: true),
      filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54))),
      inputDecorationTheme: const InputDecorationTheme(
          filled: true, fillColor: Colors.white, border: OutlineInputBorder()),
    ),
    home: const Splash(),
  ));
}

void toast(BuildContext context, String text) => ScaffoldMessenger.of(context)
    .showSnackBar(SnackBar(content: Text(text)));

class Splash extends StatefulWidget {
  const Splash({super.key});
  @override
  State<Splash> createState() => _SplashState();
}

class _SplashState extends State<Splash> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 2), () {
      if (!mounted) return;
      Navigator.pushReplacement(
          context,
          MaterialPageRoute<void>(
              builder: (_) => db.auth.currentSession == null
                  ? const Welcome()
                  : const Profile()));
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Stack(fit: StackFit.expand, children: [
          Image.asset('assets/images/splash.jpg', fit: BoxFit.cover),
          const SafeArea(
            child: Padding(
              padding: EdgeInsets.only(top: 48),
              child: Text('KIVO Rider\nRide. Deliver. Earn.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.w800)),
            ),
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
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(children: [
              Image.asset('assets/images/logo.png', height: 60),
              const SizedBox(height: 16),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(28),
                  child: Image.asset('assets/images/welcome.jpg',
                      fit: BoxFit.cover, width: double.infinity),
                ),
              ),
              const SizedBox(height: 20),
              const Text('Welcome to KIVO Rider',
                  style: TextStyle(
                      color: navy,
                      fontSize: 24,
                      fontWeight: FontWeight.w800)),
              const Text('Deliver more. Earn more.'),
              const SizedBox(height: 20),
              FilledButton(
                  onPressed: () => _open(context, true),
                  child: const Text('Get Started')),
              TextButton(
                  onPressed: () => _open(context, false),
                  child: const Text('Sign In')),
            ]),
          ),
        ),
      );
}
