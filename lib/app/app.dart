import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/maps_config.dart';
import '../core/theme.dart';
import '../data/database/app_database.dart';
import '../data/repositories/activity_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../features/tracking/location_service.dart';
import '../features/tracking/tracker_controller.dart';
import '../widgets/route_map.dart';
import 'activities_controller.dart';
import 'app_shell.dart';
import 'settings_controller.dart';
import 'shell_controller.dart';

/// Everything the app needs, created once at startup.
class AppDependencies {
  const AppDependencies({
    required this.activities,
    required this.settings,
    required this.location,
    required this.mapsEnabled,
    this.trackerTicker = true,
    this.clock,
  });

  final ActivityRepository activities;
  final SettingsRepository settings;
  final LocationService location;
  final bool mapsEnabled;

  /// Disabled in widget tests, which drive the tracker clock manually.
  final bool trackerTicker;

  /// Injectable time source for tests; defaults to [DateTime.now].
  final DateTime Function()? clock;

  static Future<AppDependencies> create() async {
    final (db, prefs, mapsEnabled) = await (
      AppDatabase.open(),
      SharedPreferences.getInstance(),
      MapsConfig.detect(),
    ).wait;
    return AppDependencies(
      activities: ActivityRepository(db),
      settings: SettingsRepository(prefs),
      location: const GeolocatorLocationService(),
      mapsEnabled: mapsEnabled,
    );
  }
}

final ThemeData _theme = AppTheme.dark();

/// Opens storage first, then shows the app (or a readable error).
class BootstrapApp extends StatefulWidget {
  const BootstrapApp({super.key});

  @override
  State<BootstrapApp> createState() => _BootstrapAppState();
}

class _BootstrapAppState extends State<BootstrapApp> {
  late Future<AppDependencies> _future = AppDependencies.create();

  @override
  Widget build(BuildContext context) => FutureBuilder<AppDependencies>(
    future: _future,
    builder: (context, snapshot) {
      if (snapshot.hasData) return MyTrackApp(dependencies: snapshot.data!);
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme,
        home: Scaffold(
          backgroundColor: AppColors.brandDark,
          body: Center(
            child: snapshot.hasError
                ? Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.error_outline, color: AppColors.error, size: 40),
                        const SizedBox(height: 12),
                        Text('Penyimpanan tidak dapat dibuka.\n${snapshot.error}', textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: () => setState(() => _future = AppDependencies.create()),
                          child: const Text('Coba lagi'),
                        ),
                      ],
                    ),
                  )
                : Image.asset('assets/images/symbol.png', width: 120),
          ),
        ),
      );
    },
  );
}

class MyTrackApp extends StatelessWidget {
  const MyTrackApp({super.key, required this.dependencies});

  final AppDependencies dependencies;

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      Provider<MapsAvailability>.value(value: MapsAvailability(dependencies.mapsEnabled)),
      Provider<LocationService>.value(value: dependencies.location),
      ChangeNotifierProvider(create: (_) => SettingsController(dependencies.settings)),
      ChangeNotifierProvider(create: (_) => ActivitiesController(dependencies.activities)..load()),
      ChangeNotifierProvider(
        create: (_) => TrackerController(
          location: dependencies.location,
          repository: dependencies.activities,
          enableTicker: dependencies.trackerTicker,
          clock: dependencies.clock,
        ),
      ),
      ChangeNotifierProvider(create: (_) => ShellController()),
    ],
    child: MaterialApp(
      title: 'MY TRACK',
      debugShowCheckedModeBanner: false,
      theme: _theme,
      locale: const Locale('id'),
      supportedLocales: const [Locale('id'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const AppShell(),
    ),
  );
}
