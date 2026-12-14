import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mytrack/app/app.dart';
import 'package:mytrack/app/settings_controller.dart';
import 'package:mytrack/core/maps_config.dart';
import 'package:mytrack/core/theme.dart';
import 'package:mytrack/core/tile_cache.dart';
import 'package:mytrack/domain/models/activity.dart';
import 'package:mytrack/domain/models/sport.dart';
import 'package:mytrack/domain/models/workout_plan.dart';
import 'package:mytrack/features/history/activity_share_page.dart';
import 'package:mytrack/features/settings/privacy_page.dart';
import 'package:mytrack/features/tracking/tracker_controller.dart';
import 'package:mytrack/widgets/route_map.dart';
import 'package:provider/provider.dart';

import '../support/fake_location.dart';
import '../support/fixtures.dart';
import '../support/test_app.dart';

void main() {
  late TestHarness h;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 2; i++) {
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
    }
    await tester.pumpAndSettle();
  }

  Finder verticalList() =>
      find.byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical).first;

  Future<Finder> reveal(WidgetTester tester, String text) async {
    final finder = find.text(text);
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(finder, 200, scrollable: verticalList());
    }
    await tester.ensureVisible(finder.last);
    await tester.pumpAndSettle();
    return finder.last;
  }

  setUp(() async => h = await createHarness());
  tearDown(() => h.db.close());

  testWidgets('Virtual Pacer, Interval HUD, Manual Lap, Pocket Lock, and Mood/Weather save', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MyTrackApp(dependencies: h.dependencies));
    await settle(tester);

    // Go to Record tab and configure Virtual Pacer + Interval workout.
    await tester.tap(find.text('Rekam'));
    await settle(tester);

    final tracker = tester.element(find.text('Mulai aktivitas').first).read<TrackerController>();
    tracker.setPaceTarget(const PaceTarget(secondsPerUnit: 300, unitMeters: 1000));
    tracker.selectInterval(IntervalWorkout.builtInPresets().first);
    await tester.pumpAndSettle();

    expect(find.textContaining('Pacer 5:00'), findsOneWidget);
    expect(find.text('Interval 400 m (6×)'), findsOneWidget);

    // Start recording.
    await tester.tap(await reveal(tester, 'MULAI'));
    await settle(tester);
    expect(find.text('Sedang merekam'), findsOneWidget);
    expect(find.textContaining('Virtual Pacer'), findsOneWidget);
    expect(find.text('PEMANASAN'), findsOneWidget);

    // Feed GPS fixes (~312 m in 80 s -> ~4:16 /km, clearly ahead of 5:00 target).
    for (var i = 0; i < 40; i++) {
      h.clock.advance(2);
      tracker.onFix(FakeLocationService.fix(i * 8.0, 0));
    }
    await tester.pump();
    expect(find.textContaining('di depan'), findsOneWidget);

    // Record a manual lap.
    await tester.tap(await reveal(tester, 'Lap'));
    await tester.pumpAndSettle();
    expect(tracker.laps.length, 1);
    expect(find.textContaining('Lap 1'), findsOneWidget);

    // Test Pocket Lock & long-press unlock.
    await tester.tap(find.byTooltip('Kunci layar sentuh'));
    await tester.pumpAndSettle();
    expect(find.text('Layar terkunci'), findsOneWidget);
    await tester.longPress(find.text('Tahan untuk buka kunci'));
    await tester.pumpAndSettle();
    expect(find.text('Layar terkunci'), findsNothing);

    // Pause, finish, tag Mood + Weather, and save.
    await tester.tap(await reveal(tester, 'Jeda'));
    await settle(tester);
    await tester.tap(await reveal(tester, 'Selesai'));
    await settle(tester);
    await tester.tap(await reveal(tester, 'Segar'));
    await tester.tap(await reveal(tester, 'Cerah'));
    await tester.tap(await reveal(tester, 'Simpan aktivitas'));
    await settle(tester);

    // Detail screen displays Mood/Weather badges & pace colour toggle.
    expect(find.text('SEGAR'), findsOneWidget);
    expect(find.text('CERAH'), findsOneWidget);
    expect(find.text('Warna pace'), findsOneWidget);
    await tester.tap(find.text('Warna pace'));
    await tester.pumpAndSettle();
    expect(find.text('Lambat'), findsOneWidget);
    expect(find.text('Cepat'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('3-2-1 countdown starts cleanly when enabled and supports immediate start', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MyTrackApp(dependencies: h.dependencies));
    await settle(tester);

    await tester.tap(find.text('Rekam'));
    await settle(tester);

    await tester.element(find.text('Mulai aktivitas').first).read<SettingsController>().setCountdownEnabled(true);
    await tester.pumpAndSettle();

    await tester.tap(await reveal(tester, 'MULAI'));
    await tester.pump();

    expect(find.text('3'), findsOneWidget);
    expect(find.text('Mulai sekarang'), findsOneWidget);

    await tester.tap(find.text('Mulai sekarang'));
    await settle(tester);
    expect(find.text('Sedang merekam'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Share studio saves PNG to gallery and supports accent + pace coloring', (tester) async {
    final pts = loopTrack(count: 200, speedMps: 3.0, start: DateTime(2026, 12, 3, 6, 0));
    final run = Activity(
      id: 1,
      sport: Sport.run,
      title: 'Lari Tempo',
      startedAt: DateTime(2026, 12, 3, 6, 0),
      activeSeconds: pts.last.elapsedSeconds,
      distanceMeters: 1200,
      points: pts,
    );
    String? savedName;
    Uint8List? savedBytes;

    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<MapsAvailability>.value(value: const MapsAvailability(MapBackend.preview)),
          ChangeNotifierProvider(create: (_) => SettingsController(h.dependencies.settings)),
        ],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: ActivitySharePage(
            activity: run,
            onSaveToGallery: ({required fileName, required bytes, mimeType = 'image/png'}) async {
              savedName = fileName;
              savedBytes = bytes;
              return 'Pictures/MY TRACK/$fileName';
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(await reveal(tester, 'Oranye'));
    await tester.pumpAndSettle();
    await tester.tap(await reveal(tester, 'Warna rute sesuai pace'));
    await tester.pumpAndSettle();
    await tester.tap(await reveal(tester, 'Simpan galeri'));
    for (var i = 0; i < 20 && savedBytes == null; i++) {
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    }
    await tester.pumpAndSettle();

    expect(savedName, endsWith('.png'));
    expect(savedBytes, isNotNull);
    expect(savedBytes!.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
    expect(find.textContaining('Disimpan ke Galeri'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('PrivacyPage displays backup reminder, CSV export, and clears offline tile cache', (tester) async {
    final cacheDir = Directory.systemTemp.createTempSync('mytrack_privacy_cache_');
    addTearDown(() {
      if (cacheDir.existsSync()) cacheDir.deleteSync(recursive: true);
    });
    final store = TileCacheStore(directoryProvider: () async => cacheDir);
    await tester.runAsync(
      () => store.write('https://tile.openstreetmap.org/12/1/1.png', Uint8List.fromList(List.filled(2048, 7))),
    );

    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MyTrackApp(dependencies: h.dependencies));
    await settle(tester);

    // Open PrivacyPage directly with injected TileCacheStore inside app providers.
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute<void>(builder: (_) => PrivacyPage(tileCache: store)));
    await settle(tester);

    final reminder = find.textContaining('Belum pernah membuat backup lokal');
    await tester.scrollUntilVisible(reminder, 200, scrollable: verticalList());
    expect(reminder, findsOneWidget);
    expect(await reveal(tester, 'Ekspor ringkasan CSV'), findsOneWidget);
    expect(await reveal(tester, 'Cache peta offline'), findsOneWidget);
    expect(find.textContaining('1 tile'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Hapus'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus cache'));
    await settle(tester);

    final afterStats = await tester.runAsync(store.stats);
    expect(afterStats?.tileCount, 0);
    expect(find.textContaining('0 tile'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Strava-style Home quick actions, Detail pace zones, Record map toggle, and You metric switcher work', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MyTrackApp(dependencies: h.dependencies));
    await settle(tester);

    // Home feed supports Strava-style sport filter chips & shows Relative Effort.
    expect(find.textContaining('Usaha '), findsWidgets);
    await tester.tap(await reveal(tester, 'Lari'));
    await tester.pumpAndSettle();
    expect(find.text('Aktivitasmu (1)'), findsOneWidget);
    await tester.ensureVisible(find.text('Semua'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Semua'));
    await tester.pumpAndSettle();
    expect(find.text('Aktivitasmu'), findsOneWidget);

    // Home feed cards expose quick Share, Analysis, and Edit actions.
    final analisis = find.text('Analisis');
    await tester.scrollUntilVisible(analisis.first, 200, scrollable: verticalList());
    await tester.ensureVisible(analisis.first);
    await tester.pumpAndSettle();
    expect(find.text('Bagikan'), findsWidgets);
    expect(analisis, findsWidgets);
    expect(find.text('Ubah'), findsWidgets);
    expect(tester.takeException(), isNull, reason: 'home feed');

    // Tap Analisis -> Activity Detail shows Strava quick actions, GAP metric, and 6-zone Pace distribution card.
    await tester.tap(analisis.first);
    await settle(tester);
    expect(await reveal(tester, 'Bagikan kartu'), findsOneWidget);
    expect(find.text('GAP'), findsWidgets);
    expect(find.text('Pace terbaik'), findsOneWidget);
    expect(await reveal(tester, 'Distribusi pace'), findsOneWidget);
    expect(find.textContaining('Z1 Pemulihan'), findsOneWidget);
    expect(find.textContaining('Z4 Ambang'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Open You tab -> switch 12-week metric from Jarak to Waktu and inspect Weekly Relative Effort.
    await tester.tap(find.text('Kamu'));
    await settle(tester);
    expect(find.text('12 minggu terakhir · jarak'), findsOneWidget);
    await tester.tap(find.text('Waktu').last);
    await tester.pumpAndSettle();
    expect(find.text('12 minggu terakhir · waktu'), findsOneWidget);
    expect(await reveal(tester, 'USAHA RELATIF MINGGU INI'), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'you tab');

    // Record tab -> start recording -> toggle full-screen live map mode and back to metrics.
    await tester.tap(find.text('Rekam'));
    await settle(tester);
    await tester.tap(find.text('MULAI'));
    await settle(tester);
    expect(find.text('Sedang merekam'), findsOneWidget);
    await tester.tap(find.byTooltip('Lihat peta penuh'));
    await tester.pumpAndSettle();
    expect(find.text('Metrik'), findsOneWidget);
    await tester.tap(find.text('Metrik'));
    await tester.pumpAndSettle();
    expect(await reveal(tester, 'Peta penuh'), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'record tab');
  });
}
