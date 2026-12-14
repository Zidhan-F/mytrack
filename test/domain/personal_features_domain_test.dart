import 'package:flutter_test/flutter_test.dart';
import 'package:mytrack/app/settings_controller.dart';
import 'package:mytrack/core/format.dart';
import 'package:mytrack/data/io/csv_codec.dart';
import 'package:mytrack/data/repositories/settings_repository.dart';
import 'package:mytrack/domain/models/activity.dart';
import 'package:mytrack/domain/models/app_settings.dart';
import 'package:mytrack/domain/models/sport.dart';
import 'package:mytrack/domain/models/track_point.dart';
import 'package:mytrack/domain/models/workout_plan.dart';
import 'package:mytrack/domain/services/analysis.dart';
import 'package:mytrack/domain/services/audio_cues.dart';
import 'package:mytrack/domain/services/interval_engine.dart';
import 'package:mytrack/domain/services/metrics.dart';
import 'package:mytrack/domain/services/pace_coloring.dart';
import 'package:mytrack/domain/services/training.dart';
import 'package:shared_preferences/shared_preferences.dart';

TrackPoint _pt(double lat, double lng, int sec, {int seg = 0, double? alt}) => TrackPoint(
  timestamp: DateTime.utc(2026, 12, 3).add(Duration(seconds: sec)),
  elapsedSeconds: sec,
  latitude: lat,
  longitude: lng,
  altitude: alt,
  accuracy: 5,
  segment: seg,
);

