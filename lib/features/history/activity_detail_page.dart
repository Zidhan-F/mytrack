import 'dart:io';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/activities_controller.dart';
import '../../app/library_controllers.dart';
import '../../app/settings_controller.dart';
import '../../core/file_transfer.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/io/gpx_codec.dart';
import '../../data/repositories/activity_repository.dart';
import '../../domain/models/activity.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/segment.dart';
import '../../domain/models/sport.dart';
import '../../domain/models/track_point.dart';
import '../../domain/services/analysis.dart';
import '../../domain/services/best_efforts.dart';
import '../../domain/services/metrics.dart';
import '../../widgets/activity_fields.dart';
import '../../widgets/activity_tile.dart';
import '../../widgets/charts.dart';
import '../../widgets/common.dart';
import '../../widgets/route_map.dart';
import '../maps/create_segment_page.dart';
import '../maps/segment_detail_page.dart';
import '../onboarding/tutorial_catalog.dart';
import '../onboarding/tutorial_widgets.dart';
import 'activity_share_page.dart';

/// Everything loaded for the detail screen.
class _Detail {
  const _Detail(this.activity, this.photos, this.efforts, this.segmentRanks);
  final Activity activity;
  final List<ActivityPhoto> photos;
  final List<SegmentEffort> efforts;

  /// Podium (1–3) of each segment effort at the time it was set.
  final Map<int, int> segmentRanks;
}

enum _Menu { share, edit, photo, segment, route, gpx, delete }

/// Detail aktivitas: route, stats, charts, splits, best efforts, segments,
/// photos and similar activities.
class ActivityDetailPage extends StatefulWidget {
  const ActivityDetailPage({super.key, required this.activityId});

  final int activityId;

  @override
  State<ActivityDetailPage> createState() => _ActivityDetailPageState();
}

class _ActivityDetailPageState extends State<ActivityDetailPage> {
  late Future<_Detail?> _future = _load();

  Future<_Detail?> _load() async {
    final activities = context.read<ActivitiesController>();
    final segments = context.read<SegmentsController>();
    final a = await activities.detail(widget.activityId);
    if (a == null) return null;
    final (photos, efforts) = await (activities.photos(a.id!), segments.effortsInActivity(a.id!)).wait;
    final ranks = <int, int>{};
    for (final segmentId in {for (final e in efforts) e.segmentId}) {
      ranks.addAll(segmentPodiums(await segments.effortsFor(segmentId)));
    }
    return _Detail(a, photos, efforts, ranks);
  }

  void _reload() {
    final next = _load();
    setState(() {
      _future = next;
    });
  }

  Future<void> _exportGpx(Activity a) async {
    final privacy = context.read<SettingsController>().value.privacyMeters;
    try {
      await FileTransfer.shareText(
        fileName: 'mytrack-${DateFormat('yyyyMMdd-HHmm').format(a.startedAt)}-${FileTransfer.slug(a.title)}.gpx',
        content: GpxCodec.encode(a, privacyMeters: privacy.toDouble()),
        mimeType: 'application/gpx+xml',
        subject: a.title,
      );
    } catch (e) {
      if (mounted) showMessage(context, 'Ekspor GPX gagal: $e');
    }
  }

