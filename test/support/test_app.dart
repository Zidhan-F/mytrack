import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:mytrack/app/app.dart';
import 'package:mytrack/core/format.dart';
import 'package:mytrack/data/database/app_database.dart';
import 'package:mytrack/data/repositories/activity_repository.dart';
import 'package:mytrack/data/repositories/settings_repository.dart';
import 'package:mytrack/domain/models/activity.dart';
import 'package:mytrack/domain/models/gear.dart';
import 'package:mytrack/domain/models/goal.dart';
import 'package:mytrack/domain/models/saved_route.dart';
import 'package:mytrack/domain/models/segment.dart';
import 'package:mytrack/domain/models/sport.dart';
import 'package:mytrack/domain/services/challenges.dart';
import 'package:mytrack/domain/services/geo.dart';
import 'package:mytrack/domain/services/metrics.dart';
import 'package:mytrack/domain/services/route_tools.dart';
import 'package:mytrack/features/onboarding/tutorial_catalog.dart';
import 'package:mytrack/features/tracking/voice_coach.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fake_location.dart';
import 'fake_photos.dart';
import 'fixtures.dart';

class TestHarness {
  TestHarness(this.db, this.dependencies, this.gps, this.clock, this.voice, this.photos);
  final FakeClock clock;
  final Database db;
  final AppDependencies dependencies;
  final FakeLocationService gps;
  final RecordingVoiceCoach voice;
  final FakePhotoStore photos;

  ActivityRepository get repository => dependencies.activities;
}

/// Real SQLite (ffi, in memory), mocked preferences, fake GPS, no Maps key.
Future<TestHarness> createHarness({
  bool seed = true,
  bool library = false,
  Map<String, Object> prefs = const {},
}) async {
  sqfliteFfiInit();
  await initializeDateFormatting(appLocale);
  Intl.defaultLocale = appLocale;
  SharedPreferences.setMockInitialValues({
    'weightKg': 68.0,
    'countdownEnabled': false,
    'onboarded': true,
    'seenTutorials': TutorialTopic.allIds,
    ...prefs,
  });
  PackageInfo.setMockInitialValues(
    appName: 'MY TRACK',
    packageName: 'com.zidhan.mytrack',
    version: '1.0.0',
    buildNumber: '1',
    buildSignature: '',
  );
  final db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
  final gps = FakeLocationService();
  final clock = FakeClock(DateTime.now());
  final voice = RecordingVoiceCoach();
  final photos = FakePhotoStore();
  final deps = AppDependencies.forDatabase(
    db,
    settings: SettingsRepository(await SharedPreferences.getInstance()),
    location: gps,
    voice: voice,
    photos: photos,
    mapsEnabled: false,
    trackerTicker: false,
    clock: clock.call,
  );
  if (seed) {
    for (final a in sampleActivities(DateTime.now())) {
      await deps.activities.insertCompleted(a);
    }
  }
  if (library) await seedLibrary(deps);
  return TestHarness(db, deps, gps, clock, voice, photos);
}

/// Gear, a saved route, a segment with efforts, a goal and a joined
/// challenge, built from the sample activities (screenshots).
Future<void> seedLibrary(AppDependencies d) async {
  final now = DateTime.now();
  final shoesId = await d.gear.save(
    Gear(
      kind: GearKind.shoes,
      name: 'Sepatu harian',
      brand: 'Lokal',
      model: 'Daily 2',
      initialMeters: 120000,
      alertMeters: 600000,
      defaultFor: {Sport.run},
      createdAt: now,
    ),
  );
  final activities = await d.activities.completed();
  final run = activities.firstWhere((a) => a.sport == Sport.run);
  await d.activities.updateDetails(run.copyWith(gearId: shoesId, perceivedExertion: 6));
  final points = await d.activities.points(run.id!);
  final geo = simplify([for (final p in points) geoOf(p)]);
  await d.routes.insert(
    SavedRoute(
      name: 'Putaran taman',
      sport: Sport.run,
      points: geo,
      distanceMeters: polylineLength(geo),
      sourceActivityId: run.id,
      createdAt: now,
    ),
  );
  final slice = [for (final p in points.sublist(20, 160)) geoOf(p)];
  final segment = Segment(
    name: 'Sisi timur taman',
    sport: Sport.run,
    points: simplify(slice, toleranceMeters: 3),
    distanceMeters: polylineLength(slice),
    createdAt: now,
  );
  final segmentId = await d.segments.insert(segment);
  await d.indexer.indexSegment(segment.copyWith(id: segmentId));
  await d.plans.saveGoal(Goal(metric: GoalMetric.distance, period: GoalPeriod.week, target: 20000, createdAt: now));
  await d.plans.join(monthlyChallenges(now).first.id);
}

/// A loop-shaped run so the route preview and splits look realistic.
List<Activity> sampleActivities(DateTime now) {
  Activity build(String title, Sport sport, DateTime start, int count, double speed) {
    final points = loopTrack(count: count, speedMps: speed, start: start);
    final seconds = points.last.elapsedSeconds;
    final meters = totalDistance(points);
    final m = ActivityMetrics.compute(
      points: points,
      sport: sport,
      activeSeconds: seconds,
      distanceMeters: meters,
      weightKg: 68,
    );
    return Activity(
      sport: sport,
      title: title,
      startedAt: start,
      endedAt: start.add(Duration(seconds: seconds)),
      activeSeconds: seconds,
      distanceMeters: meters,
      elevationGainMeters: m.elevationGainMeters,
      caloriesKcal: m.caloriesKcal,
      maxSpeedMps: m.maxSpeedMps,
      bestEfforts: m.bestEfforts,
      points: points,
    );
  }

  final today = DateTime(now.year, now.month, now.day);
  return [
    build('Lari pagi', Sport.run, today.subtract(const Duration(days: 1)).add(const Duration(hours: 6)), 330, 2.7),
    build('Jalan sore', Sport.walk, today.subtract(const Duration(days: 2)).add(const Duration(hours: 17)), 280, 1.4),
    build('Gowes santai', Sport.ride, today.subtract(const Duration(days: 9)).add(const Duration(hours: 7)), 300, 6.5),
  ];
}
