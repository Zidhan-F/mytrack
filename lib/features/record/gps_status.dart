import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../tracking/location_service.dart';
import '../tracking/tracker_controller.dart';

class GpsStatusPill extends StatelessWidget {
  const GpsStatusPill({super.key, required this.status, this.accuracy});
  final GpsStatus status;
  final double? accuracy;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final acc = accuracy == null ? '' : ' · ±${accuracy!.round()} m';
    final (label, color) = switch (status) {
      GpsStatus.unknown => ('GPS belum diperiksa', p.muted),
      GpsStatus.checking => ('Memeriksa GPS…', p.gps),
      GpsStatus.ready || GpsStatus.good => ('GPS siap$acc', p.accent),
      GpsStatus.searching => ('Mencari sinyal GPS…', p.gps),
      GpsStatus.weak => ('GPS lemah$acc', p.warning),
      GpsStatus.lost => ('Sinyal GPS hilang', p.error),
      GpsStatus.serviceDisabled => ('Layanan lokasi mati', p.error),
      GpsStatus.denied => ('Izin lokasi diperlukan', p.warning),
      GpsStatus.deniedForever => ('Izin lokasi ditolak', p.error),
      GpsStatus.error => ('GPS bermasalah', p.error),
    };
    return StatusPill(label: label, color: color);
  }
}

/// Explains why recording cannot start and offers the fix.
class GpsProblemCard extends StatelessWidget {
  const GpsProblemCard({super.key, required this.status});
  final GpsStatus status;

  @override
  Widget build(BuildContext context) {
    final location = context.read<LocationService>();
    final tracker = context.read<TrackerController>();
    final (message, action, onAction) = switch (status) {
      GpsStatus.serviceDisabled => (
        'Layanan lokasi (GPS) perangkat sedang mati. Aktifkan agar rute dapat direkam.',
        'Buka pengaturan lokasi',
        location.openLocationSettings,
      ),
      GpsStatus.deniedForever => (
        'Izin lokasi ditolak permanen. Buka pengaturan aplikasi dan izinkan lokasi untuk MY TRACK.',
        'Buka pengaturan aplikasi',
        location.openAppSettings,
      ),
      GpsStatus.denied => (
        'MY TRACK membutuhkan izin lokasi untuk merekam rute. Data lokasi tetap tersimpan hanya di perangkat.',
        'Izinkan akses lokasi',
        () async {
          await tracker.checkGps();
          return true;
        },
      ),
      _ => (
        'GPS belum dapat digunakan. Coba lagi di area terbuka.',
        'Coba lagi',
        () async {
          await tracker.checkGps();
          return true;
        },
      ),
    };
    final p = context.palette;
    return SectionCard(
      color: p.errorTint,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.location_off_rounded, color: p.error),
              const SizedBox(width: 10),
              Expanded(child: Text(message, style: const TextStyle(height: 1.4))),
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () async {
              await onAction();
              final opensSettings = status == GpsStatus.serviceDisabled || status == GpsStatus.deniedForever;
              if (context.mounted && !opensSettings) await tracker.checkGps();
            },
            child: Text(action),
          ),
        ],
      ),
    );
  }
}
