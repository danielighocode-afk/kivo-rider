import 'package:flutter/material.dart';
import 'dashboard.dart';
import 'main.dart';
import 'motion.dart';

/// Short money for the side of the chart: ₦500, ₦15k, ₦1.5M.
String _short(double v) {
  String trim(double x) => x.toStringAsFixed(x == x.roundToDouble() ? 0 : 1);
  if (v >= 1000000) return '₦${trim(v / 1000000)}M';
  if (v >= 1000) return '₦${trim(v / 1000)}k';
  return '₦${v.round()}';
}

/// Smooth earnings graph. Tap or drag to see the amount for a day.
/// [current] is today's position, so the line never runs into the future.
class EarningsChart extends StatefulWidget {
  const EarningsChart(
      {super.key, required this.labels, required this.values, required this.current});

  final List<String> labels;
  final List<int> values;
  final int current;

  @override
  State<EarningsChart> createState() => _EarningsChartState();
}

class _EarningsChartState extends State<EarningsChart> {
  late int picked = widget.current;

  @override
  void didUpdateWidget(EarningsChart old) {
    super.didUpdateWidget(old);
    if (old.labels.length != widget.labels.length) picked = widget.current;
  }

  void _pick(double x, double width) {
    final step = (width - _Painter.left) / widget.labels.length;
    final i = ((x - _Painter.left) / step).floor().clamp(0, widget.current);
    if (i != picked) setState(() => picked = i);
  }

  @override
  Widget build(BuildContext context) {
    final i = picked.clamp(0, widget.current);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      decoration: softCard(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Earnings Trend',
            style: TextStyle(color: navy, fontWeight: FontWeight.w800)),
        Money(widget.values[i],
            style: const TextStyle(color: purple, fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        SizedBox(
          height: 170,
          child: LayoutBuilder(
            builder: (_, box) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _pick(d.localPosition.dx, box.maxWidth),
              onHorizontalDragUpdate: (d) => _pick(d.localPosition.dx, box.maxWidth),
              child: TweenAnimationBuilder<double>(
                key: ValueKey(widget.labels.length),
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeOutCubic,
                builder: (_, t, __) => CustomPaint(
                  size: Size(box.maxWidth, 170),
                  painter: _Painter(widget.labels, widget.values, widget.current, i, t),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.labels, this.values, this.current, this.picked, this.t);

  static const left = 38.0;

  final List<String> labels;
  final List<int> values;
  final int current;
  final int picked;
  final double t;

  void _text(Canvas canvas, String text, Offset at, {Color color = muted, bool centre = true}) {
    final painter = TextPainter(
      text: TextSpan(
          text: text, style: TextStyle(fontFamily: 'Jakarta', fontSize: 10, color: color)),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, at - Offset(centre ? painter.width / 2 : 0, painter.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    const top = 8.0;
    final bottom = size.height - 22;
    final step = (size.width - left) / labels.length;
    final peak = values.fold<int>(0, (m, v) => v > m ? v : m);
    final max = peak == 0 ? 1000.0 : peak * 1.15;

    final grid = Paint()
      ..color = const Color(0x1F6B6880)
      ..strokeWidth = 1;
    for (var g = 0; g <= 3; g++) {
      final y = bottom - (bottom - top) * g / 3;
      for (var x = left; x < size.width; x += 8) {
        canvas.drawLine(Offset(x, y), Offset(x + 4, y), grid);
      }
      _text(canvas, _short(max * g / 3), Offset(0, y), centre: false);
    }
    for (var i = 0; i < labels.length; i++) {
      _text(canvas, labels[i], Offset(left + step * (i + 0.5), size.height - 8),
          color: i == picked ? purple : muted);
    }

    final width = step * 0.56 > 26 ? 26.0 : step * 0.56;
    for (var i = 0; i <= current; i++) {
      // A short stub marks a day with nothing earned.
      final full = (bottom - top) * values[i] / max * t;
      final height = full < 4 ? 4.0 : full;
      final x = left + step * (i + 0.5) - width / 2;
      final bar = Rect.fromLTWH(x, bottom - height, width, height);
      canvas.drawRRect(
          RRect.fromRectAndRadius(bar, const Radius.circular(7)),
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: i == picked
                  ? const [Color(0xFF8C5CCC), Color(0xFF5C347C)]
                  : const [Color(0xFFCBB3EC), Color(0xFFE5D8F6)],
            ).createShader(bar));
    }
  }

  @override
  bool shouldRepaint(_Painter old) =>
      old.t != t || old.picked != picked || old.values != values || old.current != current;
}