  Future<void> _delete(Activity a) async {
    final controller = context.read<ActivitiesController>();
    final ok = await confirmAction(
      context,
      title: 'Hapus aktivitas?',
      message: '"${a.title}" beserta rute dan fotonya akan dihapus permanen.',
      confirm: 'Hapus',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final navigator = Navigator.of(context);
    try {
      await controller.delete(a.id!);
      if (!mounted) return;
      showMessage(context, 'Aktivitas dihapus.');
      navigator.pop();
    } catch (e) {
      if (mounted) showMessage(context, 'Gagal menghapus: $e');
    }
  }

  Future<void> _addPhoto(Activity a) async {
    final camera = await askPhotoSource(context);
    if (camera == null || !mounted) return;
    try {
      final added = await context.read<ActivitiesController>().addPhotos(a.id!, camera: camera);
      if (added > 0) _reload();
    } catch (e) {
      if (mounted) showMessage(context, 'Foto tidak dapat ditambahkan: $e');
    }
  }

  Future<void> _removePhoto(ActivityPhoto p) async {
    final ok = await confirmAction(
      context,
      title: 'Hapus foto?',
      message: 'Foto dihapus dari aktivitas ini.',
      confirm: 'Hapus',
    );
    if (!ok || !mounted) return;
    await context.read<ActivitiesController>().removePhoto(p);
    _reload();
  }

  Future<void> _saveRoute(Activity a) async {
    final routes = context.read<RoutesController>();
    final name = await promptText(context, title: 'Simpan sebagai rute', initial: a.title, label: 'Nama rute');
    if (name == null) return;
    try {
      await routes.addFromActivity(a, name);
      if (mounted) showMessage(context, 'Rute disimpan. Ikuti rute ini dari tab Rekam atau Peta.');
    } catch (e) {
      if (mounted) showMessage(context, 'Gagal menyimpan rute: $e');
    }
  }

  Future<void> _share(_Detail d) async {
    final count = d.activity.id == null ? 0 : context.read<ActivitiesController>().achievementCount(d.activity.id!);
    await openPage<void>(context, ActivitySharePage(activity: d.activity, photos: d.photos, achievementsCount: count));
    if (mounted) _reload();
  }

  Future<void> _menu(_Menu m, _Detail d) async {
    final a = d.activity;
    switch (m) {
      case _Menu.share:
        await _share(d);
      case _Menu.edit:
        final changed = await openPage<bool>(context, ActivityEditPage(activity: a));
        if (changed ?? false) _reload();
      case _Menu.photo:
        await _addPhoto(a);
      case _Menu.segment:
        await openPage<void>(context, CreateSegmentPage(activity: a));
        _reload();
      case _Menu.route:
        await _saveRoute(a);
      case _Menu.gpx:
        await _exportGpx(a);
      case _Menu.delete:
        await _delete(a);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>().value;
    return FutureBuilder<_Detail?>(
      future: _future,
      builder: (context, snapshot) {
        final d = snapshot.data;
        final a = d?.activity;
        final hasRoute = a != null && a.points.length > 1;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Aktivitas'),
            actions: [
              const TutorialHelpButton(topic: TutorialTopic.activityDetail),
              if (d != null && a != null) ...[
                IconButton(tooltip: 'Bagikan', icon: const Icon(Icons.share_rounded), onPressed: () => _share(d)),
                PopupMenuButton<_Menu>(
                  tooltip: 'Opsi',
                  icon: const Icon(Icons.more_vert_rounded),
                  onSelected: (m) => _menu(m, d),
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: _Menu.share, child: Text('Bagikan track & pace')),
                    const PopupMenuItem(value: _Menu.edit, child: Text('Ubah aktivitas')),
                    const PopupMenuItem(value: _Menu.photo, child: Text('Tambah foto')),
                    if (hasRoute) ...const [
                      PopupMenuItem(value: _Menu.segment, child: Text('Buat segmen')),
                      PopupMenuItem(value: _Menu.route, child: Text('Simpan sebagai rute')),
                      PopupMenuItem(value: _Menu.gpx, child: Text('Ekspor GPX')),
                    ],
                    const PopupMenuItem(value: _Menu.delete, child: Text('Hapus aktivitas')),
                  ],
                ),
              ],
            ],
          ),
          body: switch (snapshot.connectionState) {
            ConnectionState.done when snapshot.hasError => Center(child: Text('Gagal memuat: ${snapshot.error}')),
            ConnectionState.done when d == null => const Center(child: Text('Aktivitas tidak ditemukan.')),
            ConnectionState.done => _DetailBody(
              detail: d!,
              settings: settings,
              onShare: () => _share(d),
              onAddPhoto: () => _addPhoto(d.activity),
              onRemovePhoto: _removePhoto,
              onSaveRoute: hasRoute ? () => _saveRoute(d.activity) : null,
              onExportGpx: hasRoute ? () => _exportGpx(d.activity) : null,
            ),
            _ => const Center(child: CircularProgressIndicator()),
          },
        );
      },
    );
  }
}

class _DetailBody extends StatelessWidget {
  const _DetailBody({
    required this.detail,
    required this.settings,
    required this.onShare,
    required this.onAddPhoto,
    required this.onRemovePhoto,
    this.onSaveRoute,
    this.onExportGpx,
  });

