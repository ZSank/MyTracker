import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:junk_food_tracker/core/models/app_config.dart';
import 'package:junk_food_tracker/core/state/tracker_state.dart';
import 'package:junk_food_tracker/core/utils/date_key.dart';
import 'package:junk_food_tracker/shared/utils/formatters.dart';
import 'package:timezone/data/latest.dart' as timezone_data;
import 'package:timezone/timezone.dart' as tz;

/// Schedules the daily calorie summary notification.
///
/// Flutter's local notifications cannot run app code at fire time, so the
/// service schedules one notification per day for the next week and refreshes
/// them whenever the tracker state changes. The body therefore always reflects
/// the latest total known to the app.
class CalorieReminderService {
  CalorieReminderService._();

  static final CalorieReminderService instance = CalorieReminderService._();

  static const int _dailyNotificationBase = 7300;
  static const int _breakfastNotificationBase = 7400;
  static const int _lunchNotificationBase = 7500;
  static const int _dinnerNotificationBase = 7600;

  /// Rebuilds the schedule for this many days, including today.
  static const int _daysAhead = 30;

  static const String _channelId = 'daily_calorie_summary';
  static const String _channelName = 'Daily calorie summary';
  static const String _channelDescription =
      'Shows the calories logged for the day.';

  static const String _mealChannelId = 'meal_reminders';
  static const String _mealChannelName = 'Meal reminders';
  static const String _mealChannelDescription =
      'Prompts to log breakfast, lunch, and dinner.';

