import 'package:junk_food_tracker/core/models/tracker_entry.dart';
import 'package:junk_food_tracker/core/utils/date_key.dart';

/// One day's body measurements.
///
/// Weight is always stored in kilograms and measurements in centimetres so the
/// vault stays consistent regardless of how the value was entered. Optional
/// fields are omitted from JSON when they are not known.
class BodyEntry implements TrackerEntry {
  const BodyEntry({
    required this.id,
    required this.timestamp,
    required this.weightKg,
    this.bodyFatPercent,
    this.waistCm,
    this.chestCm,
    this.armsCm,
    this.note,
  }) : assert(weightKg > 0, 'Weight must be above zero.'),
       assert(
         bodyFatPercent == null ||
             (bodyFatPercent >= 0 && bodyFatPercent <= 100),
         'Body fat must be between 0 and 100 percent.',
       ),
       assert(waistCm == null || waistCm > 0),
       assert(chestCm == null || chestCm > 0),
       assert(armsCm == null || armsCm > 0);

  factory BodyEntry.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final timestamp = json['timestamp'];
    final weight = json['weightKg'];

    if (id is! String || timestamp is! String || weight is! num) {
      throw const FormatException('Invalid body entry fields.');
    }

    final parsedTimestamp = DateTime.tryParse(timestamp);
    if (parsedTimestamp == null) {
      throw FormatException('Invalid body entry timestamp: $timestamp');
    }

    final parsedWeight = weight.toDouble();
    if (parsedWeight <= 0) {
      throw const FormatException('Invalid body entry weight.');
    }

    final bodyFat = _optionalDouble(json, 'bodyFatPercent');
    if (bodyFat != null && (bodyFat < 0 || bodyFat > 100)) {
      throw const FormatException('Invalid body entry body fat.');
    }

    final waist = _optionalDouble(json, 'waistCm');
    final chest = _optionalDouble(json, 'chestCm');
    final arms = _optionalDouble(json, 'armsCm');
    for (final value in [waist, chest, arms]) {
      if (value != null && value <= 0) {
        throw const FormatException('Invalid body entry measurement.');
      }
    }

    final note = json['note'];
    if (note != null && note is! String) {
      throw const FormatException('Invalid body entry note.');
    }

    return BodyEntry(
      id: id,
      timestamp: parsedTimestamp.toLocal(),
      weightKg: parsedWeight,
      bodyFatPercent: bodyFat,
      waistCm: waist,
      chestCm: chest,
      armsCm: arms,
      note: note as String?,
    );
  }

  @override
  final String id;

  @override
  final DateTime timestamp;

  /// Body weight in kilograms.
  final double weightKg;

  /// Body fat as a percentage (0-100), when known.
  final double? bodyFatPercent;

  /// Waist circumference in centimetres, when known.
  final double? waistCm;

  /// Chest circumference in centimetres, when known.
  final double? chestCm;

  /// Arm circumference in centimetres, when known.
  final double? armsCm;

  /// Optional free-form note.
  final String? note;

  /// Local midnight for the day this entry belongs to.
  DateTime get date => dateOnly(timestamp);

  BodyEntry copyWith({
    String? id,
    DateTime? timestamp,
    double? weightKg,
    double? bodyFatPercent,
    double? waistCm,
    double? chestCm,
    double? armsCm,
    String? note,
  }) {
    return BodyEntry(
      id: id ?? this.id,
      timestamp: timestamp ?? this.timestamp,
      weightKg: weightKg ?? this.weightKg,
      bodyFatPercent: bodyFatPercent ?? this.bodyFatPercent,
      waistCm: waistCm ?? this.waistCm,
      chestCm: chestCm ?? this.chestCm,
      armsCm: armsCm ?? this.armsCm,
      note: note ?? this.note,
    );
  }

  @override
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'timestamp': timestamp.toUtc().toIso8601String(),
      'weightKg': weightKg,
      if (bodyFatPercent != null) 'bodyFatPercent': bodyFatPercent,
      if (waistCm != null) 'waistCm': waistCm,
      if (chestCm != null) 'chestCm': chestCm,
      if (armsCm != null) 'armsCm': armsCm,
      if (note != null && note!.trim().isNotEmpty) 'note': note!.trim(),
    };
  }

  static double? _optionalDouble(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value == null) return null;
    if (value is! num) {
      throw FormatException('Invalid body entry $key.');
    }
    return value.toDouble();
  }
}
