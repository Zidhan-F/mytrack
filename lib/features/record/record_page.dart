import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/activities_controller.dart';
import '../../app/library_controllers.dart';
import '../../app/settings_controller.dart';
import '../../app/shell_controller.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/models/activity.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/geo_point.dart';
import '../../domain/models/saved_route.dart';
import '../../domain/models/sport.dart';
import '../../domain/models/workout_plan.dart';
import '../../domain/services/analysis.dart';
import '../../domain/services/interval_engine.dart';
import '../../domain/services/metrics.dart';
import '../../domain/services/route_tools.dart';
import '../../widgets/activity_fields.dart';
import '../../widgets/common.dart';
import '../../widgets/route_map.dart';
import '../history/activity_detail_page.dart';
import '../onboarding/tutorial_catalog.dart';
import '../onboarding/tutorial_widgets.dart';
import '../tracking/location_service.dart';
import '../tracking/tracker_controller.dart';
import 'gps_status.dart';
import 'map_style_sheet.dart';
import 'workout_sheets.dart';

/// Record tab: setup → live (recording/paused) → finish.
class RecordPage extends StatelessWidget {
  const RecordPage({super.key});

  @override
  Widget build(BuildContext context) {
    final phase = context.select<TrackerController, TrackerPhase>((t) => t.phase);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: switch (phase) {
        TrackerPhase.idle => const _SetupView(key: ValueKey('setup')),
        TrackerPhase.recording || TrackerPhase.paused => const _LiveView(key: ValueKey('live')),
        TrackerPhase.review => const _FinishView(key: ValueKey('finish')),
      },
    );
  }
}

GeoPosition? _position(LocationFix? fix) => fix == null ? null : (latitude: fix.latitude, longitude: fix.longitude);

// ---------------------------------------------------------------------------
// 02 · Persiapan GPS
// ---------------------------------------------------------------------------

class _SetupView extends StatefulWidget {
  const _SetupView({super.key});

  @override
  State<_SetupView> createState() => _SetupViewState();
}

class _SetupViewState extends State<_SetupView> with WidgetsBindingObserver {
  int? _countdown;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final tracker = context.read<TrackerController>();
    if (tracker.gps == GpsStatus.unknown) {
      WidgetsBinding.instance.addPostFrameCallback((_) => tracker.checkGps(prompt: false));
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Picks up permission or GPS changes made in system settings.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final tracker = context.read<TrackerController>();
    if (tracker.phase == TrackerPhase.idle) tracker.checkGps(prompt: false);
  }

  void _cancelCountdown() {
    _countdownTimer?.cancel();
    _countdownTimer = null;
    if (_countdown != null && mounted) setState(() => _countdown = null);
  }

  Future<void> _startNow(TrackerController tracker) async {
    _cancelCountdown();
    final ok = await tracker.start();
    if (!ok && mounted && tracker.notice != null) showMessage(context, tracker.notice!);
  }

