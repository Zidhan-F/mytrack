import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/library_controllers.dart';
import '../../app/settings_controller.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/gear.dart';
import '../../domain/models/sport.dart';
import '../../widgets/activity_fields.dart';
import '../../widgets/common.dart';

/// Perlengkapan: shoes and bikes with their distance and a replacement alert.
class GearPage extends StatelessWidget {
  const GearPage({super.key});

  @override
  Widget build(BuildContext context) {
    final usage = context.watch<GearController>().usage;
    final unit = context.watch<SettingsController>().value.unit;
    final active = usage.where((u) => !u.gear.retired).toList();
    final retired = usage.where((u) => u.gear.retired).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Perlengkapan')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openPage<void>(context, const GearEditorPage()),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Tambah'),
      ),
      body: ListView(
        padding: pagePadding.copyWith(bottom: 96),
        children: [
          if (usage.isEmpty)
            const EmptyState(
              icon: Icons.ice_skating_outlined,
              message:
                  'Catat sepatu dan sepeda untuk melihat jarak tempuhnya dan kapan perlu diganti. '
                  'Perlengkapan default dipilih otomatis saat menyimpan aktivitas.',
            ),
          for (final u in active) _GearCard(usage: u, unit: unit),
          if (retired.isNotEmpty) ...[
            const SectionTitle('Sudah tidak dipakai'),
            for (final u in retired) _GearCard(usage: u, unit: unit),
          ],
        ],
      ),
    );
  }
}

class _GearCard extends StatelessWidget {
  const _GearCard({required this.usage, required this.unit});
  final GearUsage usage;
  final DistanceUnit unit;

