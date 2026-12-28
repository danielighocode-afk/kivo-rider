import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'chat.dart';
import 'compass.dart';
import 'dashboard.dart' show lavender;
import 'job.dart';
import 'location.dart';
import 'main.dart';
import 'nav.dart';
import 'voice.dart';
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
  final map = MapController();
  Map<String, dynamic>? job;
  LatLng? from, to; // pickup and drop-off
  List<LatLng> delivery = []; // pickup to customer
  Road? road; // rider to the next stop
  Progress? along;
  String tripInfo = 'Finding route...';
  LatLng? me;
  DateTime? routedAt;
  final heading = ValueNotifier<double?>(null);
  StreamSubscription<double>? sensor;
  double speed = 0;
  double accuracy = 999; // how far off the GPS may be, in metres
  final voice = Voice();

  /// How close the rider must be before we say they have arrived.
  static const arrival = 25.0;
  bool follow = false;
  bool busy = false, ready = false, fittedRider = false;
  int request = 0;
  StreamSubscription<Position>? gps;
  Timer? watch;
  bool leaving = false;

  static const sheetSize = 0.3;

  bool get toCustomer =>
      const ['picked_up', 'at_customer'].contains(job?['rider_stage']);
  bool get open => !const ['completed', 'failed'].contains(job?['rider_stage']);
  LatLng? get target => toCustomer ? to : from;

  @override
  void initState() {
    super.initState();
    load();
    track();
    watch = Timer.periodic(const Duration(seconds: 10), (_) => checkFinished());
    sensor = compass().listen((h) {
      // On a moving bike the GPS direction is steadier than the compass.
      if (speed < 3) face(h);
    });
  }

  void face(double degrees) {
    final old = heading.value;
    var next = degrees;
    if (old != null) {
      // Turn the short way round, so 359 to 1 is a small step, not a spin.
      final turn = (degrees - old + 540) % 360 - 180;
      if (turn.abs() < 1) return;
      next = old + turn;
    }
    heading.value = next;
    if (follow && ready) map.rotate(-next);
  }

  @override
  void dispose() {
    watch?.cancel();
    gps?.cancel();
    sensor?.cancel();
    voice.stop();
    heading.dispose();
    map.dispose();
    super.dispose();
  }

  Future<void> track() async {
    try {
      if (!await allowLocation() || !mounted) return;
      gps = Geolocator.getPositionStream(locationSettings: riderLocationSettings)
          .listen((x) {
        if (!mounted) return;
        speed = x.speed;
        accuracy = x.accuracy;
        if (x.speed >= 3) face(x.heading);
        setState(() {
          me = LatLng(x.latitude, x.longitude);
          if (road != null) along = progressOn(road!.points, me!);
        });
        if (follow) centre();
        speakGuidance();
        routeRider();
      }, onError: (_) {});
    } catch (_) {}
  }

  LatLng? saved(String which) {
    final lat = job!['${which}_lat'] as num?, lng = job!['${which}_lng'] as num?;
    return lat == null || lng == null ? null : LatLng(lat.toDouble(), lng.toDouble());
  }

  /// Road route between two points, with its turns.
  Future<Road> drive(LatLng a, LatLng b) async {
    final d = await mapbox(
        '/directions/v5/mapbox/driving/${a.longitude},${a.latitude};${b.longitude},${b.latitude}',
        {'geometries': 'geojson', 'overview': 'full', 'steps': 'true'});
    final r = d['routes'][0];
    final line = (r['geometry']['coordinates'] as List).map(point).toList();
    final turns = <({int at, String text})>[];
    var at = 0;
    for (final step in r['legs'][0]['steps'] as List) {
      final spot = point(step['maneuver']['location']);
      var best = at;
      for (var i = at; i < line.length; i++) {
        if (metresBetween(line[i], spot) < metresBetween(line[best], spot)) {
          best = i;
        }
      }
      at = best;
      turns.add((at: at, text: step['maneuver']['instruction'] as String));
    }
    return Road(line, (r['distance'] as num).toDouble(),
        (r['duration'] as num).toDouble(), turns);
  }

  /// Leaves the map for the receipt once the delivery is done.
  bool finished(Map<String, dynamic> found) {
    if (stateOf(found) != JobState.completed || leaving) return false;
    // Wait if the chat or a dialog is on top; the next check tries again.
    if (ModalRoute.of(context)?.isCurrent != true) return false;
    leaving = true;
    openReceipt(context, found, replace: true);
    return true;
  }

  /// The business can also mark a delivery as delivered.
  Future<void> checkFinished() async {
    try {
      final list = await db.rpc('rider_deliveries') as List;
      final found = list.where((j) => j['id'] == widget.id);
      if (mounted && found.isNotEmpty) {
        finished(Map<String, dynamic>.from(found.first as Map));
      }
    } catch (_) {
      // The next check tries again.
    }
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
      if (finished(job!)) return;
      // Use the pins the business set; search the address only if there are none.
      final a = saved('pickup') ?? await locate(job!['pickup_address'] as String);
      final b = saved('dropoff') ?? await locate(job!['dropoff_address'] as String);
      final whole = await drive(a, b);
      if (!mounted) return;
      setState(() {
        from = a;
        to = b;
        delivery = whole.points;
        tripInfo =
            '${distanceText(whole.metres)} • ${timeText(whole.seconds)}';
        // The next stop may have changed, so draw the rider's route again.
        road = null;
        along = null;
        routedAt = null;
        fittedRider = false;
        voice.reset();
      });
      await routeRider();
    } catch (_) {
      if (mounted) setState(() => tripInfo = 'Map route not available');
    }
  }

  /// Draws the route from the rider, and again only if they leave it.
  Future<void> routeRider() async {
    final here = me, end = target;
    if (here == null || end == null || !open) return;
    if (road != null && along != null && along!.off < 60) return;
    final now = DateTime.now();
    if (routedAt != null && now.difference(routedAt!).inSeconds < 12) return;
    routedAt = now;
    final mine = ++request;
    try {
      final found = await drive(here, end);
      if (!mounted || mine != request || end != target) return;
      if (road != null) voice.say('reroute $mine', 'Route updated');
      setState(() {
        road = found;
        along = progressOn(found.points, me!);
      });
      speakGuidance();
      if (!fittedRider) {
        fittedRider = true;
        if (!follow) {
          WidgetsBinding.instance.addPostFrameCallback((_) => showRoute());
        }
      }
    } catch (_) {
      // The next position tries again.
    }
  }

  /// The part of the rider's route that is still to be ridden.
  List<LatLng> get leg => road == null || along == null
      ? []
      : [along!.snapped, ...road!.points.sublist(along!.segment + 1)];

  /// True only when the rider is really beside the pin.
  bool get arrived {
    final here = me, end = target;
    return here != null &&
        end != null &&
        accuracy <= 40 &&
        metresBetween(here, end) <= arrival;
  }

  /// The next turn on the road and how far away it is, in metres.
  ({double far, int at, String text})? get upcoming {
    final r = road, p = along;
    if (r == null || p == null) return null;
    // The last step is "you have arrived", which depends on distance instead.
    for (var i = 0; i < r.turns.length - 1; i++) {
      final turn = r.turns[i];
      if (turn.at > p.segment) {
        final far = lengthOf([
          p.snapped,
          ...r.points.sublist(p.segment + 1, turn.at + 1),
        ]);
        return (far: far, at: turn.at, text: turn.text);
      }
    }
    return null;
  }

  /// What the top banner shows: a distance and an instruction.
  (String, String)? get nextTurn {
    final p = along;
    if (road == null || p == null || !open) return null;
    final place = toCustomer ? 'customer' : 'pickup';
    if (arrived) return ('Arrived', 'You have reached your destination');
    final turn = upcoming;
    if (turn != null) return (distanceText(turn.far), turn.text);
    final left = metresBetween(me!, target!);
    return (
      distanceText(left),
      p.left <= arrival ? 'Your destination is nearby' : 'Continue to the $place'
    );
  }

  void speakGuidance() {
    final p = along;
    // Quiet until the job is accepted, and once it is over.
    if (road == null || p == null || !open || job?['rider_stage'] == null) return;
    if (arrived) {
      voice.say('arrived', 'You have reached your destination');
      return;
    }
    final turn = upcoming;
    if (turn != null) {
      if (turn.far <= 40) {
        voice.say('now ${turn.text}', turn.text);
      } else if (turn.far <= 250) {
        final metres = (turn.far / 10).round() * 10;
        voice.say('soon ${turn.text}', 'In $metres metres, ${turn.text}');
      }
    } else if (p.left <= arrival) {
      voice.say('nearby', 'Your destination is nearby');
    }
  }

  /// The stops still ahead: all three before pickup, then rider and customer.
  List<LatLng> get ahead => [
        ...leg,
        if (leg.isEmpty || !toCustomer) ...delivery,
      ];

  CameraFit fit() => CameraFit.coordinates(
      coordinates: ahead,
      maxZoom: 17,
      padding: EdgeInsets.fromLTRB(
          50, 190, 70, MediaQuery.sizeOf(context).height * sheetSize + 30));

  void showRoute() {
    follow = false;
    if (mounted && ready && ahead.length > 1) map.fitCamera(fit());
  }

  /// Keeps the rider in view, above the card.
  void centre() {
    if (me == null || !ready) return;
    final zoom = map.camera.zoom < 16 ? 17.0 : map.camera.zoom;
    map.move(me!, zoom,
        offset: Offset(0, -MediaQuery.sizeOf(context).height * 0.12));
  }

  /// Follows the rider, with the way they face at the top of the screen.
  void locateMe() {
    if (me == null) {
      toast(context, 'Waiting for your location. Check that it is turned on.');
      return;
    }
    follow = true;
    if (ready && heading.value != null) map.rotate(-heading.value!);
    centre();
  }

  void north() {
    follow = false;
    if (ready) map.rotate(0);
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

  Marker pin(LatLng p, String label, Color color) => Marker(
        point: p,
        width: 110,
        height: 68,
        alignment: Alignment.topCenter,
        rotate: true,
        child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
                color: color, borderRadius: BorderRadius.circular(10)),
            child: Text(label,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700)),
          ),
          Container(width: 2, height: 14, color: color),
          Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: color, width: 5)),
          ),
        ]),
      );

  Widget round(IconData icon, String tip, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Material(
          color: Colors.white,
          shape: const CircleBorder(),
          elevation: 3,
          child: IconButton(
              tooltip: tip,
              icon: Icon(icon, color: navy),
              onPressed: onTap),
        ),
      );

  Widget badge(IconData icon) => CircleAvatar(
      backgroundColor: purple, child: Icon(icon, color: Colors.white));

  Widget person(IconData icon, String title, String sub, String? phone,
          {Widget? chat}) =>
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: badge(icon),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(sub),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (chat != null) chat,
          if (phone != null)
            IconButton(
                tooltip: 'Call',
                icon: const Icon(Icons.call, color: purple),
                onPressed: () => launchUrl(Uri(scheme: 'tel', path: phone))),
        ]),
      );

  /// Opens the chat with the business, with a count of unread messages.
  Widget chatButton() => Row(mainAxisSize: MainAxisSize.min, children: [
        UnreadBadge(widget.id),
        IconButton(
          tooltip: 'Message the business',
          icon: const Icon(Icons.chat_bubble_rounded, color: purple),
          onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                  builder: (_) => ChatScreen(
                        deliveryId: widget.id,
                        quickReplies: const [
                          "I'm on my way",
                          "I'm at the pickup",
                          "I've picked it up",
                          "I'm outside",
                        ],
                        package: const Icon(Icons.inventory_2_rounded,
                            color: purple, size: 36),
                        background: lavender,
                        card: Colors.white,
                        ink: navy,
                        muted: Colors.black54,
                      ))),
        ),
      ]);

  IconData turnIcon(String? text) {
    final t = (text ?? '').toLowerCase();
    if (t.contains('u-turn')) return Icons.u_turn_left;
    if (t.contains('roundabout')) return Icons.roundabout_right;
    if (t.contains('reached') || t.contains('destination')) return Icons.place;
    if (t.contains('left')) return Icons.turn_left;
    if (t.contains('right')) return Icons.turn_right;
    return t.isEmpty ? Icons.navigation : Icons.straight;
  }

  Widget mapView() {
    if (delivery.isEmpty) {
      return const Center(
          child: Icon(Icons.map_outlined, size: 80, color: purple));
    }
    return FlutterMap(
      mapController: map,
      options: MapOptions(
          initialCameraFit: fit(),
          maxZoom: 19,
          onMapReady: () => ready = true,
          // Moving the map by hand stops following.
          onPositionChanged: (camera, byHand) {
            if (byHand) follow = false;
          }),
      children: [
        TileLayer(
            urlTemplate:
                'https://api.mapbox.com/styles/v1/mapbox/light-v11/tiles/256/{z}/{x}/{y}@2x?access_token=$token',
            userAgentPackageName: 'com.kivo.kivo_rider'),
        PolylineLayer(polylines: [
          if (leg.isEmpty || !toCustomer)
            Polyline(
                points: delivery,
                strokeWidth: 8,
                color: leg.isEmpty ? purple : const Color(0xFFCBB3EC),
                borderStrokeWidth: 3,
                borderColor: Colors.white),
          if (leg.isNotEmpty)
            Polyline(
                points: leg,
                strokeWidth: 8,
                color: purple,
                borderStrokeWidth: 3,
                borderColor: Colors.white),
        ]),
        MarkerLayer(markers: [
          if (!toCustomer) pin(from!, 'Pickup', navy),
          pin(to!, 'Drop-off', purple),
        ]),
        // The rider glides between GPS readings and turns with the phone.
        if (me != null)
          Gliding(
              point: me!,
              builder: (point) => MarkerLayer(markers: [
                Marker(
                  point: point,
                  width: 52,
                  height: 52,
                  child: ValueListenableBuilder<double?>(
                    valueListenable: heading,
                    builder: (_, h, __) => Container(
                      decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [BoxShadow(color: Color(0x40000000), blurRadius: 8)]),
                      child: Transform.rotate(
                        angle: (h ?? 0) * 3.14159265 / 180,
                        child: const Icon(Icons.navigation_rounded, color: purple, size: 32),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
      ],
    );
  }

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
    final turn = nextTurn;
    final info = road != null && along != null && open
        ? '${distanceText(along!.left)} • ${timeText(road!.seconds * along!.left / (road!.metres < 1 ? 1 : road!.metres))} to ${toCustomer ? 'customer' : 'pickup'}'
        : delivery.isEmpty
            ? tripInfo
            : '$tripInfo (pickup to customer)';
    final height = MediaQuery.sizeOf(context).height;
    return Scaffold(
      body: Stack(children: [
        Positioned.fill(child: mapView()),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Material(
                      color: navy,
                      elevation: 4,
                      borderRadius: BorderRadius.circular(16),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(children: [
                          Icon(turnIcon(turn?.$2),
                              color: Colors.white, size: 38),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(turn?.$1 ?? title,
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 22,
                                          fontWeight: FontWeight.w800)),
                                  if (turn != null)
                                    Text(turn.$2,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 15)),
                                ]),
                          ),
                        ]),
                      ),
                    ),
                    round(Icons.arrow_back, 'Back', () => Navigator.pop(context)),
                  ]),
            ),
          ),
        ),
        Positioned(
          right: 14,
          bottom: height * sheetSize + 28,
          child: Column(children: [
            round(
                voice.muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                voice.muted ? 'Turn voice on' : 'Mute voice', () {
              setState(() => voice.muted = !voice.muted);
              if (voice.muted) voice.stop();
            }),
            round(Icons.explore_outlined, 'Point north', north),
            round(Icons.route_rounded, 'Show whole route', showRoute),
            round(Icons.my_location_rounded, 'Follow me', locateMe),
          ]),
        ),
        Positioned(
          left: 10,
          bottom: height * sheetSize + 6,
          child: const Text('© Mapbox © OpenStreetMap',
              style: TextStyle(fontSize: 10, color: navy)),
        ),
        DraggableScrollableSheet(
          initialChildSize: sheetSize,
          minChildSize: 0.18,
          maxChildSize: 0.85,
          snap: true,
          snapSizes: const [sheetSize, 0.55],
          builder: (context, scroll) => Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 20)],
            ),
            child: ListView(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
                children: [
                  Center(
                    child: Container(
                        width: 42,
                        height: 5,
                        decoration: BoxDecoration(
                            color: Colors.black12,
                            borderRadius: BorderRadius.circular(3))),
                  ),
              const SizedBox(height: 10),
              Text('$title\n$info',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: navy, fontSize: 16, fontWeight: FontWeight.w800)),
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
              person(Icons.storefront, '${j['business_name']}',
                  '${j['pickup_address']}', j['business_phone'] as String?,
                  chat: stage == null ? null : chatButton()),
              person(
                  Icons.person,
                  '${j['recipient_name'] ?? 'Customer (shown after accepting)'}',
                  '${j['dropoff_address']}',
                  j['recipient_phone'] as String?),
              Text('Earnings  ${naira(j['fee'] as num)}',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800)),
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

