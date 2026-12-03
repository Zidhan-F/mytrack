import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mytrack/domain/models/activity.dart';
import 'package:mytrack/domain/models/geo_point.dart';
import 'package:mytrack/domain/models/goal.dart';
import 'package:mytrack/domain/models/sport.dart';
import 'package:mytrack/domain/services/analysis.dart';
import 'package:mytrack/domain/services/audio_cues.dart';
import 'package:mytrack/domain/services/best_efforts.dart';
import 'package:mytrack/domain/services/challenges.dart';
import 'package:mytrack/domain/services/metrics.dart';
import 'package:mytrack/domain/services/progress.dart';
import 'package:mytrack/domain/services/route_tools.dart';
import 'package:mytrack/domain/services/training.dart';

import '../support/fixtures.dart';

GeoPoint east(double meters, [double north = 0]) => GeoPoint(north / metersPerDegree, meters / metersPerDegree);

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  group('best efforts', () {
    test('times every standard distance the run covers', () {
      final points = straightTrack(count: 660, speedMps: 4); // ≈5.27 km
      final efforts = computeBestEfforts(points, Sport.run);
      expect(efforts.keys, [400, 805, 1000, 1609, 3219, 5000]);
      expect(efforts[400], closeTo(100, 1));
      expect(efforts[5000], closeTo(1250, 2));
    });

    test('rides use cycling distances', () {
      final points = straightTrack(count: 400, speedMps: 8); // ≈6.4 km
      expect(computeBestEfforts(points, Sport.ride).keys, [5000]);
    });

    test('achievements rank against earlier activities only', () {
      final a1 = activity(id: 1, startedAt: DateTime(2026, 11, 1), best1k: 300);
      final a2 = activity(id: 2, startedAt: DateTime(2026, 11, 8), best1k: 280);
      final a3 = activity(id: 3, startedAt: DateTime(2026, 11, 15), best1k: 290);
      final a4 = activity(id: 4, startedAt: DateTime(2026, 11, 22), best1k: 310);
      final result = effortAchievements([a3, a1, a4, a2]);
      expect(result[1]!.single.rank, 1);
      expect(result[2]!.single.isRecord, isTrue);
      expect(result[3]!.single.rank, 2);
      expect(result[4], isNull, reason: 'fourth fastest earns nothing');
      expect(allTimeRank([a1, a2, a3, a4], a3, 1000), 2);
      expect(effortLeaderboard([a1, a2, a3, a4], Sport.run, 1000).first.activity.id, 2);
    });
  });

  group('training load', () {
    test('own RPE wins; otherwise workout type and speed estimate it', () {
      final rated = activity(startedAt: DateTime(2026, 12, 1), rpe: 9, seconds: 3600);
      expect(relativeEffort(rated).score, 540);
      expect(relativeEffort(rated).estimated, isFalse);

      final race = activity(startedAt: DateTime(2026, 12, 1), workoutType: WorkoutType.race);
      expect(effectiveRpe(race).rpe, 8);
      final easy = activity(startedAt: DateTime(2026, 12, 1), meters: 5000, seconds: 2000);
      final fast = activity(startedAt: DateTime(2026, 12, 1), meters: 5000, seconds: 1500);
      const typical = 5000 / 2000;
      expect(effectiveRpe(fast, typicalSpeed: typical).rpe, greaterThan(effectiveRpe(easy, typicalSpeed: typical).rpe));
    });

    test('fitness builds slowly, fatigue quickly, form drops in a hard block', () {
      final today = DateTime(2026, 12, 31);
      final block = [
        for (var d = 0; d < 28; d++) activity(startedAt: DateTime(2026, 12, 4 + d, 6), rpe: 6, seconds: 3600),
      ];
      final series = fitnessSeries(block, today, days: 60);
      expect(series.length, 60);
      final last = series.last;
      expect(last.fatigue, greaterThan(last.fitness));
      expect(last.form, lessThan(0));
      expect(last.fitness, inInclusiveRange(150, 300));
      expect(series.first.fitness, 0);
    });

    test('weekly and daily streaks', () {
      final now = DateTime(2026, 12, 3, 12); // Thursday
      final acts = [
        activity(startedAt: DateTime(2026, 12, 2)), // this week, yesterday
        activity(startedAt: DateTime(2026, 12, 1)),
        activity(startedAt: DateTime(2026, 11, 25)),
        activity(startedAt: DateTime(2026, 11, 17)),
        activity(startedAt: DateTime(2026, 11, 3)), // gap week before this
      ];
      final s = streaks(acts, now);
      expect(s.currentWeeks, 3);
      expect(s.longestWeeks, 3);
      expect(s.currentDays, 2, reason: 'today is not over yet, so yesterday still counts');
      expect(s.activeToday, isFalse);
      expect(s.activeThisWeek, isTrue);
    });
  });

  group('segments', () {
    final segment = [east(500), east(750), east(1000)];

    test('a pass in the same direction is timed', () {
      final points = straightTrack(count: 300, speedMps: 4);
      final matches = matchSegment(segment, points);
      expect(matches.length, 1);
      expect(matches.single.elapsedSeconds, closeTo(125, 4));
    });

    test('the opposite direction does not count', () {
      final points = pathTrack([(2000, 0), (0, 0)]);
      expect(matchSegment(segment, points), isEmpty);
    });

    test('leaving the segment half way does not count', () {
      final points = pathTrack([(0, 0), (700, 0), (700, 1000)]);
      expect(matchSegment(segment, points), isEmpty);
    });

    test('two laps give two efforts', () {
      final points = pathTrack([(0, 0), (1200, 0), (1200, 150), (0, 150), (0, 0), (1200, 0)]);
      expect(matchSegment(segment, points).length, 2);
    });

    test('a pause in the middle breaks the effort', () {
      final a = pathTrack([(0, 0), (700, 0)]);
      final b = pathTrack([(700, 0), (1500, 0)], segment: 1, startElapsed: a.last.elapsedSeconds + 2);
      expect(matchSegment(segment, [...a, ...b]), isEmpty);
    });
  });

  group('route tools', () {
    test('simplify keeps a straight line as its two ends', () {
      final line = [for (var i = 0; i <= 100; i++) east(i * 10.0)];
      expect(simplify(line).length, 2);
      final corner = [...line, for (var i = 1; i <= 50; i++) east(1000, i * 10.0)];
      expect(simplify(corner).length, 3);
    });

    test('resample spaces points evenly', () {
      final r = resample([east(0), east(1000)], 100);
      expect(r.length, 11);
      expect(polylineLength(r), closeTo(1000, 1));
    });

    test('similar routes', () {
      final a = [
        for (final p in pathTrack([(0, 0), (1000, 0), (1000, 500)])) geoOf(p),
      ];
      final b = [
        for (final p in pathTrack([(0, 15), (1010, 15), (1010, 500)])) geoOf(p),
      ];
      final c = [
        for (final p in pathTrack([(0, 0), (0, 1000), (500, 1000)])) geoOf(p),
      ];
      expect(routesSimilar(a, b), isTrue);
      expect(routesSimilar(a, c), isFalse);
    });

    test('route progress gives distance to go and distance off the route', () {
      final route = [east(0), east(500), east(500, 500)]; // L-shaped, 1 km
      final start = routeProgress(route, east(0));
      expect(start.totalMeters, closeTo(1000, 1));
      expect(start.remainingMeters, closeTo(1000, 1));
      expect(start.offRouteMeters, closeTo(0, 0.5));

      final corner = routeProgress(route, east(500, 200));
      expect(corner.remainingMeters, closeTo(300, 1));
      expect(corner.offRouteMeters, closeTo(0, 0.5));

      final off = routeProgress(route, east(250, 80));
      expect(off.remainingMeters, closeTo(750, 1));
      expect(off.offRouteMeters, closeTo(80, 1));
      expect(routeProgress([east(0)], east(10)).totalMeters, 0);
    });

    test('privacy trim removes both ends', () {
      final points = straightTrack(count: 126, speedMps: 4); // 1000 m
      final trimmed = trimEnds(points, 200);
      expect(trimmed.first.longitude * metersPerDegree, greaterThanOrEqualTo(199));
      expect(trimmed.last.longitude * metersPerDegree, lessThanOrEqualTo(801));
      expect(trimEnds(points, 600), isEmpty);
    });
  });

  group('analysis', () {
    test('speed profile of a steady run is flat', () {
      final profile = speedProfile(straightTrack(count: 400, speedMps: 3.5));
      expect(profile, isNotEmpty);
      for (final s in profile) {
        expect(s.y, closeTo(3.5, 0.05));
      }
    });

    test('current speed uses the last 30 s', () {
      final slow = straightTrack(count: 50, speedMps: 2);
      final fast = straightTrack(count: 30, speedMps: 5, startLng: slow.last.longitude, startElapsed: 100).skip(1);
      expect(currentSpeed([...slow, ...fast]), closeTo(5, 0.1));
    });

    test('splits carry elevation change and max speed is sustained', () {
      final points = straightTrack(count: 260, speedMps: 4, altitude: (i) => i * 0.1); // climbs 0.8 m per km... ×8
      final splits = computeSplits(points);
      expect(splits.first.elevationDelta, closeTo(12.5, 1));
      expect(maxSustainedSpeed(points), closeTo(4, 0.05));
    });
  });

  group('audio cues', () {
    test('speaks once per kilometre', () {
      final planner = AudioCuePlanner(unitMeters: 1000, unitName: 'kilometer', sport: Sport.run);
      expect(planner.onProgress(950, 300), isNull);
      expect(
        planner.onProgress(1010, 330),
        '1 kilometer. Waktu 5 menit 30 detik. Pace rata-rata 5 menit 27 detik per kilometer.',
      );
      expect(planner.onProgress(1500, 480), isNull);
      final ride = AudioCuePlanner(unitMeters: 1000, unitName: 'kilometer', sport: Sport.ride);
      expect(ride.onProgress(10000, 1800), contains('Kecepatan rata-rata 20 kilometer per jam'));
      expect(spokenDuration(3725), '1 jam 2 menit 5 detik');
    });
  });

  group('challenges', () {
    final month = DateTime(2026, 12);

    test('monthly set and stable ids', () {
      final list = monthlyChallenges(month);
      expect(list.length, 7);
      expect(list.first.id, '2026-12-run-distance');
      expect(challengeById('2026-12-half')!.target, 21097.5);
      expect(challengeById('nonsense'), isNull);
    });

    test('progress and completion date', () {
      final c = challengeById('2026-12-run-distance')!;
      final acts = [
        activity(startedAt: DateTime(2026, 12, 2), meters: 20000),
        activity(startedAt: DateTime(2026, 12, 9), meters: 31000),
        activity(startedAt: DateTime(2026, 12, 12), meters: 5000, sport: Sport.ride),
        activity(startedAt: DateTime(2026, 11, 30), meters: 40000),
      ];
      final p = challengeProgress(c, acts);
      expect(p.value, 51000);
      expect(p.completed, isTrue);
      expect(p.completedAt, DateTime(2026, 12, 9));

      final days = challengeProgress(challengeById('2026-12-days')!, acts);
      expect(days.value, 3);
      expect(days.completed, isFalse);
    });
  });

  group('progress', () {
    final now = DateTime(2026, 12, 3, 12);
    final acts = [
      activity(startedAt: DateTime(2026, 12, 1), meters: 10000, seconds: 3000, elevation: 50),
      activity(startedAt: DateTime(2026, 11, 20), meters: 8000, seconds: 2400),
      activity(startedAt: DateTime(2026, 3, 1), meters: 21000, seconds: 7200),
      activity(startedAt: DateTime(2025, 6, 1), meters: 42195, seconds: 15000),
    ];

    test('goal progress and pacing', () {
      final goal = Goal(metric: GoalMetric.distance, period: GoalPeriod.week, target: 20000, createdAt: now);
      final p = goalProgress(goal, acts, now);
      expect(p.value, 10000);
      expect(p.fraction, 0.5);
      expect(p.onTrack, isTrue, reason: 'half way on Thursday noon is ahead of schedule');
    });

    test('profile stats and year in sport', () {
      final s = profileStats(acts, Sport.run, now);
      expect(s.allTime.count, 4);
      expect(s.yearToDate.distanceMeters, 39000);
      expect(s.longest!.distanceMeters, 42195);
      final y = yearSummary(acts, 2026);
      expect(y.totals.count, 3);
      expect(y.busiestMonth, 2); // March
      expect(y.favoriteSport, Sport.run);
      expect(yearSummary(acts, 2020).isEmpty, isTrue);
    });

    test('training log groups by weekday, newest week first', () {
      final log = trainingLog(acts, now, weeks: 3);
      expect(log.first.days[DateTime.tuesday - 1].length, 1);
      expect(log.first.totals.distanceMeters, 10000);
      expect(maxDayDistance(log), 10000);
      expect(weeklyTotals(acts, now, weeks: 3).last.totals.count, 1);
    });
  });
}
