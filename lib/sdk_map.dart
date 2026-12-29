import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mb;
import 'main.dart';

/// The trip map drawn by Mapbox's own SDK.
class SdkMap extends StatefulWidget {
  const SdkMap({
    super.key,
    required this.token,
    required this.delivery,
    required this.leg,
    required this.from,
    required this.to,
    required this.me,
    required this.heading,
    required this.follow,
    required this.overview,
    required this.bottom,
    required this.onUserMove,
  });

  final String token;
  final List<LatLng> delivery, leg;
  final LatLng? from, me;
  final LatLng to;
  final ValueNotifier<double?> heading;
  final bool follow;
  final int overview;
  final double bottom;
  final VoidCallback onUserMove;

  @override
  State<SdkMap> createState() => _SdkMapState();
}

class _SdkMapState extends State<SdkMap> {
  mb.MapboxMap? _map;
  mb.PolylineAnnotationManager? _lines;
  mb.PointAnnotationManager? _points;
  mb.PointAnnotation? _rider;
  Uint8List? _riderImage;
  String _drawn = '';
  bool _following = false, _adding = false;

  @override
  void initState() {
    super.initState();
    mb.MapboxOptions.setAccessToken(widget.token);
    widget.heading.addListener(_turn);
    _following = widget.follow;
  }

  @override
  void dispose() {
    widget.heading.removeListener(_turn);
    super.dispose();
  }

  mb.Point _point(LatLng p) => mb.Point(coordinates: mb.Position(p.longitude, p.latitude));

  /// A round marker image with an icon in the middle.
  Future<Uint8List> _dot(IconData icon, Color ring, Color fill, Color ink) async {
    const size = 120.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const centre = Offset(size / 2, size / 2);
    canvas.drawCircle(centre, size / 2 - 4, Paint()..color = ring);
    canvas.drawCircle(centre, size / 2 - 14, Paint()..color = fill);
    final text = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
          text: String.fromCharCode(icon.codePoint),
          style: TextStyle(fontSize: 64, fontFamily: icon.fontFamily, color: ink)),
    )..layout();
    text.paint(canvas, centre - Offset(text.width / 2, text.height / 2));
    final image = await recorder.endRecording().toImage(size.toInt(), size.toInt());
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    return bytes!.buffer.asUint8List();
  }

  Future<void> _created(mb.MapboxMap map) async {
    _map = map;
    _lines = await map.annotations.createPolylineAnnotationManager();
    await _lines!.setLineCap(mb.LineCap.ROUND);
    _points = await map.annotations.createPointAnnotationManager();
    await _points!.setIconAllowOverlap(true);
    await _points!.setIconRotationAlignment(mb.IconRotationAlignment.MAP);
    _riderImage = await _dot(Icons.navigation_rounded, Colors.white, Colors.white, purple);
    await _draw();
    await _fit();
  }

  /// Redraws the route and pins when they change.
  Future<void> _draw() async {
    final lines = _lines, points = _points;
    if (lines == null || points == null || _riderImage == null) return;
    final key = '${widget.delivery.length} ${widget.leg.length} '
        '${widget.leg.isEmpty ? '' : widget.leg.first} ${widget.from} ${widget.to}';
    if (key != _drawn) {
      _drawn = key;
      await lines.deleteAll();
      await points.deleteAll();
      _rider = null;
      Future<void> line(List<LatLng> route, Color color) async {
        if (route.length < 2) return;
        await lines.create(mb.PolylineAnnotationOptions(
          geometry: mb.LineString(coordinates: [
            for (final p in route) mb.Position(p.longitude, p.latitude)
          ]),
          lineColor: color.toARGB32(),
          lineWidth: 7,
          lineBorderColor: Colors.white.toARGB32(),
          lineBorderWidth: 2,
          lineJoin: mb.LineJoin.ROUND,
        ));
      }

      if (widget.leg.isEmpty || widget.from != null) {
        await line(widget.delivery, widget.leg.isEmpty ? purple : const Color(0xFFCBB3EC));
      }
      await line(widget.leg, purple);
      Future<void> pin(LatLng p, IconData icon, Color color) async {
        await points.create(mb.PointAnnotationOptions(
            geometry: _point(p),
            image: await _dot(icon, Colors.white, color, Colors.white),
            iconSize: 0.8));
      }

      if (widget.from != null) await pin(widget.from!, Icons.storefront_rounded, navy);
      await pin(widget.to, Icons.place_rounded, purple);
    }
    await _moveRider();
  }

  Future<void> _moveRider() async {
    final me = widget.me, points = _points;
    if (me == null || points == null || _riderImage == null) return;
    if (_rider == null) {
      // The compass fires often: only ever add one marker.
      if (_adding) return;
      _adding = true;
      _rider = await points.create(mb.PointAnnotationOptions(
          geometry: _point(me),
          image: _riderImage,
          iconSize: 0.9,
          iconRotate: widget.heading.value ?? 0));
      _adding = false;
    } else {
      _rider!
        ..geometry = _point(me)
        ..iconRotate = widget.heading.value ?? 0;
      await points.update(_rider!);
    }
  }

  void _turn() {
    _moveRider();
    if (_following) _followRider();
  }

  Future<void> _followRider() async {
    final me = widget.me;
    if (me == null) return;
    await _map?.easeTo(
        mb.CameraOptions(
          center: _point(me),
          zoom: 17,
          pitch: 45,
          bearing: widget.heading.value ?? 0,
          padding: mb.MbxEdgeInsets(top: 0, left: 0, bottom: widget.bottom, right: 0),
        ),
        mb.MapAnimationOptions(duration: 600));
  }

  Future<void> _fit() async {
    final map = _map;
    if (map == null) return;
    final all = [...widget.delivery, ...widget.leg, widget.to];
    final camera = await map.cameraForCoordinatesPadding(
        [for (final p in all) _point(p)],
        mb.CameraOptions(bearing: 0, pitch: 0),
        mb.MbxEdgeInsets(top: 190, left: 50, bottom: widget.bottom + 30, right: 70),
        17,
        null);
    await map.flyTo(camera, mb.MapAnimationOptions(duration: 900));
  }

  @override
  void didUpdateWidget(SdkMap old) {
    super.didUpdateWidget(old);
    _draw();
    if (widget.overview != old.overview) {
      _following = false;
      _fit();
    } else if (widget.follow && !old.follow) {
      _following = true;
    }
    if (_following) _followRider();
  }

  @override
  Widget build(BuildContext context) => mb.MapWidget(
        key: const ValueKey('trip-map'),
        styleUri: mb.MapboxStyles.MAPBOX_STREETS,
        cameraOptions: mb.CameraOptions(center: _point(widget.to), zoom: 14),
        onMapCreated: _created,
        // Moving the map by hand stops following.
        onScrollListener: (_) {
          _following = false;
          widget.onUserMove();
        },
      );
}
