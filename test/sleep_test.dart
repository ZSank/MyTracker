import 'package:flutter_test/flutter_test.dart';
import 'package:junk_food_tracker/features/sleep/models/monthly_sleep_log.dart';
import 'package:junk_food_tracker/features/sleep/models/sleep_entry.dart';
import 'package:junk_food_tracker/features/sleep/models/sleep_trend.dart';
import 'package:junk_food_tracker/shared/utils/formatters.dart';

void main() {
  SleepEntry sleep(
    String id,
    DateTime bedtime,
    DateTime wakeTime, {
    int? quality,
    String? note,
  }) {
    return SleepEntry(
      id: id,
      bedtime: bedtime,
      wakeTime: wakeTime,
      quality: quality,
      note: note,
    );
  }

  group('SleepEntry', () {
    test('toJson and fromJson round-trip every field', () {
      final entry = sleep(
        'sleep-1',
        DateTime(2026, 12, 3, 23, 10),
        DateTime(2026, 12, 4, 6, 52),
        quality: 4,
        note: '  Woke once  ',
      );

      final restored = SleepEntry.fromJson(entry.toJson());

      expect(restored.id, 'sleep-1');
      expect(restored.quality, 4);
      expect(restored.note, 'Woke once');
      expect(restored.bedtime.toUtc(), entry.bedtime.toUtc());
      expect(restored.wakeTime.toUtc(), entry.wakeTime.toUtc());
      expect(restored.duration, const Duration(hours: 7, minutes: 42));
    });

    test('optional fields are omitted from JSON when unknown', () {
      final entry = sleep(
        'sleep-2',
        DateTime(2026, 12, 3, 23),
        DateTime(2026, 12, 4, 7),
      );

      final json = entry.toJson();

      expect(json.containsKey('quality'), isFalse);
      expect(json.containsKey('note'), isFalse);
    });

    test('a bedtime after midnight still belongs to the wake-up day', () {
      final entry = sleep(
        'sleep-3',
        DateTime(2026, 12, 4, 1, 30),
        DateTime(2026, 12, 4, 8, 30),
      );

      expect(entry.date, DateTime(2026, 12, 4));
      expect(entry.timestamp, entry.wakeTime);
      expect(entry.duration, const Duration(hours: 7));
    });

    test('accepts a whole-number quality written as a decimal', () {
      final entry = SleepEntry.fromJson({
        'id': 'sleep-5',
        'bedtime': '2026-12-03T23:00:00Z',
        'wakeTime': '2026-12-04T07:00:00Z',
        'quality': 4.0,
      });

      expect(entry.quality, 4);
    });

    test('rejects impossible or out-of-range values', () {
      Map<String, dynamic> json({
        String bedtime = '2026-12-03T23:00:00Z',
        String wakeTime = '2026-12-04T07:00:00Z',
        Object? quality,
      }) => {
        'id': 'sleep-4',
        'bedtime': bedtime,
        'wakeTime': wakeTime,
        'quality': ?quality,
      };

      // Wake time before bedtime.
      expect(
        () => SleepEntry.fromJson(
          json(
            bedtime: '2026-12-04T07:00:00Z',
            wakeTime: '2026-12-03T23:00:00Z',
          ),
        ),
        throwsFormatException,
      );
      // More than 24 hours.
      expect(
        () => SleepEntry.fromJson(
          json(
            bedtime: '2026-12-01T07:00:00Z',
            wakeTime: '2026-12-02T08:00:00Z',
          ),
        ),
        throwsFormatException,
      );
      // Bad quality and bad timestamps.
      expect(
        () => SleepEntry.fromJson(json(quality: 6)),
        throwsFormatException,
      );
      expect(
        () => SleepEntry.fromJson(
          json(bedtime: 'not-a-date', wakeTime: 'also-not-a-date'),
        ),
        throwsFormatException,
      );
    });
  });

  group('MonthlySleepLog', () {
    test('sorts newest first and filters by wake-up date', () {
      final log = MonthlySleepLog(
        month: DateTime(2026, 12),
        entries: [
          sleep('older', DateTime(2026, 12, 1, 23), DateTime(2026, 12, 2, 7)),
          sleep('newer', DateTime(2026, 12, 3, 23), DateTime(2026, 12, 4, 7)),
        ],
      );

      expect(log.entries.first.id, 'newer');
      expect(log.entriesForDate(DateTime(2026, 12, 4)).single.id, 'newer');
      expect(log.entriesForDate(DateTime(2026, 12, 3)), isEmpty);
      expect(log.toJson()['month'], '2026-12');
    });

    test('fromJson skips only malformed entries', () {
      final log = MonthlySleepLog.fromJson({
        'month': '2026-12',
        'entries': [
          {
            'id': 'good',
            'bedtime': '2026-12-03T23:00:00.000Z',
            'wakeTime': '2026-12-04T07:00:00.000Z',
          },
          {
            'id': 'bad',
            'bedtime': '2026-12-04T07:00:00.000Z',
            'wakeTime': '2026-12-03T23:00:00.000Z',
          },
        ],
      }, month: DateTime(2026, 12));

      expect(log.entries.single.id, 'good');
    });
  });

  group('SleepTrend', () {
    test('de-duplicates nights by wake-up date', () {
      final trend = SleepTrend.fromEntries([
        sleep('early', DateTime(2026, 12, 3, 23), DateTime(2026, 12, 4, 6)),
        sleep('late', DateTime(2026, 12, 3, 23), DateTime(2026, 12, 4, 7)),
      ]);

      expect(trend.nights, hasLength(1));
      expect(trend.latest!.wakeTime, DateTime(2026, 12, 4, 7));
    });

    test('averages durations and compares against earlier nights', () {
      final trend = SleepTrend.fromEntries([
        sleep('a', DateTime(2026, 12, 1, 23), DateTime(2026, 12, 2, 6)),
        sleep('b', DateTime(2026, 12, 2, 23), DateTime(2026, 12, 3, 6, 30)),
        sleep('c', DateTime(2026, 12, 3, 23), DateTime(2026, 12, 4, 7)),
      ]);

      expect(trend.averageDurationMinutes, 450);
      expect(trend.latestDurationMinutes, 480);
      expect(trend.previousAverageDurationMinutes(7), 435);
      expect(trend.changeFromPreviousAverage(7), 45);
    });

    test('averages bedtimes with circular statistics', () {
      final trend = SleepTrend.fromEntries([
        sleep('a', DateTime(2026, 12, 2, 23, 50), DateTime(2026, 12, 3, 7)),
        sleep('b', DateTime(2026, 12, 4, 0, 10), DateTime(2026, 12, 4, 7)),
      ]);

      final stats = trend.bedtimeStats!;
      expect(stats.meanMinutes < 30 || stats.meanMinutes > 1410, isTrue);
      expect(stats.spreadMinutes, lessThan(30));
      expect(trend.wakeStats!.meanMinutes, closeTo(7 * 60, 1));
    });

    test('ignores unrated nights when averaging quality', () {
      final trend = SleepTrend.fromEntries([
        sleep(
          'a',
          DateTime(2026, 12, 2, 23),
          DateTime(2026, 12, 3, 7),
          quality: 3,
        ),
        sleep(
          'b',
          DateTime(2026, 12, 3, 23),
          DateTime(2026, 12, 4, 7),
          quality: 5,
        ),
        sleep('c', DateTime(2026, 12, 4, 23), DateTime(2026, 12, 5, 7)),
      ]);

      expect(trend.averageQuality, 4);
    });

    test('an empty trend has no statistics', () {
      final trend = SleepTrend.fromEntries(const <SleepEntry>[]);

      expect(trend.isEmpty, isTrue);
      expect(trend.latest, isNull);
      expect(trend.averageDurationMinutes, isNull);
      expect(trend.averageQuality, isNull);
      expect(trend.bedtimeStats, isNull);
      expect(trend.previousAverageDurationMinutes(7), isNull);
      expect(trend.changeFromPreviousAverage(7), isNull);
    });
  });

  group('sleep formatters', () {
    test('formats durations compactly', () {
      expect(formatSleepMinutes(462), '7h 42m');
      expect(formatSleepMinutes(480), '8h');
      expect(formatSleepMinutes(42), '42m');
      expect(formatSleepMinutes(0), '0m');
      expect(
        formatSleepDuration(const Duration(hours: 6, minutes: 5)),
        '6h 5m',
      );
    });

    test('formats clock times and signed minutes', () {
      expect(
        formatClockTimeMinutes(23 * 60 + 10),
        formatClockTime(DateTime(2000, 1, 1, 23, 10)),
      );
      expect(formatClockTimeMinutes(0), formatClockTime(DateTime(2000)));

      expect(formatSignedMinutes(18), '+18m');
      expect(formatSignedMinutes(-12), '−12m');
      expect(formatSignedMinutes(0), '0m');
      expect(formatSignedMinutes(14.6), '+15m');
    });
  });
}