  final _Detail detail;
  final AppSettings settings;
  final VoidCallback onShare;
  final VoidCallback onAddPhoto;
  final ValueChanged<ActivityPhoto> onRemovePhoto;
  final VoidCallback? onSaveRoute;
  final VoidCallback? onExportGpx;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final a = detail.activity;
    final unit = settings.unit;
    final controller = context.watch<ActivitiesController>();
    final gear = context.watch<GearController>().byId(a.gearId);
    final achievements = controller.achievementsOf(a.id!);
    final effort = controller.relativeEffortOf(a);
    final splits = computeSplits(a.points, unitMeters: unit.meters);
    final thresholdSpeedMps = a.sport.prefersSpeed
        ? null
        : (settings.thresholdPaceSecPerKm != null
              ? 1000.0 / settings.thresholdPaceSecPerKm!
              : estimateThresholdSpeedMps(controller.activities, sport: a.sport));
    final zones = computePaceZones(a.points, thresholdSpeedMps: thresholdSpeedMps);
    final timeFormat = DateFormat.Hm(appLocale);
    final hasRoute = a.points.length > 1;
    final speedSamples = hasRoute ? speedProfile(a.points) : const <ChartSample>[];
    final gapSamples = hasRoute && !a.sport.prefersSpeed ? gapProfile(a.points) : const <ChartSample>[];
    final paceMaxCap = 1800.0 * (unit.meters / 1000.0);
    final gapSeconds = hasRoute && !a.sport.prefersSpeed
        ? gradeAdjustedPaceSeconds(a.points, unitMeters: unit.meters)
        : null;
    final maxPaceSeconds = !a.sport.prefersSpeed && a.maxSpeedMps != null && a.maxSpeedMps! > 0
        ? unit.meters / a.maxSpeedMps!
        : null;
    final elevationSamples = hasRoute ? elevationProfile(a.points) : const <ChartSample>[];
    final segmentPodiums = [
      for (final e in detail.efforts)
        if (detail.segmentRanks[e.id] != null) (e, detail.segmentRanks[e.id]!),
    ];

