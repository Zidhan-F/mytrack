import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/settings_controller.dart';
import '../../core/maps_config.dart';
import '../../core/theme.dart';
import '../../domain/models/app_settings.dart';
import '../../widgets/route_map.dart';

Future<void> showMapStyleSheet(BuildContext context) {
  final settings = context.read<SettingsController>();
  final availability = context.read<MapsAvailability?>() ?? const MapsAvailability(MapBackend.preview);
  final note = switch (availability.backend) {
    MapBackend.google => 'Peta aktif: Google Maps.',
    MapBackend.openStreetMap =>
      'Peta aktif: Esri Maps (gratis tanpa API key; otomatis beralih ke Google Maps bila API key tersedia).',
    MapBackend.preview => 'Peta belum aktif pada mode ini. Pilihan disimpan untuk sesi berikutnya.',
  };
  String styleSubtitle(MapStyle style) => switch (style) {
    MapStyle.normal => 'Peta jalan bersih dengan label jelas (adaptif terang/gelap)',
    MapStyle.satellite => 'Citra satelit udara resolusi tinggi',
    MapStyle.terrain => 'Peta topografi dengan kontur dan relief bukit',
    MapStyle.hybrid => 'Citra satelit lengkap dengan jalur jalan dan nama tempat',
  };
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text('Jenis peta', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(note, style: TextStyle(color: c.palette.muted, fontSize: 13)),
          ),
          for (final style in MapStyle.values)
            ListTile(
              title: Text(style.label),
              subtitle: Text(styleSubtitle(style), style: TextStyle(color: c.palette.muted, fontSize: 12)),
              trailing: style == settings.value.mapStyle ? const Icon(Icons.check_rounded) : null,
              onTap: () {
                settings.setMapStyle(style);
                Navigator.pop(c);
              },
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}
