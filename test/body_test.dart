import 'package:flutter_test/flutter_test.dart';
import 'package:junk_food_tracker/features/body/models/body_entry.dart';
import 'package:junk_food_tracker/features/body/models/body_trend.dart';
import 'package:junk_food_tracker/features/body/models/monthly_body_log.dart';

void main() {
  group('BodyEntry', () {
    test('toJson and fromJson round-trip every field', () {
      final entry = BodyEntry(
        id: 'body-1',
        timestamp: DateTime(2026, 12, 4, 7, 30),
        weightKg: 72.4,
        bodyFatPercent: 18.5,
        waistCm: 80,
        chestCm: 95.5,
        armsCm: 32,
        note: 'Morning, after bathroom',
      );

      final restored = BodyEntry.fromJson(entry.toJson());

      expect(restored.id, entry.id);
      expect(restored.weightKg, 72.4);
      expect(restored.bodyFatPercent, 18.5);
      expect(restored.waistCm, 80);
      expect(restored.chestCm, 95.5);
      expect(restored.armsCm, 32);
      expect(restored.note, 'Morning, after bathroom');
      expect(restored.timestamp.toUtc(), entry.timestamp.toUtc());
    });

    test('optional fields are omitted from JSON when unknown', () {
      final entry = BodyEntry(
        id: 'body-2',
        timestamp: DateTime(2026, 12, 4, 7),
        weightKg: 72,
      );

      final json = entry.toJson();

      expect(json.containsKey('bodyFatPercent'), isFalse);
      expect(json.containsKey('waistCm'), isFalse);
      expect(json.containsKey('note'), isFalse);
    });

    test('rejects invalid values', () {
      Map<String, dynamic> json({Object? weight, Object? bodyFat}) => {
        'id': 'body-3',
        'timestamp': '2026-12-04T07:00:00Z',
        'weightKg': weight,
        'bodyFatPercent': ?bodyFat,
      };

      expect(() => BodyEntry.fromJson(json(weight: 0)), throwsFormatException);
      expect(
        () => BodyEntry.fromJson(json(weight: 72, bodyFat: 101)),
        throwsFormatException,
      );
      expect(
        () => BodyEntry.fromJson({
          'id': 'body-3',
          'timestamp': 'not-a-date',
          'weightKg': 72,
        }),
        throwsFormatException,
      );
    });
  });

  group('MonthlyBodyLog', () {
    test('sorts newest first and filters by date', () {
      final log = MonthlyBodyLog(
        month: DateTime(2026, 12),
        entries: [
          BodyEntry(
            id: 'older',
            timestamp: DateTime(2026, 12, 1, 7),
            weightKg: 73,
          ),
          BodyEntry(
            id: 'newer',
            timestamp: DateTime(2026, 12, 4, 7),
            weightKg: 72,
          ),
        ],
      );

      expect(log.entries.first.id, 'newer');
      expect(log.entriesForDate(DateTime(2026, 12, 1)).single.id, 'older');
      expect(log.toJson()['month'], '2026-12');
    });
  });

  group('BodyTrend', () {
    test('smooths weights with an EWMA', () {
      final trend = BodyTrend.fromEntries([
        BodyEntry(id: 'a', timestamp: DateTime(2026, 12, 1, 7), weightKg: 70),
        BodyEntry(id: 'b', timestamp: DateTime(2026, 12, 2, 7), weightKg: 72),
      ], smoothing: 0.5);

      expect(trend.points.map((point) => point.smoothedKg), [70, 71]);
      expect(trend.latestWeightKg, 72);
      expect(trend.latestSmoothedKg, 71);
      expect(trend.changeOverDays(1), 1);
    });

    test('keeps one point per day and finds the latest known body fat', () {
      final trend = BodyTrend.fromEntries([
        BodyEntry(
          id: 'a',
          timestamp: DateTime(2026, 12, 1, 7),
          weightKg: 70,
          bodyFatPercent: 20,
        ),
        BodyEntry(
          id: 'b',
          timestamp: DateTime(2026, 12, 1, 20),
          weightKg: 71,
          bodyFatPercent: 19.5,
        ),
        BodyEntry(id: 'c', timestamp: DateTime(2026, 12, 2, 7), weightKg: 72),
      ]);

      expect(trend.points, hasLength(2));
      expect(trend.points.first.weightKg, 71);
      expect(trend.latestBodyFatPercent, 19.5);
      expect(trend.latestWaistCm, isNull);
    });

    test('change over a window falls back when history is too short', () {
      final trend = BodyTrend.fromEntries([
        BodyEntry(id: 'a', timestamp: DateTime(2026, 12, 1, 7), weightKg: 70),
        BodyEntry(id: 'b', timestamp: DateTime(2026, 12, 2, 7), weightKg: 72),
      ]);

      expect(trend.changeOverDays(30), isNull);
      expect(trend.changeSinceFirst, isNotNull);
      expect(trend.changeSinceFirst! > 0, isTrue);
    });
  });
}
