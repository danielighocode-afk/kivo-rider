import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'dashboard.dart';
import 'job.dart';
import 'main.dart';
import 'trip.dart' show token, mapbox, point, locate;

/// A business's request: its price, with minus and plus to ask for another one.
class OfferBox extends StatelessWidget {
  const OfferBox({
    super.key,
    required this.job,
    required this.photo,
    required this.price,
    required this.busy,
    required this.send,
    this.onDetails,
  });

  final Row_ job;
  final String? photo;
  final ValueNotifier<int> price;
  final bool busy;

  /// Sends the rider's price, or null to decline.
  final Future<void> Function(int? amount) send;
  final VoidCallback? onDetails;

  Widget _round(IconData icon, String tip, VoidCallback? onTap) => IconButton.filled(
      tooltip: tip,
      style: IconButton.styleFrom(
          backgroundColor: orange,
          foregroundColor: Colors.white,
          disabledBackgroundColor: orange.withValues(alpha: .35),
          disabledForegroundColor: Colors.white,
          fixedSize: const Size.square(58)),
      iconSize: 30,
      onPressed: onTap,
      icon: Icon(icon));

  String _whole(int amount) => naira(amount).split('.').first;

  @override
  Widget build(BuildContext context) {
    final asked = job['price'] as int;
    final mine = job['mine'] as int?;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
            color: lavender,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: const Color(0xFFE3E4E5))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration:
                BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: lavender,
                  foregroundImage: photo == null ? null : NetworkImage(photo!),
                  child: const Icon(Icons.storefront_rounded, color: muted),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('${job['business']}',
                      style: const TextStyle(
                          color: navy, fontSize: 17, fontWeight: FontWeight.w800)),
                ),
              ]),
              const SizedBox(height: 8),
              Text('${job['pickup']} \u2192 ${job['dropoff']}',
                  style: const TextStyle(color: navy)),
              if (onDetails != null)
                TextButton.icon(
                    onPressed: onDetails,
                    icon: const Icon(Icons.map_outlined),
                    label: const Text('View details')),
            ]),
          ),
          if (mine == null)
            ValueListenableBuilder<int>(
              valueListenable: price,
              builder: (context, value, _) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                child: Row(children: [
                  _round(Icons.remove_rounded, 'Lower price',
                      busy || value <= 100 ? null : () => price.value -= 100),
                  Expanded(
                    child: Column(children: [
                      Text(_whole(value),
                          style: const TextStyle(
                              fontFamily: 'Inter',
                              color: navy,
                              fontSize: 26,
                              fontWeight: FontWeight.w700)),
                      Text(value == asked ? "Business's price" : 'Your price',
                          style: const TextStyle(fontFamily: 'Inter', color: muted)),
                    ]),
                  ),
                  _round(Icons.add_rounded, 'Raise price', busy ? null : () => price.value += 100),
                ]),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 12),
      if (mine != null)
        Text('You offered ${_whole(mine)}. Waiting for the business.',
            textAlign: TextAlign.center, style: const TextStyle(color: muted))
      else ...[
        FilledButton(
            style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(64),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                textStyle: const TextStyle(
                    fontFamily: 'Inter', fontSize: 20, fontWeight: FontWeight.w600)),
            onPressed: busy ? null : () => send(price.value),
            child: const Text('Offer your price')),
        TextButton(onPressed: busy ? null : () => send(null), child: const Text('Decline')),
      ],
    ]);
  }
}

/// The pickup, drop-off and road between them, before the rider accepts.
class OfferDetails extends StatefulWidget {
  const OfferDetails(
      {super.key, required this.job, required this.photo, required this.price, required this.send});

  final Row_ job;
  final String? photo;
  final ValueNotifier<int> price;
  final Future<void> Function(int? amount) send;

  @override
  State<OfferDetails> createState() => _OfferDetailsState();
}

class _OfferDetailsState extends State<OfferDetails> {
  LatLng? from, to;
  List<LatLng> road = [];
  String info = 'Loading map...';
  bool busy = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<LatLng> spot(String which) async {
    final lat = widget.job['${which}_lat'] as num?, lng = widget.job['${which}_lng'] as num?;
    return lat == null || lng == null
        ? await locate(widget.job[which] as String)
        : LatLng(lat.toDouble(), lng.toDouble());
  }

  Future<void> load() async {
    try {
      final a = await spot('pickup'), b = await spot('dropoff');
      var line = <LatLng>[];
      var text = '';
      try {
        final d = await mapbox(
            '/directions/v5/mapbox/driving/${a.longitude},${a.latitude};${b.longitude},${b.latitude}',
            {'geometries': 'geojson', 'overview': 'full'});
        final r = d['routes'][0];
        line = (r['geometry']['coordinates'] as List).map(point).toList();
        text = '${((r['distance'] as num) / 1000).toStringAsFixed(1)} km  •  '
            '${((r['duration'] as num) / 60).ceil()} min';
      } catch (_) {
        // The pins still show without the road.
      }
      if (!mounted) return;
      setState(() {
        from = a;
        to = b;
        road = line;
        info = text;
      });
    } catch (_) {
      if (mounted) setState(() => info = 'Map not available');
    }
  }

  Future<void> send(int? amount) async {
    setState(() => busy = true);
    await widget.send(amount);
    if (mounted) Navigator.pop(context);
  }

  Marker pin(LatLng p, IconData icon, Color color) => Marker(
        point: p,
        width: 40,
        height: 40,
        child: CircleAvatar(
            backgroundColor: color, child: Icon(icon, color: Colors.white, size: 22)),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Request details')),
        body: Column(children: [
          Expanded(
            child: from == null
                ? Center(child: Text(info))
                : FlutterMap(
                    options: MapOptions(
                        initialCameraFit: CameraFit.coordinates(
                            coordinates: [from!, to!, ...road],
                            padding: const EdgeInsets.all(50),
                            maxZoom: 17)),
                    children: [
                      TileLayer(
                          urlTemplate:
                              'https://api.mapbox.com/styles/v1/mapbox/streets-v12/tiles/256/{z}/{x}/{y}@2x?access_token=$token',
                          userAgentPackageName: 'com.kivo.kivo_rider'),
                      if (road.isNotEmpty)
                        PolylineLayer(polylines: [
                          Polyline(points: road, strokeWidth: 6, color: purple),
                        ]),
                      MarkerLayer(markers: [
                        pin(from!, Icons.storefront_rounded, navy),
                        pin(to!, Icons.place_rounded, purple),
                      ]),
                    ],
                  ),
          ),
          if (from != null && info.isNotEmpty)
            Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(info,
                    style: const TextStyle(color: navy, fontWeight: FontWeight.w800))),
          SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.5),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: OfferBox(
                    job: widget.job,
                    photo: widget.photo,
                    price: widget.price,
                    busy: busy,
                    send: send),
              ),
            ),
          ),
        ]),
      );
}
