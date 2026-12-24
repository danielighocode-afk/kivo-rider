import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'location.dart';
import 'main.dart';
import 'skeleton.dart';

const token =
    'pk.eyJ1IjoiZGFuaWVsaWdob2NvZGUiLCJhIjoiY214em9nNHB4MGQ4bzJ5bWlnNWVjYmMwMiJ9.VbV_6J_Lo-5rTHy3d3591w';

Future<dynamic> mapbox(String path, Map<String, String> query) async {
  final r = await http.get(Uri.https(
      'api.mapbox.com', path, {...query, 'access_token': token}));
  return jsonDecode(r.body);
}

LatLng point(dynamic c) =>
    LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble());

Future<LatLng> locate(String address) async {
  final j = await mapbox(
      '/search/geocode/v6/forward', {'q': address, 'country': 'ng'});
  return point(j['features'][0]['geometry']['coordinates']);
}

class Trip extends StatefulWidget {
  const Trip({super.key, required this.id});
  final String id;
  @override
  State<Trip> createState() => _TripState();
}

class _TripState extends State<Trip> {
  Map<String, dynamic>? job;
  List<LatLng> route = [];
  LatLng? target;
  LatLng? me;
  String info = 'Finding route...';
  bool busy = false;
  StreamSubscription<Position>? gps;

  @override
  void initState() {
    super.initState();
    load();
    track();
  }

  @override
  void dispose() {
    gps?.cancel();
    super.dispose();
  }

  Future<void> track() async {
    try {
      if (!await allowLocation() || !mounted) return;
      gps = Geolocator.getPositionStream(locationSettings: riderLocationSettings)
          .listen((x) {
        if (mounted) setState(() => me = LatLng(x.latitude, x.longitude));
      }, onError: (_) {});
    } catch (_) {}
  }

  LatLng? saved(String which) {
    final lat = job!['${which}_lat'] as num?, lng = job!['${which}_lng'] as num?;
    return lat == null || lng == null ? null : LatLng(lat.toDouble(), lng.toDouble());
  }

  Future<void> load() async {
    try {
      final list = await db.rpc('rider_deliveries') as List;
      final found = list.where((j) => j['id'] == widget.id);
      if (!mounted) return;
      if (found.isEmpty) {
        Navigator.pop(context);
        return;
      }
      setState(() => job = Map<String, dynamic>.from(found.first as Map));
      // Use the pins the business set; search the address only if there are none.
      final a = saved('pickup') ?? await locate(job!['pickup_address'] as String);
      final b = saved('dropoff') ?? await locate(job!['dropoff_address'] as String);
      final toCustomer =
          ['picked_up', 'at_customer'].contains(job!['rider_stage']);
      final d = await mapbox(
          '/directions/v5/mapbox/driving/${a.longitude},${a.latitude};${b.longitude},${b.latitude}',
          {'geometries': 'geojson', 'overview': 'full'});
      final r = d['routes'][0];
      if (!mounted) return;
      setState(() {
        target = toCustomer ? b : a;
        route = (r['geometry']['coordinates'] as List).map(point).toList();
        info =
            '${((r['distance'] as num) / 1000).toStringAsFixed(1)} km • ~${((r['duration'] as num) / 60).round()} min (pickup to customer)';
      });
    } catch (_) {
      if (mounted) setState(() => info = 'Map route not available');
    }
  }

  Future<void> act(String function, Map<String, dynamic> params) async {
    setState(() => busy = true);
    try {
      await db.rpc(function, params: params);
      await load();
    } on PostgrestException catch (e) {
      if (mounted) toast(context, e.message);
    } catch (_) {
      if (mounted) toast(context, 'That did not work. Try again.');
    }
    if (mounted) setState(() => busy = false);
  }

  void step(String stage, [String? reason]) => act('advance_delivery',
      {'p_id': widget.id, 'p_stage': stage, 'p_reason': reason});

  Marker pin(LatLng p, Widget child) =>
      Marker(point: p, width: 52, height: 52, child: child);

  Widget badge(IconData icon) => CircleAvatar(
      backgroundColor: purple, child: Icon(icon, color: Colors.white));

