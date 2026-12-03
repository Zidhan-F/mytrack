import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mytrack/data/database/app_database.dart';
import 'package:mytrack/data/repositories/activity_repository.dart';
import 'package:mytrack/domain/models/activity.dart';
import 'package:mytrack/domain/models/sport.dart';
import 'package:mytrack/domain/services/geo.dart';
import 'package:mytrack/domain/services/metrics.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/fixtures.dart';

void main() {
  sqfliteFfiInit();
  late Database db;
  late ActivityRepository repo;

  setUp(() async {
    db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
    repo = ActivityRepository(db);
  });

  tearDown(() => db.close());

  test('session lifecycle: create, checkpoint, recover, complete', () async {
    final started = DateTime(2026, 12, 3, 6);
    final id = await repo.createSession(Sport.run, started);
    final first = straightTrack(count: 10);
    final second = straightTrack(count: 5, startLng: first.last.longitude, startElapsed: 20).skip(1).toList();

    await repo.checkpoint(id, newPoints: first, activeSeconds: 18, distanceMeters: totalDistance(first), segment: 0);
    await repo.checkpoint(id, newPoints: second, activeSeconds: 28, distanceMeters: 80, segment: 1);

    expect(await repo.completed(), isEmpty, reason: 'in-progress sessions are not history');
    final recovered = (await repo.findInProgress())!;
    expect(recovered.id, id);
    expect(recovered.points.length, 14);
    expect(recovered.activeSeconds, 28);
    expect(await repo.currentSegment(id), 1);

    final metrics = ActivityMetrics.compute(
      points: recovered.points,
      sport: Sport.run,
      activeSeconds: 28,
      distanceMeters: 80,
      weightKg: 60,
    );
    await repo.completeSession(
      id,
      title: 'Lari pagi',
      notes: 'Enak',
      endedAt: started.add(const Duration(minutes: 1)),
      activeSeconds: 28,
      distanceMeters: 80,
      metrics: metrics,
      points: recovered.points,
      workoutType: WorkoutType.race,
      perceivedExertion: 8,
    );

    expect(await repo.findInProgress(), isNull);
    final list = await repo.completed();
    expect(list.single.title, 'Lari pagi');
    expect(list.single.points, isEmpty, reason: 'lists load summaries only');
    expect(list.single.caloriesKcal, isNotNull);
    final full = (await repo.byId(id))!;
    expect(full.points.length, 14);
    expect(full.notes, 'Enak');
    expect(full.workoutType, WorkoutType.race);
    expect(full.perceivedExertion, 8);
    expect(full.maxSpeedMps, isNotNull);
  });

  test('delete cascades to track points', () async {
    final id = await repo.insertCompleted(activity(startedAt: DateTime(2026, 12, 1), points: straightTrack(count: 20)));
    expect((await repo.storageInfo()).points, 20);
    await repo.delete(id);
    final info = await repo.storageInfo();
    expect(info.activities, 0);
    expect(info.points, 0);
  });

  test('history is ordered newest first and can be cleared', () async {
    await repo.insertCompleted(activity(startedAt: DateTime(2026, 11, 1), title: 'lama'));
    await repo.insertCompleted(activity(startedAt: DateTime(2026, 12, 1), title: 'baru'));
    expect((await repo.completed()).map((a) => a.title), ['baru', 'lama']);
    await repo.updateDetails((await repo.completed()).first.copyWith(title: 'Ganti', notes: 'n'));
    expect((await repo.completed()).first.title, 'Ganti');
    await repo.clearAll();
    expect(await repo.completed(), isEmpty);
  });

  test('migrates the v1 MVP workouts table', () async {
    final legacy = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        singleInstance: false,
        onCreate: (d, _) => d.execute(
          'CREATE TABLE workouts (id INTEGER PRIMARY KEY AUTOINCREMENT, started TEXT NOT NULL, payload TEXT NOT NULL)',
        ),
      ),
    );
    final payload = {
      'sport': 'Sepeda',
      'title': 'Gowes',
      'notes': '',
      'started': '2026-11-20T06:00:00.000',
      'seconds': 60,
      'meters': 300.0,
      'points': [
        {'lat': 0, 'lng': 0, 'alt': 0, 'acc': 5, 'second': 0, 'segment': 0},
        {'lat': 0, 'lng': 0.0027, 'alt': 0, 'acc': 5, 'second': 60, 'segment': 0},
      ],
    };
    await legacy.insert('workouts', {'started': payload['started'], 'payload': jsonEncode(payload)});
    await AppDatabase.upgrade(legacy, 1, AppDatabase.version);

    final migrated = ActivityRepository(legacy);
    final list = await migrated.completed();
    expect(list.single.sport, Sport.ride);
    expect(list.single.title, 'Gowes');
    expect(list.single.status, ActivityStatus.completed);
    final points = await migrated.points(list.single.id!);
    expect(points.length, 2);
    expect(points.first.altitude, isNull, reason: 'v1 stored 0 for missing altitude');
    final tables = await legacy.rawQuery("SELECT name FROM sqlite_master WHERE name = 'workouts'");
    expect(tables, isEmpty);
    await legacy.close();
  });
}
