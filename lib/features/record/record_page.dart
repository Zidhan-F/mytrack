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
import '../../domain/services/analysis.dart';
import '../../domain/services/metrics.dart';
import '../../domain/services/route_tools.dart';
import '../../widgets/activity_fields.dart';
import '../../widgets/common.dart';
import '../../widgets/route_map.dart';
import '../history/activity_detail_page.dart';
import '../tracking/location_service.dart';
import '../tracking/tracker_controller.dart';
import 'gps_status.dart';
import 'map_style_sheet.dart';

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
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Picks up permission or GPS changes made in system settings.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final tracker = context.read<TrackerController>();
    if (state == AppLifecycleState.resumed && tracker.phase == TrackerPhase.idle) {
      tracker.checkGps(prompt: false);
    }
  }

  Future<void> _start(TrackerController tracker) async {
    final ok = await tracker.start();
    if (!ok && mounted && tracker.notice != null) showMessage(context, tracker.notice!);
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
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'Belum ada rute tersimpan. Simpan rute dari detail aktivitas atau impor GPX di tab Peta.',
                    style: TextStyle(color: AppColors.muted),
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
    final tracker = context.watch<TrackerController>();
    final settings = context.watch<SettingsController>().value;
    final unit = settings.unit;
    return Scaffold(
      appBar: AppBar(title: const Text('Mulai aktivitas'), centerTitle: false),
      body: ListView(
        padding: pagePadding,
        children: [
          const Eyebrow('Pilih jenis olahraga'),
          const SizedBox(height: 10),
          PillChips<Sport>(
            options: Sport.values,
            selected: tracker.sport,
            label: (s) => s.label,
            onSelected: tracker.busy ? null : tracker.selectSport,
          ),
          const SizedBox(height: 14),
          SettingsGroup(
            children: [
              SettingsTile(
                leading: const Icon(Icons.route_rounded, color: AppColors.lime),
                title: tracker.route?.name ?? 'Tanpa rute',
                subtitle: tracker.route == null
                    ? 'Pilih rute tersimpan untuk diikuti'
                    : '${formatDistance(tracker.route!.distanceMeters, unit)} ${unit.symbol} · ${tracker.route!.sport.label}',
                trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
                onTap: tracker.busy ? null : () => _chooseRoute(tracker),
              ),
              SettingsTile(
                leading: Icon(
                  settings.audioCues ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                  color: settings.audioCues ? AppColors.lime : AppColors.muted,
                ),
                title: 'Petunjuk suara',
                subtitle: 'Jarak, waktu, dan pace tiap ${unit.label.toLowerCase()}',
                trailing: Switch(value: settings.audioCues, onChanged: context.read<SettingsController>().setAudioCues),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: GpsStatusPill(status: tracker.gps, accuracy: tracker.gpsAccuracy),
                ),
              ),
              TextButton.icon(
                onPressed: () => showMapStyleSheet(context),
                icon: const Icon(Icons.map_outlined, size: 18),
                label: Text(settings.mapStyle.label),
              ),
            ],
          ),
          const SizedBox(height: 8),
          RouteMap(
            points: const [],
            revision: 0,
            style: settings.mapStyle,
            current: _position(tracker.lastFix),
            follow: true,
            height: 230,
            guide: tracker.route?.points,
          ),
          const SizedBox(height: 14),
          if (tracker.gps.isProblem) ...[GpsProblemCard(status: tracker.gps), const SizedBox(height: 14)],
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MetricGrid(
                  tiles: [
                    MetricTile(label: 'Jarak', value: formatDistance(0, unit), unit: unit.symbol, valueSize: 28),
                    MetricTile(label: 'Durasi', value: formatDuration(0), valueSize: 28),
                  ],
                ),
                Footnote(
                  settings.autoPause
                      ? 'Jeda otomatis aktif: waktu berhenti saat kamu diam. Pastikan izin lokasi aktif.'
                      : 'Pastikan izin lokasi aktif sebelum memulai. Rute direkam dari GPS perangkat, tanpa simulasi.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          PrimaryButton(
            label: 'MULAI',
            icon: Icons.play_arrow_rounded,
            loading: tracker.busy,
            onPressed: () => _start(tracker),
          ),
          const SizedBox(height: 10),
          Center(
            child: TextButton(
              onPressed: tracker.gps == GpsStatus.checking ? null : () => tracker.checkGps(),
              child: const Text('Periksa GPS'),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 03 · Sedang merekam  /  04 · Aktivitas dijeda
// ---------------------------------------------------------------------------

class _LiveView extends StatelessWidget {
  const _LiveView({super.key});

  @override
  Widget build(BuildContext context) {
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
    final current = paused || t.autoPaused ? null : currentSpeed(t.points);

    final (pillLabel, pillColor, pillIcon) = switch ((paused, t.autoPaused, t.gps)) {
      (true, _, _) => ('DIJEDA', AppColors.warning, Icons.pause_rounded),
      (_, true, _) => ('JEDA OTOMATIS', AppColors.warning, Icons.pause_circle_outline),
      (_, _, GpsStatus.lost) => ('SINYAL GPS HILANG', AppColors.error, Icons.gps_off_rounded),
      (_, _, GpsStatus.weak) => ('GPS LEMAH', AppColors.warning, Icons.gps_not_fixed_rounded),
      (_, _, GpsStatus.searching) => ('MENCARI GPS', AppColors.gps, Icons.gps_not_fixed_rounded),
      _ => ('MEREKAM', AppColors.lime, null),
    };

    return Scaffold(
      appBar: AppBar(
        title: Text(paused ? 'Aktivitas dijeda' : 'Sedang merekam'),
        centerTitle: false,
        actions: [
          IconButton(
            tooltip: t.voiceEnabled ? 'Matikan petunjuk suara' : 'Nyalakan petunjuk suara',
            icon: Icon(t.voiceEnabled ? Icons.volume_up_rounded : Icons.volume_off_rounded),
            onPressed: t.toggleVoice,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView(
        padding: pagePadding,
        children: [
          if (t.notice != null) ...[
            _NoticeBanner(message: t.notice!, onClose: t.clearNotice),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              StatusPill(label: pillLabel, color: pillColor, icon: pillIcon),
              const Spacer(),
              Text(t.sport.label, style: const TextStyle(color: AppColors.muted)),
            ],
          ),
          const SizedBox(height: 10),
          RouteMap(
            points: t.points,
            revision: t.revision,
            style: settings.mapStyle,
            current: paused ? null : _position(t.lastFix),
            follow: !paused,
            height: 220,
            guide: t.route?.points,
          ),
          if (t.route != null && t.lastFix != null) ...[
            const SizedBox(height: 10),
            _RouteProgressCard(route: t.route!, fix: t.lastFix!, unit: unit),
          ],
          const SizedBox(height: 14),
          SectionCard(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Eyebrow('Durasi aktif'),
                const SizedBox(height: 4),
                BigMetric(formatDuration(seconds), size: 60),
                const SizedBox(height: 16),
                MetricGrid(
                  tiles: [
                    MetricTile(label: 'Jarak', value: formatDistance(t.distanceMeters, unit), unit: unit.symbol),
                    _speedTile(t.sport, unit, label: 'saat ini', speed: current),
                    t.sport.prefersSpeed
                        ? MetricTile(
                            label: 'Kecepatan rata-rata',
                            value: formatSpeed(t.distanceMeters, seconds, unit),
                            unit: unit.speedSymbol,
                          )
                        : MetricTile(
                            label: 'Pace rata-rata',
                            value: formatPace(t.distanceMeters, seconds, unit),
                            unit: unit.paceSymbol,
                          ),
                    MetricTile(label: 'Elevasi (est.)', value: formatOptional(t.elevationGain), unit: 'm'),
                  ],
                ),
                Footnote(
                  settings.weightKg == null
                      ? 'Isi berat badan di Pengaturan untuk estimasi kalori.'
                      : 'Kalori (est.) ${formatOptional(calories)} kcal',
                ),
                if (t.gpsAccuracy != null && !paused)
                  Footnote('Akurasi GPS ±${t.gpsAccuracy!.round()} m · ${t.points.length} titik'),
              ],
            ),
          ),
          const SizedBox(height: 16),
          PrimaryButton(
            label: paused ? 'Lanjutkan' : 'Jeda',
            icon: paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
            loading: t.busy,
            onPressed: paused ? t.resume : t.pause,
          ),
          const SizedBox(height: 10),
          SecondaryButton(label: 'Selesai', icon: Icons.stop_rounded, onPressed: t.busy ? null : t.finish),
          const Footnote(
            'Perekaman tetap berjalan saat layar terkunci (notifikasi MY TRACK tampil). '
            'Matikan penghemat baterai untuk MY TRACK agar rekaman panjang tidak terputus.',
          ),
        ],
      ),
    );
  }
}

/// Current pace (foot sports) or speed (rides) from the last 30 seconds.
MetricTile _speedTile(Sport sport, DistanceUnit unit, {required String label, required double? speed}) {
  if (sport.prefersSpeed) {
    return MetricTile(
      label: 'Kecepatan $label',
      value: speed == null ? placeholder : (speed * 3600 / unit.meters).toStringAsFixed(1),
      unit: unit.speedSymbol,
    );
  }
  return MetricTile(
    label: 'Pace $label',
    value: speed == null || speed < 0.3 ? placeholder : formatPaceValue(unit.meters / speed),
    unit: unit.paceSymbol,
  );
}

class _RouteProgressCard extends StatelessWidget {
  const _RouteProgressCard({required this.route, required this.fix, required this.unit});
  final SavedRoute route;
  final LocationFix fix;
  final DistanceUnit unit;

  @override
  Widget build(BuildContext context) {
    final p = routeProgress(route.points, GeoPoint(fix.latitude, fix.longitude));
    final off = p.offRouteMeters > 50;
    return SectionCard(
      color: off ? AppColors.errorTint : AppColors.surface,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Row(
        children: [
          Icon(
            off ? Icons.wrong_location_outlined : Icons.route_rounded,
            color: off ? AppColors.error : AppColors.lime,
          ),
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
                  style: TextStyle(color: off ? AppColors.error : AppColors.muted, fontSize: 13),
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
              backgroundColor: AppColors.surfaceHigh,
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
  Widget build(BuildContext context) => SectionCard(
    color: AppColors.limeTint,
    padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
    child: Row(
      children: [
        const Icon(Icons.restore_rounded, color: AppColors.lime),
        const SizedBox(width: 10),
        Expanded(child: Text(message, style: const TextStyle(fontSize: 13, height: 1.35))),
        IconButton(tooltip: 'Tutup', onPressed: onClose, icon: const Icon(Icons.close_rounded, size: 18)),
      ],
    ),
  );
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
            const SectionCard(
              color: AppColors.errorTint,
              child: Text(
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
