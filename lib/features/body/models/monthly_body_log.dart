import 'package:junk_food_tracker/core/utils/date_key.dart';
import 'package:junk_food_tracker/features/body/models/body_entry.dart';

/// In-memory representation of one `logs/body/YYYY-MM.json` file.
class MonthlyBodyLog {
  MonthlyBodyLog({required DateTime month, List<BodyEntry> entries = const []})
    : month = monthOnly(month),
      entries = List.unmodifiable(
        List<BodyEntry>.of(entries)
          ..sort((a, b) => b.timestamp.compareTo(a.timestamp)),
      );

  factory MonthlyBodyLog.empty(DateTime month) => MonthlyBodyLog(month: month);

  factory MonthlyBodyLog.fromJson(
    Map<String, dynamic> json, {
    required DateTime month,
  }) {
    final rawEntries = json['entries'];
    final entries = <BodyEntry>[];

    if (rawEntries is List) {
      for (final rawEntry in rawEntries) {
        if (rawEntry is! Map) continue;
        try {
          entries.add(BodyEntry.fromJson(Map<String, dynamic>.from(rawEntry)));
        } on FormatException {
          // Skip only the malformed entry so one bad record cannot hide the
          // rest of the month's measurements.
        }
      }
    }

    return MonthlyBodyLog(month: month, entries: entries);
  }

  /// Local first day of the month this file belongs to.
  final DateTime month;

  /// Every entry in the month, sorted newest first.
  final List<BodyEntry> entries;

  /// Entries whose local timestamp falls on [date].
  List<BodyEntry> entriesForDate(DateTime date) => List.unmodifiable(
    entries.where((entry) => isSameDate(entry.timestamp, date)),
  );

  Map<String, dynamic> toJson() {
    return {
      'month': monthKey(month),
      'entries': entries.map((entry) => entry.toJson()).toList(),
    };
  }
}
