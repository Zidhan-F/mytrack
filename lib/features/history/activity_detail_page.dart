import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/activities_controller.dart';
import '../../app/settings_controller.dart';
import '../../core/file_transfer.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/io/gpx_codec.dart';
import '../../domain/models/activity.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/services/metrics.dart';
import '../../widgets/common.dart';
import '../../widgets/route_map.dart';

/// 07 · Detail aktivitas.
class ActivityDetailPage extends StatefulWidget {
  const ActivityDetailPage({super.key, required this.activityId});

  final int activityId;

  @override
  State<ActivityDetailPage> createState() => _ActivityDetailPageState();
}

enum _Menu { edit, gpx, delete }

class _ActivityDetailPageState extends State<ActivityDetailPage> {
  late Future<Activity?> _future = _load();

  Future<Activity?> _load() => context.read<ActivitiesController>().detail(widget.activityId);

  void _reload() => setState(() => _future = _load());

  Future<void> _exportGpx(Activity a) async {
    try {
      await FileTransfer.shareText(
        fileName: 'mytrack-${DateFormat('yyyyMMdd-HHmm').format(a.startedAt)}-${FileTransfer.slug(a.title)}.gpx',
        content: GpxCodec.encode(a),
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
      message: '"${a.title}" beserta rutenya akan dihapus permanen.',
      confirm: 'Hapus',
      destructive: true,
    );
    if (!ok) return;
    try {
      await controller.delete(a.id!);
      if (!mounted) return;
      showMessage(context, 'Aktivitas dihapus.');
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) showMessage(context, 'Gagal menghapus: $e');
    }
  }

  Future<void> _edit(Activity a) async {
    final controller = context.read<ActivitiesController>();
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _EditDialog(title: a.title, notes: a.notes),
    );
    if (result == null) return;
    await controller.updateDetails(a.id!, title: result.$1.isEmpty ? a.sport.label : result.$1, notes: result.$2);
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>().value;
    return FutureBuilder<Activity?>(
      future: _future,
      builder: (context, snapshot) {
        final a = snapshot.data;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Detail aktivitas'),
            actions: [
              if (a != null)
                PopupMenuButton<_Menu>(
                  tooltip: 'Opsi',
                  icon: const Icon(Icons.more_vert_rounded),
                  color: AppColors.surfaceHigh,
                  onSelected: (m) => switch (m) {
                    _Menu.edit => _edit(a),
                    _Menu.gpx => _exportGpx(a),
                    _Menu.delete => _delete(a),
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: _Menu.edit, child: Text('Ubah judul & catatan')),
                    PopupMenuItem(value: _Menu.gpx, child: Text('Ekspor GPX')),
                    PopupMenuItem(value: _Menu.delete, child: Text('Hapus aktivitas')),
                  ],
                ),
            ],
          ),
          body: switch (snapshot.connectionState) {
            ConnectionState.done when snapshot.hasError => Center(child: Text('Gagal memuat: ${snapshot.error}')),
            ConnectionState.done when a == null => const Center(child: Text('Aktivitas tidak ditemukan.')),
            ConnectionState.done => _DetailBody(
              activity: a!,
              settings: settings,
              onExport: () => _exportGpx(a),
              onDelete: () => _delete(a),
            ),
            _ => const Center(child: CircularProgressIndicator()),
          },
        );
      },
    );
  }
}

class _DetailBody extends StatelessWidget {
  const _DetailBody({required this.activity, required this.settings, required this.onExport, required this.onDelete});

  final Activity activity;
  final AppSettings settings;
  final VoidCallback onExport;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final a = activity;
    final unit = settings.unit;
    final splits = computeSplits(a.points, unitMeters: unit.meters);
    final timeFormat = DateFormat.Hm(appLocale);
    return ListView(
      padding: pagePadding,
      children: [
        Eyebrow('${formatDate(a.startedAt)} · ${a.sport.label}'),
        const SizedBox(height: 6),
        Text(a.title, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(
          a.endedAt == null
              ? 'Mulai ${timeFormat.format(a.startedAt)}'
              : '${timeFormat.format(a.startedAt)} – ${timeFormat.format(a.endedAt!)}',
          style: const TextStyle(color: AppColors.muted, fontSize: 13),
        ),
        const SizedBox(height: 14),
        RouteMap(points: a.points, revision: a.id ?? 0, style: settings.mapStyle, height: 240),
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
              MetricTile(label: 'Durasi aktif', value: formatDuration(a.activeSeconds), valueSize: 28),
              MetricTile(
                label: 'Pace rata-rata',
                value: formatPace(a.distanceMeters, a.activeSeconds, unit),
                unit: unit.paceSymbol,
              ),
              MetricTile(
                label: 'Kecepatan rata-rata',
                value: formatSpeed(a.distanceMeters, a.activeSeconds, unit),
                unit: unit.speedSymbol,
              ),
              MetricTile(label: 'Elevasi (est.)', value: formatOptional(a.elevationGainMeters), unit: 'm'),
              MetricTile(label: 'Kalori (est.)', value: formatOptional(a.caloriesKcal), unit: 'kcal'),
            ],
          ),
        ),
        if (splits.isNotEmpty) ...[
          SectionTitle('Split per ${unit.symbol}'),
          SectionCard(child: _SplitList(splits: splits)),
        ],
        if (a.notes.isNotEmpty) ...[
          const SectionTitle('Catatan'),
          SectionCard(child: Text(a.notes, style: const TextStyle(height: 1.45))),
        ],
        const SizedBox(height: 20),
        SecondaryButton(label: 'Ekspor GPX', icon: Icons.ios_share_rounded, onPressed: onExport),
        const SizedBox(height: 10),
        SecondaryButton(label: 'Hapus aktivitas', danger: true, onPressed: onDelete),
        const Footnote('Elevasi dan kalori adalah estimasi dari GPS dan berat badan, bukan pengukuran medis.'),
      ],
    );
  }
}

class _SplitList extends StatelessWidget {
  const _SplitList({required this.splits});
  final List<SplitTime> splits;

  @override
  Widget build(BuildContext context) {
    final fastest = splits.map((s) => s.paceSeconds).reduce((a, b) => a < b ? a : b);
    return Column(
      children: [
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
                const SizedBox(width: 12),
                SizedBox(
                  width: 64,
                  child: Text(
                    s.isPartial ? '${formatPaceValue(s.paceSeconds)}*' : formatPaceValue(s.paceSeconds),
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
            child: Footnote('* Split terakhir ${(splits.last.distanceMeters).round()} m, pace dinormalisasi.'),
          ),
      ],
    );
  }
}

class _EditDialog extends StatefulWidget {
  const _EditDialog({required this.title, required this.notes});
  final String title;
  final String notes;

  @override
  State<_EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends State<_EditDialog> {
  late final _title = TextEditingController(text: widget.title);
  late final _notes = TextEditingController(text: widget.notes);

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Ubah aktivitas'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _title,
          maxLength: 80,
          decoration: const InputDecoration(labelText: 'Judul', counterText: ''),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _notes,
          maxLength: 500,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Catatan'),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        style: TextButton.styleFrom(foregroundColor: AppColors.muted),
        child: const Text('Batal'),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context, (_title.text.trim(), _notes.text.trim())),
        child: const Text('Simpan'),
      ),
    ],
  );
}
