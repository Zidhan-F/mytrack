import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mytrack/app/app.dart';
import 'package:mytrack/app/settings_controller.dart';
import 'package:mytrack/core/theme.dart';
import 'package:mytrack/data/repositories/settings_repository.dart';
import 'package:mytrack/domain/models/app_settings.dart';
import 'package:mytrack/widgets/common.dart';
import 'package:mytrack/widgets/osm_route_map.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_app.dart';

void main() {
  group('AppThemeMode & SettingsRepository', () {
    test('fromName parses light, dark, system and falls back to system', () {
      expect(AppThemeMode.fromName('light'), AppThemeMode.light);
      expect(AppThemeMode.fromName('dark'), AppThemeMode.dark);
      expect(AppThemeMode.fromName('system'), AppThemeMode.system);
      expect(AppThemeMode.fromName('unknown'), AppThemeMode.system);
      expect(AppThemeMode.fromName(null), AppThemeMode.system);
    });

    test('flutterMode maps every AppThemeMode to Flutter ThemeMode', () {
      expect(AppThemeMode.light.flutterMode, ThemeMode.light);
      expect(AppThemeMode.dark.flutterMode, ThemeMode.dark);
      expect(AppThemeMode.system.flutterMode, ThemeMode.system);
    });

    test('persists, reloads, and clears themeMode in SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({});
      final repo = SettingsRepository(await SharedPreferences.getInstance());

      expect(repo.load().themeMode, AppThemeMode.system);

      await repo.save(repo.load().copyWith(themeMode: AppThemeMode.light));
      expect(repo.load().themeMode, AppThemeMode.light);

      await repo.save(repo.load().copyWith(themeMode: AppThemeMode.dark));
      expect(repo.load().themeMode, AppThemeMode.dark);

      await repo.clear();
      expect(repo.load().themeMode, AppThemeMode.system);
    });
  });

  group('AppTheme & AppPalette', () {
    test('provides distinct light and dark palettes and system overlay styles', () {
      final light = AppTheme.light();
      final dark = AppTheme.dark();

      expect(light.brightness, Brightness.light);
      expect(dark.brightness, Brightness.dark);

      final lightPalette = light.extension<AppPalette>();
      final darkPalette = dark.extension<AppPalette>();
      expect(lightPalette, AppPalette.light);
      expect(darkPalette, AppPalette.dark);
      expect(lightPalette!.isDark, isFalse);
      expect(darkPalette!.isDark, isTrue);

      expect(light.scaffoldBackgroundColor, AppPalette.light.background);
      expect(dark.scaffoldBackgroundColor, AppPalette.dark.background);

      final lightOverlay = AppTheme.systemOverlayStyle(Brightness.light);
      final darkOverlay = AppTheme.systemOverlayStyle(Brightness.dark);
      expect(lightOverlay.statusBarIconBrightness, Brightness.dark);
      expect(darkOverlay.statusBarIconBrightness, Brightness.light);
    });

    test('AppPalette.lerp transitions smoothly between light and dark', () {
      expect(AppPalette.light.lerp(AppPalette.dark, 0), AppPalette.light);
      expect(AppPalette.light.lerp(AppPalette.dark, 1), AppPalette.dark);
      final mid = AppPalette.light.lerp(AppPalette.dark, 0.5);
      expect(mid.brightness, Brightness.dark);
      expect(mid.background, Color.lerp(AppPalette.light.background, AppPalette.dark.background, 0.5));
    });

    test('osmTileLayersFor uses daylight tiles in light mode and dark filter in dark mode', () {
      final lightNormal = osmTileLayersFor(MapStyle.normal, brightness: Brightness.light);
      final darkNormal = osmTileLayersFor(MapStyle.normal, brightness: Brightness.dark);

      expect(lightNormal.single.darkFilter, isFalse);
      expect(darkNormal.single.darkFilter, isTrue);
    });
  });

  group('MyTrackApp light/dark theme switching', () {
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

    testWidgets('renders all main tabs cleanly in light mode without layout errors', (tester) async {
      final harness = (await tester.runAsync(() => createHarness(library: true, prefs: {'themeMode': 'light'})))!;
      h = harness;
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(MyTrackApp(dependencies: harness.dependencies));
      await settle(tester);

      final materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(materialApp.themeMode, ThemeMode.light);

      final scaffoldContext = tester.element(find.byType(Scaffold).first);
      expect(Theme.of(scaffoldContext).brightness, Brightness.light);
      expect(scaffoldContext.palette, AppPalette.light);
      expect(find.byType(BrandWordmark), findsOneWidget);
      expectNoErrors(tester);

      for (final tab in const ['Peta', 'Rekam', 'Tantangan', 'Kamu']) {
        await tester.tap(find.text(tab).last);
        await settle(tester);
        expectNoErrors(tester);
      }
    });

    testWidgets('switching theme in Settings updates MaterialApp and persists preference', (tester) async {
      final harness = (await tester.runAsync(() => createHarness(prefs: {'themeMode': 'dark'})))!;
      h = harness;
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(MyTrackApp(dependencies: harness.dependencies));
      await settle(tester);

      expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode, ThemeMode.dark);

      // Open Pengaturan from Kamu app bar.
      await tester.tap(find.text('Kamu').last);
      await settle(tester);
      await tester.tap(find.byTooltip('Pengaturan'));
      await settle(tester);

      final themeTile = find.text('Tema');
      await tester.scrollUntilVisible(
        themeTile,
        200,
        scrollable: find
            .byWidgetPredicate((w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical)
            .last,
      );
      await tester.ensureVisible(themeTile);
      await tester.pumpAndSettle();

      expect(themeTile, findsOneWidget);
      expect(find.text('Gelap'), findsOneWidget);

      await tester.tap(themeTile);
      await settle(tester);

      expect(find.text('Terang'), findsOneWidget);
      expect(find.text('Ikuti sistem'), findsOneWidget);

      await tester.tap(find.text('Terang'));
      await settle(tester);

      final appAfterLight = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(appAfterLight.themeMode, ThemeMode.light);
      expect(harness.dependencies.settings.load().themeMode, AppThemeMode.light);

      final settingsContext = tester.element(find.text('Tema'));
      expect(Theme.of(settingsContext).brightness, Brightness.light);
      expect(settingsContext.read<SettingsController>().value.themeMode, AppThemeMode.light);
      expectNoErrors(tester);
    });
  });
}
