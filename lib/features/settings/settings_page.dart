import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../../app/activities_controller.dart';
import '../../app/settings_controller.dart';
import '../../core/format.dart';
import '../../core/maps_config.dart';
import '../../core/theme.dart';
import '../../domain/models/app_settings.dart';
import '../../widgets/common.dart';
import '../../widgets/route_map.dart';
import '../onboarding/tutorial_hub_page.dart';
import '../record/map_style_sheet.dart';
import '../you/goals_page.dart';
import 'privacy_page.dart';

/// 11 · Pengaturan.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final Future<PackageInfo> _info = PackageInfo.fromPlatform();

  Future<void> _pickUnit(SettingsController settings) async {
    final unit = await showModalBottomSheet<DistanceUnit>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final u in DistanceUnit.values)
              ListTile(
                title: Text('${u.label} (${u.symbol})'),
                subtitle: Text('Pace per ${u.symbol}, kecepatan ${u.speedSymbol}'),
                trailing: u == settings.value.unit ? const Icon(Icons.check_rounded) : null,
                onTap: () => Navigator.pop(c, u),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (unit != null) await settings.setUnit(unit);
  }

  Future<void> _pickTheme(SettingsController settings) async {
    final mode = await showModalBottomSheet<AppThemeMode>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final m in AppThemeMode.values)
              ListTile(
                leading: Icon(switch (m) {
                  AppThemeMode.light => Icons.light_mode_rounded,
                  AppThemeMode.dark => Icons.dark_mode_rounded,
                  AppThemeMode.system => Icons.brightness_auto_rounded,
                }),
                title: Text(m.label),
                subtitle: Text(m.subtitle),
                trailing: m == settings.value.themeMode ? const Icon(Icons.check_rounded) : null,
                onTap: () => Navigator.pop(c, m),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (mode != null) await settings.setThemeMode(mode);
  }

  Future<void> _pickPrivacy(SettingsController settings) async {
    final meters = await showModalBottomSheet<int>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final m in AppSettings.privacyChoices)
              ListTile(
                title: Text(m == 0 ? 'Mati' : '$m m dari awal dan akhir'),
                trailing: m == settings.value.privacyMeters ? const Icon(Icons.check_rounded) : null,
                onTap: () => Navigator.pop(c, m),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (meters != null) await settings.setPrivacyMeters(meters);
  }

  Future<void> _editWeight(SettingsController settings) async {
    final activities = context.read<ActivitiesController>();
    final result = await showDialog<_WeightResult>(
      context: context,
      builder: (_) => _WeightDialog(initial: settings.value.weightKg),
    );
    if (result == null) return;
    await settings.setWeight(result.kg);
    await activities.recomputeCalories(result.kg);
    if (mounted) {
      showMessage(context, result.kg == null ? 'Berat badan dihapus.' : 'Estimasi kalori diperbarui.');
    }
  }

  Future<void> _pickThresholdPace(SettingsController settings) async {
    const presets = [240, 270, 300, 330, 360, 390, 420];
    final current = settings.value.thresholdPaceSecPerKm;
    final choice = await showModalBottomSheet<int?>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: const Text('Otomatis (dari riwayat)'),
                subtitle: const Text('Hitung ambang lari terbaik untuk zona pace Z1–Z6'),
                trailing: current == null ? const Icon(Icons.check_rounded) : null,
                onTap: () => Navigator.pop(c, 0),
              ),
              for (final sec in presets)
                ListTile(
                  title: Text('${formatPaceValue(sec.toDouble())} /km'),
                  trailing: current == sec ? const Icon(Icons.check_rounded) : null,
                  onTap: () => Navigator.pop(c, sec),
                ),
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Atur manual (menit:detik /km)'),
                onTap: () => Navigator.pop(c, -1),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
    if (choice == null) return;
    if (choice == 0) {
      await settings.setThresholdPace(null);
      if (mounted) showMessage(context, 'Pace ambang disetel ke otomatis.');
      return;
    }
    if (choice > 0) {
      await settings.setThresholdPace(choice);
      if (mounted) showMessage(context, 'Pace ambang diatur ke ${formatPaceValue(choice.toDouble())} /km.');
      return;
    }
    if (!mounted) return;
    final custom = await showDialog<int?>(
      context: context,
      builder: (_) => _ThresholdPaceDialog(initialSecPerKm: current),
    );
    if (custom == null) return;
    await settings.setThresholdPace(custom);
    if (mounted) showMessage(context, 'Pace ambang diatur ke ${formatPaceValue(custom.toDouble())} /km.');
  }

  void _about(PackageInfo? info) {
    showAboutDialog(
      context: context,
      useRootNavigator: true,
      applicationName: 'MY TRACK',
      applicationVersion: info == null ? null : 'v${info.version} (${info.buildNumber})',
      applicationIcon: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.asset('assets/images/app_icon.png', width: 56, height: 56),
      ),
      applicationLegalese: 'Own Your Journey.\nAplikasi pribadi, tanpa akun dan tanpa server.',
      children: const [SizedBox(height: 12), Text('Font Inter dilisensikan di bawah SIL Open Font License 1.1.')],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final controller = context.watch<SettingsController>();
    final s = controller.value;
    final backend = context.watch<MapsAvailability?>()?.backend ?? MapBackend.preview;
    final mapSubtitle = switch (backend) {
      MapBackend.google => 'Google Maps',
      MapBackend.openStreetMap => 'Esri Maps · gratis tanpa API key',
      MapBackend.preview => 'Pratinjau rute',
    };
    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan'), centerTitle: false),
      body: FutureBuilder<PackageInfo>(
        future: _info,
        builder: (context, snapshot) {
          final info = snapshot.data;
          return ListView(
            padding: pagePadding,
            children: [
              SectionCard(
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.asset('assets/images/app_icon.png', width: 60, height: 60),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('MY TRACK', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                          const SizedBox(height: 2),
                          Text('Personal fitness tracker', style: TextStyle(color: p.muted, fontSize: 13)),
                          const SizedBox(height: 2),
                          Text(
                            'Mode lokal · v${info?.version ?? '1.0.0'}',
                            style: TextStyle(color: p.muted, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SectionTitle('Preferensi'),
              SettingsGroup(
                children: [
                  SettingsTile(
                    title: 'Satuan jarak',
                    subtitle: '${s.unit.label} & menit${s.unit.paceSymbol}',
                    trailing: TrailingText(s.unit.symbol),
                    onTap: () => _pickUnit(controller),
                  ),
                  SettingsTile(
                    title: 'Tema',
                    subtitle: s.themeMode.subtitle,
                    trailing: TrailingText(s.themeMode.label),
                    onTap: () => _pickTheme(controller),
                  ),
                  SettingsTile(
                    title: 'Jenis peta',
                    subtitle: mapSubtitle,
                    trailing: TrailingText(s.mapStyle.label),
                    onTap: () => showMapStyleSheet(context),
                  ),
                  SettingsTile(
                    title: 'Berat badan (opsional)',
                    subtitle: 'Untuk estimasi kalori',
                    trailing: TrailingText(
                      s.weightKg == null ? 'Belum diisi' : '${formatOptional(s.weightKg, decimals: 1)} kg',
                    ),
                    onTap: () => _editWeight(controller),
                  ),
                  SettingsTile(
                    title: 'Pace ambang (Lari)',
                    subtitle: 'Kalibrasi zona pace Z1–Z6 ala Strava',
                    trailing: TrailingText(
                      s.thresholdPaceSecPerKm == null
                          ? 'Otomatis'
                          : '${formatPaceValue(s.thresholdPaceSecPerKm!.toDouble())} /km',
                    ),
                    onTap: () => _pickThresholdPace(controller),
                  ),
                  SettingsTile(
                    title: 'Jeda otomatis',
                    subtitle: 'Hentikan waktu saat kamu berhenti bergerak',
                    trailing: Switch(value: s.autoPause, onChanged: controller.setAutoPause),
                    onTap: () => controller.setAutoPause(!s.autoPause),
                  ),
                  SettingsTile(
                    title: 'Hitung mundur 3 detik',
                    subtitle: 'Beri waktu 3-2-1 sebelum rekaman mulai berjalan',
                    trailing: Switch(value: s.countdownEnabled, onChanged: controller.setCountdownEnabled),
                    onTap: () => controller.setCountdownEnabled(!s.countdownEnabled),
                  ),
                  SettingsTile(
                    title: 'Petunjuk suara',
                    subtitle: 'Bacakan jarak, waktu, dan pace tiap ${s.unit.label.toLowerCase()}',
                    trailing: Switch(value: s.audioCues, onChanged: controller.setAudioCues),
                    onTap: () => controller.setAudioCues(!s.audioCues),
                  ),
                  SettingsTile(
                    title: 'Target',
                    subtitle: 'Mingguan, bulanan, tahunan',
                    trailing: Icon(Icons.chevron_right_rounded, color: p.muted),
                    onTap: () => openPage<void>(context, const GoalsPage()),
                  ),
                ],
              ),
              const SectionTitle('Profil'),
              SettingsGroup(
                children: [
                  SettingsTile(
                    title: 'Nama profil',
                    subtitle: 'Tampil di beranda dan profil',
                    trailing: TrailingText(s.profileName),
                    onTap: () async {
                      final name = await promptText(
                        context,
                        title: 'Nama profil',
                        initial: s.displayName,
                        maxLength: 40,
                      );
                      if (name != null) await controller.setDisplayName(name);
                    },
                  ),
                  SettingsTile(
                    title: 'Sembunyikan awal & akhir rute',
                    subtitle: 'Saat ekspor GPX, agar lokasi rumah tidak terlihat',
                    trailing: TrailingText(s.privacyMeters == 0 ? 'Mati' : '${s.privacyMeters} m'),
                    onTap: () => _pickPrivacy(controller),
                  ),
                ],
              ),
              const SectionTitle('Data & privasi'),
              SettingsGroup(
                children: [
                  SettingsTile(
                    title: 'Privasi & data',
                    subtitle: 'Penyimpanan, izin, ekspor & hapus data',
                    trailing: Icon(Icons.chevron_right_rounded, color: p.muted),
                    onTap: () =>
                        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PrivacyPage())),
                  ),
                  SettingsTile(
                    title: 'Panduan & tutorial',
                    subtitle: 'Tur awal dan cara pakai tiap fitur',
                    trailing: Icon(Icons.chevron_right_rounded, color: p.muted),
                    onTap: () => openPage<void>(context, const TutorialHubPage()),
                  ),
                  SettingsTile(
                    title: 'Tentang aplikasi',
                    subtitle: 'Versi, lisensi',
                    trailing: TrailingText(info?.version ?? '1.0.0'),
                    onTap: () => _about(info),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _WeightResult {
  const _WeightResult(this.kg);
  final double? kg;
}

class _WeightDialog extends StatefulWidget {
  const _WeightDialog({required this.initial});
  final double? initial;

  @override
  State<_WeightDialog> createState() => _WeightDialogState();
}

class _WeightDialogState extends State<_WeightDialog> {
  late final _controller = TextEditingController(
    text: widget.initial == null ? '' : formatOptional(widget.initial, decimals: 1),
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final v = parseDecimal(_controller.text);
    if (v == null || !AppSettings.isValidWeight(v)) {
      setState(
        () => _error = 'Masukkan berat ${AppSettings.minWeightKg.round()}–${AppSettings.maxWeightKg.round()} kg',
      );
      return;
    }
    Navigator.pop(context, _WeightResult(v));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AlertDialog(
      title: const Text('Berat badan'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Hanya dipakai untuk estimasi kalori dan disimpan di perangkat.',
            style: TextStyle(color: p.muted, fontSize: 13),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(suffixText: 'kg', errorText: _error),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        if (widget.initial != null)
          TextButton(
            onPressed: () => Navigator.pop(context, const _WeightResult(null)),
            style: TextButton.styleFrom(foregroundColor: p.error),
            child: const Text('Hapus'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(foregroundColor: p.muted),
          child: const Text('Batal'),
        ),
        TextButton(onPressed: _submit, child: const Text('Simpan')),
      ],
    );
  }
}

class _ThresholdPaceDialog extends StatefulWidget {
  const _ThresholdPaceDialog({required this.initialSecPerKm});
  final int? initialSecPerKm;

  @override
  State<_ThresholdPaceDialog> createState() => _ThresholdPaceDialogState();
}

class _ThresholdPaceDialogState extends State<_ThresholdPaceDialog> {
  late final _controller = TextEditingController(text: formatPaceValue((widget.initialSecPerKm ?? 300).toDouble()));
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  int? _parseMmSs(String raw) {
    final text = raw.trim();
    final parts = text.split(':');
    if (parts.length == 2) {
      final min = int.tryParse(parts[0]);
      final sec = int.tryParse(parts[1]);
      if (min == null || sec == null || sec < 0 || sec >= 60) return null;
      return min * 60 + sec;
    }
    return null;
  }

  void _submit() {
    final sec = _parseMmSs(_controller.text);
    if (sec == null || !AppSettings.isValidThresholdPace(sec)) {
      setState(() => _error = 'Gunakan format m:ss antara 2:30 dan 12:00');
      return;
    }
    Navigator.pop(context, sec);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AlertDialog(
      title: const Text('Pace ambang lari'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Pace tercepat yang bisa dipertahankan 45–60 menit (mis. 4:45).',
            style: TextStyle(color: p.muted, fontSize: 13),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: TextInputType.datetime,
            decoration: InputDecoration(hintText: '4:45', suffixText: '/km', errorText: _error),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(foregroundColor: p.muted),
          child: const Text('Batal'),
        ),
        TextButton(onPressed: _submit, child: const Text('Simpan')),
      ],
    );
  }
}
