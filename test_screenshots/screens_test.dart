// Renders every screen of the real app with real fonts into PNGs for the
// README and design review. Not part of the default suite; run with:
//
//   flutter test test_screenshots --update-goldens
//
// Output: docs/screenshots/*.png
//
// Lives outside test/ so the default suite stays fast; it drives the tracker
// the same way the widget tests do.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mytrack/app/app.dart';
import 'package:mytrack/features/tracking/tracker_controller.dart';
import 'package:provider/provider.dart';

import '../test/support/fake_location.dart';
import '../test/support/test_app.dart';

Future<void> _loadFonts() async {
  final inter = FontLoader('Inter');
  for (final w in [400, 500, 600, 700, 800]) {
    inter.addFont(rootBundle.load('assets/fonts/Inter-$w.ttf'));
  }
  await inter.load();
  final sdk = Platform.environment['FLUTTER_ROOT'] ?? '/opt/flutter-sdk/flutter';
  final icons = File('$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  final loader = FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
  await loader.load();
}

void main() {
  late TestHarness h;
  const boundary = ValueKey('screen');

  setUpAll(_loadFonts);
  setUp(() async => h = await createHarness(library: true));
  tearDown(() => h.db.close());

  // Controllers created lazily by a newly opened page need a few real I/O
  // round trips (SQLite runs outside the fake clock) before they have data.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
    }
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      for (final e in find.byType(Image).evaluate()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await tester.pumpAndSettle();
  }

  Finder verticalList() =>
      find.byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical).first;

  Future<void> tapText(WidgetTester tester, String text) async {
    final finder = find.text(text);
    if (finder.evaluate().isEmpty) await tester.scrollUntilVisible(finder, 200, scrollable: verticalList());
    await tester.ensureVisible(finder.last);
    await tester.pumpAndSettle();
    await tester.tap(finder.last);
    await settle(tester);
  }

  Future<void> top(WidgetTester tester) async {
    await tester.drag(verticalList(), const Offset(0, 3000));
    await tester.pumpAndSettle();
  }

  Future<void> shot(WidgetTester tester, String name) =>
      expectLater(find.byKey(boundary), matchesGoldenFile('../docs/screenshots/$name.png'));

  Future<void> boot(WidgetTester tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: MyTrackApp(dependencies: h.dependencies),
      ),
    );
    await settle(tester);
  }

  Future<void> back(WidgetTester tester) async {
    await tester.tap(find.byType(BackButton).last);
    await settle(tester);
  }

  testWidgets('home, activity and profile screens', (tester) async {
    await boot(tester);
    await shot(tester, '01_home');

    await tapText(tester, 'Lari pagi');
    await shot(tester, '06_detail');
    await tester.drag(verticalList(), const Offset(0, -700));
    await tester.pumpAndSettle();
    await shot(tester, '07_detail_analysis');
    await back(tester);

    await tapText(tester, 'Kamu');
    await shot(tester, '08_you_progress');
    await tapText(tester, 'Kebugaran & kesegaran');
    await shot(tester, '09_fitness');
    await back(tester);
    await tapText(tester, 'Upaya terbaik');
    await shot(tester, '10_best_efforts');
    await back(tester);
    await tapText(tester, 'Target');
    await shot(tester, '11_goals');
    await back(tester);
    await tapText(tester, 'Perlengkapan');
    await shot(tester, '12_gear');
    await back(tester);
    await tapText(tester, 'Log latihan');
    await shot(tester, '13_training_log');
    await back(tester);
    await top(tester);
    await tapText(tester, 'Aktivitas');
    await shot(tester, '14_activities');
  });

  testWidgets('maps, challenges and settings screens', (tester) async {
    await boot(tester);
    await tapText(tester, 'Peta');
    await shot(tester, '15_routes');
    await tapText(tester, 'Segmen');
    await shot(tester, '16_segments');
    await tapText(tester, 'Heatmap');
    await shot(tester, '17_heatmap');

    await tapText(tester, 'Tantangan');
    await shot(tester, '18_challenges');

    await tapText(tester, 'Kamu');
    await tester.tap(find.byTooltip('Pengaturan'));
    await settle(tester);
    await shot(tester, '19_settings');
    await tapText(tester, 'Privasi & data');
    await shot(tester, '20_privacy');
  });

  testWidgets('recording screens', (tester) async {
    await boot(tester);
    await tapText(tester, 'Rekam');
    await shot(tester, '02_record_setup');

    await tapText(tester, 'MULAI');
    final tracker = tester.element(find.text('Sedang merekam')).read<TrackerController>();
    // A rounded loop of ~1.6 km sampled every 3 s, like a real jog.
    for (var i = 0; i < 200; i++) {
      final t = 2 * math.pi * i / 260;
      h.clock.advance(3);
      tracker.onFix(
        FakeLocationService.fix(300 * math.sin(t) + 40 * math.sin(3 * t), 220 - 220 * math.cos(t), accuracy: 4),
      );
    }
    tracker.tick();
    await tester.pumpAndSettle();
    await shot(tester, '03_recording');

    await tapText(tester, 'Jeda');
    await top(tester);
    await shot(tester, '04_paused');

    await tapText(tester, 'Selesai');
    await top(tester);
    await shot(tester, '05_finish');
  });
}
