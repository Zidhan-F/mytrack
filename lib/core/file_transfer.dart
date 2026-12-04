import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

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

  /// Shares binary data (e.g. a rendered PNG share card) via the system share sheet.
  static Future<void> shareBytes({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String? subject,
    String? text,
  }) async {
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, fileName));
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: mimeType, name: fileName)],
        subject: subject,
        text: text,
      ),
    );
  }

  /// Shares plain text directly (e.g. activity pace/distance summary to chat apps).
  static Future<void> sharePlainText({required String text, String? subject}) =>
      SharePlus.instance.share(ShareParams(text: text, subject: subject));

  /// Lets the user pick a JSON backup; returns its text or `null` if cancelled.
  static Future<String?> pickJson() => _pickText('Pilih file backup MY TRACK', 'json');

  /// Lets the user pick a GPX file (activity or route).
  static Future<String?> pickGpx() => _pickText('Pilih file GPX', 'gpx');

  static Future<String?> _pickText(String title, String extension) async {
    final file = await FilePicker.pickFile(
      dialogTitle: title,
      // Many file managers do not know the .gpx type, so GPX accepts any file
      // and the decoder rejects what is not GPX.
      type: extension == 'gpx' ? FileType.any : FileType.custom,
      allowedExtensions: extension == 'gpx' ? null : [extension],
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    if (bytes.length > 50 * 1024 * 1024) {
      throw const FormatException('File terlalu besar (maksimal 50 MB).');
    }
    return utf8.decode(bytes, allowMalformed: true);
  }

  /// `nama-aktivitas` → safe file name.
  static String slug(String input) {
    final s = input.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
    return s.isEmpty ? 'aktivitas' : (s.length > 40 ? s.substring(0, 40) : s);
  }
}
