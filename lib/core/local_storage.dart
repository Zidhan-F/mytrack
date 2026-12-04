import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Saves exported cards, backups, and CSV files directly to device local storage
/// (Android MediaStore `Pictures/MY TRACK` and `Downloads/MY TRACK`, falling
/// back to the app documents folder on desktop/older platforms).
abstract final class LocalDeviceStorage {
  static const _channel = MethodChannel('mytrack/config');

  /// Saves an image (PNG/JPEG) into the phone gallery (`Pictures/MY TRACK`).
  /// Returns a human-readable destination path.
  static Future<String> saveImageToGallery({
    required String fileName,
    required Uint8List bytes,
    String mimeType = 'image/png',
  }) async {
    try {
      final saved = await _channel.invokeMethod<String>('saveToGallery', {
        'fileName': fileName,
        'bytes': bytes,
        'mimeType': mimeType,
      });
      if (saved != null && saved.isNotEmpty) return saved;
    } on MissingPluginException {
      // Non-Android / test fallback below.
    }
    final dir = Directory(p.join((await getApplicationDocumentsDirectory()).path, 'MY TRACK'));
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, fileName));
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  /// Saves a UTF-8 text file (JSON backup or CSV) into `Downloads/MY TRACK`.
  /// Returns a human-readable destination path.
  static Future<String> saveTextToDownloads({
    required String fileName,
    required String content,
    required String mimeType,
  }) async {
    try {
      final saved = await _channel.invokeMethod<String>('saveToDownloads', {
        'fileName': fileName,
        'content': content,
        'mimeType': mimeType,
      });
      if (saved != null && saved.isNotEmpty) return saved;
    } on MissingPluginException {
      // Non-Android / test fallback below.
    }
    final dir = Directory(p.join((await getApplicationDocumentsDirectory()).path, 'MY TRACK'));
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, fileName));
    await file.writeAsString(content, flush: true);
    return file.path;
  }
}
