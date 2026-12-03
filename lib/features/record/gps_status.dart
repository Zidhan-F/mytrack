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
    final acc = accuracy == null ? '' : ' · ±${accuracy!.round()} m';
    final (label, color) = switch (status) {
      GpsStatus.unknown => ('GPS belum diperiksa', AppColors.muted),
      GpsStatus.checking => ('Memeriksa GPS…', AppColors.gps),
      GpsStatus.ready || GpsStatus.good => ('GPS siap$acc', AppColors.lime),
      GpsStatus.searching => ('Mencari sinyal GPS…', AppColors.gps),
      GpsStatus.weak => ('GPS lemah$acc', AppColors.warning),
      GpsStatus.lost => ('Sinyal GPS hilang', AppColors.error),
      GpsStatus.serviceDisabled => ('Layanan lokasi mati', AppColors.error),
      GpsStatus.denied => ('Izin lokasi diperlukan', AppColors.warning),
      GpsStatus.deniedForever => ('Izin lokasi ditolak', AppColors.error),
      GpsStatus.error => ('GPS bermasalah', AppColors.error),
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
    return SectionCard(
      color: AppColors.errorTint,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.location_off_rounded, color: AppColors.error),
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
