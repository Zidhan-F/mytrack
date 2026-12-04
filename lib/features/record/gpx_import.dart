import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/activities_controller.dart';
import '../../app/library_controllers.dart';
import '../../app/settings_controller.dart';
import '../../core/file_transfer.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/io/gpx_codec.dart';
import '../../domain/models/sport.dart';
import '../../domain/services/geo.dart';
import '../../widgets/common.dart';
import '../../widgets/route_map.dart';
import '../history/activity_detail_page.dart';

enum GpxTarget { activity, route }

/// Picks a GPX file and saves it as an activity (timed tracks) or a route.
/// [prefer] preselects the target when both are possible.
Future<void> importGpxFlow(BuildContext context, {GpxTarget prefer = GpxTarget.activity}) async {
  final activities = context.read<ActivitiesController>();
  final routes = context.read<RoutesController>();
  final weight = context.read<SettingsController>().value.weightKg;
  final String? text;
  try {
    text = await FileTransfer.pickGpx();
  } catch (e) {
    if (context.mounted) showMessage(context, 'Gagal membaca file: $e');
    return;
  }
  if (text == null || !context.mounted) return;

  final GpxTrack track;
  try {
    track = GpxCodec.decode(text);
  } on FormatException catch (e) {
    showMessage(context, 'File GPX tidak dapat dibaca: ${e.message}');
    return;
  }
  if (track.points.length < 2) {
    showMessage(context, 'File GPX tidak berisi rute.');
    return;
  }

  final choice = await showModalBottomSheet<(GpxTarget, String, Sport)>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _GpxImportSheet(track: track, prefer: prefer),
  );
  if (choice == null || !context.mounted) return;
  final (target, name, sport) = choice;
  try {
    if (target == GpxTarget.route) {
      await routes.addFromGpx(track, name: name, sport: sport);
      if (context.mounted) showMessage(context, 'Rute "$name" disimpan di Peta.');
      return;
    }
    final id = await activities.importGpx(track, sport: sport, title: name, weightKg: weight);
    if (!context.mounted) return;
    if (id == null) {
      showMessage(context, 'Aktivitas ini sudah ada di riwayat.');
      return;
    }
    showMessage(context, 'Aktivitas diimpor.');
    await openPage<void>(context, ActivityDetailPage(activityId: id));
  } catch (e) {
    if (context.mounted) showMessage(context, 'Impor gagal: $e');
  }
}

class _GpxImportSheet extends StatefulWidget {
  const _GpxImportSheet({required this.track, required this.prefer});
  final GpxTrack track;
  final GpxTarget prefer;

  @override
  State<_GpxImportSheet> createState() => _GpxImportSheetState();
}

class _GpxImportSheetState extends State<_GpxImportSheet> {
  late final GpxTrack t = widget.track;
  late GpxTarget _target = t.hasTime ? widget.prefer : GpxTarget.route;
  late Sport _sport = t.sport ?? Sport.run;
  late final _name = TextEditingController(
    text: t.name?.trim().isNotEmpty ?? false
        ? t.name!.trim()
        : t.hasTime
        ? defaultTitle(_sport.label, t.points.first.timestamp)
        : 'Rute impor',
  );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final unit = context.watch<SettingsController>().value.unit;
    final distance = totalDistance(t.points);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Impor GPX', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
              [
                '${formatDistance(distance, unit)} ${unit.symbol}',
                '${t.points.length} titik',
                if (t.hasTime) formatDate(t.points.first.timestamp) else 'tanpa waktu',
              ].join(' · '),
              style: TextStyle(color: context.palette.muted, fontSize: 13),
            ),
            const SizedBox(height: 12),
            RoutePreview(points: t.points, revision: 0, caption: false).sized(height: 140),
            const SizedBox(height: 14),
            PillChips<GpxTarget>(
              options: GpxTarget.values,
              selected: _target,
              label: (g) => g == GpxTarget.activity ? 'Sebagai aktivitas' : 'Sebagai rute',
              onSelected: (g) {
                if (g == GpxTarget.activity && !t.hasTime) {
                  showMessage(context, 'File tanpa waktu hanya dapat disimpan sebagai rute.');
                  return;
                }
                setState(() => _target = g);
              },
            ),
            const SizedBox(height: 12),
            PillChips<Sport>(
              options: Sport.values,
              selected: _sport,
              label: (s) => s.label,
              onSelected: (s) => setState(() => _sport = s),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              maxLength: 80,
              decoration: InputDecoration(
                labelText: _target == GpxTarget.route ? 'Nama rute' : 'Judul',
                counterText: '',
              ),
            ),
            const SizedBox(height: 16),
            PrimaryButton(
              label: 'Simpan',
              onPressed: () {
                final name = _name.text.trim();
                Navigator.pop(context, (_target, name.isEmpty ? _sport.label : name, _sport));
              },
            ),
          ],
        ),
      ),
    );
  }
}

extension on Widget {
  Widget sized({required double height}) => ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: SizedBox(height: height, width: double.infinity, child: this),
  );
}
