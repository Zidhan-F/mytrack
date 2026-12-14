import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/activities_controller.dart';
import '../../app/backup_service.dart';
import '../../app/library_controllers.dart';
import '../../app/settings_controller.dart';
import '../../core/file_transfer.dart';
import '../../core/format.dart';
import '../../core/local_storage.dart';
import '../../core/theme.dart';
import '../../core/tile_cache.dart';
import '../../data/io/csv_codec.dart';
import '../../data/repositories/activity_repository.dart';
import '../../widgets/common.dart';
import '../onboarding/tutorial_catalog.dart';
import '../onboarding/tutorial_widgets.dart';
import '../tracking/location_service.dart';
import '../tracking/tracker_controller.dart';

/// 12 · Privasi & data.
class PrivacyPage extends StatefulWidget {
  const PrivacyPage({super.key, this.tileCache});

  final TileCacheStore? tileCache;

  @override
  State<PrivacyPage> createState() => _PrivacyPageState();
}

class _PrivacyPageState extends State<PrivacyPage> with WidgetsBindingObserver {
  TileCacheStore get _tileCache => widget.tileCache ?? TileCacheStore.shared;

  late Future<LocationAccess> _access;
  late Future<StorageInfo> _storage;
  late Future<TileCacheStats> _cacheStats;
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
    _access = _checkAccess();
    _storage = context.read<ActivitiesController>().storageInfo();
    _cacheStats = _tileCache.stats();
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
    final nextCache = _tileCache.stats();
    setState(() {
      _storage = next;
      _cacheStats = nextCache;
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
      final settings = context.read<SettingsController>();
      final json = await context.read<BackupService>().export();
      await FileTransfer.shareText(
        fileName: 'mytrack-backup-${DateFormat('yyyyMMdd-HHmm').format(DateTime.now())}.json',
        content: json,
        mimeType: 'application/json',
        subject: 'Backup MY TRACK',
      );
      await settings.recordBackup();
    } catch (e) {
      if (mounted) showMessage(context, 'Ekspor gagal: $e');
    }
  });

  Future<void> _saveBackupLocally() => _run(() async {
    try {
      final settings = context.read<SettingsController>();
      final json = await context.read<BackupService>().export();
      final name = 'mytrack-backup-${DateFormat('yyyyMMdd-HHmm').format(DateTime.now())}.json';
      final dest = await LocalDeviceStorage.saveTextToDownloads(
        fileName: name,
        content: json,
        mimeType: 'application/json',
      );
      await settings.recordBackup();
      if (mounted) showMessage(context, 'Backup lokal tersimpan di $dest.');
    } catch (e) {
      if (mounted) showMessage(context, 'Simpan backup gagal: $e');
    }
  });

  Future<void> _exportCsv() => _run(() async {
    try {
      final activities = context.read<ActivitiesController>().activities;
      if (activities.isEmpty) {
        if (mounted) showMessage(context, 'Belum ada aktivitas untuk diekspor.');
        return;
      }
      final unit = context.read<SettingsController>().value.unit;
      final csv = CsvCodec.encodeActivities(activities, unit);
      final name = 'mytrack-riwayat-${DateFormat('yyyyMMdd-HHmm').format(DateTime.now())}.csv';
      final dest = await LocalDeviceStorage.saveTextToDownloads(fileName: name, content: csv, mimeType: 'text/csv');
      if (mounted) showMessage(context, 'CSV tersimpan di $dest.');
    } catch (e) {
      if (mounted) showMessage(context, 'Ekspor CSV gagal: $e');
    }
  });

  Future<void> _clearTileCache() async {
    final ok = await confirmAction(
      context,
      title: 'Hapus cache peta offline?',
      message: 'Tile peta yang tersimpan di HP akan dihapus dan akan diunduh ulang saat peta dibuka kembali.',
      confirm: 'Hapus cache',
    );
    if (!ok) return;
    await _run(() async {
      await _tileCache.clear();
      if (!mounted) return;
      _refreshStorage();
      showMessage(context, 'Cache peta offline dibersihkan.');
    });
  }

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
    final p = context.palette;
    final location = context.read<LocationService>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Privasi & data'),
        actions: const [
          TutorialHelpButton(topic: TutorialTopic.privacyBackup),
          SizedBox(width: 4),
        ],
      ),
      body: ListView(
        padding: pagePadding,
        children: [
          const FeatureTutorialBanner(topic: TutorialTopic.privacyBackup, compact: true),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Eyebrow('Local first', color: p.accent),
                const SizedBox(height: 8),
                const Text('Aktivitas milikmu sendiri.', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text(
                  'Rute, foto, segmen, dan catatan olahraga disimpan di database SQLite pada perangkat ini. '
                  'Tidak ada akun, server, feed sosial, atau unggahan otomatis. Google Maps memuat peta sesuai '
                  'kebijakan Google. Data hanya keluar dari perangkat saat kamu mengekspornya sendiri.',
                  style: TextStyle(color: p.muted, height: 1.45, fontSize: 13),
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
                      style: TextStyle(color: access == LocationAccess.granted ? p.accent : p.warning),
                    ),
                    onTap: location.openAppSettings,
                  ),
                  SettingsTile(
                    title: 'Layanan lokasi (GPS)',
                    subtitle: 'Buka pengaturan lokasi perangkat',
                    trailing: Icon(Icons.open_in_new_rounded, size: 18, color: p.muted),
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
              final lastBackup = context.watch<SettingsController>().value.lastBackupAt;
              final needsBackupReminder =
                  (info?.activities ?? 0) > 0 &&
                  (lastBackup == null || DateTime.now().difference(lastBackup).inDays >= 30);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (needsBackupReminder) ...[
                    SectionCard(
                      color: p.limeTint,
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                      child: Row(
                        children: [
                          Icon(Icons.backup_outlined, color: p.accent),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              lastBackup == null
                                  ? 'Belum pernah membuat backup lokal. Simpan salinan JSON agar riwayat aman.'
                                  : 'Backup terakhir ${formatDate(lastBackup)} (>30 hari lalu). Sebaiknya perbarui backup lokalmu.',
                              style: const TextStyle(fontSize: 12.5, height: 1.35),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  SettingsGroup(
                    children: [
                      SettingsTile(
                        title: 'Database lokal',
                        subtitle: 'SQLite di perangkat · tidak dicadangkan ke cloud',
                        trailing: TrailingText(
                          info == null ? '…' : '${info.activities} aktivitas · ${info.photos} foto',
                        ),
                      ),
                      SettingsTile(
                        title: 'Simpan backup ke HP',
                        subtitle: lastBackup == null
                            ? 'Folder Downloads/MY TRACK (JSON lengkap)'
                            : 'Terakhir backup: ${formatDateTime(lastBackup)}',
                        trailing: Icon(Icons.save_alt_rounded, size: 20, color: p.accent),
                        onTap: _working ? null : _saveBackupLocally,
                      ),
                      SettingsTile(
                        title: 'Ekspor semua data',
                        subtitle: info == null
                            ? 'Bagikan file JSON'
                            : 'JSON · ${info.points} titik GPS, rute, segmen, perlengkapan, target (tanpa foto)',
                        trailing: Icon(Icons.ios_share_rounded, size: 20, color: p.muted),
                        onTap: _working ? null : _export,
                      ),
                      SettingsTile(
                        title: 'Ekspor ringkasan CSV',
                        subtitle: 'Simpan tabel riwayat untuk Excel / Sheets (Downloads/MY TRACK)',
                        trailing: Icon(Icons.table_chart_outlined, size: 20, color: p.muted),
                        onTap: _working ? null : _exportCsv,
                      ),
                      SettingsTile(
                        title: 'Impor dari backup',
                        subtitle: 'Gabungkan file JSON MY TRACK, duplikat dilewati',
                        trailing: Icon(Icons.file_download_outlined, size: 20, color: p.muted),
                        onTap: _working ? null : _import,
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
          const SectionTitle('Peta offline'),
          FutureBuilder<TileCacheStats>(
            future: _cacheStats,
            builder: (context, snapshot) {
              final stats = snapshot.data;
              return SettingsGroup(
                children: [
                  SettingsTile(
                    title: 'Cache peta offline',
                    subtitle: stats == null
                        ? 'Menghitung ukuran cache…'
                        : '${stats.tileCount} tile · ${stats.formattedSize} (maks 100 MB, otomatis dipakai saat offline)',
                    trailing: TextButton(
                      onPressed: _working || (stats?.tileCount ?? 0) == 0 ? null : _clearTileCache,
                      child: const Text('Hapus'),
                    ),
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
