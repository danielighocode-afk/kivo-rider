import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The green tick for a successful delivery: it pops in, draws itself and
/// throws confetti, which then rests around it.
class SuccessTick extends StatefulWidget {
  const SuccessTick({super.key, this.celebrate = true});

  /// False shows the finished picture straight away.
  final bool celebrate;

  @override
  State<SuccessTick> createState() => _SuccessTickState();
}

class _SuccessTickState extends State<SuccessTick> with SingleTickerProviderStateMixin {
  late final AnimationController _run;

  @override
  void initState() {
    super.initState();
    _run = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
    if (widget.celebrate) {
      _run.forward();
      HapticFeedback.mediumImpact();
    } else {
      _run.value = 1;
    }
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Successful',
        child: SizedBox(
            height: 136,
            width: double.infinity,
            child: CustomPaint(painter: _TickPainter(_run))),
      );
}

class _TickPainter extends CustomPainter {
  _TickPainter(this.run) : super(repaint: run);

  final Animation<double> run;

  static const _green = Color(0xFF16A34A);
  static const _colours = [
    Color(0xFF16A34A),
    Color(0xFF8C5CCC),
    Color(0xFFF26A4B),
    Color(0xFFF59E0B),
    Color(0xFF3B82F6),
  ];

  double _part(double from, double to, [Curve curve = Curves.easeOut]) =>
      curve.transform(((run.value - from) / (to - from)).clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.center(Offset.zero);

    // Confetti. The same seed every frame keeps each piece on its own path.
    final flight = _part(0.28, 1, Curves.easeOutCubic);
    if (flight > 0) {
      final random = Random(11);
      const count = 30;
      final widest = min(size.width / 2 - 8, 132.0);
      for (var i = 0; i < count; i++) {
        final angle = 2 * pi * (i + random.nextDouble() * 0.6) / count;
        final out = 0.45 + random.nextDouble() * 0.55;
        final turn = random.nextDouble() * pi;
        final reach = Offset(
          cos(angle) * (38 + (widest - 38) * out),
          sin(angle) * (40 + 22 * out),
        );
        final at = middle + reach * flight;
        final paint = Paint()..color = _colours[i % _colours.length];
        canvas.save();
        canvas.translate(at.dx, at.dy);
        canvas.rotate(turn + (1 - flight) * 5);
        switch (i % 3) {
          case 0:
            canvas.drawRRect(
                RRect.fromRectAndRadius(
                    Rect.fromCenter(center: Offset.zero, width: 10, height: 4),
                    const Radius.circular(2)),
                paint);
          case 1:
            canvas.drawCircle(Offset.zero, 2.6, paint);
          default:
            canvas.drawPath(
                Path()
                  ..moveTo(-7, 0)
                  ..quadraticBezierTo(-3.5, -5, 0, 0)
                  ..quadraticBezierTo(3.5, 5, 7, 0),
                paint
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 2.4
                  ..strokeCap = StrokeCap.round);
        }
        canvas.restore();
      }
    }

    // The circle, with a soft ring behind it.
    final grow = _part(0, 0.42, Curves.easeOutBack);
    canvas.drawCircle(middle, 42 * grow, Paint()..color = const Color(0x2616A34A));
    canvas.drawCircle(middle, 32 * grow, Paint()..color = _green);

    // The tick, drawn from left to right.
    final drawn = _part(0.28, 0.6, Curves.easeInOut);
    if (drawn > 0) {
      final tick = Path()
        ..moveTo(middle.dx - 14, middle.dy + 1)
        ..lineTo(middle.dx - 4, middle.dy + 11)
        ..lineTo(middle.dx + 15, middle.dy - 10);
      final line = tick.computeMetrics().first;
      canvas.drawPath(
          line.extractPath(0, line.length * drawn),
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round);
    }
  }

  @override
  bool shouldRepaint(_TickPainter old) => old.run != run;
}
