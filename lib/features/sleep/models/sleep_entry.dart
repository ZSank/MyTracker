import 'package:junk_food_tracker/core/models/tracker_entry.dart';
import 'package:junk_food_tracker/core/utils/date_key.dart';

/// One night's sleep.
///
/// A night is assigned to the morning the user woke up, so a 2 a.m. bedtime
/// still belongs to the following day's log. Bedtime and wake time are stored
/// as absolute instants, which keeps durations correct across DST changes and
/// lets the UI rebuild them without storing a derived duration.
class SleepEntry implements TrackerEntry {
  SleepEntry({
    required this.id,
    required this.bedtime,
    required this.wakeTime,
    this.quality,
    this.note,
  }) : assert(wakeTime.isAfter(bedtime), 'Wake time must be after bedtime.'),
       assert(
         wakeTime.difference(bedtime) <= const Duration(hours: 24),
         'Sleep cannot last longer than 24 hours.',
       ),
       assert(
         quality == null || (quality >= 1 && quality <= 5),
         'Quality must be between 1 and 5 stars.',
       );

  factory SleepEntry.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final bedtime = json['bedtime'];
    final wakeTime = json['wakeTime'];

    if (id is! String || bedtime is! String || wakeTime is! String) {
      throw const FormatException('Invalid sleep entry fields.');
    }

    final parsedBedtime = DateTime.tryParse(bedtime);
    if (parsedBedtime == null) {
      throw FormatException('Invalid sleep entry bedtime: $bedtime');
    }
    final parsedWakeTime = DateTime.tryParse(wakeTime);
    if (parsedWakeTime == null) {
      throw FormatException('Invalid sleep entry wake time: $wakeTime');
    }

    final duration = parsedWakeTime.difference(parsedBedtime);
    if (duration <= Duration.zero || duration > const Duration(hours: 24)) {
      throw const FormatException('Invalid sleep entry duration.');
    }

    final quality = json['quality'];
    int? parsedQuality;
    if (quality != null) {
      if (quality is! num) {
        throw const FormatException('Invalid sleep entry quality.');
      }
      final value = quality.toDouble();
      if (value != value.roundToDouble() || value < 1 || value > 5) {
        throw const FormatException('Invalid sleep entry quality.');
      }
      parsedQuality = value.toInt();
    }

    final note = json['note'];
    if (note != null && note is! String) {
      throw const FormatException('Invalid sleep entry note.');
    }

    return SleepEntry(
      id: id,
      bedtime: parsedBedtime.toLocal(),
      wakeTime: parsedWakeTime.toLocal(),
      quality: parsedQuality,
      note: note as String?,
    );
  }

  @override
  final String id;

  /// When the user went to sleep.
  final DateTime bedtime;

  /// When the user woke up. This determines which day the night belongs to.
  final DateTime wakeTime;

  /// Sleep quality from 1 to 5 stars, when rated.
  final int? quality;

  /// Optional free-form note.
  final String? note;

  /// How long the user slept.
  Duration get duration => wakeTime.difference(bedtime);

  /// Canonical timestamp for the shared tracker contract: the wake-up instant.
  @override
  DateTime get timestamp => wakeTime;

  /// Local midnight of the wake-up day.
  DateTime get date => dateOnly(wakeTime);

  int get durationMinutes => duration.inMinutes;

  SleepEntry copyWith({
    String? id,
    DateTime? bedtime,
    DateTime? wakeTime,
    int? quality,
    String? note,
  }) {
    return SleepEntry(
      id: id ?? this.id,
      bedtime: bedtime ?? this.bedtime,
      wakeTime: wakeTime ?? this.wakeTime,
      quality: quality ?? this.quality,
      note: note ?? this.note,
    );
  }

  @override
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'bedtime': bedtime.toUtc().toIso8601String(),
      'wakeTime': wakeTime.toUtc().toIso8601String(),
      if (quality != null) 'quality': quality,
      if (note != null && note!.trim().isNotEmpty) 'note': note!.trim(),
    };
  }
}
