import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mytrack/app/app.dart';
import 'package:mytrack/domain/models/activity.dart';
import 'package:mytrack/features/tracking/location_service.dart';
import 'package:mytrack/features/tracking/tracker_controller.dart';
import 'package:mytrack/widgets/common.dart';
import 'package:provider/provider.dart';

import '../support/fake_location.dart';
import '../support/test_app.dart';

void main() {
  late TestHarness h;

  setUp(() async => h = await createHarness());
  tearDown(() => h.db.close());

  /// Builds the next frame (so new pages start their queries), lets real
  /// SQLite I/O finish outside the fake clock, then settles animations.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 2; i++) {
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
    }
    await tester.pumpAndSettle();
  }

  /// The visible page's vertical list (horizontal chip rows are skipped).
  Finder verticalList() =>
      find.byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical).first;

  /// Finds [text], scrolling the lazily built list when it is off screen.
  Future<Finder> reveal(WidgetTester tester, String text) async {
    final finder = find.text(text);
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(finder, 200, scrollable: verticalList());
    }
    await tester.ensureVisible(finder.last);
    await tester.pumpAndSettle();
    return finder.last;
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(await reveal(tester, text));
    await settle(tester);
  }

  /// Taps the app bar back arrow. `pageBack()` cannot see the decoupled
  /// material_ui BackButton, so tap it directly like a user would.
  Future<void> goBack(WidgetTester tester) async {
    await tester.tap(find.byType(BackButton).last);
    await settle(tester);
  }

  /// Fails with the full diagnostic (which widget overflowed, and where)
  /// instead of only the one-line summary.
  void expectNoErrors(WidgetTester tester) {
    final error = tester.takeException();
    if (error is FlutterError) fail(error.toStringDeep());
    expect(error, isNull);
  }

  Future<void> boot(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MyTrackApp(dependencies: h.dependencies));
    await settle(tester);
  }

  testWidgets('home feed shows the week, streak and activity cards', (tester) async {
    await boot(tester);
    expect(find.text('MINGGU INI'), findsOneWidget);
    expect(find.textContaining('minggu'), findsWidgets, reason: 'weekly streak chip');
    expect(find.text('Lari pagi'), findsOneWidget);
    expect(find.text('Target jarak mingguan'), findsOneWidget, reason: 'v1 weekly target became a goal');
    await reveal(tester, 'Gowes santai');
    expect(find.text('Gowes santai'), findsOneWidget);
    expectNoErrors(tester);
  });

  testWidgets('profile: activities, detail, progress pages, goals, gear, settings', (tester) async {
    await boot(tester);

    await tapText(tester, 'Kamu');
    expect(find.text('Progres'), findsOneWidget);
    expect(find.text('Atlet'), findsOneWidget);
    await tapText(tester, 'Aktivitas');
    await tapText(tester, 'Lari pagi');
    expect(find.text('Waktu bergerak'), findsOneWidget);
    expect(await reveal(tester, 'Split per km'), findsOneWidget);
    expect(await reveal(tester, 'Upaya terbaik'), findsOneWidget);
    await goBack(tester);
    await tapText(tester, 'Progres');

    await tapText(tester, 'Upaya terbaik');
    expect(find.text('400 m'), findsOneWidget);
    await goBack(tester);
    await tapText(tester, 'Kebugaran & kesegaran');
    expect(find.text('HARI INI'), findsOneWidget);
    await goBack(tester);
    await tapText(tester, 'Log latihan');
    expect(find.text('Tampilkan minggu sebelumnya'), findsOneWidget);
    await goBack(tester);
    await tapText(tester, 'Rekap tahunan');
    expect(find.text('Jarak per bulan'), findsOneWidget);
    await goBack(tester);

    await tapText(tester, 'Target');
    expect(find.text('Jarak minggu ini'), findsOneWidget);
    await tapText(tester, 'Tambah target');
    await tester.enterText(find.byType(TextField), '0');
    await tapText(tester, 'Simpan target');
    expect(find.text('Masukkan target yang valid.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '25');
    await tapText(tester, 'Simpan target');
    expect(find.text('Jarak minggu ini'), findsNWidgets(2));
    await goBack(tester);

    await tapText(tester, 'Perlengkapan');
    await tapText(tester, 'Tambah');
    await tester.enterText(find.byType(TextField).first, 'Sepatu balap');
    await tapText(tester, 'Simpan');
    expect(find.text('Sepatu balap'), findsOneWidget);
    await goBack(tester);

    await tester.tap(find.byTooltip('Pengaturan'));
    await settle(tester);
    expect(find.text('Pengaturan'), findsOneWidget);
    expect(find.text('68.0 kg'), findsOneWidget);
    await tapText(tester, 'Privasi & data');
    expect(find.text('Aktivitas milikmu sendiri.'), findsOneWidget);
    expect(await reveal(tester, '3 aktivitas · 0 foto'), findsOneWidget);
    expectNoErrors(tester);
  });

  testWidgets('maps, heatmap, segments and challenges', (tester) async {
    await boot(tester);
    await tapText(tester, 'Peta');
    expect(find.textContaining('Belum ada rute'), findsOneWidget);
    await tapText(tester, 'Heatmap');
    expect(find.textContaining('3 aktivitas.'), findsOneWidget);

    // Create a segment from an activity, then find it on the Maps tab.
    await tapText(tester, 'Kamu');
    await tapText(tester, 'Aktivitas');
    await tapText(tester, 'Lari pagi');
    await tester.tap(find.byTooltip('Opsi'));
    await settle(tester);
    await tapText(tester, 'Buat segmen');
    await tester.enterText(find.byType(TextField), 'Satu putaran');
    await tester.tap(find.widgetWithText(PrimaryButton, 'Buat segmen'));
    await settle(tester);
    expect(await reveal(tester, 'Papan peringkat pribadi'), findsOneWidget);
    expect(await reveal(tester, 'Lari pagi'), findsOneWidget, reason: 'the source run is on the leaderboard');

    await tapText(tester, 'Peta');
    await tapText(tester, 'Segmen');
    expect(find.text('Satu putaran'), findsOneWidget);
    expect(find.text('1× dilewati'), findsOneWidget);

    await tapText(tester, 'Tantangan');
    expect(find.text('Tersedia'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Ikuti').first);
    await settle(tester);
    expect(find.text('Kamu ikuti'), findsOneWidget);
    expectNoErrors(tester);
  });

  testWidgets('records with voice cues, rates effort and saves an activity', (tester) async {
    await boot(tester);
    await tapText(tester, 'Rekam');
    expect(find.text('Mulai aktivitas'), findsWidgets);
    expect(find.text('Tanpa rute'), findsOneWidget);
    expect(await reveal(tester, 'MULAI'), findsOneWidget);

    await tapText(tester, 'MULAI');
    expect(find.text('Sedang merekam'), findsOneWidget);
    final tracker = tester.element(find.text('Sedang merekam')).read<TrackerController>();
    for (var i = 0; i < 40; i++) {
      h.clock.advance(2);
      tracker.onFix(FakeLocationService.fix(i * 6.0, 0));
    }
    await tester.pump();
    expect(tracker.distanceMeters, closeTo(234, 0.5));
    expect(find.text('0.23'), findsOneWidget);
    expect(find.text('Pace saat ini'), findsOneWidget);

    await tapText(tester, 'Jeda');
    expect(find.text('Aktivitas dijeda'), findsOneWidget);
    expect(h.voice.spoken, isNotEmpty, reason: 'pausing is announced');
    await tapText(tester, 'Selesai');
    expect(find.text('Selesaikan aktivitas'), findsOneWidget);
    await tapText(tester, 'Lomba');

    await tapText(tester, 'Simpan aktivitas');
    await settle(tester);
    expect(find.text('Waktu bergerak'), findsOneWidget);
    expect(find.text('LOMBA'), findsOneWidget);
    expect(tracker.phase, TrackerPhase.idle);
    final saved = await tester.runAsync(() => h.repository.completed());
    expect(saved!.length, 4);
    expect(saved.first.workoutType, WorkoutType.race);
  });

  testWidgets('adds a manual activity from the home menu', (tester) async {
    await boot(tester);
    await tester.tap(find.byTooltip('Tambah aktivitas'));
    await settle(tester);
    await tapText(tester, 'Tambah aktivitas manual');
    await tester.enterText(find.widgetWithText(TextField, 'Jarak'), '5');
    await tapText(tester, 'Simpan aktivitas');
    expect(find.text('MANUAL'), findsOneWidget);
    expect(find.text('Aktivitas manual tanpa rute GPS.'), findsOneWidget);
    final saved = await tester.runAsync(() => h.repository.completed());
    expect(saved!.where((a) => a.manual).single.distanceMeters, 5000);
  });

  testWidgets('denied permission explains how to fix it', (tester) async {
    h.gps.access = LocationAccess.deniedForever;
    await boot(tester);
    await tapText(tester, 'Rekam');
    await tapText(tester, 'MULAI');
    expect(find.text('Sedang merekam'), findsNothing);
    await tester.drag(verticalList(), const Offset(0, 1200));
    await tester.pumpAndSettle();
    expect(find.text('Izin lokasi ditolak'), findsOneWidget);
    expect(find.text('Buka pengaturan aplikasi'), findsOneWidget);
    expect(h.gps.requests, 1, reason: 'only the MULAI tap asks; opening the tab does not');
  });
}