  Future<void> _start(TrackerController tracker) async {
    final countdownEnabled = context.read<SettingsController>().value.countdownEnabled;
    if (!countdownEnabled) {
      await _startNow(tracker);
      return;
    }
    if (_countdown != null) return;
    setState(() => _countdown = 3);
    tracker.speakCue('3');
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final next = (_countdown ?? 1) - 1;
      if (next <= 0) {
        timer.cancel();
        _countdownTimer = null;
        setState(() => _countdown = null);
        _startNow(tracker);
      } else {
        setState(() => _countdown = next);
        tracker.speakCue('$next');
      }
    });
  }

  Future<void> _chooseRoute(TrackerController tracker) async {
    final routes = context.read<RoutesController>().routes;
    final unit = context.read<SettingsController>().value.unit;
    final picked = await showModalBottomSheet<({SavedRoute? route})>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * 0.7),
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(
                leading: const Icon(Icons.not_interested_rounded),
                title: const Text('Tanpa rute'),
                trailing: tracker.route == null ? const Icon(Icons.check_rounded) : null,
                onTap: () => Navigator.pop(c, (route: null)),
              ),
              if (routes.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    'Belum ada rute tersimpan. Simpan rute dari detail aktivitas atau impor GPX di tab Peta.',
                    style: TextStyle(color: c.palette.muted),
                  ),
                ),
              for (final r in routes)
                ListTile(
                  leading: SizedBox(width: 56, child: LinesMap(lines: [r.points], preview: true, height: 44)),
                  title: Text(r.name),
                  subtitle: Text('${formatDistance(r.distanceMeters, unit)} ${unit.symbol} · ${r.sport.label}'),
                  trailing: tracker.route?.id == r.id ? const Icon(Icons.check_rounded) : null,
                  onTap: () => Navigator.pop(c, (route: r)),
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
    if (picked != null) tracker.selectRoute(picked.route);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tracker = context.watch<TrackerController>();
    final settingsController = context.read<SettingsController>();
    final settings = context.watch<SettingsController>().value;
    final unit = settings.unit;

    final scaffold = Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, constraints) => RouteMap(
                points: const [],
                revision: 0,
                style: settings.mapStyle,
                current: _position(tracker.lastFix),
                follow: true,
                height: constraints.maxHeight,
                guide: tracker.route?.points,
                borderRadius: 0,
              ),
            ),
          ),
          // Top floating GPS & map controls (Strava cockpit style).
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [p.navBar.withValues(alpha: 0.85), p.navBar.withValues(alpha: 0)],
                ),
              ),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: GestureDetector(
                                onTap: tracker.gps == GpsStatus.checking ? null : () => tracker.checkGps(),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: p.navBar.withValues(alpha: 0.92),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(color: p.border),
                                  ),
                                  child: GpsStatusPill(status: tracker.gps, accuracy: tracker.gpsAccuracy),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _MapIconButton(
                            tooltip: 'Gaya peta',
                            icon: Icons.layers_outlined,
                            onTap: () => showMapStyleSheet(context),
                          ),
                          const SizedBox(width: 8),
                          _MapIconButton(
                            tooltip: 'Petunjuk suara',
                            icon: settings.audioCues ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                            active: settings.audioCues,
                            onTap: () => settingsController.setAudioCues(!settings.audioCues),
                          ),
                          const SizedBox(width: 8),
                          _MapIconButton(
                            tooltip: 'Panduan Rekam',
                            icon: Icons.help_outline_rounded,
                            onTap: () => showFeatureTutorialSheet(context, TutorialTopic.recordSetup),
                          ),
                        ],
                      ),
                      if (tracker.gps.isProblem) ...[
                        const SizedBox(height: 10),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(AppRadius.card),
                            boxShadow: [
                              BoxShadow(
                                color: p.isDark ? Colors.black38 : Colors.black12,
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: GpsProblemCard(status: tracker.gps),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Bottom Strava-style floating setup dock & circular MULAI control.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: p.navBar,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                border: Border(top: BorderSide(color: p.border)),
                boxShadow: [
                  BoxShadow(
                    color: p.isDark ? Colors.black38 : Colors.black12,
                    blurRadius: 16,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const FeatureTutorialBanner(
                        topic: TutorialTopic.recordSetup,
                        compact: true,
                        margin: EdgeInsets.only(bottom: 10),
                      ),
                      Row(
                        children: [
                          Text(
                            'Mulai aktivitas',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: p.muted),
                          ),
                          if (settings.autoPause) ...[
                            const SizedBox(width: 8),
                            StatusPill(label: 'JEDA OTOMATIS', color: p.warning),
                          ],
                          const Spacer(),
                          TextButton(
                            onPressed: tracker.gps == GpsStatus.checking ? null : () => tracker.checkGps(),
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                            ),
                            child: const Text('Periksa GPS', style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      PillChips<Sport>(
                        options: Sport.values,
                        selected: tracker.sport,
                        label: (s) => s.label,
                        onSelected: tracker.busy ? null : tracker.selectSport,
                      ),
                      const SizedBox(height: 10),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _SetupOptionChip(
                              icon: Icons.route_rounded,
                              label: tracker.route?.name ?? 'Tanpa rute',
                              active: tracker.route != null,
                              onTap: tracker.busy ? null : () => _chooseRoute(tracker),
                            ),
                            const SizedBox(width: 8),
                            _SetupOptionChip(
                              icon: Icons.speed_rounded,
                              label: tracker.paceTarget == null
                                  ? 'Target pace'
                                  : 'Pacer ${formatPaceValue(tracker.paceTarget!.secondsPerUnit, maxSeconds: 1800.0 * (unit.meters / 1000.0))}',
                              active: tracker.paceTarget != null,
                              onTap: tracker.busy
                                  ? null
                                  : () => showPaceTargetSheet(context, tracker: tracker, unit: unit),
                            ),
                            const SizedBox(width: 8),
                            _SetupOptionChip(
                              icon: Icons.timer_outlined,
                              label: tracker.intervalWorkout?.name ?? 'Interval',
                              active: tracker.intervalWorkout != null,
                              onTap: tracker.busy ? null : () => showIntervalPickerSheet(context, tracker: tracker),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: _DockSideButton(
                              icon: Icons.map_outlined,
                              label: settings.mapStyle.label,
                              onTap: () => showMapStyleSheet(context),
                            ),
                          ),
                          const SizedBox(width: 14),
                          _CircularActionButton(
                            label: 'MULAI',
                            color: p.brandLime,
                            foreground: p.onBrandLime,
                            size: 76,
                            loading: tracker.busy,
                            onTap: () => _start(tracker),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: _DockSideButton(
                              icon: settings.audioCues ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                              label: settings.audioCues ? 'Suara aktif' : 'Suara mati',
                              active: settings.audioCues,
                              onTap: () => settingsController.setAudioCues(!settings.audioCues),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    return Stack(
      children: [
        scaffold,
        if (_countdown != null)
          Positioned.fill(
            child: Material(
              color: p.overlayBackdrop,
              child: SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Eyebrow('Bersiap mulai', color: p.accent),
                        const SizedBox(height: 16),
                        Text(
                          '$_countdown',
                          style: TextStyle(
                            color: p.accent,
                            fontSize: 104,
                            fontWeight: FontWeight.w900,
                            height: 1,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 28),
                        PrimaryButton(
                          label: 'Mulai sekarang',
                          icon: Icons.play_arrow_rounded,
                          onPressed: () => _startNow(tracker),
                        ),
                        const SizedBox(height: 10),
                        SecondaryButton(label: 'Batal', onPressed: _cancelCountdown),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 03 · Sedang merekam  /  04 · Aktivitas dijeda
// ---------------------------------------------------------------------------

class _LiveView extends StatefulWidget {
  const _LiveView({super.key});

  @override
  State<_LiveView> createState() => _LiveViewState();
}

class _LiveViewState extends State<_LiveView> {
  bool _locked = false;
  bool _mapMode = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = context.watch<TrackerController>();
    final settings = context.watch<SettingsController>().value;
    final unit = settings.unit;
    final paused = t.phase == TrackerPhase.paused;
    final seconds = t.activeSeconds;
    final calories = estimateCalories(
      sport: t.sport,
      distanceMeters: t.distanceMeters,
      activeSeconds: seconds,
      weightKg: settings.weightKg,
    );
    final current = paused || t.autoPaused ? null : currentSpeed(t.points, windowSeconds: 15);
    final pacer = t.paceTarget;
    final pacerStatus = t.pacerStatus;
    final interval = t.intervalProgress;
    final laps = t.laps;

    final (pillLabel, pillColor, pillIcon) = switch ((paused, t.autoPaused, t.gps)) {
      (true, _, _) => ('DIJEDA', p.warning, Icons.pause_rounded),
      (_, true, _) => ('JEDA OTOMATIS', p.warning, Icons.pause_circle_outline),
      (_, _, GpsStatus.lost) => ('SINYAL GPS HILANG', p.error, Icons.gps_off_rounded),
      (_, _, GpsStatus.weak) => ('GPS LEMAH', p.warning, Icons.gps_not_fixed_rounded),
      (_, _, GpsStatus.searching) => ('MENCARI GPS', p.gps, Icons.gps_not_fixed_rounded),
      _ => ('MEREKAM', p.accent, null),
    };

    final (currentLabel, currentVal, currentUnit) = t.sport.prefersSpeed
        ? (
            'Kecepatan saat ini',
            current == null ? placeholder : (current * 3600 / unit.meters).toStringAsFixed(1),
            unit.speedSymbol,
          )
        : (
            'Pace saat ini',
            current == null || current < 0.3
                ? placeholder
                : formatLivePaceValue(unit.meters / current, unitMeters: unit.meters),
            unit.paceSymbol,
          );
    final (avgLabel, avgVal, avgUnit) = t.sport.prefersSpeed
        ? ('Kecepatan rata-rata', formatSpeed(t.distanceMeters, seconds, unit), unit.speedSymbol)
        : ('Pace rata-rata', formatPace(t.distanceMeters, seconds, unit), unit.paceSymbol);

    final controlDock = DecoratedBox(
      decoration: BoxDecoration(
        color: p.navBar,
        border: Border(top: BorderSide(color: p.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
          child: paused
              ? Row(
                  children: [
                    Expanded(
                      child: PrimaryButton(
                        label: 'Lanjutkan',
                        icon: Icons.play_arrow_rounded,
                        loading: t.busy,
                        onPressed: t.resume,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SecondaryButton(
                        label: 'Selesai',
                        icon: Icons.flag_rounded,
                        onPressed: t.busy ? null : t.finish,
                      ),
                    ),
                  ],
                )
              : Row(
                  children: [
                    Expanded(
                      child: _DockSideButton(
                        icon: Icons.flag_outlined,
                        label: laps.isEmpty ? 'Lap' : 'Lap (${laps.length})',
                        onTap: t.busy ? null : t.recordLap,
                      ),
                    ),
                    const SizedBox(width: 14),
                    _CircularActionButton(
                      label: 'Jeda',
                      icon: Icons.pause_rounded,
                      color: p.brandLime,
                      foreground: p.onBrandLime,
                      size: 74,
                      loading: t.busy,
                      onTap: t.pause,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _DockSideButton(
                        icon: _mapMode ? Icons.speed_rounded : Icons.map_outlined,
                        label: _mapMode ? 'Metrik' : 'Peta',
                        active: _mapMode,
                        onTap: () => setState(() => _mapMode = !_mapMode),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );

    final scaffold = Scaffold(
      appBar: AppBar(
        title: Text(paused ? 'Aktivitas dijeda' : 'Sedang merekam'),
        centerTitle: false,
        actions: [
          IconButton(
            tooltip: _mapMode ? 'Lihat metrik' : 'Lihat peta penuh',
            icon: Icon(_mapMode ? Icons.speed_rounded : Icons.map_outlined),
            onPressed: () => setState(() => _mapMode = !_mapMode),
          ),
          IconButton(
            tooltip: 'Kunci layar sentuh',
            icon: const Icon(Icons.lock_outline_rounded),
            onPressed: () => setState(() => _locked = true),
          ),
          IconButton(
            tooltip: t.voiceEnabled ? 'Matikan petunjuk suara' : 'Nyalakan petunjuk suara',
            icon: Icon(t.voiceEnabled ? Icons.volume_up_rounded : Icons.volume_off_rounded),
            onPressed: t.toggleVoice,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _mapMode
                ? Stack(
                    fit: StackFit.expand,
                    children: [
                      LayoutBuilder(
                        builder: (context, c) => RouteMap(
                          points: t.points,
                          revision: t.revision,
                          style: settings.mapStyle,
                          current: paused ? null : _position(t.lastFix),
                          follow: !paused,
                          height: c.maxHeight,
                          guide: t.route?.points,
                          borderRadius: 0,
                        ),
                      ),
                      Positioned(
                        top: 12,
                        left: 14,
                        right: 14,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                color: p.navBar.withValues(alpha: 0.94),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: p.border),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: StatColumn(label: 'Waktu', value: formatDuration(seconds)),
                                  ),
                                  Expanded(
                                    child: StatColumn(
                                      label: 'Jarak',
                                      value: '${formatDistance(t.distanceMeters, unit)} ${unit.symbol}',
                                    ),
                                  ),
                                  Expanded(
                                    child: StatColumn(label: currentLabel, value: currentVal),
                                  ),
                                ],
                              ),
                            ),
                            if (interval != null) ...[
                              const SizedBox(height: 8),
                              _IntervalCard(progress: interval, onSkip: interval.completed ? null : t.skipIntervalStep),
                            ],
                            if (pacer != null) ...[
                              const SizedBox(height: 8),
                              _PacerCard(target: pacer, status: pacerStatus, unit: unit),
                            ],
                          ],
                        ),
                      ),
                    ],
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                    children: [
                      const FeatureTutorialBanner(
                        topic: TutorialTopic.recordLive,
                        compact: true,
                        margin: EdgeInsets.only(bottom: 10),
                      ),
                      if (t.notice != null) ...[
                        _NoticeBanner(message: t.notice!, onClose: t.clearNotice),
                        const SizedBox(height: 10),
                      ],
                      Row(
                        children: [
                          StatusPill(label: pillLabel, color: pillColor, icon: pillIcon),
                          const Spacer(),
                          if (t.gpsAccuracy != null && !paused)
                            Text('±${t.gpsAccuracy!.round()} m · ', style: TextStyle(color: p.muted, fontSize: 12)),
                          Text(
                            t.sport.label,
                            style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                      if (interval != null) ...[
                        const SizedBox(height: 10),
                        _IntervalCard(progress: interval, onSkip: interval.completed ? null : t.skipIntervalStep),
                      ],
                      if (pacer != null) ...[
                        const SizedBox(height: 10),
                        _PacerCard(target: pacer, status: pacerStatus, unit: unit),
                      ],
                      if (t.route != null && t.lastFix != null) ...[
                        const SizedBox(height: 10),
                        _RouteProgressCard(route: t.route!, fix: t.lastFix!, unit: unit),
                      ],
                      if (laps.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        SectionCard(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          child: Row(
                            children: [
                              Icon(Icons.flag_rounded, size: 18, color: p.accent),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Lap ${laps.last.index} · ${formatDistance(laps.last.lapDistanceMeters, unit)} ${unit.symbol} · ${formatDuration(laps.last.lapSeconds)}',
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                                ),
                              ),
                              Text('${laps.length} lap', style: TextStyle(color: p.muted, fontSize: 12)),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      // Strava-style centered high-contrast telemetry dashboard.
                      SectionCard(
                        padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
                        child: Column(
                          children: [
                            const Eyebrow('Durasi aktif'),
                            const SizedBox(height: 4),
                            BigMetric(formatDuration(seconds), size: 60, color: paused ? p.warning : p.text),
                            const Divider(height: 26),
                            const Eyebrow('Jarak'),
                            const SizedBox(height: 4),
                            BigMetric(
                              formatDistance(t.distanceMeters, unit),
                              unit: unit.symbol,
                              size: 48,
                              color: p.accent,
                            ),
                            const Divider(height: 26),
                            IntrinsicHeight(
                              child: Row(
                                children: [
                                  Expanded(
                                    child: _LiveCenterMetric(label: currentLabel, value: currentVal, unit: currentUnit),
                                  ),
                                  VerticalDivider(width: 16, thickness: 1, color: p.border),
                                  Expanded(
                                    child: _LiveCenterMetric(label: avgLabel, value: avgVal, unit: avgUnit),
                                  ),
                                ],
                              ),
                            ),
                            const Divider(height: 24),
                            Row(
                              children: [
                                Expanded(
                                  child: StatColumn(
                                    label: 'Elevasi (est.)',
                                    value: '${formatOptional(t.elevationGain)} m',
                                  ),
                                ),
                                Expanded(
                                  child: StatColumn(
                                    label: 'Kalori (est.)',
                                    value: settings.weightKg == null ? placeholder : '${formatOptional(calories)} kcal',
                                  ),
                                ),
                                Expanded(
                                  child: StatColumn(label: 'Titik GPS', value: '${t.points.length}'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Stack(
                        children: [
                          RouteMap(
                            points: t.points,
                            revision: t.revision,
                            style: settings.mapStyle,
                            current: paused ? null : _position(t.lastFix),
                            follow: !paused,
                            height: 160,
                            guide: t.route?.points,
                          ),
                          Positioned(
                            top: 8,
                            right: 8,
                            child: Material(
                              color: p.navBar.withValues(alpha: 0.92),
                              shape: StadiumBorder(side: BorderSide(color: p.border)),
                              child: InkWell(
                                customBorder: const StadiumBorder(),
                                onTap: () => setState(() => _mapMode = true),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.open_in_full_rounded, size: 14, color: p.accent),
                                      const SizedBox(width: 5),
                                      Text(
                                        'Peta penuh',
                                        style: TextStyle(color: p.text, fontSize: 11.5, fontWeight: FontWeight.w700),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
          ),
          controlDock,
        ],
      ),
    );
    return Stack(
      children: [
        scaffold,
        if (_locked)
          Positioned.fill(
            child: Material(
              color: p.overlayBackdrop,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.lock_rounded, color: p.accent, size: 42),
                      const SizedBox(height: 12),
                      const Text('Layar terkunci', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 6),
                      Text(
                        'Sentuhan diblokir agar rekaman tidak terhenti di saku.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: p.muted, fontSize: 13),
                      ),
                      const SizedBox(height: 28),
                      BigMetric(formatDuration(seconds), size: 56),
                      const SizedBox(height: 8),
                      Text(
                        '${formatDistance(t.distanceMeters, unit)} ${unit.symbol}',
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 36),
                      GestureDetector(
                        onLongPress: () => setState(() => _locked = false),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                          decoration: BoxDecoration(
                            color: p.surface,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: p.accent, width: 1.5),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.lock_open_rounded, color: p.accent, size: 20),
                              const SizedBox(width: 10),
                              const Flexible(
                                child: Text(
                                  'Tahan untuk buka kunci',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _PacerCard extends StatelessWidget {
  const _PacerCard({required this.target, required this.status, required this.unit});
  final PaceTarget target;
  final PacerStatus? status;
  final DistanceUnit unit;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = status;
    final color = s == null ? p.muted : (s.onOrAhead ? p.accent : p.warning);
    final headline = s == null
        ? 'Menunggu jarak > 50 m'
        : s.absDelta <= 2
        ? 'Tepat sesuai target'
        : '${s.onOrAhead ? '-' : '+'}${formatDuration(s.absDelta)} ${s.onOrAhead ? 'di depan' : 'di belakang'}';
    return SectionCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Row(
        children: [
          Icon(Icons.speed_rounded, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Virtual Pacer · ${formatPaceValue(target.secondsPerUnit, maxSeconds: 1800.0 * (unit.meters / 1000.0))} ${unit.paceSymbol}',
                  style: TextStyle(color: p.muted, fontSize: 12),
                ),
                const SizedBox(height: 2),
                Text(
                  headline,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          if (s?.projectedFinishSeconds != null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('Est. finis', style: TextStyle(color: p.muted, fontSize: 11)),
                Text(
                  formatDuration(s!.projectedFinishSeconds!),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()]),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _IntervalCard extends StatelessWidget {
  const _IntervalCard({required this.progress, this.onSkip});
  final IntervalProgress progress;
  final VoidCallback? onSkip;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = switch (progress.step.kind) {
      IntervalKind.work => p.accent,
      IntervalKind.recovery => p.gps,
      IntervalKind.warmup => p.warning,
      IntervalKind.cooldown => p.muted,
    };
    final remaining = progress.completed
        ? 'Selesai'
        : progress.step.measure == IntervalMeasure.duration
        ? formatDuration(progress.remainingValue.ceil())
        : '${progress.remainingValue.round()} m';
    return SectionCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    StatusPill(label: progress.step.displayLabel.toUpperCase(), color: color),
                    const SizedBox(height: 4),
                    Text(
                      'Fase ${progress.stepIndex + 1}/${progress.totalSteps}',
                      style: TextStyle(color: p.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                remaining,
                style: TextStyle(
                  color: color,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (onSkip != null)
                IconButton(
                  tooltip: 'Lewati fase',
                  icon: const Icon(Icons.skip_next_rounded, size: 20),
                  onPressed: onSkip,
                ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress.fraction,
              minHeight: 5,
              backgroundColor: p.surfaceHigh,
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
        ],
      ),
    );
  }
}

class _MapIconButton extends StatelessWidget {
  const _MapIconButton({required this.tooltip, required this.icon, required this.onTap, this.active = false});

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: p.navBar.withValues(alpha: 0.92),
        shape: CircleBorder(side: BorderSide(color: active ? p.accent : p.border)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 44, height: 44, child: Icon(icon, size: 20, color: active ? p.accent : p.text)),
        ),
      ),
    );
  }
}

class _SetupOptionChip extends StatelessWidget {
  const _SetupOptionChip({required this.icon, required this.label, required this.active, required this.onTap});

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: active ? p.limeTint : p.surface,
      shape: StadiumBorder(side: BorderSide(color: active ? p.accent : p.border)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: active ? p.accent : p.muted),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: active ? p.accent : p.text),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CircularActionButton extends StatelessWidget {
  const _CircularActionButton({
    required this.label,
    required this.color,
    required this.foreground,
    required this.size,
    required this.onTap,
    this.icon,
    this.loading = false,
  });

  final String label;
  final IconData? icon;
  final Color color;
  final Color foreground;
  final double size;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: loading ? color.withValues(alpha: 0.45) : color,
      shape: CircleBorder(side: p.isDark ? BorderSide.none : BorderSide(color: p.chartAccent, width: 1.5)),
      elevation: p.isDark ? 4 : 2,
      shadowColor: p.isDark ? Colors.black87 : Colors.black26,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: loading ? null : onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Center(
            child: loading
                ? SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5, color: foreground))
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon != null) Icon(icon, size: 26, color: foreground),
                      Text(
                        label,
                        style: TextStyle(
                          color: foreground,
                          fontSize: icon == null ? 14 : 11.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _DockSideButton extends StatelessWidget {
  const _DockSideButton({required this.icon, required this.label, required this.onTap, this.active = false});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: active ? p.limeTint : (p.isDark ? p.surface : p.surfaceHigh),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: p.isDark ? BorderSide.none : BorderSide(color: active ? p.accent : p.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 20, color: active ? p.accent : p.text),
                const SizedBox(height: 3),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: active ? p.accent : p.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LiveCenterMetric extends StatelessWidget {
  const _LiveCenterMetric({required this.label, required this.value, required this.unit});

  final String label;
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: p.muted, fontSize: 11.5, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              if (value != placeholder) ...[
                const SizedBox(width: 4),
                Text(unit, style: TextStyle(color: p.muted, fontSize: 12)),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _RouteProgressCard extends StatelessWidget {
  const _RouteProgressCard({required this.route, required this.fix, required this.unit});
  final SavedRoute route;
  final LocationFix fix;
  final DistanceUnit unit;

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    final p = routeProgress(route.points, GeoPoint(fix.latitude, fix.longitude));
    final off = p.offRouteMeters > 50;
    return SectionCard(
      color: off ? pal.errorTint : null,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Row(
        children: [
          Icon(off ? Icons.wrong_location_outlined : Icons.route_rounded, color: off ? pal.error : pal.accent),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  route.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  off
                      ? 'Keluar rute ±${p.offRouteMeters.round()} m'
                      : 'Sisa ${formatDistance(p.remainingMeters, unit)} ${unit.symbol} dari ${formatDistance(p.totalMeters, unit)} ${unit.symbol}',
                  style: TextStyle(color: off ? pal.error : pal.muted, fontSize: 13),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 44,
            height: 44,
            child: CircularProgressIndicator(
              value: p.totalMeters == 0 ? 0 : (1 - p.remainingMeters / p.totalMeters).clamp(0.0, 1.0),
              strokeWidth: 4,
              backgroundColor: pal.surfaceHigh,
            ),
          ),
        ],
      ),
    );
  }
}

class _NoticeBanner extends StatelessWidget {
  const _NoticeBanner({required this.message, required this.onClose});
  final String message;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SectionCard(
      color: p.limeTint,
      padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
      child: Row(
        children: [
          Icon(Icons.restore_rounded, color: p.accent),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: const TextStyle(fontSize: 13, height: 1.35))),
          IconButton(tooltip: 'Tutup', onPressed: onClose, icon: const Icon(Icons.close_rounded, size: 18)),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 05 · Simpan aktivitas
// ---------------------------------------------------------------------------

class _FinishView extends StatefulWidget {
  const _FinishView({super.key});

  @override
  State<_FinishView> createState() => _FinishViewState();
}

class _FinishViewState extends State<_FinishView> {
  late final TextEditingController _title;
  final _notes = TextEditingController();
  WorkoutType _type = WorkoutType.none;
  int? _rpe;
  ActivityMood? _mood;
  ActivityWeather? _weather;
  int? _gearId;
  bool _gearTouched = false;
  final List<String> _photos = [];
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    final t = context.read<TrackerController>();
    _title = TextEditingController(text: defaultTitle(t.sport.label, t.startedAt ?? DateTime.now()));
  }

  @override
  void dispose() {
    // Photos picked for an activity that was never saved are not kept.
    if (!_saved && _photos.isNotEmpty) context.read<ActivitiesController>().discardPhotos(List.of(_photos));
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _addPhoto() async {
    final camera = await askPhotoSource(context);
    if (camera == null || !mounted) return;
    try {
      final paths = await context.read<ActivitiesController>().pickPhotos(camera: camera);
      if (mounted) setState(() => _photos.addAll(paths));
    } catch (e) {
      if (mounted) showMessage(context, 'Foto tidak dapat ditambahkan: $e');
    }
  }

  Future<void> _removePhoto(int i) async {
    final path = _photos[i];
    setState(() => _photos.removeAt(i));
    await context.read<ActivitiesController>().discardPhotos([path]);
  }

  Future<void> _save() async {
    final tracker = context.read<TrackerController>();
    final activities = context.read<ActivitiesController>();
    final gear = context.read<GearController>();
    final shell = context.read<ShellController>();
    final weight = context.read<SettingsController>().value.weightKg;
    try {
      final id = await tracker.save(
        title: _title.text,
        notes: _notes.text,
        weightKg: weight,
        workoutType: _type,
        perceivedExertion: _rpe,
        mood: _mood,
        weather: _weather,
        gearId: _gearTouched ? _gearId : gear.defaultFor(tracker.sport)?.id,
      );
      if (id == null) return;
      _saved = true;
      if (_photos.isNotEmpty) await activities.attachPhotos(id, List.of(_photos));
      await activities.onRecorded(id);
      if (!mounted) return;
      showMessage(context, 'Aktivitas disimpan.');
      await shell.open<void>(AppTab.home, ActivityDetailPage(activityId: id));
    } catch (e) {
      if (mounted) showMessage(context, 'Gagal menyimpan: $e');
    }
  }

  Future<void> _discard() async {
    final tracker = context.read<TrackerController>();
    final ok = await confirmAction(
      context,
      title: 'Buang aktivitas?',
      message: 'Rute dan data sesi ini akan dihapus permanen.',
      confirm: 'Buang',
      destructive: true,
    );
    if (ok) await tracker.discard();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<TrackerController>();
    final settings = context.watch<SettingsController>().value;
    final gear = context.watch<GearController>();
    final unit = settings.unit;
    final hasRoute = t.points.length >= 2;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Kembali ke sesi',
          icon: const Icon(Icons.chevron_left_rounded, size: 30),
          onPressed: t.busy ? null : t.backToPaused,
        ),
        title: const Text('Selesaikan aktivitas'),
      ),
      body: ListView(
        padding: pagePadding,
        children: [
          RouteMap(points: t.points, revision: t.revision, style: settings.mapStyle, height: 200),
          const SizedBox(height: 14),
          SectionCard(
            child: MetricGrid(
              tiles: [
                MetricTile(
                  label: 'Jarak',
                  value: formatDistance(t.distanceMeters, unit),
                  unit: unit.symbol,
                  valueSize: 28,
                ),
                MetricTile(label: 'Durasi', value: formatDuration(t.activeSeconds), valueSize: 28),
                t.sport.prefersSpeed
                    ? MetricTile(
                        label: 'Kecepatan rata-rata',
                        value: formatSpeed(t.distanceMeters, t.activeSeconds, unit),
                        unit: unit.speedSymbol,
                      )
                    : MetricTile(
                        label: 'Pace rata-rata',
                        value: formatPace(t.distanceMeters, t.activeSeconds, unit),
                        unit: unit.paceSymbol,
                      ),
                MetricTile(label: 'Elevasi (est.)', value: formatOptional(t.elevationGain), unit: 'm'),
              ],
            ),
          ),
          if (!hasRoute) ...[
            const SizedBox(height: 12),
            SectionCard(
              color: context.palette.errorTint,
              child: const Text(
                'Belum ada rute GPS yang terekam, jadi aktivitas ini tidak dapat disimpan. '
                'Kembali ke sesi dan lanjutkan di area terbuka, atau buang sesi ini.',
                style: TextStyle(height: 1.4),
              ),
            ),
          ],
          const FieldLabel('Judul aktivitas'),
          TextField(
            controller: _title,
            maxLength: 80,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(counterText: ''),
          ),
          const FieldLabel('Catatan (opsional)'),
          TextField(
            controller: _notes,
            maxLines: 3,
            maxLength: 500,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Bagaimana aktivitasmu?'),
          ),
          const FieldLabel('Foto'),
          PhotoStrip(paths: _photos, onAdd: _addPhoto, onRemove: _removePhoto),
          const FieldLabel('Jenis latihan'),
          WorkoutTypeChips(value: _type, onChanged: (v) => setState(() => _type = v)),
          const FieldLabel('Seberapa berat?'),
          ExertionField(value: _rpe, onChanged: (v) => setState(() => _rpe = v)),
          const FieldLabel('Perasaan (opsional)'),
          MoodChips(value: _mood, onChanged: (v) => setState(() => _mood = v)),
          const FieldLabel('Cuaca (opsional)'),
          WeatherChips(value: _weather, onChanged: (v) => setState(() => _weather = v)),
          const FieldLabel('Perlengkapan'),
          GearDropdown(
            sport: t.sport,
            value: _gearTouched ? _gearId : gear.defaultFor(t.sport)?.id,
            onChanged: (id) => setState(() {
              _gearTouched = true;
              _gearId = id;
            }),
          ),
          const SizedBox(height: 18),
          PrimaryButton(label: 'Simpan aktivitas', loading: t.busy, onPressed: hasRoute ? _save : null),
          const SizedBox(height: 10),
          SecondaryButton(label: 'Buang aktivitas', danger: true, onPressed: t.busy ? null : _discard),
        ],
      ),
    );
  }
}
