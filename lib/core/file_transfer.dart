import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Writes exports to the app cache and hands them to the system share sheet:
/// location data leaves the device only through an explicit user choice.
abstract final class FileTransfer {
  static Future<void> shareText({
    required String fileName,
    required String content,
    required String mimeType,
    String? subject,
  }) async {
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, fileName));
    await file.writeAsString(content, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: mimeType, name: fileName)],
        subject: subject,
      ),
    );
  }

  /// Lets the user pick a JSON backup; returns its text or `null` if cancelled.
  static Future<String?> pickJson() async {
    final file = await FilePicker.pickFile(
      dialogTitle: 'Pilih file backup MY TRACK',
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    if (bytes.length > 50 * 1024 * 1024) {
      throw const FormatException('File terlalu besar (maksimal 50 MB).');
    }
    return utf8.decode(bytes);
  }

  /// `nama-aktivitas` → safe file name.
  static String slug(String input) {
    final s = input.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
    return s.isEmpty ? 'aktivitas' : (s.length > 40 ? s.substring(0, 40) : s);
  }
}
