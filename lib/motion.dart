import 'main.dart';
import 'dart:math';
import 'package:flutter/material.dart';

/// Fades and lifts its child into place when it first scrolls into view.
/// [order] staggers items that appear together.
class Appear extends StatefulWidget {
  const Appear({super.key, required this.child, this.order = 0});

  final Widget child;
  final int order;

  @override
  State<Appear> createState() => _AppearState();
}

class _AppearState extends State<Appear> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 450));
  late final Animation<double> _curve =
      CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(milliseconds: 60 * min(widget.order, 8)), () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _curve,
        child: SlideTransition(
          position: Tween<Offset>(begin: const Offset(0, 0.12), end: Offset.zero)
              .animate(_curve),
          child: widget.child,
        ),
      );
}

/// Gently moves its child up and down.
class Floating extends StatefulWidget {
  const Floating({super.key, required this.child, this.distance = 5});

  final Widget child;
  final double distance;

  @override
  State<Floating> createState() => _FloatingState();
}

class _FloatingState extends State<Floating> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))
        ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (_, child) => Transform.translate(
            offset: Offset(0, widget.distance * (Curves.easeInOut.transform(_c.value) - 0.5)),
            child: child),
      );
}

/// Screens slide in from the right while fading.
class SlideFade extends PageTransitionsBuilder {
  const SlideFade();

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context,
      Animation<double> animation, Animation<double> secondary, Widget child) {
    final curve = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: curve,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0.12, 0), end: Offset.zero).animate(curve),
        child: child,
      ),
    );
  }
}

/// Money that counts up when it first shows, and rolls to each new amount.
class Money extends StatelessWidget {
  const Money(this.value, {super.key, this.style, this.prefix = ''});

  final int value;
  final TextStyle? style;
  final String prefix;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: value.toDouble()),
        duration: const Duration(milliseconds: 1100),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => Text('$prefix${naira(v.round())}', style: style),
      );
}
