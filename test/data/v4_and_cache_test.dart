import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mytrack/core/tile_cache.dart';
import 'package:mytrack/data/database/app_database.dart';
import 'package:mytrack/data/io/backup_codec.dart';
import 'package:mytrack/data/repositories/activity_repository.dart';
import 'package:mytrack/data/repositories/interval_repository.dart';
import 'package:mytrack/domain/models/activity.dart';
import 'package:mytrack/domain/models/sport.dart';
import 'package:mytrack/domain/models/workout_plan.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  group('SQLite v4 schema & repositories', () {
    test('persists mood/weather on activities, round-trips JSON backup, and CRUDs intervals', () async {
      final db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
      addTearDown(db.close);

      final repo = ActivityRepository(db);
      final intervals = IntervalRepository(db);

      final id = await repo.insertCompleted(
        Activity(
          sport: Sport.run,
          title: 'Lari sore',
          startedAt: DateTime(2026, 12, 3, 17, 0),
          activeSeconds: 1500,
          distanceMeters: 4500,
          mood: ActivityMood.fresh,
          weather: ActivityWeather.cloudy,
          manual: true,
        ),
      );
      final loaded = await repo.byId(id);
      expect(loaded!.mood, ActivityMood.fresh);
      expect(loaded.weather, ActivityWeather.cloudy);

      await repo.updateDetails(loaded.copyWith(mood: ActivityMood.tired, weather: ActivityWeather.rainy));
      final updated = await repo.byId(id);
      expect(updated!.mood, ActivityMood.tired);
      expect(updated.weather, ActivityWeather.rainy);

      // Backup codec round trip keeps mood and weather.
      final encoded = BackupCodec.encode(BackupData(activities: [updated]));
      final decoded = BackupCodec.decode(encoded);
      expect(decoded.activities.single.mood, ActivityMood.tired);
      expect(decoded.activities.single.weather, ActivityWeather.rainy);

      // Interval CRUD
      final wId = await intervals.insert(
        IntervalWorkout.repeats(
          name: 'Sprint 300 m',
          sport: Sport.run,
          repeats: 4,
          measure: IntervalMeasure.distance,
          workValue: 300,
          recoveryValue: 150,
          warmupSeconds: 180,
        ),
      );
      final savedList = await intervals.all();
      expect(savedList.length, 1);
      expect(savedList.single.id, wId);
      expect(savedList.single.name, 'Sprint 300 m');
      expect(savedList.single.steps.length, 8);

      await intervals.delete(wId);
      expect(await intervals.all(), isEmpty);
    });

    test('migrates a v3 database to v4 cleanly without losing data', () async {
      final tempDir = await Directory.systemTemp.createTemp('mytrack_v3_mig_');
      addTearDown(() => tempDir.delete(recursive: true));
      final dbPath = '${tempDir.path}/v3.db';

      // Create v3 database directly.
      final v3 = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 3,
          onCreate: (db, _) async {
            await AppDatabase.upgrade(db, 1, 3);
            await db.insert('activities', {
              'sport': 'run',
              'title': 'Legacy v3 run',
              'notes': '',
              'status': 'completed',
              'started_at': DateTime(2026, 11, 1).millisecondsSinceEpoch,
              'active_seconds': 1200,
              'distance_m': 3500.0,
              'updated_at': DateTime(2026, 11, 1).millisecondsSinceEpoch,
            });
          },
        ),
      );
      await v3.close();

      // Reopen at v4 via AppDatabase.open.
      final v4 = await AppDatabase.open(factory: databaseFactoryFfi, path: dbPath);
      addTearDown(v4.close);

      final acts = await ActivityRepository(v4).completed();
      expect(acts.single.title, 'Legacy v3 run');
      expect(acts.single.mood, isNull);
      expect(acts.single.weather, isNull);

      final intervals = IntervalRepository(v4);
      expect(await intervals.all(), isEmpty);
    });
  });

  group('TileCacheStore (offline map cache)', () {
    test('caches tiles on disk, reports stats, respects TTL, prunes LRU, and clears', () async {
      final dir = await Directory.systemTemp.createTemp('mytrack_tile_cache_');
      addTearDown(() => dir.delete(recursive: true));

      var now = DateTime(2026, 12, 3, 12, 0);
      final store = TileCacheStore(
        directoryProvider: () async => dir,
        maxBytes: 1000,
        maxAge: const Duration(days: 7),
        clock: () => now,
      );

      final tileA = Uint8List.fromList(List.filled(400, 1));
      final tileB = Uint8List.fromList(List.filled(400, 2));
      final tileC = Uint8List.fromList(List.filled(400, 3));

      await store.write('https://tile.openstreetmap.org/12/1/1.png', tileA);
      await store.write('https://tile.openstreetmap.org/12/1/2.png', tileB);
      expect(await store.read('https://tile.openstreetmap.org/12/1/1.png'), tileA);

      final stats = await store.stats();
      expect(stats.tileCount, 2);
      expect(stats.totalBytes, 800);

      // Exceed maxBytes (1200 > 1000) and prune -> drops oldest tile.
      await store.write('https://tile.openstreetmap.org/12/1/3.png', tileC);
      await store.pruneIfNeeded();
      final afterPrune = await store.stats();
      expect(afterPrune.totalBytes, lessThanOrEqualTo(1000));

      // Expired tile returns null normally, but returns bytes with allowStale: true (offline fallback).
      now = now.add(const Duration(days: 30));
      expect(await store.read('https://tile.openstreetmap.org/12/1/3.png'), isNull);
      expect(await store.read('https://tile.openstreetmap.org/12/1/3.png', allowStale: true), tileC);

      // Clear empties the cache.
      await store.clear();
      expect((await store.stats()).tileCount, 0);
    });
  });
}
