import '../../domain/models/activity.dart';
import '../../domain/models/sport.dart';

/// GPX 1.1 export, one `<trkseg>` per recording segment.
abstract final class GpxCodec {
  static String encode(Activity a) {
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
    for (final p in a.points) {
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
        Sport.ride => 'cycling',
      };
}
