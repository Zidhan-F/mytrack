import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' show Database;

import '../core/maps_config.dart';
import '../core/photo_store.dart';
import '../core/theme.dart';
import '../data/database/app_database.dart';
import '../data/repositories/activity_repository.dart';
import '../data/repositories/library_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../features/tracking/location_service.dart';
import '../features/tracking/tracker_controller.dart';
import '../features/tracking/voice_coach.dart';
import '../widgets/route_map.dart';
import 'activities_controller.dart';
import 'app_shell.dart';
import 'backup_service.dart';
import 'library_controllers.dart';
import 'segment_indexer.dart';
import 'settings_controller.dart';
import 'shell_controller.dart';

/// Everything the app needs, created once at startup.
class AppDependencies {
  AppDependencies({
    required this.activities,
    required this.gear,
    required this.routes,
    required this.segments,
    required this.plans,
    required this.settings,
    required this.location,
    required this.voice,
    required this.photos,
    required this.mapsEnabled,
    this.trackerTicker = true,
    this.clock,
  }) : indexer = SegmentIndexer(activities, segments);

  /// Repositories over one database.
  factory AppDependencies.forDatabase(
    Database db, {
    required SettingsRepository settings,
    required LocationService location,
    required VoiceCoach voice,
    required PhotoStore photos,
    required bool mapsEnabled,
    bool trackerTicker = true,
    DateTime Function()? clock,
  }) => AppDependencies(
    activities: ActivityRepository(db),
    gear: GearRepository(db),
    routes: RouteRepository(db),
    segments: SegmentRepository(db),
    plans: PlanRepository(db),
    settings: settings,
    location: location,
    voice: voice,
    photos: photos,
    mapsEnabled: mapsEnabled,
    trackerTicker: trackerTicker,
    clock: clock,
  );

  final ActivityRepository activities;
  final GearRepository gear;
  final RouteRepository routes;
  final SegmentRepository segments;
  final PlanRepository plans;
  final SegmentIndexer indexer;
  final SettingsRepository settings;
  final LocationService location;
  final VoiceCoach voice;
  final PhotoStore photos;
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
    return AppDependencies.forDatabase(
      db,
      settings: SettingsRepository(prefs),
      location: const GeolocatorLocationService(),
      voice: TtsVoiceCoach(),
      photos: DevicePhotoStore(),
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
                          onPressed: () {
                            final next = AppDependencies.create();
                            setState(() {
                              _future = next;
                            });
                          },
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
  Widget build(BuildContext context) {
    final d = dependencies;
    return MultiProvider(
      providers: [
        Provider<MapsAvailability>.value(value: MapsAvailability(d.mapsEnabled)),
        Provider<LocationService>.value(value: d.location),
        Provider<BackupService>.value(
          value: BackupService(
            activities: d.activities,
            gear: d.gear,
            routes: d.routes,
            segments: d.segments,
            plans: d.plans,
            indexer: d.indexer,
            photos: d.photos,
          ),
        ),
        ChangeNotifierProvider(create: (_) => SettingsController(d.settings)),
        ChangeNotifierProvider(
          create: (_) =>
              ActivitiesController(d.activities, segments: d.segments, indexer: d.indexer, photos: d.photos)..load(),
        ),
        ChangeNotifierProvider(create: (c) => GearController(d.gear, c.read<ActivitiesController>())..load()),
        ChangeNotifierProvider(create: (_) => RoutesController(d.routes)..load()),
        ChangeNotifierProvider(
          create: (c) => SegmentsController(d.segments, d.indexer, c.read<ActivitiesController>())..load(),
        ),
        ChangeNotifierProvider(create: (c) => GoalsController(d.plans, c.read<SettingsController>())..load()),
        ChangeNotifierProvider(
          create: (_) => TrackerController(
            location: d.location,
            repository: d.activities,
            voice: d.voice,
            enableTicker: d.trackerTicker,
            clock: d.clock,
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
}
