import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mytrack/app/app.dart';
import 'package:mytrack/app/settings_controller.dart';
import 'package:mytrack/core/maps_config.dart';
import 'package:mytrack/core/share_summary.dart';
import 'package:mytrack/core/theme.dart';
import 'package:mytrack/domain/models/activity.dart';
import 'package:mytrack/domain/models/app_settings.dart';
import 'package:mytrack/domain/models/sport.dart';
import 'package:mytrack/domain/services/geo.dart';
import 'package:mytrack/domain/services/metrics.dart';
import 'package:mytrack/features/history/activity_share_page.dart';
import 'package:mytrack/widgets/activity_share_card.dart';
import 'package:mytrack/widgets/route_map.dart';
import 'package:provider/provider.dart';

import '../support/fixtures.dart';
import '../support/test_app.dart';

Activity _sampleRun() {
  final start = DateTime(2026, 12, 3, 6, 15);
  final pts = loopTrack(count: 450, speedMps: 3.0, start: start);
  final sec = pts.last.elapsedSeconds;
  final dist = totalDistance(pts);
  final m = ActivityMetrics.compute(
    points: pts,
    sport: Sport.run,
    activeSeconds: sec,
    distanceMeters: dist,
    weightKg: 68,
  );
  return Activity(
    id: 1,
    sport: Sport.run,
    title: 'Lari pagi Senayan',
    startedAt: start,
    endedAt: start.add(Duration(seconds: sec)),
    activeSeconds: sec,
    distanceMeters: dist,
    elevationGainMeters: m.elevationGainMeters,
    caloriesKcal: m.caloriesKcal,
    maxSpeedMps: m.maxSpeedMps,
    bestEfforts: m.bestEfforts,
    points: pts,
  );
}

Activity _sampleRide() => Activity(
  id: 2,
  sport: Sport.ride,
  title: 'Gowes akhir pekan',
  startedAt: DateTime(2026, 12, 3, 7, 0),
  activeSeconds: 3600,
  distanceMeters: 25000,
  elevationGainMeters: 180,
  manual: true,
);

