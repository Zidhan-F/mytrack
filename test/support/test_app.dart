import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:mytrack/app/app.dart';
import 'package:mytrack/core/format.dart';
import 'package:mytrack/data/database/app_database.dart';
import 'package:mytrack/data/repositories/activity_repository.dart';
import 'package:mytrack/data/repositories/settings_repository.dart';
import 'package:mytrack/domain/models/activity.dart';
import 'package:mytrack/domain/models/sport.dart';
import 'package:mytrack/domain/services/geo.dart';
import 'package:mytrack/domain/services/metrics.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fake_location.dart';
import 'fixtures.dart';

class TestHarness {
  TestHarness(this.db, this.repository, this.dependencies, this.gps, this.clock);
  final FakeClock clock;
  final Database db;
  final ActivityRepository repository;
  final AppDependencies dependencies;
  final FakeLocationService gps;
}

/// Real SQLite (ffi, in memory), mocked preferences, fake GPS, no Maps key.
Future<TestHarness> createHarness({bool seed = true, Map<String, Object> prefs = const {}}) async {
  sqfliteFfiInit();
  await initializeDateFormatting(appLocale);
  Intl.defaultLocale = appLocale;
  SharedPreferences.setMockInitialValues({'weightKg': 68.0, ...prefs});
  PackageInfo.setMockInitialValues(
    appName: 'MY TRACK',
    packageName: 'com.zidhan.mytrack',
    version: '1.0.0',
    buildNumber: '1',
    buildSignature: '',
  );
  final db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
  final repo = ActivityRepository(db);
  if (seed) {
    for (final a in sampleActivities(DateTime.now())) {
      await repo.insertCompleted(a);
    }
  }
  final gps = FakeLocationService();
  final clock = FakeClock();
  final deps = AppDependencies(
    activities: repo,
    settings: SettingsRepository(await SharedPreferences.getInstance()),
    location: gps,
    mapsEnabled: false,
    trackerTicker: false,
    clock: clock.call,
  );
  return TestHarness(db, repo, deps, gps, clock);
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
      best1kSeconds: m.best1kSeconds,
      best5kSeconds: m.best5kSeconds,
      best10kSeconds: m.best10kSeconds,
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
