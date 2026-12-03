import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/activities_controller.dart';
import '../../app/backup_service.dart';
import '../../app/library_controllers.dart';
import '../../app/settings_controller.dart';
import '../../core/file_transfer.dart';
import '../../core/theme.dart';
import '../../data/repositories/activity_repository.dart';
import '../../widgets/common.dart';
import '../tracking/location_service.dart';
import '../tracking/tracker_controller.dart';

/// 12 · Privasi & data.
class PrivacyPage extends StatefulWidget {
  const PrivacyPage({super.key});

  @override
  State<PrivacyPage> createState() => _PrivacyPageState();
}

class _PrivacyPageState extends State<PrivacyPage> with WidgetsBindingObserver {
  late Future<LocationAccess> _access = _checkAccess();
  late Future<StorageInfo> _storage = context.read<ActivitiesController>().storageInfo();
  bool _working = false;

  Future<LocationAccess> _checkAccess() async {
    try {
      return await context.read<LocationService>().checkAccess();
    } catch (_) {
      return LocationAccess.denied;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Refresh permission state after returning from system settings.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final next = _checkAccess();
    setState(() {
      _access = next;
    });
  }

  void _refreshStorage() {
    final next = context.read<ActivitiesController>().storageInfo();
    setState(() {
      _storage = next;
    });
  }

  Future<void> _run(Future<void> Function() task) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      await task();
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _export() => _run(() async {
    try {
      final json = await context.read<BackupService>().export();
      await FileTransfer.shareText(
        fileName: 'mytrack-backup-${DateFormat('yyyyMMdd-HHmm').format(DateTime.now())}.json',
        content: json,
        mimeType: 'application/json',
        subject: 'Backup MY TRACK',
      );
    } catch (e) {
      if (mounted) showMessage(context, 'Ekspor gagal: $e');
    }
  });

  Future<void> _import() => _run(() async {
    final backup = context.read<BackupService>();
    final weight = context.read<SettingsController>().value.weightKg;
    try {
      final json = await FileTransfer.pickJson();
      if (json == null) return;
      final r = await backup.import(json, weightKg: weight);
      if (!mounted) return;
      await reloadLibrary(context);
      if (!mounted) return;
      final parts = [
        '${r.imported} aktivitas diimpor',
        if (r.library > 0) '${r.library} item pustaka',
        if (r.duplicates > 0) '${r.duplicates} sudah ada',
        if (r.invalid > 0) '${r.invalid} tidak valid',
      ];
      showMessage(context, '${parts.join(' · ')}.');
      _refreshStorage();
    } on FormatException catch (e) {
      if (mounted) showMessage(context, 'Impor gagal: ${e.message}');
    } catch (e) {
      if (mounted) showMessage(context, 'Impor gagal: $e');
    }
  });

  Future<void> _deleteAll() async {
    final tracker = context.read<TrackerController>();
    final backup = context.read<BackupService>();
    if (tracker.phase != TrackerPhase.idle) {
      showMessage(context, 'Selesaikan atau buang sesi yang sedang berjalan terlebih dahulu.');
      return;
    }
    final ok = await confirmAction(
      context,
      title: 'Hapus semua data?',
      message:
          'Seluruh aktivitas, foto, rute, segmen, perlengkapan, target, dan tantangan akan dihapus permanen '
          'dari perangkat ini. '
          'Ekspor backup terlebih dahulu jika ingin menyimpannya.',
      confirm: 'Hapus semua',
      destructive: true,
    );
    if (!ok) return;
    await _run(() async {
      await backup.clearAll();
      if (!mounted) return;
      await reloadLibrary(context);
      if (!mounted) return;
      showMessage(context, 'Semua data dihapus.');
      _refreshStorage();
    });
  }

  @override
  Widget build(BuildContext context) {
    final location = context.read<LocationService>();
    return Scaffold(
      appBar: AppBar(title: const Text('Privasi & data')),
      body: ListView(
        padding: pagePadding,
        children: [
          const SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Eyebrow('Local first', color: AppColors.lime),
                SizedBox(height: 8),
                Text('Aktivitas milikmu sendiri.', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                SizedBox(height: 8),
                Text(
                  'Rute, foto, segmen, dan catatan olahraga disimpan di database SQLite pada perangkat ini. '
                  'Tidak ada akun, server, feed sosial, atau unggahan otomatis. Google Maps memuat peta sesuai '
                  'kebijakan Google. Data hanya keluar dari perangkat saat kamu mengekspornya sendiri.',
                  style: TextStyle(color: AppColors.muted, height: 1.45, fontSize: 13),
                ),
              ],
            ),
          ),
          const SectionTitle('Izin aplikasi'),
          FutureBuilder<LocationAccess>(
            future: _access,
            builder: (context, snapshot) {
              final access = snapshot.data;
              final label = switch (access) {
                null => 'Memeriksa…',
                LocationAccess.granted => 'Diizinkan',
                LocationAccess.serviceDisabled => 'GPS mati',
                LocationAccess.denied => 'Belum diizinkan',
                LocationAccess.deniedForever => 'Ditolak',
              };
              return SettingsGroup(
                children: [
                  SettingsTile(
                    title: 'Lokasi saat digunakan',
                    subtitle: 'Diperlukan untuk merekam rute',
                    trailing: Text(
                      label,
                      style: TextStyle(color: access == LocationAccess.granted ? AppColors.lime : AppColors.warning),
                    ),
                    onTap: location.openAppSettings,
                  ),
                  SettingsTile(
                    title: 'Layanan lokasi (GPS)',
                    subtitle: 'Buka pengaturan lokasi perangkat',
                    trailing: const Icon(Icons.open_in_new_rounded, size: 18, color: AppColors.muted),
                    onTap: location.openLocationSettings,
                  ),
                  const SettingsTile(
                    title: 'Rekam saat layar terkunci',
                    subtitle: 'Berjalan sebagai layanan latar depan dengan notifikasi, hanya selama sesi aktif',
                  ),
                ],
              );
            },
          ),
          const SectionTitle('Penyimpanan'),
          FutureBuilder<StorageInfo>(
            future: _storage,
            builder: (context, snapshot) {
              final info = snapshot.data;
              return SettingsGroup(
                children: [
                  SettingsTile(
                    title: 'Database lokal',
                    subtitle: 'SQLite di perangkat · tidak dicadangkan ke cloud',
                    trailing: TrailingText(info == null ? '…' : '${info.activities} aktivitas · ${info.photos} foto'),
                  ),
                  SettingsTile(
                    title: 'Ekspor semua data',
                    subtitle: info == null
                        ? 'File JSON'
                        : 'JSON · ${info.points} titik GPS, rute, segmen, perlengkapan, target (tanpa foto)',
                    trailing: const Icon(Icons.ios_share_rounded, size: 20, color: AppColors.muted),
                    onTap: _working ? null : _export,
                  ),
                  SettingsTile(
                    title: 'Impor dari backup',
                    subtitle: 'Gabungkan file JSON MY TRACK, duplikat dilewati',
                    trailing: const Icon(Icons.file_download_outlined, size: 20, color: AppColors.muted),
                    onTap: _working ? null : _import,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          if (_working) const LinearProgressIndicator(),
          const SizedBox(height: 8),
          SecondaryButton(label: 'Hapus semua data', danger: true, onPressed: _working ? null : _deleteAll),
          const Footnote(
            'Menghapus aplikasi juga menghapus seluruh data. Cadangan Android dinonaktifkan agar riwayat lokasi '
            'tidak tersalin ke cloud.',
          ),
        ],
      ),
    );
  }
}
