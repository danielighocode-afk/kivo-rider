import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Drag and pinch a photo inside a circle. Returns a square PNG, or null if cancelled.
class CropPage extends StatefulWidget {
  const CropPage({super.key, required this.bytes});

  final Uint8List bytes;

  @override
  State<CropPage> createState() => _CropPageState();
}

class _CropPageState extends State<CropPage> {
  final boundary = GlobalKey();
  TransformationController? controller;
  Size? picture;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    _measure();
  }

  Future<void> _measure() async {
    try {
      final image = await decodeImageFromList(widget.bytes);
      final size = Size(image.width.toDouble(), image.height.toDouble());
      image.dispose();
      if (mounted) setState(() => picture = size);
    } catch (_) {
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    controller?.dispose();
    super.dispose();
  }

  Future<void> _done(double side) async {
    setState(() => saving = true);
    final render = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await render.toImage(pixelRatio: 720 / side);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (mounted) Navigator.pop(context, data?.buffer.asUint8List());
  }

  @override
  Widget build(BuildContext context) {
    final side = min(MediaQuery.sizeOf(context).width - 40, 360.0);
    final size = picture;
    // The shorter edge always fills the circle.
    final scale = size == null ? 1.0 : side / min(size.width, size.height);
    final width = (size?.width ?? side) * scale, height = (size?.height ?? side) * scale;
    if (size != null) {
      controller ??= TransformationController(
          Matrix4.translationValues((side - width) / 2, (side - height) / 2, 0));
    }
    return Scaffold(
      backgroundColor: const Color(0xFF12102A),
      appBar: AppBar(
          backgroundColor: const Color(0xFF12102A),
          foregroundColor: Colors.white,
          title: const Text('Crop photo')),
      body: SafeArea(
        child: Column(children: [
          const Spacer(),
          SizedBox.square(
            dimension: side,
            child: size == null
                ? null
                : Stack(children: [
                    RepaintBoundary(
                      key: boundary,
                      child: ClipRect(
                        child: InteractiveViewer(
                          transformationController: controller,
                          constrained: false,
                          minScale: 1,
                          maxScale: 5,
                          child: Image.memory(widget.bytes,
                              width: width, height: height, fit: BoxFit.fill),
                        ),
                      ),
                    ),
                    Positioned.fill(
                        child: IgnorePointer(child: CustomPaint(painter: _Circle()))),
                  ]),
          ),
          const SizedBox(height: 20),
          const Text('Drag to move. Pinch to zoom.', style: TextStyle(color: Colors.white70)),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.all(20),
            child: FilledButton(
              onPressed: size == null || saving ? null : () => _done(side),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
              child: Text(saving ? 'Saving...' : 'Use photo'),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Dims everything outside the circle.
class _Circle extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(rect)
          ..addOval(rect),
        Paint()..color = const Color(0xB312102A));
    canvas.drawOval(
        rect.deflate(1),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Colors.white);
  }

  @override
  bool shouldRepaint(_Circle old) => false;
}
