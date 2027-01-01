import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';

/// How many delivery screens are open. While riding, only a strip is shown.
int deliveriesOpen = 0;

/// Covers the app while there is no internet, and uncovers it by itself when
/// the connection returns. The screens underneath stay as they were.
class OfflineGate extends StatefulWidget {
  const OfflineGate({super.key, required this.child});
  final Widget child;

  @override
  State<OfflineGate> createState() => _OfflineGateState();
}

class _OfflineGateState extends State<OfflineGate> with WidgetsBindingObserver {
  Timer? _next;
  bool _offline = false, _checking = false;
  int _misses = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _next?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  /// Any reply at all means the internet is there.
  Future<bool> _reaches(String address) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final request =
          await client.headUrl(Uri.parse(address)).timeout(const Duration(seconds: 8));
      final reply = await request.close().timeout(const Duration(seconds: 8));
      await reply.drain<void>();
      return true;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _check() async {
    if (_checking) return;
    _next?.cancel();
    setState(() => _checking = true);
    // The second address stops a server fault being reported as no internet.
    final online = await _reaches('https://uvthabqiyvyalpqaucfw.supabase.co') ||
        await _reaches('https://www.google.com/generate_204');
    if (!mounted) return;
    _misses = online ? 0 : _misses + 1;
    // One slow reply is not enough to interrupt anyone.
    final offline = _misses >= 2;
    if (offline && !_offline) FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _offline = offline;
      _checking = false;
    });
    _next = Timer(Duration(seconds: _misses > 0 ? 3 : 12), _check);
  }

  Widget _screen(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.scaffoldBackgroundColor,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Image.asset('assets/images/offline_rider.webp',
                  height: MediaQuery.sizeOf(context).height * 0.38, fit: BoxFit.contain),
              const SizedBox(height: 28),
              Text('No internet connection',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: theme.colorScheme.onSurface,
                      fontSize: 22,
                      fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text('Check your Wi-Fi or mobile data, then try again.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontSize: 15)),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _checking ? null : _check,
                  child: Text(_checking ? 'Checking...' : 'Try again'),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  /// A small strip that leaves the map and the customer's number usable.
  Widget _strip() => const Positioned(
        left: 0,
        right: 0,
        top: 0,
        child: IgnorePointer(
          child: SafeArea(
            child: Center(
              child: Material(
                color: Color(0xFF1C1C1E),
                shape: StadiumBorder(),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.wifi_off_rounded, color: Colors.white, size: 18),
                    SizedBox(width: 8),
                    Text('No internet connection',
                        style: TextStyle(color: Colors.white, fontSize: 13)),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Stack(children: [
        widget.child,
        if (_offline && deliveriesOpen > 0) _strip(),
        if (_offline && deliveriesOpen <= 0) Positioned.fill(child: _screen(context)),
      ]);
}