/// The blue "you are here" dot, with a beam showing which way you face.
class MeDot extends CustomPainter {
  MeDot(this.heading);
  final double? heading;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    if (heading != null) {
      final area = Rect.fromCircle(center: c, radius: size.width / 2);
      canvas.drawArc(
          area,
          (heading! - 90 - 30) * 3.14159265 / 180,
          60 * 3.14159265 / 180,
          true,
          Paint()
            ..shader = RadialGradient(
                    colors: [blue.withValues(alpha: 0.6), blue.withValues(alpha: 0)])
                .createShader(area));
    }
    canvas.drawCircle(c, 13, Paint()..color = Colors.white);
    canvas.drawCircle(c, 9, Paint()..color = blue);
  }

  @override
  bool shouldRepaint(MeDot old) => old.heading != heading;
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
        await openReceipt(
            context,
            {
              ...widget.job,
              'status': 'delivered',
              'delivered_at': DateTime.now().toUtc().toIso8601String(),
            },
            replace: true);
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

/// Moves smoothly from the last position to the new one.
class Gliding extends StatefulWidget {
  const Gliding({super.key, required this.point, required this.builder});

  final LatLng point;
  final Widget Function(LatLng) builder;

  @override
  State<Gliding> createState() => _GlidingState();
}

class _GlidingState extends State<Gliding> with SingleTickerProviderStateMixin {
  late final AnimationController _move =
      AnimationController(vsync: this, duration: const Duration(seconds: 1), value: 1);
  late LatLng _from = widget.point, _to = widget.point;

  LatLng get _now => LatLng(
      _from.latitude + (_to.latitude - _from.latitude) * _move.value,
      _from.longitude + (_to.longitude - _from.longitude) * _move.value);

  @override
  void didUpdateWidget(Gliding old) {
    super.didUpdateWidget(old);
    if (widget.point != _to) {
      _from = _now;
      _to = widget.point;
      _move.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      AnimatedBuilder(animation: _move, builder: (_, __) => widget.builder(_now));
}
