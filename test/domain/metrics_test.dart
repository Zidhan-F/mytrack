import 'package:flutter_test/flutter_test.dart';
import 'package:mytrack/domain/models/sport.dart';
import 'package:mytrack/domain/models/track_point.dart';
import 'package:mytrack/domain/services/geo.dart';
import 'package:mytrack/domain/services/metrics.dart';

import '../support/fixtures.dart';

void main() {
  group('geo', () {
    test('haversine matches one hundredth of a degree on the equator', () {
      expect(haversineMeters(0, 0, 0, 0.01), closeTo(1111.95, 0.5));
    });

    test('distance is never bridged across segments', () {
      final a = straightTrack(count: 2, segment: 0);
      final b = straightTrack(count: 2, segment: 1, startLng: 0.01, startElapsed: 10);
      final points = [...a, ...b];
      expect(totalDistance(points), closeTo(12, 0.1)); // 6 m + 6 m, not the 1.1 km jump
      expect(segmentsOf(points).length, 2);
      expect(cumulativeDistances(points).last, closeTo(12, 0.1));
    });

    test('bounds of a track', () {
      final b = GeoBounds.of(straightTrack(count: 3))!;
      expect(b.minLng, 0);
      expect(b.maxLng, greaterThan(0));
      expect(GeoBounds.of(const []), isNull);
    });
  });

  group('pace and speed', () {
    test('pace per km and per mile', () {
      expect(paceSeconds(5000, 1800), 360);
      expect(paceSeconds(1609.344, 480, unitMeters: 1609.344), 480);
      expect(paceSeconds(5, 100), isNull, reason: 'too short to be meaningful');
      expect(paceSeconds(1000, 0), isNull);
    });

    test('speed', () {
      expect(speedPerHour(10000, 3600), 10);
      expect(speedPerHour(100, 0), isNull);
    });
  });

  group('splits', () {
    test('3.5 km at 4 m/s gives three full splits and one partial', () {
      // 4 m/s → 250 s per km. 3500 m / 8 m per step = 437.5 steps.
      final points = straightTrack(count: 439, speedMps: 4);
      final splits = computeSplits(points);
      expect(splits.length, 4);
      for (final s in splits.take(3)) {
        expect(s.isPartial, isFalse);
        expect(s.seconds, closeTo(250, 1));
      }
      expect(splits.last.isPartial, isTrue);
      expect(splits.last.paceSeconds, closeTo(250, 2));
    });

    test('pause time is excluded because elapsed time is active time', () {
      final first = straightTrack(count: 64, speedMps: 4); // 504 m
      final second = straightTrack(
        count: 64,
        speedMps: 4,
        segment: 1,
        startLng: first.last.longitude + 0.001, // moved while paused
        startElapsed: first.last.elapsedSeconds + 2,
        start: DateTime.utc(2026, 12, 1, 7), // one hour later in wall time
      );
      final splits = computeSplits([...first, ...second]);
      expect(splits.first.seconds, closeTo(252, 4));
    });

    test('splits per mile', () {
      final points = straightTrack(count: 450, speedMps: 4); // ≈3.6 km
      final splits = computeSplits(points, unitMeters: 1609.344);
      expect(splits.where((s) => !s.isPartial).length, 2);
      expect(splits.first.seconds, closeTo(402, 1));
    });

    test('empty or single point has no splits', () {
      expect(computeSplits(const []), isEmpty);
      expect(computeSplits(straightTrack(count: 1)), isEmpty);
    });
  });

  group('best effort', () {
    test('finds the fastest kilometre inside a run', () {
      final slow = straightTrack(count: 160, speedMps: 2.5); // 795 m @ 400 s/km
      final fast = straightTrack(
        count: 200,
        speedMps: 5,
        startLng: slow.last.longitude + 5 / metersPerDegree,
        startElapsed: slow.last.elapsedSeconds + 1,
      ); // 1990 m @ 200 s/km
      final best = bestEffortSeconds([...slow, ...fast], 1000);
      expect(best, closeTo(200, 2));
    });

    test('returns null when the activity is shorter than the target', () {
      expect(bestEffortSeconds(straightTrack(count: 10), 1000), isNull);
    });
  });

  group('elevation', () {
    test('null without altitude data', () {
      expect(computeElevationGain(straightTrack(count: 50)), isNull);
      expect(computeElevationGain(straightTrack(count: 50, altitude: (_) => 0)), isNull);
    });

    test('counts a steady climb and ignores noise', () {
      // Climb 0.5 m per point for 100 points (≈50 m) with ±1 m jitter.
      final climb = straightTrack(count: 100, altitude: (i) => 100 + i * 0.5 + (i.isEven ? 1 : -1));
      expect(computeElevationGain(climb), closeTo(48, 4));

      final flatNoise = straightTrack(count: 100, altitude: (i) => 100 + (i.isEven ? 1.2 : -1.2));
      expect(computeElevationGain(flatNoise), 0);
    });
  });

  group('calories', () {
    test('needs a weight', () {
      expect(estimateCalories(sport: Sport.run, distanceMeters: 5000, activeSeconds: 1800, weightKg: null), isNull);
    });

    test('running 10 km/h for an hour at 70 kg is around 770 kcal', () {
      final kcal = estimateCalories(sport: Sport.run, distanceMeters: 10000, activeSeconds: 3600, weightKg: 70)!;
      expect(kcal, closeTo(773, 5));
    });

    test('walking burns less than running', () {
      final walk = estimateCalories(sport: Sport.walk, distanceMeters: 5000, activeSeconds: 3600, weightKg: 70)!;
      expect(walk, closeTo(248, 5));
    });

    test('cycling uses speed bands', () {
      final easy = estimateCalories(sport: Sport.ride, distanceMeters: 15000, activeSeconds: 3600, weightKg: 70)!;
      final fast = estimateCalories(sport: Sport.ride, distanceMeters: 30000, activeSeconds: 3600, weightKg: 70)!;
      expect(easy, 280);
      expect(fast, 840);
    });
  });

  test('ActivityMetrics.compute fills best efforts for a 5 km run', () {
    final points = straightTrack(count: 630, speedMps: 4); // 5032 m
    final m = ActivityMetrics.compute(
      points: points,
      sport: Sport.run,
      activeSeconds: points.last.elapsedSeconds,
      distanceMeters: totalDistance(points),
      weightKg: 70,
    );
    expect(m.best1kSeconds, closeTo(250, 1));
    expect(m.best5kSeconds, closeTo(1250, 2));
    expect(m.best10kSeconds, isNull);
    expect(m.caloriesKcal, isNotNull);
    expect(m.elevationGainMeters, isNull);
  });

  test('TrackPoint JSON round trip and validation', () {
    final p = straightTrack(count: 2, altitude: (_) => 12.5).last;
    final copy = TrackPoint.fromJson(p.toJson());
    expect(copy.latitude, p.latitude);
    expect(copy.longitude, p.longitude);
    expect(copy.altitude, 12.5);
    expect(copy.timestamp.isAtSameMomentAs(p.timestamp), isTrue);
    expect(
      () => TrackPoint.fromJson({...p.toJson(), 'lat': 95}),
      throwsFormatException,
    );
  });
}
