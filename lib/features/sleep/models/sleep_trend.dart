import 'dart:math' as math;

import 'package:junk_food_tracker/core/utils/date_key.dart';
import 'package:junk_food_tracker/features/sleep/models/sleep_entry.dart';

const int _minutesPerDay = 24 * 60;

/// One plotted night on the sleep chart.
class SleepNight {
  const SleepNight({
    required this.date,
    required this.bedtime,
    required this.wakeTime,
    required this.duration,
    this.quality,
  });

  /// Local midnight of the wake-up day.
  final DateTime date;

  /// Local bedtime instant.
  final DateTime bedtime;

  /// Local wake-up instant.
  final DateTime wakeTime;

  final Duration duration;

  /// Quality from 1 to 5 stars, when rated.
  final int? quality;

  double get hours => duration.inMinutes / 60;
}

/// Average and spread of a time of day, in minutes after midnight.
///
/// Both values use circular statistics so a bedtime near midnight does not
/// average out to midday.
class ClockTimeStats {
  const ClockTimeStats({
    required this.meanMinutes,
    required this.spreadMinutes,
  });

  /// Mean time of day in `[0, 1440)` minutes after midnight.
  final double meanMinutes;

  /// Standard deviation around the mean, in minutes.
  final double spreadMinutes;
}

/// Nightly sleep history with derived averages.
///
/// This is a pure value object: file access and UI live elsewhere. Entries are
/// de-duplicated by wake-up date (the latest wake time wins) and sorted oldest
/// first so the chart can plot them directly.
class SleepTrend {
  SleepTrend._(this.nights);

  factory SleepTrend.fromEntries(Iterable<SleepEntry> entries) {
    final byDate = <String, SleepEntry>{};
    for (final entry in entries) {
      final key = dateKey(entry.wakeTime);
      final existing = byDate[key];
      if (existing == null || entry.wakeTime.isAfter(existing.wakeTime)) {
        byDate[key] = entry;
      }
    }

    final sorted = byDate.values.toList()
      ..sort((a, b) => a.wakeTime.compareTo(b.wakeTime));

    return SleepTrend._(
      List.unmodifiable([
        for (final entry in sorted)
          SleepNight(
            date: dateOnly(entry.wakeTime),
            bedtime: entry.bedtime,
            wakeTime: entry.wakeTime,
            duration: entry.duration,
            quality: entry.quality,
          ),
      ]),
    );
  }

  /// Nights in ascending wake-date order.
  final List<SleepNight> nights;

  bool get isEmpty => nights.isEmpty;

  SleepNight? get latest => nights.isEmpty ? null : nights.last;

  int? get latestDurationMinutes => latest?.duration.inMinutes;

  /// Mean sleep duration across the selected range, in minutes.
  double? get averageDurationMinutes => _averageMinutes(0, nights.length);

  /// Mean star rating, or null when no night was rated.
  double? get averageQuality {
    final ratings = [
      for (final night in nights)
        if (night.quality != null) night.quality!,
    ];
    if (ratings.isEmpty) return null;
    return ratings.reduce((a, b) => a + b) / ratings.length;
  }

  /// Mean bedtime over the selected range.
  ClockTimeStats? get bedtimeStats => _clockStats(
    nights.map((night) => night.bedtime.hour * 60 + night.bedtime.minute),
  );

  /// Mean wake-up time over the selected range.
  ClockTimeStats? get wakeStats => _clockStats(
    nights.map((night) => night.wakeTime.hour * 60 + night.wakeTime.minute),
  );

  /// Mean duration of the [window] nights before the latest one.
  ///
  /// Returns null when there is no earlier night to compare against, so the UI
  /// can hide the comparison instead of showing a misleading zero.
  double? previousAverageDurationMinutes(int window) {
    if (window <= 0 || nights.length < 2) return null;

    final end = nights.length - 1;
    final start = end - window < 0 ? 0 : end - window;
    return _averageMinutes(start, end);
  }

  /// The latest night's duration minus the previous [window]-night average.
  double? changeFromPreviousAverage(int window) {
    final latestMinutes = latestDurationMinutes;
    final previousAverage = previousAverageDurationMinutes(window);
    if (latestMinutes == null || previousAverage == null) return null;
    return latestMinutes - previousAverage;
  }

  double? _averageMinutes(int start, int end) {
    if (end <= start) return null;
    var total = 0;
    for (var index = start; index < end; index++) {
      total += nights[index].duration.inMinutes;
    }
    return total / (end - start);
  }

  ClockTimeStats? _clockStats(Iterable<int> minutes) {
    final values = minutes.toList();
    if (values.isEmpty) return null;

    var sinSum = 0.0;
    var cosSum = 0.0;
    for (final value in values) {
      final angle = 2 * math.pi * value / _minutesPerDay;
      sinSum += math.sin(angle);
      cosSum += math.cos(angle);
    }

    var mean = math.atan2(sinSum, cosSum) * _minutesPerDay / (2 * math.pi);
    if (mean < 0) mean += _minutesPerDay;

    final resultant =
        math.sqrt(sinSum * sinSum + cosSum * cosSum) / values.length;
    final spread = resultant <= 0
        ? _minutesPerDay / 2
        : math.sqrt(-2 * math.log(resultant.clamp(0.0, 1.0))) *
              _minutesPerDay /
              (2 * math.pi);

    return ClockTimeStats(
      meanMinutes: mean,
      spreadMinutes: spread.clamp(0.0, _minutesPerDay / 2),
    );
  }
}