    return ListView(
      padding: pagePadding,
      children: [
        const FeatureTutorialBanner(topic: TutorialTopic.activityDetail, compact: true),
        Row(
          children: [
            InitialsAvatar(settings.profileName, size: 42),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(settings.profileName, style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(
                    '${formatDate(a.startedAt)} · ${a.endedAt == null ? timeFormat.format(a.startedAt) : '${timeFormat.format(a.startedAt)}–${timeFormat.format(a.endedAt!)}'}',
                    style: TextStyle(color: p.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            Icon(sportIcon(a.sport), color: p.accent),
          ],
        ),
        const SizedBox(height: 14),
        Text(a.title, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, height: 1.15)),
        if (a.notes.isNotEmpty) ...[const SizedBox(height: 8), Text(a.notes, style: const TextStyle(height: 1.45))],
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            StatusPill(label: a.sport.label.toUpperCase()),
            if (a.workoutType != WorkoutType.none)
              StatusPill(label: a.workoutType.label.toUpperCase(), color: p.warning),
            if (a.mood != null)
              StatusPill(label: a.mood!.label.toUpperCase(), color: p.accent, icon: Icons.mood_rounded),
            if (a.weather != null)
              StatusPill(label: a.weather!.label.toUpperCase(), color: p.gps, icon: Icons.wb_sunny_outlined),
            if (a.manual) StatusPill(label: 'MANUAL', color: p.muted),
            if (gear != null)
              StatusPill(label: gear.name.toUpperCase(), color: p.gps, icon: Icons.ice_skating_outlined),
          ],
        ),
        const SizedBox(height: 14),
        if (hasRoute)
          _DetailMapCard(points: a.points, revision: a.id ?? 0, style: settings.mapStyle)
        else
          SectionCard(
            child: Row(
              children: [
                const IconBox(Icons.edit_note_rounded),
                const SizedBox(width: 14),
                Expanded(
                  child: Text('Aktivitas manual tanpa rute GPS.', style: TextStyle(color: p.muted)),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _QuickActionPill(icon: Icons.share_rounded, label: 'Bagikan kartu', highlight: true, onTap: onShare),
              const SizedBox(width: 8),
              _QuickActionPill(icon: Icons.add_a_photo_outlined, label: 'Tambah foto', onTap: onAddPhoto),
              if (onSaveRoute != null) ...[
                const SizedBox(width: 8),
                _QuickActionPill(icon: Icons.route_rounded, label: 'Simpan rute', onTap: onSaveRoute!),
              ],
              if (onExportGpx != null) ...[
                const SizedBox(width: 8),
                _QuickActionPill(icon: Icons.ios_share_rounded, label: 'Ekspor GPX', onTap: onExportGpx!),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        PhotoStrip(
          paths: [for (final photo in detail.photos) photo.path],
          onAdd: onAddPhoto,
          onRemove: (i) => onRemovePhoto(detail.photos[i]),
          onOpen: (i) => _openPhoto(context, detail.photos[i].path),
        ),
        const SizedBox(height: 14),
        SectionCard(
          child: MetricGrid(
            spacing: 18,
            tiles: [
              MetricTile(
                label: 'Jarak',
                value: formatDistance(a.distanceMeters, unit),
                unit: unit.symbol,
                valueSize: 28,
              ),
              MetricTile(label: 'Waktu bergerak', value: formatDuration(a.activeSeconds), valueSize: 28),
              a.sport.prefersSpeed
                  ? MetricTile(
                      label: 'Kecepatan rata-rata',
                      value: formatSpeed(a.distanceMeters, a.activeSeconds, unit),
                      unit: unit.speedSymbol,
                    )
                  : MetricTile(
                      label: 'Pace rata-rata',
                      value: formatPace(a.distanceMeters, a.activeSeconds, unit),
                      unit: unit.paceSymbol,
                    ),
              if (!a.sport.prefersSpeed)
                MetricTile(
                  label: 'GAP',
                  value: formatPaceValue(gapSeconds, maxSeconds: paceMaxCap),
                  unit: unit.paceSymbol,
                ),
              MetricTile(label: 'Elevasi naik', value: formatOptional(a.elevationGainMeters), unit: 'm'),
              MetricTile(label: 'Waktu total', value: formatDuration(a.elapsedSeconds)),
              a.sport.prefersSpeed
                  ? MetricTile(
                      label: 'Kecepatan maks',
                      value: a.maxSpeedMps == null
                          ? placeholder
                          : (a.maxSpeedMps! * 3600 / unit.meters).toStringAsFixed(1),
                      unit: unit.speedSymbol,
                    )
                  : MetricTile(
                      label: 'Pace terbaik',
                      value: formatPaceValue(maxPaceSeconds, maxSeconds: paceMaxCap),
                      unit: unit.paceSymbol,
                    ),
              MetricTile(label: 'Kalori (est.)', value: formatOptional(a.caloriesKcal), unit: 'kcal'),
              MetricTile(label: 'Usaha relatif', value: '${effort.score}${effort.estimated ? '*' : ''}'),
            ],
          ),
        ),
        if (a.perceivedExertion != null)
          Footnote('Tingkat usaha: ${a.perceivedExertion}/10 (${exertionLabel(a.perceivedExertion!)})')
        else if (effort.estimated)
          const Footnote('* Usaha relatif diperkirakan karena tingkat usaha (RPE) belum diisi.'),
        if (achievements.isNotEmpty || segmentPodiums.isNotEmpty) ...[
          SectionTitle('Pencapaian (${achievements.length + segmentPodiums.length})'),
          SectionCard(
            child: Column(
              children: [
                for (final x in achievements)
                  _AchievementRow(
                    rank: x.rank,
                    title: x.isRecord
                        ? 'Rekor pribadi ${x.distance.label}'
                        : 'Waktu ke-${x.rank} tercepat ${x.distance.label}',
                    value: formatDuration(x.seconds),
                  ),
                for (final (e, rank) in segmentPodiums)
                  _AchievementRow(
                    rank: rank,
                    title: rank == 1 ? 'Rekor pribadi segmen ${e.segmentName}' : 'Waktu ke-$rank di ${e.segmentName}',
                    value: formatDuration(e.elapsedSeconds),
                  ),
              ],
            ),
          ),
        ],
        if (speedSamples.length > 1) ...[
          SectionTitle(a.sport.prefersSpeed ? 'Kecepatan' : (gapSamples.length > 1 ? 'Pace & GAP' : 'Pace')),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LineChart(
                  series: [
                    ChartSeries(speedSamples, label: a.sport.prefersSpeed ? null : 'Pace', fill: true),
                    if (gapSamples.length > 1) ChartSeries(gapSamples, color: p.gps, label: 'GAP (elevasi)'),
                  ],
                  invertY: false,
                  zeroBased: a.sport.prefersSpeed,
                  yLabel: (v) => a.sport.prefersSpeed
                      ? '${(v * 3600 / unit.meters).toStringAsFixed(0)} ${unit.speedSymbol}'
                      : formatPaceValue(v <= 0 ? null : unit.meters / v, maxSeconds: paceMaxCap),
                  xLabel: (x) => '${formatDistance(x, unit, decimals: 1)} ${unit.symbol}',
                  semanticLabel: 'Grafik ${a.sport.prefersSpeed ? 'kecepatan' : 'pace dan GAP'} sepanjang rute',
                ),
                if (gapSamples.length > 1) ...[
                  const SizedBox(height: 10),
                  ChartLegend(
                    series: [
                      ChartSeries(speedSamples, label: 'Pace'),
                      ChartSeries(gapSamples, color: p.gps, label: 'GAP (elevasi)'),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
        if (elevationSamples.length > 1) ...[
          const SectionTitle('Elevasi'),
          SectionCard(
            child: LineChart(
              series: [ChartSeries(elevationSamples, color: p.gps, fill: true)],
              yLabel: (v) => '${v.round()} m',
              xLabel: (x) => '${formatDistance(x, unit, decimals: 1)} ${unit.symbol}',
              semanticLabel: 'Grafik elevasi sepanjang rute',
            ),
          ),
        ],
        if (splits.isNotEmpty) ...[
          SectionTitle('Split per ${unit.symbol}'),
          SectionCard(
            child: _SplitList(splits: splits, sport: a.sport, unit: unit),
          ),
        ],
        if (zones.isNotEmpty) ...[
          SectionTitle(a.sport.prefersSpeed ? 'Distribusi kecepatan' : 'Distribusi pace'),
          SectionCard(
            child: _PaceZonesCard(
              zones: zones,
              sport: a.sport,
              unit: unit,
              palette: p,
              thresholdSpeedMps: thresholdSpeedMps,
            ),
          ),
        ],
        if (a.bestEfforts.isNotEmpty) ...[
          const SectionTitle('Upaya terbaik'),
          SectionCard(
            child: Column(
              children: [
                for (final e in (a.bestEfforts.entries.toList()..sort((x, y) => x.key.compareTo(y.key))))
                  if (effortDistance(a.sport, e.key) case final d?)
                    _EffortRow(
                      label: d.label,
                      seconds: e.value,
                      pace: a.sport.prefersSpeed
                          ? '${formatSpeed(e.key.toDouble(), e.value, unit)} ${unit.speedSymbol}'
                          : '${formatPace(e.key.toDouble(), e.value, unit)} ${unit.paceSymbol}',
                      rank: achievements.where((x) => x.distance.meters == e.key).firstOrNull?.rank,
                    ),
              ],
            ),
          ),
        ],
        if (detail.efforts.isNotEmpty) ...[
          SectionTitle('Segmen (${detail.efforts.length})'),
          SectionCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                for (final e in detail.efforts)
                  ListTile(
                    dense: true,
                    leading: detail.segmentRanks[e.id] == null
                        ? Icon(Icons.timeline_rounded, color: p.muted)
                        : Medal(detail.segmentRanks[e.id]!, size: 26),
                    title: Text(e.segmentName, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text('${formatDistance(e.segmentDistanceMeters, unit)} ${unit.symbol}'),
                    trailing: Text(
                      formatDuration(e.elapsedSeconds),
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                    ),
                    onTap: () => openPage<void>(context, SegmentDetailPage(segmentId: e.segmentId)),
                  ),
              ],
            ),
          ),
        ],
        if (hasRoute) _SimilarActivities(activity: a, unit: unit),
        const Footnote(
          'Elevasi, kalori, dan usaha relatif adalah estimasi dari GPS, berat badan, dan tingkat usaha, '
          'bukan pengukuran medis.',
        ),
      ],
    );
  }

  static Future<void> _openPhoto(BuildContext context, String path) => showDialog<void>(
    context: context,
    useRootNavigator: true,
    builder: (c) => Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              child: Image.file(
                File(path),
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Center(
                  child: Text('Foto tidak ditemukan.', style: TextStyle(color: Colors.white)),
                ),
              ),
            ),
          ),
          SafeArea(
            child: IconButton(
              tooltip: 'Tutup',
              icon: const Icon(Icons.close_rounded, color: Colors.white),
              onPressed: () => Navigator.pop(c),
            ),
          ),
        ],
      ),
    ),
  );
}

class _AchievementRow extends StatelessWidget {
  const _AchievementRow({required this.rank, required this.title, required this.value});
  final int rank;
  final String title;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Medal(rank),
        const SizedBox(width: 12),
        Expanded(child: Text(title, style: const TextStyle(fontSize: 14))),
        Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()]),
        ),
      ],
    ),
  );
}

