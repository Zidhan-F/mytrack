import '../models/sport.dart';
import '../models/workout_plan.dart';

/// Spoken Indonesian duration, e.g. "1 jam 5 menit 12 detik".
String spokenDuration(int seconds) {
  final h = seconds ~/ 3600, m = (seconds % 3600) ~/ 60, s = seconds % 60;
  return [if (h > 0) '$h jam', if (m > 0) '$m menit', if (s > 0 || (h == 0 && m == 0)) '$s detik'].join(' ');
}

String _spokenNumber(double value) {
  final rounded = (value * 10).round() / 10;
  return rounded == rounded.roundToDouble()
      ? rounded.toStringAsFixed(0)
      : rounded.toStringAsFixed(1).replaceAll('.', ' koma ');
}

/// Spoken comparison against a Virtual Pacer target.
String spokenPacerDelta(PacerStatus status) {
  if (status.absDelta <= 2) return 'Tepat sesuai target.';
  final dur = spokenDuration(status.absDelta);
  return status.onOrAhead ? '$dur di depan target.' : '$dur di belakang target.';
}

/// Decides when to speak progress during a recording: once every [unitMeters]
/// (1 km or 1 mile). Pure logic so it can be tested; the app hands the text
/// to a text-to-speech engine.
class AudioCuePlanner {
  AudioCuePlanner({required this.unitMeters, required this.unitName, required this.sport, int alreadyAnnounced = 0})
    : _announced = alreadyAnnounced;

  final double unitMeters;

  /// Spoken unit, e.g. "kilometer" or "mil".
  final String unitName;
  final Sport sport;
  int _announced;

  int get announced => _announced;

  /// Text to speak when [distanceMeters] has crossed the next unit, else
  /// `null`. Several units crossed at once (after a GPS gap) speak once.
  String? onProgress(double distanceMeters, int activeSeconds, {PacerStatus? pacer}) {
    final units = (distanceMeters / unitMeters).floor();
    if (units <= _announced || units <= 0) return null;
    _announced = units;
    final distance = distanceMeters / unitMeters;
    final average = sport.prefersSpeed
        ? 'Kecepatan rata-rata ${_spokenNumber(distance / (activeSeconds / 3600))} $unitName per jam.'
        : 'Pace rata-rata ${spokenDuration((activeSeconds / distance).round())} per $unitName.';
    final pacerCue = pacer == null ? '' : ' ${spokenPacerDelta(pacer)}';
    return '$units $unitName. Waktu ${spokenDuration(activeSeconds)}. $average$pacerCue';
  }
}
