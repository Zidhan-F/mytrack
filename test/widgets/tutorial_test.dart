import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mytrack/app/app.dart';
import 'package:mytrack/app/settings_controller.dart';
import 'package:mytrack/data/repositories/settings_repository.dart';
import 'package:mytrack/features/onboarding/tutorial_catalog.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_app.dart';

void main() {
  group('Tutorial state persistence', () {
    test('SettingsRepository & SettingsController persist onboarding and seenTutorials', () async {
      SharedPreferences.setMockInitialValues({});
      final repo = SettingsRepository(await SharedPreferences.getInstance());
      final controller = SettingsController(repo);

      expect(controller.onboarded, isFalse);
      expect(controller.seenTutorials, isEmpty);

      await controller.completeOnboarding();
      expect(controller.onboarded, isTrue);
      expect(repo.onboarded, isTrue);

      await controller.markTutorialSeen(TutorialTopic.home.name);
      expect(controller.isTutorialSeen(TutorialTopic.home.name), isTrue);
      expect(controller.isTutorialSeen(TutorialTopic.maps.name), isFalse);
      expect(repo.seenTutorials, {TutorialTopic.home.name});

      await controller.markAllTutorialsSeen(TutorialTopic.allIds);
      expect(controller.seenTutorials.length, TutorialTopic.values.length);

      await controller.resetAllTutorials();
      expect(controller.seenTutorials, isEmpty);

      await controller.resetOnboarding();
      expect(controller.onboarded, isFalse);
    });

    test('every TutorialTopic has a complete Indonesian guide with steps and tip', () {
      for (final topic in TutorialTopic.values) {
        final g = topic.guide;
        expect(g.title, isNotEmpty);
        expect(g.shortTitle, isNotEmpty);
        expect(g.summary, isNotEmpty);
        expect(g.steps, isNotEmpty);
        expect(g.tip, isNotEmpty);
      }
    });
  });

  group('Onboarding & contextual feature tutorials', () {
    TestHarness? h;

    tearDown(() async {
      await h?.db.close();
      h = null;
    });

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 2; i++) {
        await tester.pump();
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
      }
      await tester.pumpAndSettle();
    }

    void expectNoErrors(WidgetTester tester) {
      final error = tester.takeException();
      if (error is FlutterError) fail(error.toStringDeep());
      expect(error, isNull);
    }

    testWidgets('first launch shows welcome tour and Skip enters the app immediately', (tester) async {
      final harness = (await tester.runAsync(
        () => createHarness(prefs: {'onboarded': false, 'seenTutorials': <String>[]}),
      ))!;
      h = harness;
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(MyTrackApp(dependencies: harness.dependencies));
      await settle(tester);

      expect(find.text('Panduan awal · 1/5'), findsOneWidget);
      expect(find.text('Lacak olahraga secara pribadi di HP-mu'), findsOneWidget);
      expect(find.text('Lewati'), findsOneWidget);

      await tester.tap(find.text('Lewati'));
      await settle(tester);

      expect(harness.dependencies.settings.onboarded, isTrue);
      expect(find.text('MINGGU INI'), findsOneWidget);
      expect(find.text('Panduan cepat: Beranda'), findsOneWidget);
      expectNoErrors(tester);
    });

    testWidgets('welcome tour steps through all 5 slides, saves optional profile name, and respects tips toggle', (
      tester,
    ) async {
      final harness = (await tester.runAsync(
        () => createHarness(prefs: {'onboarded': false, 'seenTutorials': <String>[], 'themeMode': 'light'}),
      ))!;
      h = harness;
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(MyTrackApp(dependencies: harness.dependencies));
      await settle(tester);

      for (var step = 1; step <= 4; step++) {
        expect(find.text('Panduan awal · $step/5'), findsOneWidget);
        await tester.tap(find.text('Lanjut'));
        await tester.pumpAndSettle();
      }

      expect(find.text('Panduan awal · 5/5'), findsOneWidget);
      expect(find.text('Mulai gunakan'), findsOneWidget);

      // Go back once and forward again to confirm back button works.
      await tester.tap(find.text('Kembali'));
      await tester.pumpAndSettle();
      expect(find.text('Panduan awal · 4/5'), findsOneWidget);
      await tester.tap(find.text('Lanjut'));
      await tester.pumpAndSettle();

      // Fill optional profile name and keep feature tips enabled.
      final nameField = find.byType(TextField);
      await tester.ensureVisible(nameField);
      await tester.enterText(nameField, 'Zidhan');
      await tester.tap(find.text('Mulai gunakan'));
      await settle(tester);

      expect(harness.dependencies.settings.onboarded, isTrue);
      expect(harness.dependencies.settings.load().displayName, 'Zidhan');
      expect(find.text('MINGGU INI'), findsOneWidget);
      expect(find.text('Panduan cepat: Beranda'), findsOneWidget);
      expectNoErrors(tester);
    });

    testWidgets('contextual menu banners open step-by-step guide, dismiss individually, and skip all', (tester) async {
      final harness = (await tester.runAsync(
        () => createHarness(prefs: {'onboarded': true, 'seenTutorials': <String>[]}),
      ))!;
      h = harness;
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(MyTrackApp(dependencies: harness.dependencies));
      await settle(tester);

      // Home banner -> open full guide sheet -> dismiss via Mengerti.
      expect(find.text('Panduan cepat: Beranda'), findsOneWidget);
      await tester.tap(find.text('Lihat panduan').first);
      await tester.pumpAndSettle();
      expect(find.text('Beranda & Ringkasan Mingguan'), findsOneWidget);
      await tester.tap(find.text('Mengerti').last);
      await tester.pumpAndSettle();
      expect(find.text('Panduan cepat: Beranda'), findsNothing);

      // Re-open on demand via AppBar ? button.
      await tester.tap(find.byTooltip('Panduan Beranda'));
      await tester.pumpAndSettle();
      expect(find.text('Beranda & Ringkasan Mingguan'), findsOneWidget);
      await tester.tap(find.text('Mengerti').last);
      await tester.pumpAndSettle();

      // Switch to Peta -> sees Maps guide -> dismiss individually.
      await tester.tap(find.text('Peta').last);
      await settle(tester);
      expect(find.text('Panduan cepat: Peta'), findsOneWidget);
      await tester.tap(find.text('Mengerti').first);
      await tester.pumpAndSettle();
      expect(find.text('Panduan cepat: Peta'), findsNothing);

      // Switch to Rekam -> sees Record setup guide -> Skip All silences remaining menus.
      await tester.tap(find.text('Rekam').last);
      await settle(tester);
      expect(find.text('Panduan cepat: Rekam'), findsOneWidget);
      await tester.tap(find.text('Lewati semua').first);
      await tester.pumpAndSettle();
      expect(find.text('Panduan cepat: Rekam'), findsNothing);

      // Verify Tantangan and Kamu banners are now suppressed too.
      await tester.tap(find.text('Tantangan').last);
      await settle(tester);
      expect(find.text('Panduan cepat: Tantangan'), findsNothing);

      await tester.tap(find.text('Kamu').last);
      await settle(tester);
      expect(find.text('Panduan cepat: Kamu'), findsNothing);
      expectNoErrors(tester);
    });

    testWidgets('Settings Tutorial Hub lists all feature guides, resets tips, and replays welcome tour', (
      tester,
    ) async {
      final harness = (await tester.runAsync(() => createHarness()))!;
      h = harness;
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(MyTrackApp(dependencies: harness.dependencies));
      await settle(tester);

      await tester.tap(find.text('Kamu').last);
      await settle(tester);
      await tester.tap(find.byTooltip('Pengaturan'));
      await settle(tester);

      final hubTile = find.text('Panduan & tutorial');
      final list = find
          .byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical)
          .last;
      await tester.scrollUntilVisible(hubTile, 200, scrollable: list);
      await tester.drag(list, const Offset(0, -140));
      await tester.pumpAndSettle();
      await tester.tap(hubTile);
      await settle(tester);

      expect(find.text('Pelajari semua fitur MY TRACK'), findsOneWidget);
      expect(find.text('Reset tips'), findsOneWidget);

      // Reset all tips so banners show again.
      await tester.tap(find.text('Reset tips'));
      await tester.pumpAndSettle();
      expect(harness.dependencies.settings.seenTutorials, isEmpty);

      // Open a specific feature tutorial from the hub directory.
      final shareGuideTile = find.text('Studio Bagikan Track & Pace');
      await tester.ensureVisible(shareGuideTile);
      await tester.pumpAndSettle();
      await tester.tap(shareGuideTile);
      await tester.pumpAndSettle();
      expect(find.text('Pilih gaya kartu & warna aksen'), findsOneWidget);
      await tester.tap(find.text('Mengerti').last);
      await tester.pumpAndSettle();

      // Scroll back to top and replay welcome tour, then tap Lewati to return cleanly.
      final replayBtn = find.text('Putar ulang tur awal');
      await tester.scrollUntilVisible(
        replayBtn,
        -250,
        scrollable: find
            .byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical)
            .last,
      );
      await tester.ensureVisible(replayBtn);
      await tester.pumpAndSettle();
      await tester.tap(replayBtn);
      await tester.pumpAndSettle();
      expect(find.text('Panduan awal · 1/5'), findsOneWidget);
      await tester.tap(find.text('Lewati'));
      await tester.pumpAndSettle();
      expect(find.text('Pelajari semua fitur MY TRACK'), findsOneWidget);
      expectNoErrors(tester);
    });
  });
}
