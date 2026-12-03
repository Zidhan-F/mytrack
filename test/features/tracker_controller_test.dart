import 'package:flutter_test/flutter_test.dart';
import 'package:mytrack/data/database/app_database.dart';
import 'package:mytrack/data/repositories/activity_repository.dart';
import 'package:mytrack/domain/models/sport.dart';
import 'package:mytrack/features/tracking/location_service.dart';
import 'package:mytrack/features/tracking/tracker_controller.dart';
import 'package:mytrack/features/tracking/voice_coach.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/fake_location.dart';

void main() {
  sqfliteFfiInit();
  late Database db;
  late ActivityRepository repo;
  late FakeLocationService gps;
  late FakeClock clock;
  late TrackerController tracker;

  TrackerController newTracker() =>
      TrackerController(location: gps, repository: repo, clock: clock.call, enableTicker: false);

  /// Advances the clock by [seconds] and delivers a fix at [east] metres.
  void move(double east, {int seconds = 2, double accuracy = 5, double? speed}) {
    clock.advance(seconds);
    tracker.onFix(FakeLocationService.fix(east, 0, accuracy: accuracy, speed: speed));
  }

  setUp(() async {
    db = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
    repo = ActivityRepository(db);
    gps = FakeLocationService();
    clock = FakeClock();
    tracker = newTracker();
  });

  tearDown(() async {
    await tracker.pendingWrites;
    tracker.dispose();
    await db.close();
  });

  test('permission denied does not create a session', () async {
    gps.access = LocationAccess.denied;
    expect(await tracker.start(), isFalse);
    expect(tracker.phase, TrackerPhase.idle);
    expect(tracker.gps, GpsStatus.denied);
    expect(await repo.findInProgress(), isNull);

    gps.access = LocationAccess.serviceDisabled;
    await tracker.checkGps();
    expect(tracker.gps, GpsStatus.serviceDisabled);
  });

  test('automatic GPS checks never show the permission dialog', () async {
    gps.access = LocationAccess.denied;
    await tracker.checkGps(prompt: false);
    expect(tracker.gps, GpsStatus.denied);
    expect(gps.requests, 0);

    await tracker.checkGps(); // explicit user action may prompt
    expect(gps.requests, 1);

    gps.access = LocationAccess.granted;
    await tracker.checkGps(prompt: false);
    expect(tracker.gps, GpsStatus.ready);
    expect(gps.requests, 1);
  });

  test('records distance and active time, filtering bad fixes', () async {
    expect(await tracker.start(), isTrue);
    expect(tracker.phase, TrackerPhase.recording);
    expect(gps.listening, isTrue);

    move(0); // first point
    move(6); // +6 m
    move(7); // +1 m: jitter, ignored
    move(12); // +6 m from the last accepted point
    move(40, accuracy: 80); // inaccurate, ignored
    expect(tracker.gps, GpsStatus.weak);
    move(500); // 488 m in 4 s: GPS spike, ignored
    move(18);
    expect(tracker.gps, GpsStatus.good);

    expect(tracker.points.length, 4);
    expect(tracker.distanceMeters, closeTo(18, 0.05));
    expect(tracker.activeSeconds, 14);
  });

  test('pause freezes time and distance, resume never bridges the gap', () async {
    await tracker.start();
    move(0);
    move(10);
    await tracker.pause();
    expect(tracker.phase, TrackerPhase.paused);
    expect(gps.listening, isFalse);
    final frozen = tracker.activeSeconds;

    clock.advance(300); // five minutes paused
    tracker.onFix(FakeLocationService.fix(900, 0)); // ignored while paused
    expect(tracker.activeSeconds, frozen);

    await tracker.resume();
    expect(tracker.segment, 1);
    move(1000); // first point of the new segment, 990 m away
    move(1010);
    expect(tracker.distanceMeters, closeTo(20, 0.05));
    expect(tracker.points.map((p) => p.segment).toSet(), {0, 1});
    expect(tracker.activeSeconds, frozen + 4);
  });

  test('a long GPS gap starts a new segment instead of inventing a path', () async {
    await tracker.start();
    move(0);
    move(8);
    move(150, seconds: 40); // no fix for 40 s
    move(158);
    expect(tracker.points.last.segment, 1);
    expect(tracker.distanceMeters, closeTo(16, 0.05));
  });

  test('GPS lost status after silence', () async {
    await tracker.start();
    move(0);
    clock.advance(20);
    tracker.tick();
    expect(tracker.gps, GpsStatus.lost);
  });

  test('consistent jumps are eventually trusted as a new segment', () async {
    await tracker.start();
    move(0);
    move(5);
    for (var i = 0; i < 5; i++) {
      move(5000.0 + i, seconds: 1);
    }
    expect(tracker.points.last.segment, 1);
    expect(tracker.distanceMeters, closeTo(5, 0.05));
  });

  test('auto-pause stops the clock when standing still and resumes on movement', () async {
    tracker.autoPauseEnabled = true;
    await tracker.start();
    move(0);
    move(8);
    final atLastMove = tracker.activeSeconds;
    for (var i = 0; i < 6; i++) {
      move(8.5, speed: 0);
      tracker.tick();
    }
    expect(tracker.autoPaused, isTrue);
    expect(tracker.activeSeconds, atLastMove, reason: 'standing still is not active time');

    clock.advance(60);
    expect(tracker.activeSeconds, atLastMove);

    move(20, speed: 3); // moving again
    expect(tracker.autoPaused, isFalse);
    expect(tracker.points.last.segment, 0, reason: 'auto-pause keeps the route continuous');
    expect(tracker.distanceMeters, closeTo(20, 0.05));
  });

  test('audio cues speak each kilometre once and respect mute', () async {
    final voice = RecordingVoiceCoach();
    tracker.dispose();
    tracker = TrackerController(location: gps, repository: repo, clock: clock.call, enableTicker: false, voice: voice);
    tracker.configureVoice(enabled: true, unitMeters: 1000, unitName: 'kilometer');
    await tracker.start();
    for (var i = 0; i <= 260; i++) {
      move(i * 8.0, seconds: 2); // 4 m/s, about 2.08 km
    }
    final kmCues = voice.spoken.where((t) => t.contains('kilometer. Waktu')).toList();
    expect(kmCues, hasLength(2));
    expect(kmCues.first, startsWith('1 kilometer.'));
    expect(kmCues.last, startsWith('2 kilometer.'));

    tracker.toggleVoice();
    expect(tracker.voiceEnabled, isFalse);
    for (var i = 261; i <= 390; i++) {
      move(i * 8.0, seconds: 2); // past 3 km while muted
    }
    expect(voice.spoken.where((t) => t.startsWith('3 kilometer')), isEmpty, reason: 'muted cues stay silent');
  });

  test('recovers an unfinished session after the app is killed', () async {
    tracker.selectSport(Sport.ride);
    await tracker.start();
    for (var i = 0; i <= 12; i++) {
      move(i * 10.0);
    }
    tracker.tick(); // flushes the remaining points
    clock.advance(16);
    tracker.tick();
    await tracker.pendingWrites;

    // Simulate a force close: a new controller over the same database.
    tracker.dispose();
    tracker = newTracker();
    expect(await tracker.restore(), isTrue);
    expect(tracker.phase, TrackerPhase.paused);
    expect(tracker.sport, Sport.ride);
    expect(tracker.points.length, 13);
    expect(tracker.distanceMeters, closeTo(120, 0.1));
    expect(tracker.notice, isNotNull);

    await tracker.finish();
    expect(tracker.phase, TrackerPhase.review);
    tracker.backToPaused();
    expect(tracker.phase, TrackerPhase.paused);
    await tracker.finish();
    final id = await tracker.save(title: '  ', notes: 'pulih', weightKg: 70);
    expect(tracker.phase, TrackerPhase.idle);

    final saved = (await repo.byId(id!))!;
    expect(saved.title, 'Sepeda', reason: 'blank title falls back to the sport');
    expect(saved.points.length, 13);
    expect(saved.distanceMeters, closeTo(120, 0.1));
    expect(saved.caloriesKcal, isNotNull);
    expect(await repo.findInProgress(), isNull);
  });

  test('discard removes the session and its points', () async {
    await tracker.start();
    move(0);
    move(10);
    await tracker.finish();
    await tracker.discard();
    expect(tracker.phase, TrackerPhase.idle);
    expect(tracker.points, isEmpty);
    expect(await repo.findInProgress(), isNull);
    expect((await repo.storageInfo()).points, 0);
  });

  test('sport cannot change while recording', () async {
    await tracker.start();
    tracker.selectSport(Sport.walk);
    expect(tracker.sport, Sport.run);
  });
}
