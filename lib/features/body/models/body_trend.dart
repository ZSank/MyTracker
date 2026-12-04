import 'package:junk_food_tracker/core/utils/date_key.dart';
import 'package:junk_food_tracker/features/body/models/body_entry.dart';

/// One plotted point on the weight chart.
class WeightTrendPoint {
  const WeightTrendPoint({
    required this.date,
    required this.weightKg,
    required this.smoothedKg,
  });

  /// Local midnight of the weigh-in.
  final DateTime date;

  /// The value the user entered.
  final double weightKg;

  /// Exponentially smoothed weight, which removes water-weight noise.
  final double smoothedKg;
}

/// Smoothed weight history derived from [BodyEntry] values.
///
/// This is a pure value object: file access and UI live elsewhere, so the
/// calculations are easy to test. Entries are de-duplicated by day (the latest
/// timestamp wins) and then smoothed with an exponentially weighted moving
/// average.
class BodyTrend {
  BodyTrend._({
    required this.entries,
    required this.points,
    required this.smoothing,
  });

  factory BodyTrend.fromEntries(
    Iterable<BodyEntry> entries, {
    double smoothing = 0.1,
  }) {
    assert(smoothing > 0 && smoothing <= 1, 'Smoothing must be in (0, 1].');

    final byDate = <String, BodyEntry>{};
    for (final entry in entries) {
      final key = dateKey(entry.timestamp);
      final existing = byDate[key];
      if (existing == null || entry.timestamp.isAfter(existing.timestamp)) {
        byDate[key] = entry;
      }
    }

    final sorted = byDate.values.toList()
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));

    final points = <WeightTrendPoint>[];
    double? smoothed;
    for (final entry in sorted) {
      smoothed = smoothed == null
          ? entry.weightKg
          : smoothed + smoothing * (entry.weightKg - smoothed);
      points.add(
        WeightTrendPoint(
          date: dateOnly(entry.timestamp),
          weightKg: entry.weightKg,
          smoothedKg: smoothed,
        ),
      );
    }

    return BodyTrend._(
      entries: List.unmodifiable(sorted),
      points: List.unmodifiable(points),
      smoothing: smoothing,
    );
  }

  /// De-duplicated entries in ascending date order.
  final List<BodyEntry> entries;

  /// Chart points in ascending date order.
  final List<WeightTrendPoint> points;

  /// The EWMA smoothing factor (0.1 keeps roughly a 10-day memory).
  final double smoothing;

  bool get isEmpty => points.isEmpty;

  WeightTrendPoint? get latest => points.isEmpty ? null : points.last;

  double? get latestWeightKg => latest?.weightKg;

  double? get latestSmoothedKg => latest?.smoothedKg;

  /// The most recent body fat value, scanning back past days without one.
  double? get latestBodyFatPercent =>
      _latestValue((entry) => entry.bodyFatPercent);

  /// The most recent waist measurement, scanning back past days without one.
  double? get latestWaistCm => _latestValue((entry) => entry.waistCm);

  /// The most recent chest measurement, scanning back past days without one.
  double? get latestChestCm => _latestValue((entry) => entry.chestCm);

  /// The most recent arm measurement, scanning back past days without one.
  double? get latestArmsCm => _latestValue((entry) => entry.armsCm);

  /// Smoothed change over the last [days] days.
  ///
  /// Returns `null` when the history does not reach back that far, so callers
  /// can fall back to [changeSinceFirst] instead of showing a misleading value.
  double? changeOverDays(int days) {
    final last = latest;
    if (last == null) return null;

    final cutoff = DateTime(
      last.date.year,
      last.date.month,
      last.date.day - days,
    );
    WeightTrendPoint? base;
    for (final point in points) {
      if (point.date.isAfter(cutoff)) break;
      base = point;
    }

    if (base == null) return null;
    return last.smoothedKg - base.smoothedKg;
  }

  /// Smoothed change between the first and latest weigh-in.
  double? get changeSinceFirst {
    if (points.length < 2) return null;
    return points.last.smoothedKg - points.first.smoothedKg;
  }

  double? _latestValue(double? Function(BodyEntry entry) read) {
    for (var index = entries.length - 1; index >= 0; index--) {
      final value = read(entries[index]);
      if (value != null) return value;
    }
    return null;
  }
}
