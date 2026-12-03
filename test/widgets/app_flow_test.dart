import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mytrack/app/app.dart';
import 'package:mytrack/features/tracking/location_service.dart';
import 'package:mytrack/features/tracking/tracker_controller.dart';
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

  Future<void> boot(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MyTrackApp(dependencies: h.dependencies));
    await settle(tester);
  }

  testWidgets('home shows weekly progress and recent activities', (tester) async {
    await boot(tester);
    expect(find.text('Siap bergerak?'), findsOneWidget);
    expect(find.text('JARAK MINGGU INI'), findsOneWidget);
    expect(find.text('Lari pagi'), findsOneWidget);
    await reveal(tester, 'Gowes santai');
    expect(find.text('Gowes santai'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('history, detail, stats, records, settings and privacy render', (tester) async {
    await boot(tester);

    await tapText(tester, 'History');
    expect(find.text('Riwayat'), findsOneWidget);
    await tapText(tester, 'Lari pagi');
    expect(find.text('Detail aktivitas'), findsOneWidget);
    expect(find.text('Split per km'), findsOneWidget);
    expect(find.text('Elevasi (est.)'), findsOneWidget);
    await goBack(tester);

    await tapText(tester, 'Stats');
    expect(find.text('Statistik'), findsOneWidget);
    await tapText(tester, 'Bulan');
    expect(find.text('TOTAL JARAK · BULAN'), findsOneWidget);
    await tapText(tester, 'Rekor pribadi');
    expect(find.text('1 km tercepat'), findsOneWidget);
    await goBack(tester);
    await tapText(tester, 'Target latihan');
    expect(find.text('Simpan target'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '0');
    await tapText(tester, 'Simpan target');
    expect(find.textContaining('Masukkan angka'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '25');
    await tapText(tester, 'Simpan target');
    expect(find.text('25'), findsWidgets);
    await goBack(tester);

    await tapText(tester, 'Settings');
    expect(find.text('Pengaturan'), findsOneWidget);
    expect(find.text('68.0 kg'), findsOneWidget);
    await tapText(tester, 'Privasi & data');
    expect(find.text('Aktivitas milikmu sendiri.'), findsOneWidget);
    expect(await reveal(tester, '3 aktivitas'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('records, pauses and saves an activity', (tester) async {
    await boot(tester);
    await tapText(tester, 'Record');
    expect(find.text('Mulai aktivitas'), findsWidgets);
    expect(find.text('MULAI'), findsOneWidget);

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

    await tapText(tester, 'Jeda');
    expect(find.text('Aktivitas dijeda'), findsOneWidget);
    await tapText(tester, 'Selesai');
    expect(find.text('Selesaikan aktivitas'), findsOneWidget);

    await tapText(tester, 'Simpan aktivitas');
    await settle(tester);
    expect(find.text('Detail aktivitas'), findsOneWidget);
    expect(tracker.phase, TrackerPhase.idle);
    final saved = await tester.runAsync(() => h.repository.completed());
    expect(saved!.length, 4);
  });

  testWidgets('denied permission explains how to fix it', (tester) async {
    h.gps.access = LocationAccess.deniedForever;
    await boot(tester);
    await tapText(tester, 'Record');
    await tapText(tester, 'MULAI');
    expect(find.text('Sedang merekam'), findsNothing);
    await tester.drag(verticalList(), const Offset(0, 1200));
    await tester.pumpAndSettle();
    expect(find.text('Izin lokasi ditolak'), findsOneWidget);
    expect(find.text('Buka pengaturan aplikasi'), findsOneWidget);
    expect(h.gps.requests, 1, reason: 'only the MULAI tap asks; opening the tab does not');
  });
}
