import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:gal/gal.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Everything about one finished delivery.
class Receipt {
  const Receipt({
    required this.code,
    required this.deliveredAt,
    required this.business,
    required this.rider,
    required this.customer,
    required this.pickup,
    required this.dropoff,
    required this.price,
  });

  final String code;
  final DateTime? deliveredAt;
  final String business;
  final String rider;
  final String customer;
  final String pickup;
  final String dropoff;

  /// Already formatted, such as ₦2,000.00.
  final String price;

  String get when {
    final d = deliveredAt;
    if (d == null) return 'Not recorded';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return '${d.day} ${months[d.month - 1]} ${d.year}, '
        '$hour:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
  }
}

/// The end of a delivery: the receipt, which can be saved.
class ReceiptScreen extends StatefulWidget {
  const ReceiptScreen(this.receipt, {super.key, this.onHome, this.onReport});

  final Receipt receipt;

  /// Runs before returning to the first screen.
  final VoidCallback? onHome;
  final VoidCallback? onReport;

  @override
  State<ReceiptScreen> createState() => _ReceiptScreenState();
}

class _ReceiptScreenState extends State<ReceiptScreen> {
  static const _purple = Color(0xFF5B21E6);
  static const _ink = Color(0xFF12102A);
  static const _grey = Color(0xFF6B6880);

  final _paper = GlobalKey();
  bool _busy = false;

  String get _fileName => 'KIVO-${widget.receipt.code}';

  void _say(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  /// A sharp picture of the receipt as it looks on screen.
  Future<Uint8List> _picture() async {
    final boundary = _paper.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 3);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data!.buffer.asUint8List();
  }

  Future<void> _run(Future<void> Function() save) async {
    setState(() => _busy = true);
    try {
      await save();
    } catch (_) {
      if (mounted) _say('Could not save. Check that KIVO may save files and try again.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _saveImage() async {
    final png = await _picture();
    if (!await Gal.hasPermission()) await Gal.requestPermission();
    await Gal.putImageBytes(png, name: _fileName);
    if (mounted) _say('Receipt saved to your gallery');
  }

  Future<void> _savePdf() async {
    final picture = pw.MemoryImage(await _picture());
    const margin = 32.0;
    final width = PdfPageFormat.a5.width;
    final height = (width - margin * 2) * picture.height! / picture.width! + margin * 2;
    final document = pw.Document()
      ..addPage(pw.Page(
        pageFormat: PdfPageFormat(width, height, marginAll: margin),
        build: (_) => pw.Image(picture),
      ));
    final saved = await FlutterFileDialog.saveFile(
      params: SaveFileDialogParams(data: await document.save(), fileName: '$_fileName.pdf'),
    );
    // Null when the person closes the save window.
    if (saved != null && mounted) _say('Receipt saved as PDF');
  }

  void _home() {
    widget.onHome?.call();
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Widget _line(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: 92, child: Text(label, style: const TextStyle(color: _grey, fontSize: 13))),
          Expanded(
              child: Text(value,
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                      color: _ink, fontSize: 14, fontWeight: FontWeight.w700))),
        ]),
      );

  /// Always dark ink on white, so the saved copy reads well in any theme.
  Widget _receipt() {
    final r = widget.receipt;
    const rule = Divider(height: 24, color: Color(0xFFD9D4EC));
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(22),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('KIVO',
            style: TextStyle(color: _purple, fontSize: 26, fontWeight: FontWeight.w800)),
        const Text('Delivery receipt', style: TextStyle(color: _grey)),
        const SizedBox(height: 14),
        const CircleAvatar(
            radius: 26,
            backgroundColor: Color(0xFF16A34A),
            child: Icon(Icons.check_rounded, color: Colors.white, size: 34)),
        const SizedBox(height: 8),
        const Text('Delivery completed',
            style: TextStyle(color: _ink, fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(r.price,
            style: const TextStyle(color: _ink, fontSize: 30, fontWeight: FontWeight.w800)),
        rule,
        _line('Receipt no.', r.code),
        _line('Date', r.when),
        _line('Business', r.business),
        _line('Rider', r.rider),
        _line('Customer', r.customer),
        rule,
        _line('Pickup', r.pickup),
        _line('Drop-off', r.dropoff),
        rule,
        _line('Price', r.price),
        const SizedBox(height: 12),
        const Text('Thank you for using KIVO', style: TextStyle(color: _grey, fontSize: 12)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Receipt')),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              DecoratedBox(
                decoration: const BoxDecoration(boxShadow: [
                  BoxShadow(color: Color(0x1F5B21E6), blurRadius: 18, offset: Offset(0, 6))
                ]),
                child: RepaintBoundary(key: _paper, child: _receipt()),
              ),
              const SizedBox(height: 18),
              Row(children: [
                Expanded(
                    child: OutlinedButton.icon(
                        onPressed: _busy ? null : () => _run(_saveImage),
                        icon: const Icon(Icons.image_outlined),
                        label: const Text('Save as image'))),
                const SizedBox(width: 12),
                Expanded(
                    child: OutlinedButton.icon(
                        onPressed: _busy ? null : () => _run(_savePdf),
                        icon: const Icon(Icons.picture_as_pdf_outlined),
                        label: const Text('Save as PDF'))),
              ]),
              const SizedBox(height: 12),
              FilledButton(onPressed: _home, child: const Text('Return to home')),
              if (widget.onReport != null)
                TextButton(onPressed: widget.onReport, child: const Text('Report a problem')),
            ]),
          ),
        ),
      );
}
