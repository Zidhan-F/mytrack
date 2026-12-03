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

/// Everything loaded for the detail screen.
class _Detail {
  const _Detail(this.activity, this.photos, this.efforts, this.segmentRanks);
  final Activity activity;
  final List<ActivityPhoto> photos;
  final List<SegmentEffort> efforts;

  /// Podium (1–3) of each segment effort at the time it was set.
  final Map<int, int> segmentRanks;
}

enum _Menu { edit, photo, segment, route, gpx, delete }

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

  Future<void> _menu(_Menu m, Activity a) async {
    switch (m) {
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
              if (a != null)
                PopupMenuButton<_Menu>(
                  tooltip: 'Opsi',
                  icon: const Icon(Icons.more_vert_rounded),
                  color: AppColors.surfaceHigh,
                  onSelected: (m) => _menu(m, a),
                  itemBuilder: (_) => [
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
          ),
          body: switch (snapshot.connectionState) {
            ConnectionState.done when snapshot.hasError => Center(child: Text('Gagal memuat: ${snapshot.error}')),
            ConnectionState.done when d == null => const Center(child: Text('Aktivitas tidak ditemukan.')),
            ConnectionState.done => _DetailBody(
              detail: d!,
              settings: settings,
              onAddPhoto: () => _addPhoto(d.activity),
              onRemovePhoto: _removePhoto,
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
    required this.onAddPhoto,
    required this.onRemovePhoto,
  });

  final _Detail detail;
  final AppSettings settings;
  final VoidCallback onAddPhoto;
  final ValueChanged<ActivityPhoto> onRemovePhoto;

  @override
  Widget build(BuildContext context) {
    final a = detail.activity;
    final unit = settings.unit;
    final controller = context.watch<ActivitiesController>();
    final gear = context.watch<GearController>().byId(a.gearId);
    final achievements = controller.achievementsOf(a.id!);
    final effort = controller.relativeEffortOf(a);
    final splits = computeSplits(a.points, unitMeters: unit.meters);
    final timeFormat = DateFormat.Hm(appLocale);
    final hasRoute = a.points.length > 1;
    final speedSamples = hasRoute ? speedProfile(a.points) : const <ChartSample>[];
    final elevationSamples = hasRoute ? elevationProfile(a.points) : const <ChartSample>[];
    final segmentPodiums = [
      for (final e in detail.efforts)
        if (detail.segmentRanks[e.id] != null) (e, detail.segmentRanks[e.id]!),
    ];

    return ListView(
      padding: pagePadding,
      children: [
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
                    style: const TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            Icon(sportIcon(a.sport), color: AppColors.lime),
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
              StatusPill(label: a.workoutType.label.toUpperCase(), color: AppColors.warning),
            if (a.manual) const StatusPill(label: 'MANUAL', color: AppColors.muted),
            if (gear != null)
              StatusPill(label: gear.name.toUpperCase(), color: AppColors.gps, icon: Icons.ice_skating_outlined),
          ],
        ),
        const SizedBox(height: 14),
        if (hasRoute)
          RouteMap(points: a.points, revision: a.id ?? 0, style: settings.mapStyle, height: 240)
        else
          const SectionCard(
            child: Row(
              children: [
                IconBox(Icons.edit_note_rounded),
                SizedBox(width: 14),
                Expanded(
                  child: Text('Aktivitas manual tanpa rute GPS.', style: TextStyle(color: AppColors.muted)),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        PhotoStrip(
          paths: [for (final p in detail.photos) p.path],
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
              MetricTile(label: 'Elevasi naik', value: formatOptional(a.elevationGainMeters), unit: 'm'),
              MetricTile(label: 'Waktu total', value: formatDuration(a.elapsedSeconds)),
              MetricTile(
                label: 'Kecepatan maks',
                value: a.maxSpeedMps == null ? placeholder : (a.maxSpeedMps! * 3600 / unit.meters).toStringAsFixed(1),
                unit: unit.speedSymbol,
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
          SectionTitle(a.sport.prefersSpeed ? 'Kecepatan' : 'Pace'),
          SectionCard(
            child: LineChart(
              series: [ChartSeries(speedSamples, fill: true)],
              invertY: false,
              zeroBased: a.sport.prefersSpeed,
              yLabel: (v) => a.sport.prefersSpeed
                  ? '${(v * 3600 / unit.meters).toStringAsFixed(0)} ${unit.speedSymbol}'
                  : formatPaceValue(v <= 0 ? null : unit.meters / v),
              xLabel: (x) => '${formatDistance(x, unit, decimals: 1)} ${unit.symbol}',
              semanticLabel: 'Grafik ${a.sport.prefersSpeed ? 'kecepatan' : 'pace'} sepanjang rute',
            ),
          ),
        ],
        if (elevationSamples.length > 1) ...[
          const SectionTitle('Elevasi'),
          SectionCard(
            child: LineChart(
              series: [ChartSeries(elevationSamples, color: AppColors.gps, fill: true)],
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
                        ? const Icon(Icons.timeline_rounded, color: AppColors.muted)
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
                errorBuilder: (_, _, _) => const Center(child: Text('Foto tidak ditemukan.')),
              ),
            ),
          ),
          SafeArea(
            child: IconButton(
              tooltip: 'Tutup',
              icon: const Icon(Icons.close_rounded),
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
        Text(pace, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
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
    final fastest = splits.map((s) => s.paceSeconds).reduce((a, b) => a < b ? a : b);
    const header = TextStyle(color: AppColors.muted, fontSize: 11);
    return Column(
      children: [
        Row(
          children: [
            SizedBox(width: 28, child: Text(unit.symbol, style: header)),
            Expanded(child: Text(sport.prefersSpeed ? 'Kecepatan' : 'Pace', style: header)),
            const SizedBox(
              width: 56,
              child: Text('Elev', textAlign: TextAlign.right, style: header),
            ),
            const SizedBox(width: 64),
          ],
        ),
        const SizedBox(height: 4),
        for (final s in splits)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                SizedBox(
                  width: 28,
                  child: Text('${s.index}', style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, c) => Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        height: 8,
                        width: c.maxWidth * (fastest / s.paceSeconds).clamp(0.15, 1.0),
                        decoration: BoxDecoration(
                          color: s.isPartial ? AppColors.lime.withValues(alpha: 0.45) : AppColors.lime,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: 56,
                  child: Text(
                    s.elevationDelta == null ? '' : '${s.elevationDelta! >= 0 ? '+' : ''}${s.elevationDelta!.round()}',
                    textAlign: TextAlign.right,
                    style: const TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ),
                SizedBox(
                  width: 64,
                  child: Text(
                    sport.prefersSpeed
                        ? (3600 / s.paceSeconds).toStringAsFixed(1) // units per hour
                        : (s.isPartial ? '${formatPaceValue(s.paceSeconds)}*' : formatPaceValue(s.paceSeconds)),
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()]),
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
            color: AppColors.limeTint,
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
