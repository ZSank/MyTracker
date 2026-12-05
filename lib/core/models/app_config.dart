/// Which meal a reminder belongs to.
enum MealReminderType { breakfast, lunch, dinner }

/// A time-of-day reminder for one meal.
class MealReminder {
  const MealReminder({
    required this.enabled,
    required this.hour,
    required this.minute,
  });

  factory MealReminder.fromJson(
    Object? json, {
    required MealReminder fallback,
  }) {
    if (json is! Map) return fallback;
    final enabled = json['enabled'];
    final hour = json['hour'];
    final minute = json['minute'];
    return MealReminder(
      enabled: enabled is bool ? enabled : fallback.enabled,
      hour: hour is int && hour >= 0 && hour <= 23 ? hour : fallback.hour,
      minute: minute is int && minute >= 0 && minute <= 59
          ? minute
          : fallback.minute,
    );
  }

  final bool enabled;
  final int hour;
  final int minute;

  MealReminder copyWith({bool? enabled, int? hour, int? minute}) {
    return MealReminder(
      enabled: enabled ?? this.enabled,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
    );
  }

  Map<String, dynamic> toJson() {
    return {'enabled': enabled, 'hour': hour, 'minute': minute};
  }
}

/// Contents of `config.json`.
///
/// This object is loaded once at startup, kept in memory by [TrackerState] and
/// written back asynchronously whenever a setting changes.
class AppConfig {
  AppConfig({
    required this.vaultVersion,
    required this.dailyCalorieGoal,
    required List<String> junkFoodCategories,
    required List<String> foodCategories,
    required List<String> enabledModules,
    this.dailyReminderEnabled = false,
    this.dailyReminderHour = defaultReminderHour,
    this.dailyReminderMinute = defaultReminderMinute,
    this.sleepLogReminderEnabled = true,
    this.breakfastReminder = defaultBreakfastReminder,
    this.lunchReminder = defaultLunchReminder,
    this.dinnerReminder = defaultDinnerReminder,
  }) : junkFoodCategories = List.unmodifiable(junkFoodCategories),
       foodCategories = List.unmodifiable(foodCategories),
       enabledModules = List.unmodifiable(enabledModules);

  factory AppConfig.defaults() {
    return AppConfig(
      vaultVersion: currentVaultVersion,
      dailyCalorieGoal: 2200,
      junkFoodCategories: const ['Junk', 'Fast Food', 'Sweets'],
      foodCategories: const [
        'Healthy',
        'Junk',
        'Protein',
        'Snacks',
        'Beverages',
      ],
      enabledModules: const ['food'],
    );
  }

  factory AppConfig.fromJson(Map<String, dynamic> json) {
    final defaults = AppConfig.defaults();
    final calorieGoal = json['dailyCalorieGoal'];
    final vaultVersion = json['vaultVersion'];
    final reminderEnabled = json['dailyReminderEnabled'];
    final reminderHour = json['dailyReminderHour'];
    final reminderMinute = json['dailyReminderMinute'];
    final sleepLogReminderEnabled = json['sleepLogReminderEnabled'];
    return AppConfig(
      vaultVersion: vaultVersion is int ? vaultVersion : defaults.vaultVersion,
      dailyCalorieGoal: calorieGoal is int && calorieGoal > 0
          ? calorieGoal
          : defaults.dailyCalorieGoal,
      junkFoodCategories:
          _stringList(json['junkFoodCategories']) ??
          defaults.junkFoodCategories,
      foodCategories:
          _stringList(json['foodCategories']) ?? defaults.foodCategories,
      enabledModules:
          _stringList(json['enabledModules']) ?? defaults.enabledModules,
      dailyReminderEnabled: reminderEnabled is bool
          ? reminderEnabled
          : defaults.dailyReminderEnabled,
      dailyReminderHour: reminderHour is int && _isValidHour(reminderHour)
          ? reminderHour
          : defaults.dailyReminderHour,
      dailyReminderMinute:
          reminderMinute is int && _isValidMinute(reminderMinute)
          ? reminderMinute
          : defaults.dailyReminderMinute,
      sleepLogReminderEnabled: sleepLogReminderEnabled is bool
          ? sleepLogReminderEnabled
          : defaults.sleepLogReminderEnabled,
      breakfastReminder: MealReminder.fromJson(
        json['breakfastReminder'],
        fallback: defaults.breakfastReminder,
      ),
      lunchReminder: MealReminder.fromJson(
        json['lunchReminder'],
        fallback: defaults.lunchReminder,
      ),
      dinnerReminder: MealReminder.fromJson(
        json['dinnerReminder'],
        fallback: defaults.dinnerReminder,
      ),
    );
  }

