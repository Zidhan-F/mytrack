import 'package:xml/xml.dart';

import '../../domain/models/activity.dart';
import '../../domain/models/geo_point.dart';
import '../../domain/models/sport.dart';
import '../../domain/models/track_point.dart';
import '../../domain/services/geo.dart';
import '../../domain/services/route_tools.dart';

/// A track read from a GPX file.
class GpxTrack {
  const GpxTrack({this.name, this.sport, required this.points, required this.hasTime});
  final String? name;
  final Sport? sport;
  final List<TrackPoint> points;

  /// Without timestamps the file can only become a route, not an activity.
  final bool hasTime;

  List<GeoPoint> get geoPoints => [for (final p in points) geoOf(p)];
}

/// GPX 1.1 export (one `<trkseg>` per recording segment) and import.
abstract final class GpxCodec {
  /// Exported activity. [privacyMeters] hides the first and last metres of
  /// the route so the file does not reveal home or work.
  static String encode(Activity a, {double privacyMeters = 0}) {
    final points = trimEnds(a.points, privacyMeters);
    final b = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
      ..writeln('<gpx version="1.1" creator="MY TRACK" xmlns="http://www.topografix.com/GPX/1/1">')
      ..writeln('  <metadata>')
      ..writeln('    <name>${escape(a.title)}</name>')
      ..writeln('    <time>${_time(a.startedAt)}</time>')
      ..writeln('  </metadata>')
      ..writeln('  <trk>')
      ..writeln('    <name>${escape(a.title)}</name>');
    if (a.notes.isNotEmpty) b.writeln('    <desc>${escape(a.notes)}</desc>');
    b.writeln('    <type>${_type(a.sport)}</type>');

    int? segment;
    for (final p in points) {
      if (p.segment != segment) {
        if (segment != null) b.writeln('    </trkseg>');
        b.writeln('    <trkseg>');
        segment = p.segment;
      }
      b.write('      <trkpt lat="${p.latitude.toStringAsFixed(7)}" lon="${p.longitude.toStringAsFixed(7)}">');
      if (p.altitude != null) b.write('<ele>${p.altitude!.toStringAsFixed(1)}</ele>');
      b.writeln('<time>${_time(p.timestamp)}</time></trkpt>');
    }
    if (segment != null) b.writeln('    </trkseg>');
    b
      ..writeln('  </trk>')
      ..writeln('</gpx>');
    return b.toString();
  }

  /// Route export (no timestamps) for use in other apps or devices.
  static String encodeRoute(String name, Sport sport, List<GeoPoint> points) {
    final b = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
      ..writeln('<gpx version="1.1" creator="MY TRACK" xmlns="http://www.topografix.com/GPX/1/1">')
      ..writeln('  <trk>')
      ..writeln('    <name>${escape(name)}</name>')
      ..writeln('    <type>${_type(sport)}</type>')
      ..writeln('    <trkseg>');
    for (final p in points) {
      b.write('      <trkpt lat="${p.latitude.toStringAsFixed(7)}" lon="${p.longitude.toStringAsFixed(7)}">');
      if (p.altitude != null) b.write('<ele>${p.altitude!.toStringAsFixed(1)}</ele>');
      b.writeln('</trkpt>');
    }
    b
      ..writeln('    </trkseg>')
      ..writeln('  </trk>')
      ..writeln('</gpx>');
    return b.toString();
  }

  /// Reads the first track (or route) of a GPX file. Pauses inside a segment
  /// (over 30 s barely moving) are excluded from active time and split the
  /// track, as if the athlete had pressed pause.
  static GpxTrack decode(String source) {
    final XmlDocument doc;
    try {
      doc = XmlDocument.parse(source);
    } on XmlException catch (e) {
      throw FormatException('Bukan file GPX yang valid: ${e.message}');
    }
    final root = doc.rootElement;
    if (root.name.local != 'gpx') throw const FormatException('Bukan file GPX.');

    XmlElement? first(XmlElement parent, String name) {
      for (final e in parent.childElements) {
        if (e.name.local == name) return e;
      }
      return null;
    }

    Iterable<XmlElement> children(XmlElement parent, String name) =>
        parent.childElements.where((e) => e.name.local == name);

    final track = first(root, 'trk');
    final route = first(root, 'rte');
    final container = track ?? route;
    if (container == null) throw const FormatException('File GPX tidak berisi trek atau rute.');

    final groups = track != null
        ? [for (final seg in children(track, 'trkseg')) children(seg, 'trkpt').toList()]
        : [children(route!, 'rtept').toList()];

    final raw = <({double lat, double lng, double? ele, DateTime? time, int group})>[];
    for (var g = 0; g < groups.length; g++) {
      for (final pt in groups[g]) {
        final lat = double.tryParse(pt.getAttribute('lat') ?? '');
        final lng = double.tryParse(pt.getAttribute('lon') ?? '');
        if (lat == null || lng == null || lat.abs() > 90 || lng.abs() > 180) continue;
        final ele = double.tryParse(first(pt, 'ele')?.innerText.trim() ?? '');
        final time = DateTime.tryParse(first(pt, 'time')?.innerText.trim() ?? '');
        raw.add((lat: lat, lng: lng, ele: ele, time: time, group: g));
      }
    }
    if (raw.length < 2) throw const FormatException('File GPX berisi kurang dari dua titik.');

    final hasTime = raw.every((r) => r.time != null);
    final start = hasTime ? raw.first.time!.toLocal() : DateTime.now();
    final points = <TrackPoint>[];
    var segment = 0;
    var active = 0;
    for (var i = 0; i < raw.length; i++) {
      final r = raw[i];
      if (i > 0) {
        final prev = raw[i - 1];
        final moved = haversineMeters(prev.lat, prev.lng, r.lat, r.lng);
        if (r.group != prev.group) {
          segment++;
        } else if (hasTime) {
          final dt = r.time!.difference(prev.time!).inSeconds;
          if (dt > 30 && moved < 10) {
            segment++; // a stop: the clock was effectively paused
          } else if (dt > 0) {
            active += dt;
          }
        }
      }
      points.add(
        TrackPoint(
          timestamp: hasTime ? r.time!.toLocal() : start,
          elapsedSeconds: active,
          latitude: r.lat,
          longitude: r.lng,
          accuracy: 0,
          segment: segment,
          altitude: r.ele,
        ),
      );
    }
    final name = first(container, 'name')?.innerText.trim();
    return GpxTrack(
      name: name == null || name.isEmpty ? null : name,
      sport: _sportOf(first(container, 'type')?.innerText.trim()),
      points: points,
      hasTime: hasTime,
    );
  }

  static Sport? _sportOf(String? type) {
    final t = type?.toLowerCase() ?? '';
    if (t.contains('hik')) return Sport.hike;
    if (t.contains('walk')) return Sport.walk;
    if (t.contains('cycl') || t.contains('bik') || t.contains('ride')) return Sport.ride;
    if (t.contains('run')) return Sport.run;
    return null;
  }

  static String escape(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  static String _time(DateTime t) {
    final iso = t.toUtc().toIso8601String();
    // Strip sub-second precision: 2026-12-03T06:15:00Z.
    final dot = iso.indexOf('.');
    return dot == -1 ? iso : '${iso.substring(0, dot)}Z';
  }

  static String _type(Sport s) => switch (s) {
    Sport.run => 'running',
    Sport.walk => 'walking',
    Sport.hike => 'hiking',
    Sport.ride => 'cycling',
  };
}
