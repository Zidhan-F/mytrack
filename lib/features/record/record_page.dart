import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/activities_controller.dart';
import '../../app/settings_controller.dart';
import '../../app/shell_controller.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/models/sport.dart';
import '../../domain/services/metrics.dart';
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

    final (pillLabel, pillColor, pillIcon) = switch ((paused, t.autoPaused, t.gps)) {
      (true, _, _) => ('DIJEDA', AppColors.warning, Icons.pause_rounded),
      (_, true, _) => ('JEDA OTOMATIS', AppColors.warning, Icons.pause_circle_outline),
      (_, _, GpsStatus.lost) => ('SINYAL GPS HILANG', AppColors.error, Icons.gps_off_rounded),
      (_, _, GpsStatus.weak) => ('GPS LEMAH', AppColors.warning, Icons.gps_not_fixed_rounded),
      (_, _, GpsStatus.searching) => ('MENCARI GPS', AppColors.gps, Icons.gps_not_fixed_rounded),
      _ => ('MEREKAM', AppColors.lime, null),
    };

    return Scaffold(
      appBar: AppBar(title: Text(paused ? 'Aktivitas dijeda' : 'Sedang merekam'), centerTitle: false),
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
          ),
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
                    MetricTile(label: 'Kalori (est.)', value: formatOptional(calories), unit: 'kcal'),
                    MetricTile(label: 'Elevasi (est.)', value: formatOptional(t.elevationGain), unit: 'm'),
                  ],
                ),
                if (settings.weightKg == null) const Footnote('Isi berat badan di Pengaturan untuk estimasi kalori.'),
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

  @override
  void initState() {
    super.initState();
    final t = context.read<TrackerController>();
    _title = TextEditingController(text: defaultTitle(t.sport.label, t.startedAt ?? DateTime.now()));
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final tracker = context.read<TrackerController>();
    final activities = context.read<ActivitiesController>();
    final shell = context.read<ShellController>();
    final weight = context.read<SettingsController>().value.weightKg;
    try {
      final id = await tracker.save(title: _title.text, notes: _notes.text, weightKg: weight);
      if (id == null) return;
      await activities.load();
      if (!mounted) return;
      showMessage(context, 'Aktivitas disimpan.');
      await shell.open<void>(AppTab.history, ActivityDetailPage(activityId: id));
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
          const SizedBox(height: 18),
          const Text('Judul aktivitas', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          TextField(
            controller: _title,
            maxLength: 80,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(counterText: ''),
          ),
          const SizedBox(height: 14),
          const Text('Catatan (opsional)', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          TextField(
            controller: _notes,
            maxLines: 3,
            maxLength: 500,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Bagaimana aktivitasmu?'),
          ),
          const SizedBox(height: 10),
          PrimaryButton(label: 'Simpan aktivitas', loading: t.busy, onPressed: hasRoute ? _save : null),
          const SizedBox(height: 10),
          SecondaryButton(label: 'Buang aktivitas', danger: true, onPressed: t.busy ? null : _discard),
        ],
      ),
    );
  }
}
