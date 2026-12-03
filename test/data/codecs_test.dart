import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mytrack/data/io/backup_codec.dart';
import 'package:mytrack/data/io/gpx_codec.dart';
import 'package:mytrack/domain/models/sport.dart';

import '../support/fixtures.dart';

void main() {
  group('BackupCodec', () {
    test('round trip keeps activities, routes and derived values', () {
      final a = activity(
        startedAt: DateTime(2026, 12, 2, 6, 15),
        title: 'Lari pagi',
        best1k: 300,
        points: straightTrack(count: 30, altitude: (i) => 10.0 + i),
      );
      final decoded = BackupCodec.decode(BackupCodec.encode(BackupData(activities: [a])));
      expect(decoded.invalid, 0);
      final copy = decoded.activities.single;
      expect(copy.title, 'Lari pagi');
      expect(copy.sport, Sport.run);
      expect(copy.startedAt.isAtSameMomentAs(a.startedAt), isTrue);
      expect(copy.points.length, 30);
      expect(copy.best1kSeconds, 300);
      expect(copy.distanceMeters, a.distanceMeters);
    });

    test('rejects unrelated JSON and unsupported versions', () {
      expect(() => BackupCodec.decode('not json'), throwsFormatException);
      expect(() => BackupCodec.decode('{"hello":1}'), throwsFormatException);
      expect(
        () => BackupCodec.decode(jsonEncode({'format': BackupCodec.format, 'version': 99, 'activities': []})),
        throwsFormatException,
      );
    });

    test('skips invalid entries instead of failing the whole import', () {
      final json = jsonEncode({
        'format': BackupCodec.format,
        'version': 2,
        'activities': [
          {'sport': 'swim', 'title': 'x'},
          {
            'sport': 'walk',
            'title': '',
            'startedAt': '2026-12-01T00:00:00Z',
            'activeSeconds': 600,
            'distanceMeters': 800,
            'points': [],
          },
        ],
      });
      final r = BackupCodec.decode(json);
      expect(r.invalid, 1);
      expect(r.activities.single.title, 'Jalan kaki', reason: 'empty title falls back to the sport');
    });

    test('imports the v1 MVP export format and computes metrics', () {
      final points = straightTrack(count: 200, speedMps: 4);
      final legacy = [
        {
          'sport': 'Lari',
          'title': 'Lama',
          'notes': '',
          'started': '2026-11-01T06:00:00.000',
          'seconds': points.last.elapsedSeconds,
          'meters': 1592.0,
          'points': [
            for (final p in points)
              {'lat': p.latitude, 'lng': p.longitude, 'alt': 0, 'acc': 5, 'second': p.elapsedSeconds, 'segment': 0},
          ],
        },
      ];
      final r = BackupCodec.decode(jsonEncode(legacy));
      expect(r.activities.single.sport, Sport.run);
      expect(r.activities.single.best1kSeconds, closeTo(250, 1));
    });
  });

  group('GpxCodec', () {
    test('writes one trkseg per segment, escapes text and includes time', () {
      final a = activity(
        startedAt: DateTime.utc(2026, 12, 2, 6),
        title: 'Lari <pagi> & "santai"',
        points: [
          ...straightTrack(count: 3, altitude: (_) => 5),
          ...straightTrack(count: 2, segment: 1, startLng: 0.01, startElapsed: 30),
        ],
      );
      final gpx = GpxCodec.encode(a);
      expect('<trkseg>'.allMatches(gpx).length, 2);
      expect('<trkpt '.allMatches(gpx).length, 5);
      expect(gpx, contains('Lari &lt;pagi&gt; &amp; &quot;santai&quot;'));
      expect(gpx, contains('<time>2026-12-01T06:00:00Z</time>'));
      expect(gpx, contains('<ele>5.0</ele>'));
      expect(gpx, contains('<type>running</type>'));
    });
  });
}
