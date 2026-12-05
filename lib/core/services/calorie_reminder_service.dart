import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:junk_food_tracker/core/models/app_config.dart';
import 'package:junk_food_tracker/core/state/tracker_state.dart';
import 'package:junk_food_tracker/core/utils/date_key.dart';
import 'package:junk_food_tracker/shared/utils/formatters.dart';
import 'package:flutter/services.dart';
import 'package:timezone/data/latest.dart' as timezone_data;
import 'package:timezone/timezone.dart' as tz;

/// Platform-facing notification client abstracted for unit testing.
@visibleForTesting
abstract class ReminderNotificationClient {
  Future<void> initialize(String defaultIcon);

  Future<void> createChannel({
    required String id,
    required String name,
    required String description,
    required Importance importance,
  });

  Future<bool?> areNotificationsEnabled();

  Future<bool?> requestNotificationsPermission();

  Future<bool?> canScheduleExactNotifications();

  Future<bool?> requestExactAlarmsPermission();

  Future<void> cancelAllPendingNotifications();

  Future<void> zonedSchedule({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required NotificationDetails notificationDetails,
    required AndroidScheduleMode androidScheduleMode,
    DateTimeComponents? matchDateTimeComponents,
    String? payload,
  });
}

class _FlutterLocalNotificationsClient implements ReminderNotificationClient {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  Future<void> initialize(String defaultIcon) async {
    await _plugin.initialize(
      settings: InitializationSettings(
        android: AndroidInitializationSettings(defaultIcon),
      ),
    );
  }

  @override
  Future<void> createChannel({
    required String id,
    required String name,
    required String description,
    required Importance importance,
  }) async {
    await _android?.createNotificationChannel(
      AndroidNotificationChannel(
        id,
        name,
        description: description,
        importance: importance,
      ),
    );
  }

  @override
  Future<bool?> areNotificationsEnabled() async {
    return _android?.areNotificationsEnabled();
  }

  @override
  Future<bool?> requestNotificationsPermission() async {
    return _android?.requestNotificationsPermission();
  }

  @override
  Future<bool?> canScheduleExactNotifications() async {
    return _android?.canScheduleExactNotifications();
  }

  @override
  Future<bool?> requestExactAlarmsPermission() async {
    return _android?.requestExactAlarmsPermission();
  }

  @override
  Future<void> cancelAllPendingNotifications() {
    return _plugin.cancelAllPendingNotifications();
  }

  @override
  Future<void> zonedSchedule({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required NotificationDetails notificationDetails,
    required AndroidScheduleMode androidScheduleMode,
    DateTimeComponents? matchDateTimeComponents,
    String? payload,
  }) {
    return _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: scheduledDate,
      notificationDetails: notificationDetails,
      androidScheduleMode: androidScheduleMode,
      matchDateTimeComponents: matchDateTimeComponents,
      payload: payload,
    );
  }
}

/// Schedules the daily calorie summary and meal reminder notifications.
///
/// Flutter's local notifications cannot run app code at fire time, so the daily
/// calorie summary schedules one notification per day for [_daysAhead] days and
/// refreshes whenever tracker state changes. Meal reminders have static text and
/// repeat daily via [DateTimeComponents.time].
class CalorieReminderService with WidgetsBindingObserver {
  CalorieReminderService._()
    : _client = _FlutterLocalNotificationsClient(),
      _getLocalTimezone = _defaultGetLocalTimezone,
      _isAndroidOverride = null,
      _now = DateTime.now,
      _observeLifecycle = true;

  /// Creates an isolated instance with fake dependencies for unit tests.
  @visibleForTesting
  CalorieReminderService.forTesting({
    required this._client,
    Future<String> Function()? getLocalTimezone,
    bool isAndroid = true,
    DateTime Function()? now,
    this._observeLifecycle = false,
  }) : _getLocalTimezone = getLocalTimezone ?? _defaultGetLocalTimezone,
       _isAndroidOverride = isAndroid,
       _now = now ?? DateTime.now;

  static final CalorieReminderService instance = CalorieReminderService._();

  static const int _dailyNotificationBase = 7300;
  static const int _breakfastNotificationId = 7400;
  static const int _lunchNotificationId = 7500;
  static const int _dinnerNotificationId = 7600;

  /// Rebuilds the daily calorie summary schedule for this many days,
  /// including today.
  static const int _daysAhead = 30;