  static const int currentVaultVersion = 1;
  static const int defaultReminderHour = 21;
  static const int defaultReminderMinute = 0;
  static const MealReminder defaultBreakfastReminder = MealReminder(
    enabled: false,
    hour: 8,
    minute: 0,
  );
  static const MealReminder defaultLunchReminder = MealReminder(
    enabled: false,
    hour: 13,
    minute: 0,
  );
  static const MealReminder defaultDinnerReminder = MealReminder(
    enabled: false,
    hour: 19,
    minute: 0,
  );

  final int vaultVersion;
  final int dailyCalorieGoal;
  final List<String> junkFoodCategories;
  final List<String> foodCategories;
  final List<String> enabledModules;

  /// Whether the app posts a daily notification with the day's calorie total.
  final bool dailyReminderEnabled;

  /// Hour of the daily reminder (0-23).
  final int dailyReminderHour;

  /// Minute of the daily reminder (0-59).
  final int dailyReminderMinute;

  /// Breakfast prompt settings.
  final MealReminder breakfastReminder;

  /// Lunch prompt settings.
  final MealReminder lunchReminder;

  /// Dinner prompt settings.
  final MealReminder dinnerReminder;

  /// Whether the home screen shows a flag to log today's missing sleep.
  final bool sleepLogReminderEnabled;

  MealReminder reminderFor(MealReminderType type) {
    return switch (type) {
      MealReminderType.breakfast => breakfastReminder,
      MealReminderType.lunch => lunchReminder,
      MealReminderType.dinner => dinnerReminder,
    };
  }

  bool isJunkCategory(String category) => junkFoodCategories.contains(category);

  AppConfig copyWith({
    int? vaultVersion,
    int? dailyCalorieGoal,
    List<String>? junkFoodCategories,
    List<String>? foodCategories,
    List<String>? enabledModules,
    bool? dailyReminderEnabled,
    int? dailyReminderHour,
    int? dailyReminderMinute,
    MealReminder? breakfastReminder,
    MealReminder? lunchReminder,
    MealReminder? dinnerReminder,
    bool? sleepLogReminderEnabled,
  }) {
    return AppConfig(
      vaultVersion: vaultVersion ?? this.vaultVersion,
      dailyCalorieGoal: dailyCalorieGoal ?? this.dailyCalorieGoal,
      junkFoodCategories: junkFoodCategories ?? this.junkFoodCategories,
      foodCategories: foodCategories ?? this.foodCategories,
      enabledModules: enabledModules ?? this.enabledModules,
      dailyReminderEnabled: dailyReminderEnabled ?? this.dailyReminderEnabled,
      dailyReminderHour: dailyReminderHour ?? this.dailyReminderHour,
      dailyReminderMinute: dailyReminderMinute ?? this.dailyReminderMinute,
      breakfastReminder: breakfastReminder ?? this.breakfastReminder,
      lunchReminder: lunchReminder ?? this.lunchReminder,
      dinnerReminder: dinnerReminder ?? this.dinnerReminder,
      sleepLogReminderEnabled:
          sleepLogReminderEnabled ?? this.sleepLogReminderEnabled,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'vaultVersion': vaultVersion,
      'dailyCalorieGoal': dailyCalorieGoal,
      'junkFoodCategories': junkFoodCategories,
      'foodCategories': foodCategories,
      'enabledModules': enabledModules,
      'dailyReminderEnabled': dailyReminderEnabled,
      'dailyReminderHour': dailyReminderHour,
      'dailyReminderMinute': dailyReminderMinute,
      'breakfastReminder': breakfastReminder.toJson(),
      'lunchReminder': lunchReminder.toJson(),
      'dinnerReminder': dinnerReminder.toJson(),
      'sleepLogReminderEnabled': sleepLogReminderEnabled,
    };
  }

  static bool _isValidHour(int hour) => hour >= 0 && hour <= 23;

  static bool _isValidMinute(int minute) => minute >= 0 && minute <= 59;

  static List<String>? _stringList(Object? value) {
    if (value is! List) return null;
    return value.whereType<String>().toList(growable: false);
  }
}
