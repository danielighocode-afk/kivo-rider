import 'package:flutter_tts/flutter_tts.dart';

/// Speaks the directions with the phone's own voice.
class Voice {
  final _tts = FlutterTts();
  final _said = <String>{};
  bool muted = false;

  Voice() {
    _setUp();
  }

  Future<void> _setUp() async {
    try {
      await _tts.setLanguage('en-US');
      await _tts.setSpeechRate(0.5);
      await _tts.setAudioAttributesForNavigation();
    } catch (_) {
      // The phone's default voice settings are used.
    }
  }

  /// Says [text] once. [key] stops the same thing being repeated.
  Future<void> say(String key, String text) async {
    if (muted || !_said.add(key)) return;
    try {
      await _tts.stop();
      await _tts.speak(text);
    } catch (_) {
      // No voice on this phone: the written directions still show.
    }
  }

  /// Forgets what was said, for a new stage of the trip.
  void reset() => _said.clear();

  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
