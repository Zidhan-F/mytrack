import 'package:flutter_test/flutter_test.dart';
import 'package:mytrack/domain/models/sport.dart';
import 'package:mytrack/domain/services/stats.dart';

import '../support/fixtures.dart';

void main() {
  // Thursday 3 December 2026.
  final now = DateTime(2026, 12, 3, 9);

  test('week starts on Monday', () {
    expect(startOfWeek(now), DateTime(2026, 11, 30));
    expect(startOfWeek(DateTime(2026, 11, 30, 0, 0)), DateTime(2026, 11, 30));
    expect(startOfWeek(DateTime(2026, 12, 6, 23, 59)), DateTime(2026, 11, 30));
  });

  test('weekly summary buckets by weekday and ignores other weeks', () {
    final list = [
      activity(startedAt: DateTime(2026, 11, 30, 6), meters: 5000, seconds: 1800), // Mon
      activity(startedAt: DateTime(2026, 12, 3, 6), meters: 3000, seconds: 1200), // Thu
      activity(startedAt: DateTime(2026, 11, 29, 6), meters: 9000, seconds: 3000), // previous Sunday
    ];
    final s = summarize(list, StatsPeriod.week, now);
    expect(s.count, 2);
    expect(s.distanceMeters, 8000);
    expect(s.activeSeconds, 3000);
    expect(s.buckets, [5000, 0, 0, 3000, 0, 0, 0]);
    expect(s.labels, weekdayLabels);
  });

  test('monthly and yearly buckets', () {
    final list = [
      activity(startedAt: DateTime(2026, 12, 1), meters: 1000),
      activity(startedAt: DateTime(2026, 12, 8), meters: 2000),
      activity(startedAt: DateTime(2026, 3, 8), meters: 4000),
    ];
    final month = summarize(list, StatsPeriod.month, now);
    expect(month.buckets.length, 5); // 31 days → 5 week buckets
    expect(month.buckets[0], 1000);
    expect(month.buckets[1], 2000);

    final year = summarize(list, StatsPeriod.year, now);
    expect(year.count, 3);
    expect(year.buckets[2], 4000);
    expect(year.buckets[11], 3000);

    final feb = summarize(list, StatsPeriod.month, DateTime(2026, 2, 10));
    expect(feb.buckets.length, 4); // 28 days
  });

  test('change versus previous week', () {
    final list = [
      activity(startedAt: DateTime(2026, 12, 1), meters: 6000),
      activity(startedAt: DateTime(2026, 11, 25), meters: 5000),
    ];
    expect(distanceChangePercent(list, StatsPeriod.week, now), closeTo(20, 0.001));
    expect(distanceChangePercent([list.first], StatsPeriod.week, now), isNull);
  });

  test('personal records per sport', () {
    final a = activity(
      id: 1,
      startedAt: DateTime(2026, 11, 15),
      meters: 10240,
      seconds: 3720,
      best1k: 312,
      best5k: 1720,
    );
    final b = activity(
      id: 2,
      startedAt: DateTime(2026, 11, 20),
      meters: 5000,
      seconds: 1500,
      best1k: 290,
      best5k: 1500,
    );
    final ride = activity(id: 3, sport: Sport.ride, startedAt: DateTime(2026, 11, 21), meters: 40000, seconds: 7200);
    final r = recordsFor([a, b, ride], Sport.run);
    expect(r.longestDistance!.activity.id, 1);
    expect(r.longestDuration!.value, 3720);
    expect(r.fastest1k!.value, 290);
    expect(r.fastest5k!.activity.id, 2);
    expect(r.fastest10k, isNull);
    expect(recordsFor([a], Sport.walk).isEmpty, isTrue);
  });
}
