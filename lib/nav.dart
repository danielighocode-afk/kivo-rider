import 'dart:math';
import 'package:latlong2/latlong.dart';

/// A road route with the turns along it.
class Road {
  Road(this.points, this.metres, this.seconds, this.turns);

  final List<LatLng> points;
  final double metres, seconds;
  final List<({int at, String text})> turns;
}

/// Where the rider is along a road.
class Progress {
  Progress(this.segment, this.snapped, this.off, this.left);

  final int segment;
  final LatLng snapped;
  final double off, left; // metres away from the road, metres still to go
}

double metresBetween(LatLng a, LatLng b) =>
    const Distance().as(LengthUnit.Meter, a, b);

double lengthOf(List<LatLng> points) {
  var total = 0.0;
  for (var i = 1; i < points.length; i++) {
    total += metresBetween(points[i - 1], points[i]);
  }
  return total;
}

Progress progressOn(List<LatLng> line, LatLng me) {
  final scale = cos(me.latitude * pi / 180);
  var best = double.infinity;
  var segment = 0;
  var snapped = line.first;
  for (var i = 0; i < line.length - 1; i++) {
    final a = line[i], b = line[i + 1];
    final dx = (b.longitude - a.longitude) * scale;
    final dy = b.latitude - a.latitude;
    final length = dx * dx + dy * dy;
    final t = length == 0
        ? 0.0
        : ((((me.longitude - a.longitude) * scale * dx +
                        (me.latitude - a.latitude) * dy) /
                    length)
                .clamp(0.0, 1.0))
            .toDouble();
    final p = LatLng(a.latitude + (b.latitude - a.latitude) * t,
        a.longitude + (b.longitude - a.longitude) * t);
    final d = metresBetween(me, p);
    if (d < best) {
      best = d;
      segment = i;
      snapped = p;
    }
  }
  return Progress(segment, snapped, best,
      lengthOf([snapped, ...line.sublist(min(segment + 1, line.length - 1))]));
}

String distanceText(double metres) => metres < 1000
    ? '${(metres / 10).round() * 10} m'
    : '${(metres / 1000).toStringAsFixed(1)} km';

String timeText(double seconds) => '~${max(1, (seconds / 60).round())} min';