  @override
  Widget build(BuildContext context) {
    final g = usage.gear;
    final wear = usage.wear;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SectionCard(
        onTap: () => openPage<void>(context, GearEditorPage(gear: g)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconBox(g.kind == GearKind.bike ? Icons.directions_bike_rounded : Icons.ice_skating_outlined),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(g.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      if (g.subtitle.isNotEmpty)
                        Text(g.subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                    ],
                  ),
                ),
                if (g.defaultFor.isNotEmpty) const StatusPill(label: 'DEFAULT'),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: StatColumn(
                    label: 'Jarak total',
                    value: '${formatDistance(usage.totalMeters, unit, decimals: 0)} ${unit.symbol}',
                  ),
                ),
                Expanded(
                  child: StatColumn(label: 'Aktivitas', value: '${usage.activities}'),
                ),
                Expanded(
                  child: StatColumn(
                    label: 'Terakhir',
                    value: usage.lastUsed == null ? placeholder : formatDayMonth(usage.lastUsed!),
                  ),
                ),
              ],
            ),
            if (wear != null) ...[
              const SizedBox(height: 12),
              ProgressBar(wear, color: usage.needsReplacement ? AppColors.error : AppColors.lime),
              const SizedBox(height: 6),
              Text(
                usage.needsReplacement
                    ? 'Sudah melewati batas ${formatDistance(g.alertMeters!, unit, decimals: 0)} ${unit.symbol}: saatnya ganti.'
                    : 'Pengingat ganti di ${formatDistance(g.alertMeters!, unit, decimals: 0)} ${unit.symbol}',
                style: TextStyle(color: usage.needsReplacement ? AppColors.error : AppColors.muted, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class GearEditorPage extends StatefulWidget {
  const GearEditorPage({super.key, this.gear});
  final Gear? gear;

  @override
  State<GearEditorPage> createState() => _GearEditorPageState();
}

class _GearEditorPageState extends State<GearEditorPage> {
  late final Gear? g = widget.gear;
  late GearKind _kind = g?.kind ?? GearKind.shoes;
  late final _name = TextEditingController(text: g?.name ?? '');
  late final _brand = TextEditingController(text: g?.brand ?? '');
  late final _model = TextEditingController(text: g?.model ?? '');
  late final DistanceUnit _unit = context.read<SettingsController>().value.unit;
  late final _initial = TextEditingController(text: g == null ? '' : _fmt(g!.initialMeters));
  late final _alert = TextEditingController(text: g?.alertMeters == null ? '' : _fmt(g!.alertMeters!));
  late Set<Sport> _defaults = {...?g?.defaultFor};
  late bool _retired = g?.retired ?? false;
  String? _error;

  String _fmt(double meters) => formatDistance(meters, _unit, decimals: 0);

  @override
  void dispose() {
    for (final c in [_name, _brand, _model, _initial, _alert]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final initial = _initial.text.trim().isEmpty ? 0.0 : parseDecimal(_initial.text);
    final alert = _alert.text.trim().isEmpty ? null : parseDecimal(_alert.text);
    if (name.isEmpty) return setState(() => _error = 'Nama wajib diisi.');
    if (initial == null || initial < 0 || initial > 100000) return setState(() => _error = 'Jarak awal tidak valid.');
    if (alert != null && (alert <= 0 || alert > 100000)) return setState(() => _error = 'Batas pengingat tidak valid.');
    final controller = context.read<GearController>();
    final navigator = Navigator.of(context);
    final gear = Gear(
      id: g?.id,
      kind: _kind,
      name: name,
      brand: _brand.text.trim(),
      model: _model.text.trim(),
      initialMeters: initial * _unit.meters,
      alertMeters: alert == null ? null : alert * _unit.meters,
      retired: _retired,
      defaultFor: _retired ? const {} : _defaults.intersection(_kind.sports),
      createdAt: g?.createdAt ?? DateTime.now(),
    );
    await controller.save(gear);
    navigator.pop();
  }

  Future<void> _delete() async {
    final controller = context.read<GearController>();
    final navigator = Navigator.of(context);
    final ok = await confirmAction(
      context,
      title: 'Hapus perlengkapan?',
      message: '"${g!.name}" akan dihapus. Aktivitas tetap ada, hanya tautan perlengkapannya yang dilepas.',
      confirm: 'Hapus',
      destructive: true,
    );
    if (!ok) return;
    await controller.delete(g!.id!);
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(g == null ? 'Perlengkapan baru' : 'Ubah perlengkapan'),
      actions: [
        if (g != null) IconButton(tooltip: 'Hapus', icon: const Icon(Icons.delete_outline_rounded), onPressed: _delete),
      ],
    ),
    body: ListView(
      padding: pagePadding,
      children: [
        PillChips<GearKind>(
          options: GearKind.values,
          selected: _kind,
          label: (k) => k.label,
          onSelected: g == null ? (k) => setState(() => _kind = k) : null,
        ),
        const FieldLabel('Nama'),
        TextField(
          controller: _name,
          maxLength: 40,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            hintText: _kind == GearKind.bike ? 'Sepeda balap' : 'Sepatu harian',
            counterText: '',
          ),
        ),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _brand,
                maxLength: 30,
                decoration: const InputDecoration(labelText: 'Merek', counterText: ''),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _model,
                maxLength: 30,
                decoration: const InputDecoration(labelText: 'Model', counterText: ''),
              ),
            ),
          ],
        ),
        const FieldLabel('Jarak'),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _initial,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: 'Jarak awal', suffixText: _unit.symbol),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _alert,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: 'Ingatkan ganti di', suffixText: _unit.symbol),
              ),
            ),
          ],
        ),
        const Footnote('Sepatu lari umumnya diganti setelah 500–800 km.'),
        const FieldLabel('Default untuk'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in _kind.sports)
              FilterChip(
                label: Text(s.label),
                selected: _defaults.contains(s),
                onSelected: _retired
                    ? null
                    : (on) => setState(() => _defaults = on ? {..._defaults, s} : (_defaults..remove(s))),
              ),
          ],
        ),
        const SizedBox(height: 10),
        SettingsGroup(
          children: [
            SettingsTile(
              title: 'Sudah tidak dipakai',
              subtitle: 'Disembunyikan dari pilihan saat menyimpan aktivitas',
              trailing: Switch(value: _retired, onChanged: (v) => setState(() => _retired = v)),
              onTap: () => setState(() => _retired = !_retired),
            ),
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!, style: const TextStyle(color: AppColors.error)),
        ],
        const SizedBox(height: 18),
        PrimaryButton(label: 'Simpan', onPressed: _save),
      ],
    ),
  );
}
