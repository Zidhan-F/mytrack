import 'sport.dart';

enum GoalMetric {
  distance('distance', 'Jarak'),
  time('time', 'Waktu'),
  elevation('elevation', 'Elevasi'),
  count('count', 'Aktivitas');

  const GoalMetric(this.id, this.label);
  final String id;
  final String label;

  static GoalMetric fromId(String? id) =>
      GoalMetric.values.firstWhere((m) => m.id == id, orElse: () => GoalMetric.distance);
}

enum GoalPeriod {
  week('week', 'Mingguan', 'minggu ini'),
  month('month', 'Bulanan', 'bulan ini'),
  year('year', 'Tahunan', 'tahun ini');

  const GoalPeriod(this.id, this.label, this.phrase);
  final String id;
  final String label;
  final String phrase;

  static GoalPeriod fromId(String? id) =>
      GoalPeriod.values.firstWhere((p) => p.id == id, orElse: () => GoalPeriod.week);
}

/// A training goal. [target] is metres (distance, elevation), seconds (time)
/// or a number of activities (count). [sport] `null` counts every sport.
class Goal {
  const Goal({
    this.id,
    this.sport,
    required this.metric,
    required this.period,
    required this.target,
    required this.createdAt,
  });

  final int? id;
  final Sport? sport;
  final GoalMetric metric;
  final GoalPeriod period;
  final double target;
  final DateTime createdAt;
}
