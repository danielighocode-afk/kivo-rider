import 'dart:async';
import 'dart:math';
import 'package:sensors_plus/sensors_plus.dart';

/// Which way the top of the phone points, in degrees clockwise from north.
Stream<double> compass() {
  List<double>? gravity, magnet;
  StreamSubscription<AccelerometerEvent>? a;
  StreamSubscription<MagnetometerEvent>? m;
  late final StreamController<double> out;

  // Smooths out the shaking of the sensors.
  List<double> smooth(List<double>? old, double x, double y, double z) =>
      old == null
          ? [x, y, z]
          : [
              old[0] + 0.12 * (x - old[0]),
              old[1] + 0.12 * (y - old[1]),
              old[2] + 0.12 * (z - old[2]),
            ];

  void emit() {
    final g = gravity, e = magnet;
    if (g == null || e == null) return;
    final hx = e[1] * g[2] - e[2] * g[1];
    final hy = e[2] * g[0] - e[0] * g[2];
    final hz = e[0] * g[1] - e[1] * g[0];
    final h = sqrt(hx * hx + hy * hy + hz * hz);
    final n = sqrt(g[0] * g[0] + g[1] * g[1] + g[2] * g[2]);
    if (h < 0.1 || n < 0.1) return;
    final northY = (g[2] / n) * (hx / h) - (g[0] / n) * (hz / h);
    out.add((atan2(hy / h, northY) * 180 / pi + 360) % 360);
  }

  out = StreamController<double>(
    onListen: () {
      a = accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval)
          .listen((v) => gravity = smooth(gravity, v.x, v.y, v.z),
              onError: (_) {});
      m = magnetometerEventStream(samplingPeriod: SensorInterval.gameInterval)
          .listen((v) {
        magnet = smooth(magnet, v.x, v.y, v.z);
        emit();
      }, onError: (_) {});
    },
    onCancel: () async {
      await a?.cancel();
      await m?.cancel();
    },
  );
  return out.stream;
}
