import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class TileCacheStats {
  const TileCacheStats({required this.tileCount, required this.totalBytes});

  final int tileCount;
  final int totalBytes;

  String get formattedSize {
    if (totalBytes < 1024) return '$totalBytes B';
    if (totalBytes < 1024 * 1024) return '${(totalBytes / 1024).toStringAsFixed(0)} KB';
    return '${(totalBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

/// On-device disk cache for map tiles (`<cacheDir>/map_tiles`) with size cap
/// and TTL, enabling offline viewing of previously visited map areas.
class TileCacheStore {
  TileCacheStore({
    Future<Directory> Function()? directoryProvider,
    this.maxBytes = 100 * 1024 * 1024,
    this.maxAge = const Duration(days: 30),
    DateTime Function()? clock,
  }) : _dirProvider = directoryProvider,
       _clock = clock ?? DateTime.now;

  static final TileCacheStore shared = TileCacheStore();

  final Future<Directory> Function()? _dirProvider;
  final int maxBytes;
  final Duration maxAge;
  final DateTime Function() _clock;

  Directory? _dir;
  int _writesSincePrune = 0;

  Future<Directory> _resolveDir() async {
    if (_dir != null) return _dir!;
    final base = _dirProvider != null
        ? await _dirProvider()
        : Directory(p.join((await getApplicationCacheDirectory()).path, 'map_tiles'));
    if (!base.existsSync()) await base.create(recursive: true);
    return _dir = base;
  }

  /// Deterministic safe filename for a tile URL (64-bit FNV-1a hex).
  static String keyForUrl(String url) {
    var h1 = 0x811c9dc5;
    var h2 = 0x01000193;
    for (var i = 0; i < url.length; i++) {
      final c = url.codeUnitAt(i);
      h1 = ((h1 ^ c) * 0x01000193) & 0xffffffff;
      h2 = ((h2 ^ (c + i)) * 0x01000193) & 0xffffffff;
    }
    return '${h1.toRadixString(16).padLeft(8, '0')}${h2.toRadixString(16).padLeft(8, '0')}.tile';
  }

  Future<Uint8List?> read(String url, {bool allowStale = false}) async {
    try {
      final dir = await _resolveDir();
      final file = File(p.join(dir.path, keyForUrl(url)));
      if (!file.existsSync()) return null;
      if (!allowStale) {
        final modified = file.lastModifiedSync();
        if (_clock().difference(modified) > maxAge) return null;
      }
      final bytes = await file.readAsBytes();
      return bytes.isEmpty ? null : bytes;
    } catch (_) {
      return null;
    }
  }

  Future<void> write(String url, Uint8List bytes) async {
    if (bytes.isEmpty) return;
    try {
      final dir = await _resolveDir();
      final target = File(p.join(dir.path, keyForUrl(url)));
      final tmp = File('${target.path}.tmp');
      await tmp.writeAsBytes(bytes, flush: true);
      await tmp.rename(target.path);
      _writesSincePrune++;
      if (_writesSincePrune >= 25) {
        _writesSincePrune = 0;
        unawaited(pruneIfNeeded());
      }
    } catch (_) {
      // Cache writes are best-effort; never interrupt map rendering.
    }
  }

  Future<TileCacheStats> stats() async {
    try {
      final dir = await _resolveDir();
      if (!dir.existsSync()) return const TileCacheStats(tileCount: 0, totalBytes: 0);
      var count = 0;
      var bytes = 0;
      for (final entity in dir.listSync(followLinks: false)) {
        if (entity is File && entity.path.endsWith('.tile')) {
          count++;
          bytes += entity.lengthSync();
        }
      }
      return TileCacheStats(tileCount: count, totalBytes: bytes);
    } catch (_) {
      return const TileCacheStats(tileCount: 0, totalBytes: 0);
    }
  }

  Future<void> clear() async {
    try {
      final dir = await _resolveDir();
      if (!dir.existsSync()) return;
      for (final entity in dir.listSync(followLinks: false)) {
        if (entity is File) {
          try {
            entity.deleteSync();
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  /// Evicts oldest cached tiles until total size is within [maxBytes].
  Future<void> pruneIfNeeded() async {
    try {
      final dir = await _resolveDir();
      if (!dir.existsSync()) return;
      final entries = <({File file, int size, DateTime modified})>[];
      var total = 0;
      for (final entity in dir.listSync(followLinks: false)) {
        if (entity is File && entity.path.endsWith('.tile')) {
          final stat = entity.statSync();
          total += stat.size;
          entries.add((file: entity, size: stat.size, modified: stat.modified));
        }
      }
      if (total <= maxBytes) return;
      entries.sort((a, b) => a.modified.compareTo(b.modified));
      final target = (maxBytes * 0.85).round();
      for (final e in entries) {
        if (total <= target) break;
        try {
          e.file.deleteSync();
          total -= e.size;
        } catch (_) {}
      }
    } catch (_) {}
  }
}

/// [TileProvider] that reads tiles from [TileCacheStore] first and caches
/// network downloads to disk for offline use and lower data usage.
class DiskCachedTileProvider extends TileProvider {
  DiskCachedTileProvider({TileCacheStore? store, HttpClient? httpClient, super.headers})
    : _store = store ?? TileCacheStore.shared,
      _httpClient = httpClient ?? _sharedClient;

  static final DiskCachedTileProvider shared = DiskCachedTileProvider();

  static final HttpClient _sharedClient = HttpClient()..connectionTimeout = const Duration(seconds: 12);

  final TileCacheStore _store;
  final HttpClient _httpClient;

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) => _DiskCachedTileImage(
    url: getTileUrl(coordinates, options),
    headers: Map<String, String>.from(headers),
    store: _store,
    httpClient: _httpClient,
  );
}

@immutable
class _DiskCachedTileImage extends ImageProvider<_DiskCachedTileImage> {
  const _DiskCachedTileImage({required this.url, required this.headers, required this.store, required this.httpClient});

  final String url;
  final Map<String, String> headers;
  final TileCacheStore store;
  final HttpClient httpClient;

  @override
  Future<_DiskCachedTileImage> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_DiskCachedTileImage key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _loadAsync(decode), scale: 1.0);

  Future<ui.Codec> _loadAsync(ImageDecoderCallback decode) async {
    final cached = await store.read(url);
    if (cached != null) {
      final buffer = await ui.ImmutableBuffer.fromUint8List(cached);
      return decode(buffer);
    }

    try {
      final req = await httpClient.getUrl(Uri.parse(url));
      headers.forEach((k, v) => req.headers.set(k, v));
      final resp = await req.close();
      if (resp.statusCode != HttpStatus.ok) {
        await resp.drain<void>();
        throw HttpException('Tile HTTP ${resp.statusCode}', uri: Uri.parse(url));
      }
      final bytes = await consolidateHttpClientResponseBytes(resp);
      if (bytes.isEmpty) throw StateError('Empty tile response for $url');
      unawaited(store.write(url, bytes));
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      return await decode(buffer);
    } catch (_) {
      final stale = await store.read(url, allowStale: true);
      if (stale != null) {
        final buffer = await ui.ImmutableBuffer.fromUint8List(stale);
        return decode(buffer);
      }
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) => other is _DiskCachedTileImage && other.url == url;

  @override
  int get hashCode => url.hashCode;
}
