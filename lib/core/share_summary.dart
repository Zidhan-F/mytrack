import '../domain/models/activity.dart';
import '../domain/models/app_settings.dart';
import '../domain/services/metrics.dart';
import 'format.dart';

/// Primary speed/pace label + formatted value for an activity.
({String label, String value}) activityPaceStat(Activity a, DistanceUnit unit) {
  if (a.sport.prefersSpeed) {
    final speed = formatSpeed(a.distanceMeters, a.activeSeconds, unit);
    return (label: 'Kecepatan', value: speed == placeholder ? placeholder : '$speed ${unit.speedSymbol}');
  }
  final pace = formatPace(a.distanceMeters, a.activeSeconds, unit);
  return (label: 'Pace', value: pace == placeholder ? placeholder : '$pace ${unit.paceSymbol}');
}

/// Compact one-line caption sent alongside a shared activity image.
String formatActivityShareCaption(Activity a, DistanceUnit unit) {
  final dist = '${formatDistance(a.distanceMeters, unit)} ${unit.symbol}';
  final pace = activityPaceStat(a, unit);
  final parts = <String>[
    a.title,
    dist,
    if (pace.value != placeholder) '${pace.label} ${pace.value}',
    formatDuration(a.activeSeconds),
  ];
  return '${parts.join(' · ')} — MY TRACK';
}

/// Multi-line plain-text summary ready to paste into WhatsApp, Telegram, etc.
String formatActivityShareText(Activity a, DistanceUnit unit, {bool includeSplits = true}) {
  final dist = '${formatDistance(a.distanceMeters, unit)} ${unit.symbol}';
  final pace = activityPaceStat(a, unit);
  final lines = <String>[
    '${a.title} (${a.sport.label})',
    formatDateTime(a.startedAt),
    '',
    'Jarak: $dist',
    '${pace.label}: ${pace.value}',
    'Waktu: ${formatDuration(a.activeSeconds)}',
    if (a.elevationGainMeters != null) 'Elevasi: +${formatOptional(a.elevationGainMeters)} m',
    if (a.caloriesKcal != null) 'Kalori: ${formatOptional(a.caloriesKcal)} kkal (est.)',
  ];

  if (includeSplits && a.points.length > 1) {
    final splits = computeSplits(a.points, unitMeters: unit.meters);
    if (splits.isNotEmpty) {
      lines
        ..add('')
        ..add('Split per ${unit.symbol}:');
      for (final s in splits) {
        final label = s.isPartial
            ? '${formatDistance(s.distanceMeters, unit)} ${unit.symbol}'
            : '${unit.symbol} ${s.index}';
        final val = a.sport.prefersSpeed
            ? '${formatSpeed(s.distanceMeters, s.seconds, unit)} ${unit.speedSymbol}'
            : '${formatPaceValue(s.paceSeconds)} ${unit.paceSymbol}';
        lines.add('  $label · $val');
      }
    }
  }

  lines
    ..add('')
    ..add('Direkam dengan MY TRACK');
  return lines.join('\n');
}