class _EffortRow extends StatelessWidget {
  const _EffortRow({required this.label, required this.seconds, required this.pace, this.rank});
  final String label;
  final int seconds;
  final String pace;
  final int? rank;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        SizedBox(width: 30, child: rank == null ? null : Medal(rank!, size: 20)),
        Expanded(child: Text(label)),
        Text(pace, style: TextStyle(color: context.palette.muted, fontSize: 12)),
        const SizedBox(width: 14),
        SizedBox(
          width: 70,
          child: Text(
            formatDuration(seconds),
            textAlign: TextAlign.right,
            style: const TextStyle(fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()]),
          ),
        ),
      ],
    ),
  );
}

class _SplitList extends StatelessWidget {
  const _SplitList({required this.splits, required this.sport, required this.unit});
  final List<SplitTime> splits;
  final Sport sport;
  final DistanceUnit unit;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fullSplits = splits.where((s) => !s.isPartial).toList();
    final fastest = (fullSplits.isEmpty ? splits : fullSplits)
        .map((s) => s.paceSeconds)
        .reduce((a, b) => a < b ? a : b);
    final showGap = !sport.prefersSpeed && splits.any((s) => s.gapSeconds != null);
    final paceMaxCap = 1800.0 * (unit.meters / 1000.0);
    final header = TextStyle(color: p.muted, fontSize: 11, fontWeight: FontWeight.w600);
    return Column(
      children: [
        Row(
          children: [
            SizedBox(width: 28, child: Text(unit.symbol, style: header)),
            Expanded(child: Text(sport.prefersSpeed ? 'Kecepatan' : 'Pace', style: header)),
            SizedBox(
              width: 48,
              child: Text('Elev', textAlign: TextAlign.right, style: header),
            ),
            if (showGap)
              SizedBox(
                width: 52,
                child: Text('GAP', textAlign: TextAlign.right, style: header),
              ),
            SizedBox(
              width: 62,
              child: Text(sport.prefersSpeed ? unit.speedSymbol : 'Pace', textAlign: TextAlign.right, style: header),
            ),
          ],
        ),
        const SizedBox(height: 6),
        for (final s in splits)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                SizedBox(
                  width: 28,
                  child: Text(
                    '${s.index}',
                    style: TextStyle(
                      color: !s.isPartial && (s.paceSeconds - fastest).abs() < 0.01 ? p.accent : p.muted,
                      fontSize: 13,
                      fontWeight: !s.isPartial && (s.paceSeconds - fastest).abs() < 0.01
                          ? FontWeight.w800
                          : FontWeight.w500,
                    ),
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, c) {
                      final isFastest = !s.isPartial && (s.paceSeconds - fastest).abs() < 0.01;
                      return Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          height: 10,
                          width: c.maxWidth * (fastest / s.paceSeconds).clamp(0.18, 1.0),
                          decoration: BoxDecoration(
                            color: s.isPartial
                                ? p.chartAccent.withValues(alpha: 0.45)
                                : (isFastest
                                      ? (p.isDark ? p.brandLime : p.accent)
                                      : p.chartAccent.withValues(alpha: 0.78)),
                            borderRadius: BorderRadius.circular(5),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                SizedBox(
                  width: 48,
                  child: Text(
                    s.elevationDelta == null ? '' : '${s.elevationDelta! >= 0 ? '+' : ''}${s.elevationDelta!.round()}',
                    textAlign: TextAlign.right,
                    style: TextStyle(color: p.muted, fontSize: 12),
                  ),
                ),
                if (showGap)
                  SizedBox(
                    width: 52,
                    child: Text(
                      s.gapSeconds == null ? placeholder : formatPaceValue(s.gapSeconds, maxSeconds: paceMaxCap),
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        color: p.gps,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                SizedBox(
                  width: 62,
                  child: Text(
                    sport.prefersSpeed
                        ? (3600 / s.paceSeconds).toStringAsFixed(1)
                        : (s.isPartial
                              ? '${formatPaceValue(s.paceSeconds, maxSeconds: paceMaxCap)}*'
                              : formatPaceValue(s.paceSeconds, maxSeconds: paceMaxCap)),
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      color: !s.isPartial && (s.paceSeconds - fastest).abs() < 0.01 ? p.accent : p.text,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (splits.last.isPartial)
          Align(
            alignment: Alignment.centerLeft,
            child: Footnote(
              '* Split terakhir ${(splits.last.distanceMeters).round()} m, dinormalisasi per ${unit.symbol}.',
            ),
          ),
      ],
    );
  }
}

class _QuickActionPill extends StatelessWidget {
  const _QuickActionPill({required this.icon, required this.label, required this.onTap, this.highlight = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: highlight ? p.limeTint : p.surface,
      shape: StadiumBorder(side: BorderSide(color: highlight ? p.accent : p.border)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: highlight ? p.accent : p.text),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: highlight ? p.accent : p.text),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PaceZonesCard extends StatelessWidget {
  const _PaceZonesCard({
    required this.zones,
    required this.sport,
    required this.unit,
    required this.palette,
    this.thresholdSpeedMps,
  });

  final List<PaceZoneBucket> zones;
  final Sport sport;
  final DistanceUnit unit;
  final AppPalette palette;
  final double? thresholdSpeedMps;

  String _rangeLabel(PaceZoneBucket z, double paceMaxCap) {
    final min = z.minSpeedMps;
    final max = z.maxSpeedMps;
    if (sport.prefersSpeed) {
      String fmtSpeed(double mps) => (mps * 3600 / unit.meters).toStringAsFixed(1);
      if (min == null && max != null) return '< ${fmtSpeed(max)} ${unit.speedSymbol}';
      if (min != null && max == null) return '>= ${fmtSpeed(min)} ${unit.speedSymbol}';
      if (min != null && max != null) return '${fmtSpeed(min)}–${fmtSpeed(max)}';
      return '';
    }
    String fmtPace(double mps) => formatPaceValue(unit.meters / mps, maxSeconds: paceMaxCap);
    if (min == null && max != null) return '> ${fmtPace(max)}';
    if (min != null && max == null) return '<= ${fmtPace(min)}';
    if (min != null && max != null) return '${fmtPace(max)}–${fmtPace(min)}';
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final peak = zones.map((z) => z.fraction).reduce((a, b) => a > b ? a : b);
    final zoneSpan = zones.length > 1 ? zones.length - 1 : 1;
    final paceMaxCap = 1800.0 * (unit.meters / 1000.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final z in zones)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                SizedBox(
                  width: 112,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Z${z.zone} ${z.label}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      if (_rangeLabel(z, paceMaxCap) case final range when range.isNotEmpty)
                        Text(range, style: TextStyle(color: p.muted, fontSize: 10.5)),
                    ],
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, c) => Stack(
                      children: [
                        Container(
                          height: 10,
                          width: c.maxWidth,
                          decoration: BoxDecoration(color: p.surfaceHigh, borderRadius: BorderRadius.circular(5)),
                        ),
                        if (z.seconds > 0)
                          Container(
                            height: 10,
                            width: c.maxWidth * (peak <= 0 ? 0 : (z.fraction / peak).clamp(0.08, 1.0)),
                            decoration: BoxDecoration(
                              color: p.isDark
                                  ? paceColorForRatio((z.zone - 1) / zoneSpan)
                                  : Color.lerp(p.error, p.accent, (z.zone - 1) / zoneSpan),
                              borderRadius: BorderRadius.circular(5),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 38,
                  child: Text(
                    '${(z.fraction * 100).round()}%',
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                SizedBox(
                  width: 48,
                  child: Text(
                    formatDuration(z.seconds),
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      color: p.muted,
                      fontSize: 11.5,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
        Footnote(
          thresholdSpeedMps != null && !sport.prefersSpeed
              ? 'Zona pace 6-tingkat terkalibrasi ke pace ambang ${formatPaceValue(unit.meters / thresholdSpeedMps!, maxSeconds: paceMaxCap)} ${unit.paceSymbol} (ubah di Pengaturan).'
              : 'Berdasarkan kecepatan bergerak GPS terhadap ambang ${sport.prefersSpeed ? 'kecepatan' : 'pace'} (${unit.symbol}).',
        ),
      ],
    );
  }
}

class _SimilarActivities extends StatefulWidget {
  const _SimilarActivities({required this.activity, required this.unit});
  final Activity activity;
  final DistanceUnit unit;

  @override
  State<_SimilarActivities> createState() => _SimilarActivitiesState();
}

class _SimilarActivitiesState extends State<_SimilarActivities> {
  late final Future<List<Activity>> _future = context.read<ActivitiesController>().similarTo(widget.activity);

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Activity>>(
    future: _future,
    builder: (context, snapshot) {
      final list = snapshot.data ?? const <Activity>[];
      if (list.isEmpty) return const SizedBox.shrink();
      final a = widget.activity;
      final all = [a, ...list]..sort((x, y) => x.activeSeconds.compareTo(y.activeSeconds));
      final rank = all.indexWhere((x) => x.id == a.id) + 1;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle('Aktivitas serupa (${list.length})'),
          SectionCard(
            color: context.palette.limeTint,
            child: Text(
              rank == 1
                  ? 'Tercepat dari ${all.length} kali kamu menempuh rute ini.'
                  : 'Peringkat $rank dari ${all.length} di rute ini · terbaik ${formatDuration(all.first.activeSeconds)}.',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 10),
          for (final x in list.take(5))
            ActivityTile(
              activity: x,
              unit: widget.unit,
              onTap: () => openPage<void>(context, ActivityDetailPage(activityId: x.id!)),
            ),
        ],
      );
    },
  );
}

/// Ubah aktivitas: title, notes, sport, workout type, effort and gear.
class ActivityEditPage extends StatefulWidget {
  const ActivityEditPage({super.key, required this.activity});
  final Activity activity;

  @override
  State<ActivityEditPage> createState() => _ActivityEditPageState();
}

class _ActivityEditPageState extends State<ActivityEditPage> {
  late final a = widget.activity;
  late final _title = TextEditingController(text: a.title);
  late final _notes = TextEditingController(text: a.notes);
  late Sport _sport = a.sport;
  late WorkoutType _type = a.workoutType;
  late int? _rpe = a.perceivedExertion;
  late ActivityMood? _mood = a.mood;
  late ActivityWeather? _weather = a.weather;
  late int? _gearId = a.gearId;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final controller = context.read<ActivitiesController>();
    final navigator = Navigator.of(context);
    setState(() => _saving = true);
    try {
      await controller.updateDetails(
        a.copyWith(
          title: _title.text.trim().isEmpty ? _sport.label : _title.text.trim(),
          notes: _notes.text.trim(),
          sport: _sport,
          workoutType: _type,
          perceivedExertion: _rpe,
          clearExertion: _rpe == null,
          mood: _mood,
          clearMood: _mood == null,
          weather: _weather,
          clearWeather: _weather == null,
          gearId: _gearId,
          clearGear: _gearId == null,
        ),
      );
      navigator.pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showMessage(context, 'Gagal menyimpan: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Ubah aktivitas')),
    body: ListView(
      padding: pagePadding,
      children: [
        const FieldLabel('Judul'),
        TextField(
          controller: _title,
          maxLength: 80,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(counterText: ''),
        ),
        const FieldLabel('Catatan'),
        TextField(controller: _notes, maxLines: 3, maxLength: 500, textCapitalization: TextCapitalization.sentences),
        const FieldLabel('Olahraga'),
        PillChips<Sport>(
          options: Sport.values,
          selected: _sport,
          label: (s) => s.label,
          onSelected: (s) => setState(() => _sport = s),
        ),
        const FieldLabel('Jenis latihan'),
        WorkoutTypeChips(value: _type, onChanged: (t) => setState(() => _type = t)),
        const FieldLabel('Tingkat usaha'),
        ExertionField(value: _rpe, onChanged: (v) => setState(() => _rpe = v)),
        const FieldLabel('Perasaan (opsional)'),
        MoodChips(value: _mood, onChanged: (v) => setState(() => _mood = v)),
        const FieldLabel('Cuaca (opsional)'),
        WeatherChips(value: _weather, onChanged: (v) => setState(() => _weather = v)),
        const FieldLabel('Perlengkapan'),
        GearDropdown(sport: _sport, value: _gearId, onChanged: (id) => setState(() => _gearId = id)),
        const SizedBox(height: 20),
        PrimaryButton(label: 'Simpan', loading: _saving, onPressed: _save),
        if (_sport != a.sport)
          const Footnote('Mengganti olahraga menghitung ulang upaya terbaik dan segmen aktivitas ini.'),
      ],
    ),
  );
}

class _DetailMapCard extends StatefulWidget {
  const _DetailMapCard({required this.points, required this.revision, required this.style});
  final List<TrackPoint> points;
  final int revision;
  final MapStyle style;

  @override
  State<_DetailMapCard> createState() => _DetailMapCardState();
}

class _DetailMapCardState extends State<_DetailMapCard> {
  bool _colorByPace = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RouteMap(
          points: widget.points,
          revision: widget.revision,
          style: widget.style,
          height: 240,
          colorByPace: _colorByPace,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            FilterChip(
              label: const Text('Warna pace'),
              selected: _colorByPace,
              onSelected: (v) => setState(() => _colorByPace = v),
              selectedColor: p.limeTint,
              checkmarkColor: p.accent,
              labelStyle: TextStyle(
                color: _colorByPace ? p.accent : p.muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (_colorByPace)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Lambat', style: TextStyle(color: p.muted, fontSize: 11)),
                  const SizedBox(width: 6),
                  Container(
                    width: 56,
                    height: 6,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      border: p.isDark ? null : Border.all(color: p.border, width: 0.5),
                      gradient: LinearGradient(
                        colors: [paceColorForRatio(0), paceColorForRatio(0.5), paceColorForRatio(1)],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Cepat',
                    style: TextStyle(color: p.accent, fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}
