import 'package:flutter/material.dart';

/// A grey-lavender block that gently pulses while real content loads.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.height = 16, this.width, this.radius = 12});

  final double height;
  final double? width;
  final double radius;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
        ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween<double>(begin: 0.45, end: 1).animate(_c),
        child: Container(
          height: widget.height,
          width: widget.width,
          decoration: BoxDecoration(
              color: const Color(0xFFE5DEF8),
              borderRadius: BorderRadius.circular(widget.radius)),
        ),
      );
}

/// The shape of a screen with a header and a few cards.
class SkeletonPage extends StatelessWidget {
  const SkeletonPage({super.key, this.cards = 4});

  final int cards;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.all(18),
          children: [
            const Row(children: [
              Skeleton(height: 64, width: 64, radius: 32),
              SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Skeleton(height: 20, width: 160),
                  SizedBox(height: 10),
                  Skeleton(height: 14, width: 110),
                ]),
              ),
            ]),
            const SizedBox(height: 20),
            const Skeleton(height: 160, radius: 24),
            for (var i = 0; i < cards; i++) ...const [
              SizedBox(height: 14),
              Skeleton(height: 76, radius: 20),
            ],
          ],
        ),
      );
}
