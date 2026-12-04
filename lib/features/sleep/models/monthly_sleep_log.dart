import 'package:junk_food_tracker/core/utils/date_key.dart';
import 'package:junk_food_tracker/features/sleep/models/sleep_entry.dart';

/// In-memory representation of one `logs/sleep/YYYY-MM.json` file.
class MonthlySleepLog {
  MonthlySleepLog({
    required DateTime month,
    List<SleepEntry> entries = const [],
  }) : month = monthOnly(month),
       entries = List.unmodifiable(
         List<SleepEntry>.of(entries)
           ..sort((a, b) => b.wakeTime.compareTo(a.wakeTime)),
       );

  factory MonthlySleepLog.empty(DateTime month) =>
      MonthlySleepLog(month: month);

  factory MonthlySleepLog.fromJson(
    Map<String, dynamic> json, {
    required DateTime month,
  }) {
    final rawEntries = json['entries'];
    final entries = <SleepEntry>[];

    if (rawEntries is List) {
      for (final rawEntry in rawEntries) {
        if (rawEntry is! Map) continue;
        try {
          entries.add(SleepEntry.fromJson(Map<String, dynamic>.from(rawEntry)));
        } on FormatException {
          // Skip only the malformed entry so one bad record cannot hide the
          // rest of the month's nights.
        }
      }
    }

    return MonthlySleepLog(month: month, entries: entries);
  }

  /// Local first day of the month this file belongs to.
  final DateTime month;

  /// Every night in the month, sorted by wake time, newest first.
  final List<SleepEntry> entries;

  /// Nights whose wake-up date is [date].
  List<SleepEntry> entriesForDate(DateTime date) => List.unmodifiable(
    entries.where((entry) => isSameDate(entry.wakeTime, date)),
  );

  Map<String, dynamic> toJson() {
    return {
      'month': monthKey(month),
      'entries': entries.map((entry) => entry.toJson()).toList(),
    };
  }
}
