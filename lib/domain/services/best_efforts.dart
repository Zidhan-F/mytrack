import '../models/activity.dart';
import '../models/segment.dart';
import '../models/sport.dart';
import '../models/track_point.dart';
import 'geo.dart';
import 'metrics.dart';

/// A standard distance for best efforts.
class EffortDistance {
  const EffortDistance(this.meters, this.label);
  final int meters;
  final String label;
}

/// Distances timed for running, walking and hiking.
const footEffortDistances = [
  EffortDistance(400, '400 m'),
  EffortDistance(805, '1/2 mil'),
  EffortDistance(1000, '1 km'),
  EffortDistance(1609, '1 mil'),
  EffortDistance(3219, '2 mil'),
  EffortDistance(5000, '5 km'),
  EffortDistance(10000, '10 km'),
  EffortDistance(15000, '15 km'),
  EffortDistance(16093, '10 mil'),
  EffortDistance(20000, '20 km'),
  EffortDistance(21098, 'Half marathon'),
  EffortDistance(42195, 'Marathon'),
];

/// Distances timed for cycling.
const rideEffortDistances = [
  EffortDistance(5000, '5 km'),
  EffortDistance(10000, '10 km'),
  EffortDistance(20000, '20 km'),
  EffortDistance(40000, '40 km'),
  EffortDistance(50000, '50 km'),
  EffortDistance(100000, '100 km'),
];

List<EffortDistance> effortDistancesFor(Sport sport) => sport == Sport.ride ? rideEffortDistances : footEffortDistances;

EffortDistance? effortDistance(Sport sport, int meters) {
  for (final d in effortDistancesFor(sport)) {
    if (d.meters == meters) return d;
  }
  return null;
}

/// Fastest active time for every standard distance the route covers.
Map<int, int> computeBestEfforts(List<TrackPoint> points, Sport sport, {List<double>? cumulative}) {
  if (points.length < 2) return const {};
  final cum = cumulative ?? cumulativeDistances(points);
  final result = <int, int>{};
  for (final d in effortDistancesFor(sport)) {
    if (cum.last < d.meters) break;
    final seconds = bestEffortSeconds(points, d.meters.toDouble(), cumulative: cum);
    if (seconds != null && seconds > 0) result[d.meters] = seconds;
  }
  return result;
}

/// A best effort that ranked in the top three when it was set.
class EffortAchievement {
  const EffortAchievement({required this.distance, required this.seconds, required this.rank});
  final EffortDistance distance;
  final int seconds;

  /// 1 = personal record, 2 = second best, 3 = third best.
  final int rank;
  bool get isRecord => rank == 1;
}

/// Achievements per activity id, ranked against earlier activities of the
/// same sport only ("at the time"), like a trophy earned on the day.
Map<int, List<EffortAchievement>> effortAchievements(List<Activity> activities) {
  final sorted = [
    for (final a in activities)
      if (a.id != null && a.status == ActivityStatus.completed && a.bestEfforts.isNotEmpty) a,
  ]..sort((a, b) => a.startedAt.compareTo(b.startedAt));

  final podium = <(Sport, int), List<int>>{};
  final result = <int, List<EffortAchievement>>{};
  for (final a in sorted) {
    for (final entry in a.bestEfforts.entries) {
      final distance = effortDistance(a.sport, entry.key);
      if (distance == null) continue;
      final top = podium.putIfAbsent((a.sport, entry.key), () => []);
      final rank = 1 + top.where((s) => s <= entry.value).length;
      if (rank <= 3) {
        (result[a.id!] ??= []).add(EffortAchievement(distance: distance, seconds: entry.value, rank: rank));
      }
      top
        ..add(entry.value)
        ..sort();
      if (top.length > 3) top.removeLast();
    }
  }
  return result;
}

/// One entry of an all-time best effort leaderboard.
class EffortEntry {
  const EffortEntry(this.seconds, this.activity);
  final int seconds;
  final Activity activity;
}

/// All efforts at [meters] for [sport], fastest first.
List<EffortEntry> effortLeaderboard(List<Activity> activities, Sport sport, int meters) {
  final entries =
      [
        for (final a in activities)
          if (a.sport == sport && a.status == ActivityStatus.completed && a.bestEfforts[meters] != null)
            EffortEntry(a.bestEfforts[meters]!, a),
      ]..sort(
        (a, b) => a.seconds != b.seconds
            ? a.seconds.compareTo(b.seconds)
            : a.activity.startedAt.compareTo(b.activity.startedAt),
      );
  return entries;
}

/// 1-based all-time rank of [activity]'s effort at [meters], or `null`.
int? allTimeRank(List<Activity> activities, Activity activity, int meters) {
  final board = effortLeaderboard(activities, activity.sport, meters);
  final index = board.indexWhere((e) => e.activity.id == activity.id);
  return index < 0 ? null : index + 1;
}

/// Podium (1–3) of each segment effort among the efforts on the same segment
/// that happened before it, like "2nd fastest time" badges. Keyed by effort
/// id; efforts outside the podium are absent.
Map<int, int> segmentPodiums(List<SegmentEffort> efforts) {
  final bySegment = <int, List<SegmentEffort>>{};
  for (final e in efforts) {
    (bySegment[e.segmentId] ??= []).add(e);
  }
  final result = <int, int>{};
  for (final list in bySegment.values) {
    list.sort((a, b) => a.startedAt.compareTo(b.startedAt));
    final times = <int>[];
    for (final e in list) {
      final rank = times.where((t) => t <= e.elapsedSeconds).length + 1;
      if (rank <= 3 && e.id != null) result[e.id!] = rank;
      times.add(e.elapsedSeconds);
    }
  }
  return result;
}
