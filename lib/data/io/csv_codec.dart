import '../../core/format.dart';
import '../../domain/models/activity.dart';
import '../../domain/models/app_settings.dart';

/// Exports completed activities to RFC 4180 CSV (ready for Excel / Google Sheets).
abstract final class CsvCodec {
  static String encodeActivities(List<Activity> activities, DistanceUnit unit) {
    final b = StringBuffer()
      ..writeln(
        [
          'tanggal',
          'judul',
          'olahraga',
          'jarak_${unit.symbol}',
          'durasi_detik',
          'durasi',
          'pace_${unit.symbol}',
          'kecepatan_${unit.speedSymbol}',
          'elevasi_m',
          'kalori_kkal',
          'jenis_latihan',
          'rpe',
          'perasaan',
          'cuaca',
          'manual',
          'catatan',
        ].join(','),
      );
    for (final a in activities) {
      final pace = formatPace(a.distanceMeters, a.activeSeconds, unit);
      final speed = formatSpeed(a.distanceMeters, a.activeSeconds, unit);
      final row = [
        a.startedAt.toIso8601String(),
        a.title,
        a.sport.label,
        formatDistance(a.distanceMeters, unit),
        '${a.activeSeconds}',
        formatDuration(a.activeSeconds),
        pace == placeholder ? '' : pace,
        speed == placeholder ? '' : speed,
        a.elevationGainMeters == null ? '' : a.elevationGainMeters!.toStringAsFixed(1),
        a.caloriesKcal == null ? '' : a.caloriesKcal!.toStringAsFixed(0),
        a.workoutType.label,
        a.perceivedExertion == null ? '' : '${a.perceivedExertion}',
        a.mood?.label ?? '',
        a.weather?.label ?? '',
        a.manual ? 'ya' : 'tidak',
        a.notes,
      ];
      b.writeln(row.map(_escape).join(','));
    }
    return b.toString();
  }

  static String _escape(String value) {
    if (value.contains(',') || value.contains('"') || value.contains('\n') || value.contains('\r')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }
}
