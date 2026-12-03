import 'dart:math' as math;

import 'package:intl/intl.dart';

import '../models/activity.dart';
import '../models/sport.dart';

enum ChallengeMetric {
  /// Sum of distance in the period.
  totalDistance,

  /// One activity at least this long.
  singleDistance,

  /// Sum of elevation gain.
  elevation,

  /// Number of distinct days with an activity.
  activeDays,

  /// Sum of active time.
  totalTime,
}

/// Badge artwork key; the UI maps it to an icon.
enum ChallengeBadge { distance, fiveK, half, climb, ride, days, walk }

/// A monthly challenge generated on the device (no server, no other athletes).
class Challenge {
  const Challenge({
    required this.id,
    required this.title,
    required this.description,
    required this.metric,
    required this.target,
    required this.start,
    required this.end,
    required this.badge,
    this.sports,
  });

  /// Stable id, e.g. `2026-12-run-distance`; joins are stored by id.
  final String id;
  final String title;
  final String description;
  final ChallengeMetric metric;

  /// Metres, seconds or days depending on [metric].
  final double target;
  final DateTime start;

  /// Exclusive.
  final DateTime end;
  final ChallengeBadge badge;

  /// `null` accepts every sport.
  final Set<Sport>? sports;

  bool accepts(Sport sport) => sports == null || sports!.contains(sport);
  bool isActive(DateTime now) => !now.isBefore(start) && now.isBefore(end);
  int daysLeft(DateTime now) => math.max(0, (end.difference(now).inMinutes / Duration.minutesPerDay).ceil());
}

String _monthName(DateTime month) => DateFormat.MMMM('id_ID').format(month);

/// The challenges offered for [month].
List<Challenge> monthlyChallenges(DateTime month) {
  final start = DateTime(month.year, month.month);
  final end = DateTime(month.year, month.month + 1);
  final ym = DateFormat('yyyy-MM').format(start);
  final name = _monthName(start);
  Challenge c(
    String key,
    String title,
    String description,
    ChallengeMetric metric,
    double target,
    ChallengeBadge badge, [
    Set<Sport>? sports,
  ]) => Challenge(
    id: '$ym-$key',
    title: title,
    description: description,
    metric: metric,
    target: target,
    start: start,
    end: end,
    badge: badge,
    sports: sports,
  );
  return [
    c(
      'run-distance',
      'Lari 50 km $name',
      'Kumpulkan total 50 km lari selama $name.',
      ChallengeMetric.totalDistance,
      50000,
      ChallengeBadge.distance,
      {Sport.run},
    ),
    c(
      '5k',
      'Tantangan 5K',
      'Selesaikan satu lari sejauh 5 km tanpa berhenti merekam di bulan $name.',
      ChallengeMetric.singleDistance,
      5000,
      ChallengeBadge.fiveK,
      {Sport.run},
    ),
    c(
      'half',
      'Half Marathon $name',
      'Tuntaskan 21,1 km dalam satu aktivitas lari.',
      ChallengeMetric.singleDistance,
      21097.5,
      ChallengeBadge.half,
      {Sport.run},
    ),
    c(
      'climb',
      'Pendaki $name',
      'Kumpulkan elevasi 1.000 m dari olahraga apa pun.',
      ChallengeMetric.elevation,
      1000,
      ChallengeBadge.climb,
    ),
    c(
      'ride',
      'Gowes 200 km',
      'Kayuh total 200 km selama $name.',
      ChallengeMetric.totalDistance,
      200000,
      ChallengeBadge.ride,
      {Sport.ride},
    ),
    c(
      'walk',
      'Jalan & Hiking 30 km',
      'Kumpulkan 30 km jalan kaki atau mendaki.',
      ChallengeMetric.totalDistance,
      30000,
      ChallengeBadge.walk,
      {Sport.walk, Sport.hike},
    ),
    c(
      'days',
      'Aktif 12 Hari',
      'Bergerak di 12 hari berbeda sepanjang $name.',
      ChallengeMetric.activeDays,
      12,
      ChallengeBadge.days,
    ),
  ];
}

class ChallengeProgress {
  const ChallengeProgress(this.challenge, {required this.value, this.completedAt});
  final Challenge challenge;
  final double value;

  /// When the target was reached, `null` while incomplete.
  final DateTime? completedAt;

  bool get completed => completedAt != null;
  double get fraction => (value / challenge.target).clamp(0.0, 1.0);
}

ChallengeProgress challengeProgress(Challenge c, List<Activity> all) {
  final relevant = [
    for (final a in all)
      if (a.status == ActivityStatus.completed &&
          c.accepts(a.sport) &&
          !a.startedAt.isBefore(c.start) &&
          a.startedAt.isBefore(c.end))
        a,
  ]..sort((a, b) => a.startedAt.compareTo(b.startedAt));

  var value = 0.0;
  DateTime? completedAt;
  final days = <DateTime>{};
  for (final a in relevant) {
    switch (c.metric) {
      case ChallengeMetric.totalDistance:
        value += a.distanceMeters;
      case ChallengeMetric.singleDistance:
        value = math.max(value, a.distanceMeters);
      case ChallengeMetric.elevation:
        value += a.elevationGainMeters ?? 0;
      case ChallengeMetric.activeDays:
        days.add(DateTime(a.startedAt.year, a.startedAt.month, a.startedAt.day));
        value = days.length.toDouble();
      case ChallengeMetric.totalTime:
        value += a.activeSeconds;
    }
    if (completedAt == null && value >= c.target) completedAt = a.startedAt;
  }
  return ChallengeProgress(c, value: value, completedAt: completedAt);
}

/// Parses the month encoded in a challenge id (`yyyy-MM-...`).
DateTime? challengeMonth(String id) {
  final match = RegExp(r'^(\d{4})-(\d{2})-').firstMatch(id);
  if (match == null) return null;
  return DateTime(int.parse(match.group(1)!), int.parse(match.group(2)!));
}

/// Rebuilds a challenge definition from its stored id.
Challenge? challengeById(String id) {
  final month = challengeMonth(id);
  if (month == null) return null;
  for (final c in monthlyChallenges(month)) {
    if (c.id == id) return c;
  }
  return null;
}
