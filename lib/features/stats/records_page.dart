import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/activities_controller.dart';
import '../../app/settings_controller.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/models/sport.dart';
import '../../domain/services/stats.dart';
import '../../widgets/common.dart';
import '../history/activity_detail_page.dart';

/// 10 · Rekor pribadi.
class RecordsPage extends StatefulWidget {
  const RecordsPage({super.key});

  @override
  State<RecordsPage> createState() => _RecordsPageState();
}

class _RecordsPageState extends State<RecordsPage> {
  Sport _sport = Sport.run;

  void _open(RecordEntry<num>? entry) {
    final id = entry?.activity.id;
    if (id == null) return;
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ActivityDetailPage(activityId: id)));
  }

  @override
  Widget build(BuildContext context) {
    final all = context.watch<ActivitiesController>().activities;
    final unit = context.watch<SettingsController>().value.unit;
    final r = recordsFor(all, _sport);

    String time(RecordEntry<int>? e) => e == null ? placeholder : formatDuration(e.value);
    String? date(RecordEntry<num>? e) => e == null ? null : formatDate(e.activity.startedAt);

    return Scaffold(
      appBar: AppBar(title: const Text('Rekor pribadi')),
      body: ListView(
        padding: pagePadding,
        children: [
          PillChips<Sport>(
            options: Sport.values,
            selected: _sport,
            label: (s) => s.label,
            onSelected: (s) => setState(() => _sport = s),
          ),
          const SizedBox(height: 14),
          SectionCard(
            onTap: r.longestDistance == null ? null : () => _open(r.longestDistance),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Eyebrow('${_sport.label} · jarak terjauh'),
                      const SizedBox(height: 8),
                      BigMetric(
                        r.longestDistance == null ? placeholder : formatDistance(r.longestDistance!.value, unit),
                        unit: unit.symbol,
                        size: 40,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        date(r.longestDistance) ?? 'Belum ada data',
                        style: const TextStyle(color: AppColors.muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.emoji_events_outlined, color: AppColors.lime, size: 30),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SettingsGroup(
            children: [
              _RecordRow(
                title: '1 km tercepat',
                subtitle: date(r.fastest1k),
                value: time(r.fastest1k),
                onTap: () => _open(r.fastest1k),
              ),
              _RecordRow(
                title: '5 km tercepat',
                subtitle: date(r.fastest5k),
                value: time(r.fastest5k),
                onTap: () => _open(r.fastest5k),
              ),
              _RecordRow(
                title: '10 km tercepat',
                subtitle: date(r.fastest10k),
                value: time(r.fastest10k),
                onTap: () => _open(r.fastest10k),
              ),
              _RecordRow(
                title: 'Aktivitas terlama',
                subtitle: date(r.longestDuration),
                value: r.longestDuration == null ? placeholder : formatDurationShort(r.longestDuration!.value),
                onTap: () => _open(r.longestDuration),
              ),
            ],
          ),
          const Footnote(
            'Rekor dihitung dari aktivitas tersimpan. Waktu 1/5/10 km tercepat diambil dari bagian terbaik di dalam '
            'satu aktivitas berdasarkan waktu aktif (tanpa jeda).',
          ),
        ],
      ),
    );
  }
}

class _RecordRow extends StatelessWidget {
  const _RecordRow({required this.title, required this.value, required this.onTap, this.subtitle});
  final String title;
  final String? subtitle;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SettingsTile(
    title: title,
    subtitle: subtitle ?? 'Belum ada data',
    onTap: subtitle == null ? null : onTap,
    trailing: Text(
      value,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()]),
    ),
  );
}
