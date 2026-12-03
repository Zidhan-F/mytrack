import 'package:flutter_test/flutter_test.dart';
import 'package:mytrack/data/database/app_database.dart';
import 'package:mytrack/data/io/backup_codec.dart';
import 'package:mytrack/data/io/gpx_codec.dart';
import 'package:mytrack/data/repositories/activity_repository.dart';
import 'package:mytrack/data/repositories/library_repository.dart';
import 'package:mytrack/domain/models/activity.dart';
import 'package:mytrack/domain/models/gear.dart';
import 'package:mytrack/domain/models/goal.dart';
import 'package:mytrack/domain/models/saved_route.dart';
import 'package:mytrack/domain/models/segment.dart';
import 'package:mytrack/domain/models/sport.dart';
import 'package:mytrack/domain/models/track_point.dart';
import 'package:mytrack/domain/services/geo.dart';
import 'package:mytrack/domain/services/metrics.dart';
import 'package:mytrack/domain/services/route_tools.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/fixtures.dart';

Activity measured(DateTime start, List<TrackPoint> points, {Sport sport = Sport.run, int? gearId}) {
  final a = activity(startedAt: start, sport: sport, points: points, gearId: gearId);
  final m = ActivityMetrics.compute(
    points: a.points,
    sport: sport,
    activeSeconds: a.points.last.elapsedSeconds,
    distanceMeters: a.distanceMeters,
  );
  return a.copyWith(
    activeSeconds: a.points.last.elapsedSeconds,
    bestEfforts: m.bestEfforts,
    maxSpeedMps: m.maxSpeedMps,
  );
}

