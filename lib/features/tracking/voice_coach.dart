import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Speaks recording feedback (audio cues).
abstract interface class VoiceCoach {
  Future<void> speak(String text);
}

/// Indonesian text-to-speech through the platform engine.
class TtsVoiceCoach implements VoiceCoach {
  TtsVoiceCoach();

  final FlutterTts _tts = FlutterTts();
  bool _ready = false;

  Future<void> _prepare() async {
    if (_ready) return;
    _ready = true;
    try {
      await _tts.setLanguage('id-ID');
      await _tts.setSpeechRate(0.5);
      // Duck other audio (music) instead of stopping it, like a running app should.
      await _tts.setIosAudioCategory(IosTextToSpeechAudioCategory.playback, [
        IosTextToSpeechAudioCategoryOptions.duckOthers,
        IosTextToSpeechAudioCategoryOptions.mixWithOthers,
      ]);
    } catch (e) {
      debugPrint('MY TRACK TTS setup failed: $e');
    }
  }

  @override
  Future<void> speak(String text) async {
    try {
      await _prepare();
      await _tts.speak(text);
    } catch (e) {
      debugPrint('MY TRACK TTS failed: $e');
    }
  }
}

/// Records what would be spoken; used by tests.
class RecordingVoiceCoach implements VoiceCoach {
  final List<String> spoken = [];

  @override
  Future<void> speak(String text) async => spoken.add(text);
}