  static const NotificationDetails _dailyDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDescription,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      category: AndroidNotificationCategory.reminder,
    ),
  );

  static const NotificationDetails _mealDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      _mealChannelId,
      _mealChannelName,
      channelDescription: _mealChannelDescription,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      category: AndroidNotificationCategory.reminder,
    ),
  );

  static const MethodChannel _settingsChannel = MethodChannel(
    'stride_tracker/settings',
  );

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  Future<void>? _initializing;
  bool _syncing = false;
  bool _resyncRequested = false;
  String? _lastSignature;
  TrackerState? _state;

  /// Prepares the notification plugin, channel, and local timezone.
  ///
  /// Safe to call more than once. No-op on non-Android hosts so widget tests
  /// can pump the app without platform channels.
  Future<void> initialize() {
    if (_initialized || !Platform.isAndroid) return Future<void>.value();
    return _initializing ??= _initializeOnce();
  }

  Future<void> _initializeOnce() async {
    try {
      timezone_data.initializeTimeZones();
      tz.setLocalLocation(await _resolveLocalLocation());

      const initializationSettings = InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_calorie'),
      );
      await _plugin.initialize(settings: initializationSettings);

      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      try {
        await android?.createNotificationChannel(
          const AndroidNotificationChannel(
            _channelId,
            _channelName,
            description: _channelDescription,
            importance: Importance.defaultImportance,
          ),
        );
      } catch (error) {
        // The channel is also created when the first notification is
        // scheduled, so this must not block reminders or permission prompts.
        debugPrint('Could not create the calorie reminder channel: $error');
      }

      try {
        await android?.createNotificationChannel(
          const AndroidNotificationChannel(
            _mealChannelId,
            _mealChannelName,
            description: _mealChannelDescription,
            importance: Importance.defaultImportance,
          ),
        );
      } catch (error) {
        debugPrint('Could not create the meal reminder channel: $error');
      }

      _initialized = true;
      _handleStateChanged();
    } catch (error) {
      debugPrint('Could not initialize daily calorie reminders: $error');
    } finally {
      _initializing = null;
    }
  }

  /// Resolves the device's timezone, falling back to its current UTC offset.
  ///
  /// Some devices report a fixed offset such as `GMT+05:30` instead of an IANA
  /// name, which the timezone database cannot look up. The fallback keeps
  /// reminder scheduling (and the permission prompt) working there.
  Future<tz.Location> _resolveLocalLocation() async {
    try {
      final localTimezone = await FlutterTimezone.getLocalTimezone();
      return tz.getLocation(localTimezone.identifier);
    } catch (error) {
      debugPrint(
        'Could not resolve the local timezone, using the device offset: $error',
      );
      final now = DateTime.now();
      return tz.Location('device', const [], const [], [
        tz.TimeZone(
          now.timeZoneOffset,
          isDst: false,
          abbreviation: now.timeZoneName,
        ),
      ]);
    }
  }

  /// Opens this app's notification settings so a denied permission can be
  /// re-enabled even when Android no longer shows the system prompt.
  Future<void> openNotificationSettings() async {
    if (!Platform.isAndroid) return;
    try {
      await _settingsChannel.invokeMethod<void>('openNotificationSettings');
    } catch (error) {
      debugPrint('Could not open notification settings: $error');
    }
  }

  /// Listens to [state] so the schedule follows config and calorie changes.
  void attach(TrackerState state) {
    if (identical(_state, state)) return;
    _state?.removeListener(_handleStateChanged);
    _state = state;
    state.addListener(_handleStateChanged);
    _handleStateChanged();
  }

  /// Asks for the Android 13+ notification permission.
  ///
  /// Returns `true` when notifications can be shown. Scheduling setup is not a
  /// prerequisite: the permission prompt can still be shown when the plugin
  /// initialization had trouble, so a scheduling failure never makes the
  /// toggle claim notifications are blocked.
  Future<bool> requestPermission() async {
    if (!Platform.isAndroid) return true;

    await initialize();

    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return true;

    try {
      // Already allowed (including Android 12 and older) means no prompt is
      // needed and reminders can be scheduled right away.
      final alreadyEnabled = await android.areNotificationsEnabled();
      if (alreadyEnabled == true) return true;

      final granted = await android.requestNotificationsPermission();
      if (granted == true) return true;

      // A null result means the platform could not answer. Trust the
      // app-level notification setting instead of reporting a block.
      if (granted == null) {
        return await android.areNotificationsEnabled() ?? true;
      }

      // The user may have denied the system prompt; only report blocked when
      // notifications are actually disabled for the app.
      return await android.areNotificationsEnabled() ?? false;
    } catch (error) {
      debugPrint('Could not request notification permission: $error');
      try {
        return await android.areNotificationsEnabled() ?? false;
      } catch (_) {
        return false;
      }
    }
  }

  /// Rewrites the scheduled notifications when the tracker values changed.
  Future<void> syncNow(TrackerState state) async {
    if (!Platform.isAndroid || !_initialized || !state.isReady) return;
    if (_syncing) {
      _resyncRequested = true;
      return;
    }

    _syncing = true;
    try {
      do {
        _resyncRequested = false;
        await _syncOnce(state);
      } while (_resyncRequested);
    } finally {
      _syncing = false;
    }
  }

  void _handleStateChanged() {
    final state = _state;
    if (state == null || !state.isReady) return;
    unawaited(syncNow(state));
  }

  Future<void> _syncOnce(TrackerState state) async {
    final signature = _signatureFor(state);
    if (signature == _lastSignature) return;

    try {
      await _cancelScheduled();
      if (state.config.dailyReminderEnabled) {
        await _schedule(state);
      }
      _lastSignature = signature;
    } catch (error) {
      debugPrint('Could not update daily calorie reminders: $error');
    }
  }

  String _signatureFor(TrackerState state) {
    final config = state.config;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final signature = StringBuffer()
      ..write(config.dailyReminderEnabled)
      ..write('|')
      ..write(config.dailyReminderHour)
      ..write(':')
      ..write(config.dailyReminderMinute)
      ..write('|')
      ..write(config.dailyCalorieGoal);

    _writeMealSignature(signature, config.breakfastReminder);
    _writeMealSignature(signature, config.lunchReminder);
    _writeMealSignature(signature, config.dinnerReminder);

    for (var offset = 0; offset < _daysAhead; offset++) {
      final day = DateTime(today.year, today.month, today.day + offset);
      signature
        ..write('|')
        ..write(dateKey(day))
        ..write(':')
        ..write(_totalForDate(state, day));
    }
    return signature.toString();
  }

  void _writeMealSignature(StringBuffer buffer, MealReminder reminder) {
    buffer
      ..write('|')
      ..write(reminder.enabled)
      ..write(':')
      ..write(reminder.hour)
      ..write(':')
      ..write(reminder.minute);
  }

  Future<void> _cancelScheduled() async {
    // Clears every pending reminder, including ids left behind by older
    // builds that only scheduled the daily summary.
    await _plugin.cancelAllPendingNotifications();
  }

  Future<void> _schedule(TrackerState state) async {
    final config = state.config;
    final now = tz.TZDateTime.now(tz.local);
    final today = DateTime(now.year, now.month, now.day);

    if (config.dailyReminderEnabled) {
      await _scheduleDailySummary(state, now, today);
    }

    await _scheduleMealReminder(
      type: MealReminderType.breakfast,
      reminder: config.breakfastReminder,
      baseId: _breakfastNotificationBase,
      now: now,
      today: today,
    );
    await _scheduleMealReminder(
      type: MealReminderType.lunch,
      reminder: config.lunchReminder,
      baseId: _lunchNotificationBase,
      now: now,
      today: today,
    );
    await _scheduleMealReminder(
      type: MealReminderType.dinner,
      reminder: config.dinnerReminder,
      baseId: _dinnerNotificationBase,
      now: now,
      today: today,
    );
  }

  Future<void> _scheduleDailySummary(
    TrackerState state,
    tz.TZDateTime now,
    DateTime today,
  ) async {
    final config = state.config;
    for (var offset = 0; offset < _daysAhead; offset++) {
      final day = DateTime(today.year, today.month, today.day + offset);
      final scheduledDate = tz.TZDateTime(
        tz.local,
        day.year,
        day.month,
        day.day,
        config.dailyReminderHour,
        config.dailyReminderMinute,
      );
      if (!scheduledDate.isAfter(now)) continue;

      final total = _totalForDate(state, day);
      final goal = config.dailyCalorieGoal;
      final calories = goal > 0
          ? '${formatNumber(total)} of ${formatNumber(goal)} kcal'
          : '${formatNumber(total)} kcal';
      final protein = formatProtein(state.totalProteinForDate(day));
      final body = protein == null
          ? '$calories logged today.'
          : '$calories · $protein logged today.';

      await _plugin.zonedSchedule(
        id: _dailyNotificationBase + offset,
        title: "Today's calories",
        body: body,
        scheduledDate: scheduledDate,
        notificationDetails: _dailyDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: dateKey(day),
      );
    }
  }

  Future<void> _scheduleMealReminder({
    required MealReminderType type,
    required MealReminder reminder,
    required int baseId,
    required tz.TZDateTime now,
    required DateTime today,
  }) async {
    if (!reminder.enabled) return;

    for (var offset = 0; offset < _daysAhead; offset++) {
      final day = DateTime(today.year, today.month, today.day + offset);
      final scheduledDate = tz.TZDateTime(
        tz.local,
        day.year,
        day.month,
        day.day,
        reminder.hour,
        reminder.minute,
      );
      if (!scheduledDate.isAfter(now)) continue;

      await _plugin.zonedSchedule(
        id: baseId + offset,
        title: _mealTitle(type),
        body: _mealBody(type),
        scheduledDate: scheduledDate,
        notificationDetails: _mealDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: dateKey(day),
      );
    }
  }

  String _mealTitle(MealReminderType type) {
    return switch (type) {
      MealReminderType.breakfast => 'Breakfast reminder',
      MealReminderType.lunch => 'Lunch reminder',
      MealReminderType.dinner => 'Dinner reminder',
    };
  }

  String _mealBody(MealReminderType type) {
    return switch (type) {
      MealReminderType.breakfast =>
        'Log your breakfast to keep your day on track.',
      MealReminderType.lunch => 'Log your lunch to keep your day on track.',
      MealReminderType.dinner => 'Log your dinner to keep your day on track.',
    };
  }

  int _totalForDate(TrackerState state, DateTime day) {
    if (dateKey(day) == dateKey(DateTime.now())) {
      return state.todayTotalCalories;
    }
    return state
        .entriesForDate(day)
        .fold<int>(0, (total, entry) => total + entry.calories);
  }
}