void main() {
  group('PaceTarget (Virtual Pacer)', () {
    test('returns null before 50 m and evaluates ahead/behind accurately', () {
      const target = PaceTarget(secondsPerUnit: 300, unitMeters: 1000, targetDistanceMeters: 5000);
      expect(target.evaluate(30, 10), isNull);

      // 1 km in 285 s vs 300 s target -> 15 s ahead
      final ahead = target.evaluate(1000, 285)!;
      expect(ahead.onOrAhead, isTrue);
      expect(ahead.deltaSeconds, -15);
      expect(ahead.projectedFinishSeconds, 1425);
      expect(spokenPacerDelta(ahead), contains('di depan target'));

      // 1 km in 312 s vs 300 s target -> 12 s behind
      final behind = target.evaluate(1000, 312)!;
      expect(behind.onOrAhead, isFalse);
      expect(behind.deltaSeconds, 12);
      expect(spokenPacerDelta(behind), contains('di belakang target'));
    });

    test('PaceTarget.fromGoal derives pace and AudioCuePlanner appends pacer delta', () {
      final goal = PaceTarget.fromGoal(distanceMeters: 5000, targetSeconds: 1500, unitMeters: 1000);
      expect(goal.secondsPerUnit, closeTo(300, 0.01));

      final planner = AudioCuePlanner(unitMeters: 1000, unitName: 'kilometer', sport: Sport.run);
      final status = goal.evaluate(1000, 288);
      final cue = planner.onProgress(1000, 288, pacer: status);
      expect(cue, isNotNull);
      expect(cue, contains('1 kilometer'));
      expect(cue, contains('12 detik di depan target'));
    });
  });

  group('IntervalEngine', () {
    test('advances duration and distance phases and emits voice cues', () {
      const workout = IntervalWorkout(
        name: 'Tes Campuran',
        sport: Sport.run,
        steps: [
          IntervalStep(kind: IntervalKind.warmup, measure: IntervalMeasure.duration, targetValue: 60),
          IntervalStep(kind: IntervalKind.work, measure: IntervalMeasure.distance, targetValue: 400),
          IntervalStep(kind: IntervalKind.cooldown, measure: IntervalMeasure.duration, targetValue: 30),
        ],
      );
      final engine = IntervalEngine(workout);

      final s0 = engine.update(0, 0);
      expect(s0.progress.stepIndex, 0);
      expect(s0.progress.remainingValue, 60);
      expect(s0.cue, contains('Pemanasan'));

      final s1 = engine.update(100, 30);
      expect(s1.progress.stepIndex, 0);
      expect(s1.progress.remainingValue, 30);
      expect(s1.cue, isNull);

      // Crossing 60 s triggers distance phase (400 m starting from 150 m).
      final s2 = engine.update(150, 60);
      expect(s2.progress.stepIndex, 1);
      expect(s2.progress.remainingValue, 400);
      expect(s2.cue, contains('400 meter'));

      // 250 m into step -> 150 m left
      final s3 = engine.update(400, 120);
      expect(s3.progress.stepIndex, 1);
      expect(s3.progress.remainingValue, closeTo(150, 0.01));

      // Crossing 400 m (total 550 m) triggers cooldown (30 s from t=150)
      final s4 = engine.update(550, 150);
      expect(s4.progress.stepIndex, 2);
      expect(s4.cue, contains('Pendinginan'));

      // Crossing 30 s finishes workout
      final s5 = engine.update(620, 180);
      expect(s5.progress.completed, isTrue);
      expect(s5.cue, contains('selesai'));
    });

    test('skipStep jumps cleanly to next phase', () {
      final workout = IntervalWorkout.builtInPresets().first;
      final engine = IntervalEngine(workout);
      engine.update(0, 0);
      final cue = engine.skipStep(50, 20);
      expect(cue, isNotNull);
      expect(engine.stepIndex, 1);
    });
  });

  group('computePaceColoredSlices', () {
    test('separates fast and slow sections without bridging across segments', () {
      // Slow segment 0 (~1 m/s), then fast segment 1 (~5 m/s)
      final pts = <TrackPoint>[];
      for (var i = 0; i <= 10; i++) {
        pts.add(_pt(-6.2 + i * 0.000018, 106.8, i * 2, seg: 0)); // ~1 m/s
      }
      for (var i = 0; i <= 10; i++) {
        pts.add(_pt(-6.19 + i * 0.00009, 106.8, 40 + i * 2, seg: 1)); // ~5 m/s
      }
      final slices = computePaceColoredSlices(pts);
      expect(slices.length, greaterThanOrEqualTo(2));
      // Every slice stays strictly within a single segment.
      for (final s in slices) {
        final seg = s.points.first.segment;
        expect(s.points.every((p) => p.segment == seg), isTrue);
      }
      final slowRatio = slices.first.speedRatio;
      final fastRatio = slices.last.speedRatio;
      expect(fastRatio, greaterThan(slowRatio));
    });
  });

  group('CsvCodec', () {
    test('encodes activities with mood, weather and RFC 4180 quoting', () {
      final a = Activity(
        id: 1,
        sport: Sport.run,
        title: 'Lari "Pagi", Senayan',
        notes: 'Angin sejuk,\nnyaman',
        startedAt: DateTime(2026, 12, 3, 6, 0),
        activeSeconds: 1800,
        distanceMeters: 5000,
        elevationGainMeters: 42.5,
        caloriesKcal: 340,
        perceivedExertion: 6,
        mood: ActivityMood.fresh,
        weather: ActivityWeather.sunny,
      );
      final csv = CsvCodec.encodeActivities([a], DistanceUnit.km);
      final lines = csv.trim().split('\n');
      expect(lines.first, contains('jarak_km'));
      expect(lines.first, contains('perasaan,cuaca'));
      expect(csv, contains('"Lari ""Pagi"", Senayan"'));
      expect(csv, contains('Segar,Cerah'));
      expect(csv, contains('5.00'));
      expect(csv, contains('6:00'));
    });
  });

  group('Strava-style analytics: computePaceZones & weeklyEffortSummary', () {
    test('computePaceZones distributes moving time across 6 Strava threshold zones summing to 100%', () {
      final pts = <TrackPoint>[];
      var t = 0;
      var lat = -6.2;
      // 15 slow samples (~1.5 m/s), 15 steady (~3.0 m/s), 15 fast (~4.5 m/s)
      for (final stepDeg in [0.000027, 0.000054, 0.000081]) {
        for (var i = 0; i < 15; i++) {
          pts.add(_pt(lat, 106.8, t));
          lat += stepDeg;
          t += 2;
        }
      }
      final zones = computePaceZones(pts, thresholdSpeedMps: 3.2);
      expect(zones.length, 6);
      expect(zones.first.label, 'Pemulihan');
      expect(zones[3].label, 'Ambang');
      expect(zones.last.label, 'Anaerobik');
      final totalFraction = zones.fold<double>(0, (sum, z) => sum + z.fraction);
      expect(totalFraction, closeTo(1.0, 0.001));
      expect(zones.first.seconds, greaterThan(0));
      expect(zones.last.seconds, greaterThan(0));
    });

    test('formatLivePaceValue rounds to nearest 5 seconds and hides slow-crawl GPS jitter', () {
      expect(formatLivePaceValue(297), '4:55');
      expect(formatLivePaceValue(298), '5:00');
      expect(formatLivePaceValue(300), '5:00');
      expect(formatLivePaceValue(1800), '30:00');
      expect(formatLivePaceValue(1801), placeholder);
      expect(formatLivePaceValue(2700, unitMeters: DistanceUnit.mi.meters), '45:00');
      expect(formatLivePaceValue(3000, unitMeters: DistanceUnit.mi.meters), placeholder);
    });

    test('Grade Adjusted Pace (GAP) adjusts uphill pace faster and populates SplitTime.gapSeconds', () {
      // Steady ~3.0 m/s horizontal speed over ~1.1 km with +10% continuous climb
      final pts = <TrackPoint>[];
      var lat = -6.2;
      var alt = 100.0;
      // ~0.000054 deg lat ~= 6.0 m every 2 seconds -> ~3.0 m/s -> 333 s/km raw pace
      for (var i = 0; i < 190; i++) {
        pts.add(_pt(lat, 106.8, i * 2, alt: alt));
        lat += 0.000054;
        alt += 0.6; // +10% climb
      }
      final gap = gradeAdjustedPaceSeconds(pts);
      expect(gap, isNotNull);
      // Flat raw pace is ~333 s/km; climbing +10% yields much faster GAP (< 260 s/km).
      expect(gap!, lessThan(260));
      expect(gap, greaterThan(150));

      final splits = computeSplits(pts);
      expect(splits, isNotEmpty);
      expect(splits.first.gapSeconds, isNotNull);
      expect(splits.first.gapSeconds!, lessThan(splits.first.paceSeconds));

      final profile = gapProfile(pts);
      expect(profile.length, greaterThan(10));
      expect(profile.every((s) => s.y > 3.0), isTrue);
    });

    test('estimateThresholdSpeedMps and SettingsRepository thresholdPaceSecPerKm work cleanly', () async {
      final fastRun = Activity(
        id: 1,
        sport: Sport.run,
        title: 'Tempo 25m',
        startedAt: DateTime(2026, 12, 1),
        activeSeconds: 25 * 60,
        distanceMeters: 25 * 60 * 3.8, // 3.8 m/s (~4:23/km)
      );
      final easyRun = Activity(
        id: 2,
        sport: Sport.run,
        title: 'Santai 30m',
        startedAt: DateTime(2026, 12, 2),
        activeSeconds: 30 * 60,
        distanceMeters: 30 * 60 * 2.8, // 2.8 m/s
      );
      final est = estimateThresholdSpeedMps([fastRun, easyRun], sport: Sport.run);
      expect(est, closeTo(3.8 * 1.03, 0.05));

      SharedPreferences.setMockInitialValues({});
      final repo = SettingsRepository(await SharedPreferences.getInstance());
      final controller = SettingsController(repo);
      expect(controller.value.thresholdPaceSecPerKm, isNull);

      await controller.setThresholdPace(285);
      expect(controller.value.thresholdPaceSecPerKm, 285);
      expect(repo.load().thresholdPaceSecPerKm, 285);

      // Invalid values rejected cleanly.
      expect(() => controller.setThresholdPace(90), throwsArgumentError);
      expect(controller.value.thresholdPaceSecPerKm, 285);

      await controller.setThresholdPace(null);
      expect(controller.value.thresholdPaceSecPerKm, isNull);
    });

    test('weeklyEffortSummary compares current week effort against 3-week typical range', () {
      final now = DateTime(2026, 12, 3, 18, 0); // Thursday
      Activity act(DateTime when, int minutes, int rpe) => Activity(
        id: when.millisecondsSinceEpoch,
        sport: Sport.run,
        title: 'Run',
        startedAt: when,
        activeSeconds: minutes * 60,
        distanceMeters: minutes * 160,
        perceivedExertion: rpe,
      );
      final list = [
        act(now.subtract(const Duration(days: 1)), 40, 6), // this week: 240
        act(now.subtract(const Duration(days: 8)), 30, 5), // -1w: 150
        act(now.subtract(const Duration(days: 15)), 30, 5), // -2w: 150
        act(now.subtract(const Duration(days: 22)), 30, 5), // -3w: 150
      ];
      final summary = weeklyEffortSummary(list, now);
      expect(summary.currentScore, 240);
      expect(summary.typicalMin, lessThan(summary.typicalMax));
      expect(summary.band, WeeklyEffortBand.above);
    });
  });
}
