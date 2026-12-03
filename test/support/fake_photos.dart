import 'package:mytrack/core/photo_store.dart';

/// Returns preset paths instead of opening the camera or gallery.
class FakePhotoStore implements PhotoStore {
  List<String> next = const [];
  final List<String> deleted = [];

  @override
  Future<List<String>> pick({required bool camera}) async => List.of(next);

  @override
  Future<void> delete(Iterable<String> paths) async => deleted.addAll(paths);
}