void main() {
  late TestHarness h;

  setUp(() async => h = await createHarness());
  tearDown(() => h.db.close());

  group('share summary formatters', () {
    test('formats running caption and multi-line text with pace and splits', () {
      final run = _sampleRun();
      final caption = formatActivityShareCaption(run, DistanceUnit.km);
      expect(caption, contains('Lari pagi Senayan'));
      expect(caption, contains('km'));
      expect(caption, contains('Pace'));
      expect(caption, contains('/km'));
      expect(caption, endsWith('— MY TRACK'));

      final text = formatActivityShareText(run, DistanceUnit.km);
      expect(text, contains('Lari pagi Senayan (Lari)'));
      expect(text, contains('Jarak:'));
      expect(text, contains('Pace:'));
      expect(text, contains('Waktu:'));
      expect(text, contains('Split per km:'));
      expect(text, contains('km 1'));
      expect(text, contains('Direkam dengan MY TRACK'));
    });

    test('formats cycling with speed instead of pace and skips splits for manual activities', () {
      final ride = _sampleRide();
      final caption = formatActivityShareCaption(ride, DistanceUnit.km);
      expect(caption, contains('Kecepatan 25.0 km/j'));

      final text = formatActivityShareText(ride, DistanceUnit.km);
      expect(text, contains('Kecepatan: 25.0 km/j'));
      expect(text, contains('Elevasi: +180 m'));
      expect(text, isNot(contains('Split per km:')));
    });
  });

  group('ActivityShareCard', () {
    testWidgets('renders all styles and aspects without overflow', (tester) async {
      final run = _sampleRun();
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      for (final style in ShareCardStyle.values) {
        for (final aspect in ShareCardAspect.values) {
          await tester.pumpWidget(
            Provider<MapsAvailability>.value(
              value: const MapsAvailability(MapBackend.preview),
              child: MaterialApp(
                theme: AppTheme.dark(),
                home: Scaffold(
                  body: Center(
                    child: SizedBox(
                      width: 320,
                      child: ActivityShareCard(
                        activity: run,
                        routePoints: run.points,
                        unit: DistanceUnit.km,
                        style: style,
                        aspect: aspect,
                        showRoute: true,
                        showSplits: true,
                        athleteName: 'Zidhan',
                        achievementsCount: 2,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.text('Lari pagi Senayan'), findsOneWidget);
          expect(find.text('JARAK'), findsOneWidget);
          expect(find.text('PACE'), findsOneWidget);
          expect(find.text('WAKTU'), findsOneWidget);
          expect(find.text('2'), findsOneWidget);
          expect(tester.takeException(), isNull, reason: 'No overflow for $style / $aspect');
        }
      }
    });
  });

  group('ActivitySharePage', () {
    testWidgets('exports valid PNG sticker and plain-text summary', (tester) async {
      final run = _sampleRun();
      String? sharedFileName;
      Uint8List? sharedBytes;
      String? sharedCaption;
      String? sharedPlainText;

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
              onShareImage: ({required fileName, required bytes, required mimeType, subject, text}) async {
                sharedFileName = fileName;
                sharedBytes = bytes;
                sharedCaption = text;
              },
              onShareText: ({required text, subject}) async {
                sharedPlainText = text;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Finder verticalList() =>
          find.byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical).first;

      Future<Finder> reveal(String text) async {
        final f = find.text(text);
        if (f.evaluate().isEmpty) {
          await tester.scrollUntilVisible(f, 200, scrollable: verticalList());
        }
        await tester.ensureVisible(f.last);
        await tester.pumpAndSettle();
        return f.last;
      }

      // Switch to transparent sticker style & 9:16 story aspect.
      await tester.tap(await reveal('Transparan'));
      await tester.pumpAndSettle();

      await tester.tap(await reveal('9:16 · Story'));
      await tester.pumpAndSettle();

      final shareStickerBtn = await reveal('Bagikan stiker');
      expect(shareStickerBtn, findsOneWidget);

      // Export PNG inside runAsync so dart:ui toByteData finishes cleanly.
      await tester.tap(shareStickerBtn);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 250)));
      await tester.pumpAndSettle();

      expect(sharedFileName, endsWith('-sticker.png'));
      expect(sharedBytes, isNotNull);
      expect(sharedBytes!.length, greaterThan(100));
      // PNG magic bytes: 89 50 4E 47
      expect(sharedBytes!.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
      expect(sharedCaption, contains('Pace'));

      // Share plain text summary.
      await tester.tap(await reveal('Bagikan teks'));
      await tester.pumpAndSettle();

      expect(sharedPlainText, contains('Lari pagi Senayan'));
      expect(sharedPlainText, contains('Split per km:'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('hides Map style for manual activity without GPS route', (tester) async {
      final manual = _sampleRide();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<MapsAvailability>.value(value: const MapsAvailability(MapBackend.preview)),
            ChangeNotifierProvider(create: (_) => SettingsController(h.dependencies.settings)),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: ActivitySharePage(activity: manual),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Peta'), findsNothing);
      expect(find.text('Kartu Gelap'), findsOneWidget);
      expect(find.text('Transparan'), findsOneWidget);
      expect(find.text('KECEPATAN'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('opens from ActivityDetailPage via the AppBar share icon', (tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(MyTrackApp(dependencies: h.dependencies));
      for (var i = 0; i < 2; i++) {
        await tester.pump();
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
      }
      await tester.pumpAndSettle();

      await tester.tap(find.text('Lari pagi'));
      for (var i = 0; i < 2; i++) {
        await tester.pump();
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
      }
      await tester.pumpAndSettle();

      expect(find.byTooltip('Bagikan'), findsOneWidget);
      await tester.tap(find.byTooltip('Bagikan'));
      await tester.pumpAndSettle();

      expect(find.text('Bagikan aktivitas'), findsOneWidget);
      final verticalList = find
          .byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical)
          .first;
      await tester.scrollUntilVisible(find.text('Bagikan gambar'), 200, scrollable: verticalList);
      expect(find.text('Bagikan gambar'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Bagikan teks'), 200, scrollable: verticalList);
      expect(find.text('Bagikan teks'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