void main() {
  sqfliteFfiInit();
  late Database db;
  late ActivityRepository activities;

  setUp(() async {
    db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
    activities = ActivityRepository(db);
  });
  tearDown(() => db.close());

  test('v2 databases upgrade and derived data is backfilled', () async {
    final v2 = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(version: 1, singleInstance: false),
    );
    await AppDatabase.upgrade(v2, 0, 2); // build the v2 schema
    final points = straightTrack(count: 700, speedMps: 4);
    final id = await v2.insert('activities', {
      'sport': 'run',
      'title': 'Lama',
      'status': 'completed',
      'started_at': DateTime(2026, 10, 1).millisecondsSinceEpoch,
      'active_seconds': points.last.elapsedSeconds,
      'distance_m': totalDistance(points),
      'best_1k_s': 250,
      'updated_at': 0,
    });
    for (final p in points) {
      await v2.insert('track_points', AppDatabase.pointRow(id, p));
    }
    await AppDatabase.upgrade(v2, 2, AppDatabase.version);
    final repo = ActivityRepository(v2);
    expect((await repo.completed()).single.bestEfforts, {1000: 250}, reason: 'old columns are carried over');

    expect(await repo.backfillDerived(), 1);
    final upgraded = (await repo.completed()).single;
    expect(upgraded.bestEfforts.keys, containsAll([400, 1000, 5000]));
    expect(upgraded.maxSpeedMps, closeTo(4, 0.1));
    expect(await repo.backfillDerived(), 0, reason: 'only stale rows are recomputed');
    await v2.close();
  });

  test('gear distance, defaults and deletion', () async {
    final gearRepo = GearRepository(db);
    final now = DateTime(2026, 12, 1);
    final shoes = await gearRepo.save(
      Gear(
        kind: GearKind.shoes,
        name: 'Harian',
        initialMeters: 100000,
        alertMeters: 105000,
        defaultFor: {Sport.run},
        createdAt: now,
      ),
    );
    final racer = await gearRepo.save(
      Gear(kind: GearKind.shoes, name: 'Balap', defaultFor: {Sport.run}, createdAt: now),
    );
    await activities.insertCompleted(activity(startedAt: now, meters: 6000, gearId: shoes));
    await activities.insertCompleted(
      activity(startedAt: now.add(const Duration(days: 1)), meters: 4000, gearId: shoes),
    );

    final usage = await gearRepo.usage();
    final daily = usage.firstWhere((u) => u.gear.id == shoes);
    expect(daily.activities, 2);
    expect(daily.totalMeters, 110000);
    expect(daily.needsReplacement, isTrue);
    expect(daily.gear.defaultFor, isEmpty, reason: 'the newer default took over running');
    expect(usage.firstWhere((u) => u.gear.id == racer).gear.defaultFor, {Sport.run});

    await gearRepo.delete(shoes);
    expect((await activities.completed()).every((a) => a.gearId == null), isTrue);
  });

  test('segments store efforts and join names', () async {
    final segments = SegmentRepository(db);
    final points = straightTrack(count: 300, speedMps: 4);
    final aid = await activities.insertCompleted(measured(DateTime(2026, 12, 1), points));
    final geo = [for (final p in points.sublist(60, 130)) geoOf(p)];
    final sid = await segments.insert(
      Segment(
        name: 'Tanjakan',
        sport: Sport.run,
        points: geo,
        distanceMeters: polylineLength(geo),
        createdAt: DateTime(2026, 12, 2),
      ),
    );
    final matches = matchSegment(geo, points);
    await segments.replaceForSegment(sid, [
      for (final m in matches)
        SegmentEffort(
          segmentId: sid,
          activityId: aid,
          startIndex: m.startIndex,
          endIndex: m.endIndex,
          elapsedSeconds: m.elapsedSeconds,
          startedAt: points[m.startIndex].timestamp,
        ),
    ]);
    final efforts = await segments.effortsForSegment(sid);
    expect(efforts.single.segmentName, 'Tanjakan');
    expect(efforts.single.elapsedSeconds, closeTo(138, 4));
    expect((await segments.effortsForActivity(aid)).length, 1);

    expect(await activities.idsCovering(Sport.run, GeoBounds.of(points.sublist(60, 130))!), [aid]);
    expect(await activities.idsCovering(Sport.ride, GeoBounds.of(points.sublist(60, 130))!), isEmpty);

    await activities.delete(aid);
    expect(await segments.effortsForSegment(sid), isEmpty, reason: 'efforts cascade with the activity');
  });

  test('photos, similar activities, goals and challenges', () async {
    final route = pathTrack([(0, 0), (1500, 0), (1500, 800)]);
    final a = await activities.insertCompleted(measured(DateTime(2026, 12, 1), route));
    await activities.insertCompleted(measured(DateTime(2026, 12, 3), pathTrack([(0, 10), (1505, 10), (1505, 790)])));
    await activities.insertCompleted(measured(DateTime(2026, 12, 4), pathTrack([(0, 0), (0, 2300)])));
    final target = (await activities.byId(a, withPoints: false))!;
    expect((await activities.similarCandidates(target)).length, 1);

    await activities.addPhotos(a, ['/tmp/a.jpg', '/tmp/b.jpg']);
    expect((await activities.coverPhotos())[a], '/tmp/a.jpg');
    expect((await activities.storageInfo()).photos, 2);
    expect(await activities.delete(a), ['/tmp/a.jpg', '/tmp/b.jpg']);

    final plans = PlanRepository(db);
    await plans.saveGoal(
      Goal(metric: GoalMetric.time, period: GoalPeriod.month, target: 36000, createdAt: DateTime(2026, 12, 1)),
    );
    expect((await plans.goals()).single.metric, GoalMetric.time);
    await plans.join('2026-12-5k');
    await plans.join('2026-12-5k');
    expect((await plans.joinedChallenges()).keys, ['2026-12-5k']);
    await plans.leave('2026-12-5k');
    expect(await plans.joinedChallenges(), isEmpty);

    final routes = RouteRepository(db);
    final geo = simplify([for (final p in route) geoOf(p)]);
    final rid = await routes.insert(
      SavedRoute(
        name: 'Kantor',
        sport: Sport.run,
        points: geo,
        distanceMeters: polylineLength(geo),
        createdAt: DateTime(2026, 12, 1),
      ),
    );
    expect((await routes.byId(rid))!.points.length, 3);
  });

  group('GPX import', () {
    test('round trip with segments and a stop', () {
      final moving = straightTrack(count: 50, altitude: (i) => 5.0 + i);
      final stop = moving.last;
      final after = straightTrack(
        count: 50,
        startLng: stop.longitude,
        start: stop.timestamp.add(const Duration(minutes: 3)),
      ).skip(1).toList();
      final gpx = GpxCodec.encode(activity(startedAt: moving.first.timestamp, points: [...moving, ...after]));
      final track = GpxCodec.decode(gpx);
      expect(track.hasTime, isTrue);
      expect(track.sport, Sport.run);
      expect(track.points.length, 99);
      expect(track.points.last.segment, 1, reason: 'the three-minute stop splits the track');
      expect(track.points.last.elapsedSeconds, closeTo(98 * 2, 3), reason: 'the stop is not active time');
      expect(track.points.first.altitude, 5);
    });

    test('routes without time and invalid files', () {
      const gpx =
          '<?xml version="1.0"?><gpx version="1.1"><rte><name>Bukit</name><type>hiking</type>'
          '<rtept lat="-6.2" lon="106.8"><ele>10</ele></rtept><rtept lat="-6.21" lon="106.81"/></rte></gpx>';
      final track = GpxCodec.decode(gpx);
      expect(track.hasTime, isFalse);
      expect(track.name, 'Bukit');
      expect(track.sport, Sport.hike);
      expect(() => GpxCodec.decode('<html></html>'), throwsFormatException);
      expect(() => GpxCodec.decode('not xml'), throwsFormatException);
    });

    test('privacy trim on export', () {
      final a = activity(startedAt: DateTime(2026, 12, 1), points: straightTrack(count: 126, speedMps: 4));
      final full = GpxCodec.decode(GpxCodec.encode(a)).points.length;
      final trimmed = GpxCodec.decode(GpxCodec.encode(a, privacyMeters: 200)).points.length;
      expect(trimmed, lessThan(full * 0.65));
    });
  });

  test('backup v3 carries the whole library', () {
    final now = DateTime(2026, 12, 1);
    final points = straightTrack(count: 40);
    final data = BackupData(
      activities: [measured(now, points, gearId: 7).copyWith(workoutType: WorkoutType.longRun, perceivedExertion: 6)],
      gear: [
        Gear(id: 7, kind: GearKind.shoes, name: 'Harian', defaultFor: {Sport.run}, createdAt: now),
      ],
      routes: [
        SavedRoute(
          name: 'R',
          sport: Sport.run,
          points: [for (final p in points) geoOf(p)],
          distanceMeters: 300,
          createdAt: now,
        ),
      ],
      segments: [
        Segment(
          name: 'S',
          sport: Sport.run,
          points: [for (final p in points) geoOf(p)],
          distanceMeters: 300,
          createdAt: now,
        ),
      ],
      goals: [
        Goal(sport: Sport.run, metric: GoalMetric.distance, period: GoalPeriod.year, target: 1e6, createdAt: now),
      ],
      challengeJoins: {'2026-12-5k': now},
    );
    final back = BackupCodec.decode(BackupCodec.encode(data));
    expect(back.invalid, 0);
    final a = back.activities.single;
    expect(a.workoutType, WorkoutType.longRun);
    expect(a.perceivedExertion, 6);
    expect(a.gearId, 7, reason: 'refers to the gear ref until the importer maps it');
    expect(a.bestEfforts, data.activities.single.bestEfforts);
    expect(back.gear.single.defaultFor, {Sport.run});
    expect(back.routes.single.points.length, 40);
    expect(back.segments.single.name, 'S');
    expect(back.goals.single.period, GoalPeriod.year);
    expect(back.challengeJoins.keys, ['2026-12-5k']);
  });
}