  Widget person(IconData icon, String title, String sub, String? phone) =>
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: badge(icon),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(sub),
        trailing: phone == null
            ? null
            : IconButton(
                icon: const Icon(Icons.call, color: purple),
                onPressed: () => launchUrl(Uri(scheme: 'tel', path: phone))),
      );

  @override
  Widget build(BuildContext context) {
    final j = job;
    if (j == null) {
      return Scaffold(
          appBar: AppBar(),
          body: const SkeletonPage(cards: 3));
    }
    final stage = j['rider_stage'] as String?;
    final (title, button, next) = switch (stage) {
      null => ('Delivery Request', 'Accept Delivery', ''),
      'accepted' => ('Head to Pickup', 'Arrived at Pickup', 'at_pickup'),
      'at_pickup' => ('At Pickup', 'Picked Up Package', 'picked_up'),
      'picked_up' => ('Head to Customer', 'Arrived at Customer', 'at_customer'),
      'at_customer' => ('At Customer', 'Enter Delivery OTP', 'otp'),
      _ => ('Delivery $stage', '', ''),
    };
    final open = stage != 'completed' && stage != 'failed';
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Column(children: [
        Padding(
            padding: const EdgeInsets.all(6),
            child: Text(info, style: const TextStyle(color: navy))),
        Expanded(
          child: route.isEmpty
              ? const Center(
                  child: Icon(Icons.map_outlined, size: 80, color: purple))
              : FlutterMap(
                  options: MapOptions(
                      initialCameraFit: CameraFit.coordinates(
                          coordinates: route,
                          padding: const EdgeInsets.all(50))),
                  children: [
                    TileLayer(
                        urlTemplate:
                            'https://api.mapbox.com/styles/v1/mapbox/light-v11/tiles/256/{z}/{x}/{y}@2x?access_token=$token',
                        userAgentPackageName: 'com.kivo.kivo_rider'),
                    PolylineLayer(polylines: [
                      Polyline(points: route, strokeWidth: 5, color: purple)
                    ]),
                    MarkerLayer(markers: [
                      pin(route.first, badge(Icons.storefront)),
                      pin(route.last, badge(Icons.home)),
                      if (me != null)
                        pin(me!, Image.asset('assets/images/scooter.png')),
                    ]),
                    const SimpleAttributionWidget(
                        source: Text('Mapbox, OpenStreetMap')),
                  ],
                ),
        ),
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
          child: SafeArea(
            top: false,
            child: Column(children: [
              person(Icons.storefront, '${j['business_name']}',
                  '${j['pickup_address']}', j['business_phone'] as String?),
              person(
                  Icons.person,
                  '${j['recipient_name'] ?? 'Customer (shown after accepting)'}',
                  '${j['dropoff_address']}',
                  j['recipient_phone'] as String?),
              Text('Earnings  ₦${j['fee']}',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              if (button.isNotEmpty)
                FilledButton(
                  onPressed: busy
                      ? null
                      : () {
                          if (stage == null) {
                            act('accept_delivery', {'p_id': widget.id});
                          } else if (next == 'otp') {
                            Navigator.pushReplacement(
                                context,
                                MaterialPageRoute<void>(
                                    builder: (_) => Otp(job: j)));
                          } else {
                            step(next);
                          }
                        },
                  child: Text('$button  →'),
                ),
              if (target != null && stage != null && open)
                TextButton(
                    onPressed: () => launchUrl(
                        Uri.parse(
                            'https://www.google.com/maps/dir/?api=1&destination=${target!.latitude},${target!.longitude}'),
                        mode: LaunchMode.externalApplication),
                    child: const Text('Navigate')),
              if (stage != null && open)
                TextButton(
                    onPressed: () async {
                      final reason = await showDialog<String>(
                          context: context,
                          builder: (c) => SimpleDialog(
                                  title: const Text('Why did it fail?'),
                                  children: [
                                    for (final r in [
                                      'Customer not reachable',
                                      'Wrong address',
                                      'Customer refused',
                                      'Vehicle problem'
                                    ])
                                      SimpleDialogOption(
                                          onPressed: () => Navigator.pop(c, r),
                                          child: Text(r))
                                  ]));
                      if (reason != null) step('failed', reason);
                    },
                    child: const Text('Delivery failed')),
            ]),
          ),
        ),
      ]),
    );
  }
}

class Otp extends StatefulWidget {
  const Otp({super.key, required this.job});
  final Map<String, dynamic> job;
  @override
  State<Otp> createState() => _OtpState();
}

class _OtpState extends State<Otp> {
  final code = TextEditingController();
  bool busy = false;

  Future<void> confirm() async {
    setState(() => busy = true);
    try {
      final ok = await db.rpc('confirm_delivery',
          params: {'p_id': widget.job['id'], 'p_code': code.text});
      if (!mounted) return;
      if (ok == true) {
        Navigator.pushReplacement(
            context,
            MaterialPageRoute<void>(
                builder: (_) => Done(fee: widget.job['fee'] as int)));
        return;
      }
      toast(context, 'Wrong code. Ask the customer again.');
    } on PostgrestException catch (e) {
      if (mounted) toast(context, e.message);
    } catch (_) {
      if (mounted) toast(context, 'No connection. Try again.');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Delivery OTP')),
        body: ListView(padding: const EdgeInsets.all(28), children: [
          Image.asset('assets/images/lock.png', height: 180),
          const SizedBox(height: 16),
          const Text('Ask the customer for the delivery OTP',
              textAlign: TextAlign.center),
          const SizedBox(height: 16),
          TextField(
              controller: code,
              maxLength: 4,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 34, letterSpacing: 24)),
          const SizedBox(height: 16),
          FilledButton(
              onPressed: busy ? null : confirm,
              child: const Text('Confirm Delivery')),
        ]),
      );
}

class Done extends StatelessWidget {
  const Done({super.key, required this.fee});
  final int fee;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child:
                Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Text('🎉', style: TextStyle(fontSize: 48)),
              const CircleAvatar(
                  radius: 56,
                  backgroundColor: Colors.green,
                  child: Icon(Icons.check, size: 70, color: Colors.white)),
              const SizedBox(height: 24),
              const Text('Delivery Completed!',
                  style: TextStyle(
                      color: navy,
                      fontSize: 26,
                      fontWeight: FontWeight.w800)),
              const Text('Well done! You delivered the package.'),
              Card(
                  margin: const EdgeInsets.symmetric(vertical: 28),
                  child: ListTile(
                      leading: const Icon(Icons.account_balance_wallet,
                          color: purple, size: 40),
                      title: const Text('Earnings'),
                      subtitle: Text('₦$fee',
                          style: const TextStyle(
                              fontSize: 28, fontWeight: FontWeight.w800)))),
              FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Back to Home')),
            ]),
          ),
        ),
      );
}
