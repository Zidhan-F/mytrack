import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/settings_controller.dart';
import '../../core/theme.dart';
import '../../domain/models/app_settings.dart';
import '../../widgets/route_map.dart';

Future<void> showMapStyleSheet(BuildContext context) {
  final settings = context.read<SettingsController>();
  final maps = context.read<MapsAvailability?>()?.enabled ?? false;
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
          if (!maps)
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                'Google Maps belum dikonfigurasi pada build ini. Pilihan disimpan dan dipakai saat API key tersedia.',
                style: TextStyle(color: AppColors.muted, fontSize: 13),
              ),
            ),
          for (final style in MapStyle.values)
            ListTile(
              title: Text(style.label),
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
