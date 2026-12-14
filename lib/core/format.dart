import 'package:intl/intl.dart';

import '../domain/models/app_settings.dart';
import '../domain/models/goal.dart';
import '../domain/services/metrics.dart';

/// Locale used for dates and numbers. Initialised in `main()`.
const appLocale = 'id_ID';

const placeholder = '—';

/// `5.24` (two decimals) in the chosen unit.
String formatDistance(double meters, DistanceUnit unit, {int decimals = 2}) =>
    (meters / unit.meters).toStringAsFixed(decimals);

/// `12:34` below one hour, `1:02:03` above.
String formatDuration(int seconds) {
  final s = seconds < 0 ? 0 : seconds;
  final h = s ~/ 3600, m = (s ~/ 60) % 60, sec = s % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(sec)}' : '${two(m)}:${two(sec)}';
}

/// `1j 28m`, `45m`, `0m` — compact totals.
String formatDurationShort(int seconds) {
  final h = seconds ~/ 3600, m = (seconds ~/ 60) % 60;
  if (h == 0) return '${m}m';
  return '${h}j ${m.toString().padLeft(2, '0')}m';
}

/// Pace as `m:ss` per unit, or [placeholder] when slower than [maxSeconds].
String formatPaceValue(double? secondsPerUnit, {double maxSeconds = 1800}) {
  if (secondsPerUnit == null || !secondsPerUnit.isFinite || secondsPerUnit <= 0) return placeholder;
  if (secondsPerUnit > maxSeconds) return placeholder;
  final total = secondsPerUnit.round();
  return '${total ~/ 60}:${(total % 60).toString().padLeft(2, '0')}';
}

/// Live recording pace rounded to the nearest 5 seconds like Strava, reducing
/// second-to-second GPS flicker while running.
String formatLivePaceValue(double? secondsPerUnit, {double unitMeters = 1000}) {
  if (secondsPerUnit == null || !secondsPerUnit.isFinite || secondsPerUnit <= 0) return placeholder;
  final maxSec = 1800.0 * (unitMeters / 1000.0);
  if (secondsPerUnit > maxSec) return placeholder;
  final rounded = ((secondsPerUnit / 5).round() * 5).clamp(5, maxSec.round());
  return '${rounded ~/ 60}:${(rounded % 60).toString().padLeft(2, '0')}';
}

String formatPace(double meters, int seconds, DistanceUnit unit) =>
    formatPaceValue(paceSeconds(meters, seconds, unitMeters: unit.meters), maxSeconds: 1800.0 * (unit.meters / 1000.0));

String formatSpeed(double meters, int seconds, DistanceUnit unit) {
  final v = speedPerHour(meters, seconds, unitMeters: unit.meters);
  return v == null || meters < 10 ? placeholder : v.toStringAsFixed(1);
}

String formatOptional(double? value, {int decimals = 0}) =>
    value == null || !value.isFinite ? placeholder : value.toStringAsFixed(decimals);

final _date = DateFormat('d MMM yyyy', appLocale);
final _dayMonth = DateFormat('d MMM', appLocale);
final _dateTime = DateFormat('d MMM yyyy · HH:mm', appLocale);
final _monthYear = DateFormat('MMMM yyyy', appLocale);

String formatDate(DateTime t) => _date.format(t);
String formatDayMonth(DateTime t) => _dayMonth.format(t);
String formatDateTime(DateTime t) => _dateTime.format(t);
String formatMonthYear(DateTime t) => _monthYear.format(t);

/// Default activity title based on the time of day, e.g. `Lari pagi`.
String defaultTitle(String sportLabel, DateTime startedAt) {
  final h = startedAt.hour;
  final part = h < 4
      ? 'malam'
      : h < 11
      ? 'pagi'
      : h < 15
      ? 'siang'
      : h < 19
      ? 'sore'
      : 'malam';
  return '$sportLabel $part';
}

/// Parses user numeric input accepting both `12.5` and `12,5`.
double? parseDecimal(String input) => double.tryParse(input.trim().replaceAll(',', '.'));

/// Goal values: metres (distance, elevation), seconds (time) or a count.
String formatGoalValue(GoalMetric metric, double value, DistanceUnit unit) => switch (metric) {
  GoalMetric.distance => '${formatDistance(value, unit, decimals: value / unit.meters < 100 ? 1 : 0)} ${unit.symbol}',
  GoalMetric.time => formatDurationShort(value.round()),
  GoalMetric.elevation => '${value.round()} m',
  GoalMetric.count => '${value.round()} aktivitas',
};
