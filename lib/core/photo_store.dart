import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Activity photos: picked by the user, copied into the app's own storage
/// (so they survive the gallery being cleaned up) and never uploaded.
abstract interface class PhotoStore {
  /// Lets the user choose photos; returns the stored copies (empty if cancelled).
  Future<List<String>> pick({required bool camera});

  /// Removes stored copies; missing files are ignored.
  Future<void> delete(Iterable<String> paths);
}

class DevicePhotoStore implements PhotoStore {
  DevicePhotoStore();

  final ImagePicker _picker = ImagePicker();

  @override
  Future<List<String>> pick({required bool camera}) async {
    final picked = camera
        ? [?await _picker.pickImage(source: ImageSource.camera, maxWidth: 2048, imageQuality: 85)]
        : await _picker.pickMultiImage(maxWidth: 2048, imageQuality: 85, limit: 10);
    if (picked.isEmpty) return const [];
    final dir = Directory(p.join((await getApplicationDocumentsDirectory()).path, 'photos'));
    await dir.create(recursive: true);
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final stored = <String>[];
    for (var i = 0; i < picked.length; i++) {
      final ext = p.extension(picked[i].path).isEmpty ? '.jpg' : p.extension(picked[i].path);
      final target = p.join(dir.path, 'photo_${stamp}_$i$ext');
      await picked[i].saveTo(target);
      stored.add(target);
    }
    return stored;
  }

  @override
  Future<void> delete(Iterable<String> paths) async {
    for (final path in paths) {
      try {
        await File(path).delete();
      } on PathNotFoundException {
        // Already gone.
      } catch (e) {
        debugPrint('MY TRACK photo delete failed: $e');
      }
    }
  }
}
