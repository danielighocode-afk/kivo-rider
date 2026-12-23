import 'package:geolocator/geolocator.dart';

/// Shared by every screen: the plugin keeps one position stream, using the
/// settings of whoever opened it first. The notification keeps sharing alive
/// while the rider is in another app, such as Google Maps.
final riderLocationSettings = AndroidSettings(
  accuracy: LocationAccuracy.high,
  intervalDuration: const Duration(seconds: 5),
  foregroundNotificationConfig: const ForegroundNotificationConfig(
    notificationTitle: 'KIVO Rider is sharing your location',
    notificationText: 'Businesses can see you while you are online or delivering.',
    enableWakeLock: true,
    setOngoing: true,
  ),
);

/// Asks for permission when needed. False if location is off or refused.
Future<bool> allowLocation() async {
  if (!await Geolocator.isLocationServiceEnabled()) return false;
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  return permission == LocationPermission.whileInUse ||
      permission == LocationPermission.always;
}