  static const String _defaultIcon = 'ic_stat_calorie';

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
      icon: _defaultIcon,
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
      icon: _defaultIcon,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      category: AndroidNotificationCategory.reminder,
    ),
  );

  static const MethodChannel _settingsChannel = MethodChannel(
    'stride_tracker/settings',
  );

  final ReminderNotificationClient _client;
  final Future<String> Function() _getLocalTimezone;
  final bool? _isAndroidOverride;
  final DateTime Function() _now;
  final bool _observeLifecycle;

  bool _initialized = false;
  bool _lifecycleObserved = false;
  bool _exactAlarmPrompted = false;
  Future<void>? _initializing;
  bool _syncing = false;
  bool _resyncRequested = false;
  String? _lastSignature;
  TrackerState? _state;

  bool get _isAndroid => _isAndroidOverride ?? Platform.isAndroid;

  static Future<String> _defaultGetLocalTimezone() async {
    final info = await FlutterTimezone.getLocalTimezone();
    return info.identifier;
  }

  /// Prepares the notification plugin, channels, and local timezone.
  ///
  /// Safe to call more than once. No-op on non-Android hosts so widget tests
  /// can pump the app without platform channels.
  Future<void> initialize() {
    if (_initialized || !_isAndroid) return Future<void>.value();
    return _initializing ??= _initializeOnce();
  }

  Future<void> _initializeOnce() async {
    try {
      timezone_data.initializeTimeZones();
      tz.setLocalLocation(await _resolveLocalLocation());

      await _client.initialize(_defaultIcon);
      await _createChannelSafely(
        id: _channelId,
        name: _channelName,
        description: _channelDescription,
      );
      await _createChannelSafely(
        id: _mealChannelId,
        name: _mealChannelName,
        description: _mealChannelDescription,
      );

      if (_observeLifecycle && !_lifecycleObserved) {
        WidgetsBinding.instance.addObserver(this);
        _lifecycleObserved = true;
      }

      _initialized = true;
      _handleStateChanged();
    } catch (error) {
      debugPrint('Could not initialize calorie reminders: $error');
    } finally {
      _initializing = null;
    }
  }

  Future<void> _createChannelSafely({
    required String id,
    required String name,
    required String description,
  }) async {
    try {
      await _client.createChannel(
        id: id,
        name: name,
        description: description,
        importance: Importance.defaultImportance,
      );
    } catch (error) {
      // The channel is also created when the first notification is scheduled,
      // so channel creation errors must not block reminders or permission UI.
      debugPrint('Could not create notification channel $id: $error');
    }
  }

  /// Resolves the device's timezone, falling back to its current UTC offset.
  ///
  /// Some devices report a fixed offset such as `GMT+05:30` instead of an IANA
  /// name. Using an ISO offset identifier like `+05:30` or `UTC` keeps both
  /// Dart `timezone` lookups and Android `java.time.ZoneId.of` working.
  Future<tz.Location> _resolveLocalLocation() async {
    try {
      final identifier = await _getLocalTimezone();
      return _locationFromIdentifier(identifier);
    } catch (error) {
      debugPrint(
        'Could not resolve the local timezone, using the device offset: $error',
      );
      final now = _now();
      return _locationForOffset(now.timeZoneOffset, now.timeZoneName);
    }
  }

  tz.Location _locationFromIdentifier(String identifier) {
    try {
      return tz.getLocation(identifier);
    } catch (_) {
      final parsedOffset = _tryParseOffsetIdentifier(identifier);
      if (parsedOffset != null) {
        return _locationForOffset(parsedOffset, identifier);
      }
      rethrow;
    }
  }

  static Duration? _tryParseOffsetIdentifier(String identifier) {
    final trimmed = identifier.trim();
    if (trimmed == 'Z' || trimmed == 'UTC' || trimmed == 'GMT') {
      return Duration.zero;
    }

    final match = RegExp(
      r'^(?:GMT|UTC)?([+-])(\d{1,2})(?::?(\d{2}))?(?::?(\d{2}))?$',
    ).firstMatch(trimmed);
    if (match == null) return null;

    final sign = match.group(1) == '-' ? -1 : 1;
    final hours = int.parse(match.group(2)!);
    final minutes = int.parse(match.group(3) ?? '0');
    final seconds = int.parse(match.group(4) ?? '0');
    if (hours > 18 || minutes >= 60 || seconds >= 60) return null;

    return Duration(
      hours: sign * hours,
      minutes: sign * minutes,
      seconds: sign * seconds,
    );
  }

  tz.Location _locationForOffset(Duration offset, String abbreviation) {
    if (offset == Duration.zero) {
      return tz.UTC;
    }
    final zoneId = _formatOffsetZoneId(offset);
    return tz.Location(zoneId, const [], const [], [
      tz.TimeZone(offset, isDst: false, abbreviation: abbreviation),
    ]);
  }

  static String _formatOffsetZoneId(Duration offset) {
    final sign = offset.isNegative ? '-' : '+';
    final totalSeconds = offset.inSeconds.abs();
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    final hh = hours.toString().padLeft(2, '0');
    final mm = minutes.toString().padLeft(2, '0');
    if (seconds == 0) return '$sign$hh:$mm';
    final ss = seconds.toString().padLeft(2, '0');
    return '$sign$hh:$mm:$ss';
  }

  /// Opens this app's notification settings so a denied permission can be
  /// re-enabled even when Android no longer shows the system prompt.
  Future<void> openNotificationSettings() async {
    if (!_isAndroid) return;
    try {
      await _settingsChannel.invokeMethod<void>('openNotificationSettings');
    } catch (error) {
      debugPrint('Could not open notification settings: $error');
    }
  }

  /// Whether Android allows exact alarm timing for scheduled reminders.
  Future<bool> canScheduleExactAlarms() async {
    if (!_isAndroid) return true;
    await initialize();
    return _canScheduleExactAlarms();
  }

  /// Prompts the user to grant exact alarm access on Android 14+.
  Future<bool> requestExactAlarmsPermission() async {
    if (!_isAndroid) return true;
    await initialize();
    try {
      final granted = await _client.requestExactAlarmsPermission();
      final allowed = granted ?? await _canScheduleExactAlarms();
      final state = _state;
      if (state != null && state.isReady) {
        await syncNow(state);
      }
      return allowed;
    } catch (error) {
      debugPrint('Could not request exact alarm permission: $error');
      return _canScheduleExactAlarms();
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

  /// Asks for the Android 13+ notification permission, and prompts once per
  /// session for Android 14+ exact alarm permission when not yet granted.
  ///
  /// Returns `true` when notifications can be shown (even if exact alarms are
  /// declined, since reminders fall back to inexact alarms).
  Future<bool> requestPermission() async {
    if (!_isAndroid) return true;

    await initialize();

    bool notificationsAllowed;
    try {
      final alreadyEnabled = await _client.areNotificationsEnabled();
      if (alreadyEnabled == true) {
        notificationsAllowed = true;
      } else {
        final granted = await _client.requestNotificationsPermission();
        if (granted == true) {
          notificationsAllowed = true;
        } else {
          // A null result means the platform could not answer; trust the
          // app-level setting instead of wrongly reporting a block.
          notificationsAllowed =
              await _client.areNotificationsEnabled() ?? (granted == null);
        }
      }
    } catch (error) {
      debugPrint('Could not request notification permission: $error');
      try {
        notificationsAllowed = await _client.areNotificationsEnabled() ?? false;
      } catch (_) {
        notificationsAllowed = false;
      }
    }

    if (!notificationsAllowed) return false;

    if (!_exactAlarmPrompted && !await _canScheduleExactAlarms()) {
      _exactAlarmPrompted = true;
      await requestExactAlarmsPermission();
    }

    return true;
  }

  /// Rewrites the scheduled notifications when the tracker values changed.
  Future<void> syncNow(TrackerState state) async {
    if (!_isAndroid || !_initialized || !state.isReady) return;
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

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshOnResume());
    }
  }

  Future<void> _refreshOnResume() async {
    if (!_isAndroid || !_initialized) return;
    tz.setLocalLocation(await _resolveLocalLocation());
    final state = _state;
    if (state != null && state.isReady) {
      await syncNow(state);
    }
  }

  void _handleStateChanged() {
    final state = _state;
    if (state == null || !state.isReady) return;
    unawaited(syncNow(state));
  }

  Future<bool> _canScheduleExactAlarms() async {
    try {
      return await _client.canScheduleExactNotifications() ?? false;
    } catch (_) {
      return false;
    }
  }

  static bool _hasAnyReminderEnabled(AppConfig config) {
    return config.dailyReminderEnabled ||
        config.breakfastReminder.enabled ||
        config.lunchReminder.enabled ||
        config.dinnerReminder.enabled;
  }

  Future<void> _syncOnce(TrackerState state) async {
    final exactAlarmsAllowed = await _canScheduleExactAlarms();
    final signature = _signatureFor(
      state,
      exactAlarmsAllowed: exactAlarmsAllowed,
    );
    if (signature == _lastSignature) return;

    try {
      await _cancelScheduled();
      if (_hasAnyReminderEnabled(state.config)) {
        await _schedule(
          state,
          scheduleMode: exactAlarmsAllowed
              ? AndroidScheduleMode.exactAllowWhileIdle
              : AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
      _lastSignature = signature;
    } catch (error) {
      debugPrint('Could not update reminders: $error');
    }
  }

  String _signatureFor(
    TrackerState state, {
    required bool exactAlarmsAllowed,
  }) {
    final config = state.config;
    final now = _now();
    final today = DateTime(now.year, now.month, now.day);
    final signature = StringBuffer()
      ..write(tz.local.name)
      ..write('|')
      ..write(exactAlarmsAllowed)
      ..write('|')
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

    if (config.dailyReminderEnabled) {
      for (var offset = 0; offset < _daysAhead; offset++) {
        final day = DateTime(today.year, today.month, today.day + offset);
        signature
          ..write('|')
          ..write(dateKey(day))
          ..write(':')
          ..write(_totalForDate(state, day))
          ..write('/')
          ..write(state.totalProteinForDate(day));
      }
    } else {
      signature
        ..write('|')
        ..write(dateKey(today));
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
    // builds that scheduled per-day meal notifications.
    await _client.cancelAllPendingNotifications();
  }

  Future<void> _schedule(
    TrackerState state, {
    required AndroidScheduleMode scheduleMode,
  }) async {
    final config = state.config;
    final now = tz.TZDateTime.from(_now(), tz.local);
    final today = DateTime(now.year, now.month, now.day);

    if (config.dailyReminderEnabled) {
      await _scheduleDailySummary(state, now, today, scheduleMode);
    }

    await _scheduleMealReminder(
      type: MealReminderType.breakfast,
      reminder: config.breakfastReminder,
      id: _breakfastNotificationId,
      now: now,
      scheduleMode: scheduleMode,
    );
    await _scheduleMealReminder(
      type: MealReminderType.lunch,
      reminder: config.lunchReminder,
      id: _lunchNotificationId,
      now: now,
      scheduleMode: scheduleMode,
    );
    await _scheduleMealReminder(
      type: MealReminderType.dinner,
      reminder: config.dinnerReminder,
      id: _dinnerNotificationId,
      now: now,
      scheduleMode: scheduleMode,
    );
  }

  Future<void> _scheduleDailySummary(
    TrackerState state,
    tz.TZDateTime now,
    DateTime today,
    AndroidScheduleMode scheduleMode,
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

      await _client.zonedSchedule(
        id: _dailyNotificationBase + offset,
        title: "Today's calories",
        body: body,
        scheduledDate: scheduledDate,
        notificationDetails: _dailyDetails,
        androidScheduleMode: scheduleMode,
        payload: dateKey(day),
      );
    }
  }

  Future<void> _scheduleMealReminder({
    required MealReminderType type,
    required MealReminder reminder,
    required int id,
    required tz.TZDateTime now,
    required AndroidScheduleMode scheduleMode,
  }) async {
    if (!reminder.enabled) return;

    var scheduledDate = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      reminder.hour,
      reminder.minute,
    );
    if (!scheduledDate.isAfter(now)) {
      scheduledDate = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day + 1,
        reminder.hour,
        reminder.minute,
      );
    }

    await _client.zonedSchedule(
      id: id,
      title: _mealTitle(type),
      body: _mealBody(type),
      scheduledDate: scheduledDate,
      notificationDetails: _mealDetails,
      androidScheduleMode: scheduleMode,
      matchDateTimeComponents: DateTimeComponents.time,
    );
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
    if (dateKey(day) == dateKey(_now())) {
      return state.todayTotalCalories;
    }
    return state
        .entriesForDate(day)
        .fold<int>(0, (total, entry) => total + entry.calories);
  }
}
