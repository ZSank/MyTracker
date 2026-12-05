import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:junk_food_tracker/core/models/app_config.dart';
import 'package:junk_food_tracker/core/services/calorie_reminder_service.dart';
import 'package:junk_food_tracker/core/state/tracker_state.dart';
import 'package:junk_food_tracker/features/food/models/food_entry.dart';
import 'package:junk_food_tracker/main.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import 'support/fake_vault_service.dart';

class _ScheduledCall {
  const _ScheduledCall({
    required this.id,
    required this.title,
    required this.body,
    required this.scheduledDate,
    required this.notificationDetails,
    required this.androidScheduleMode,
    required this.matchDateTimeComponents,
    required this.payload,
  });

  final int id;
  final String title;
  final String body;
  final tz.TZDateTime scheduledDate;
  final NotificationDetails notificationDetails;
  final AndroidScheduleMode androidScheduleMode;
  final DateTimeComponents? matchDateTimeComponents;
  final String? payload;
}

class _FakeReminderNotificationClient implements ReminderNotificationClient {
  bool initialized = false;
  String? initializedIcon;
  final List<String> createdChannels = [];
  bool? notificationsEnabled = true;
  bool? notificationPermissionResult = true;
  bool? exactAlarmsAllowed = true;
  bool? exactAlarmPermissionResult = true;
  int notificationPermissionRequests = 0;
  int exactAlarmPermissionRequests = 0;
  int cancelAllCalls = 0;
  final List<_ScheduledCall> scheduled = [];

  @override
  Future<void> initialize(String defaultIcon) async {
    initialized = true;
    initializedIcon = defaultIcon;
  }

  @override
  Future<void> createChannel({
    required String id,
    required String name,
    required String description,
    required Importance importance,
  }) async {
    createdChannels.add(id);
  }

  @override
  Future<bool?> areNotificationsEnabled() async => notificationsEnabled;

  @override
  Future<bool?> requestNotificationsPermission() async {
    notificationPermissionRequests++;
    return notificationPermissionResult;
  }

  @override
  Future<bool?> canScheduleExactNotifications() async => exactAlarmsAllowed;

  @override
  Future<bool?> requestExactAlarmsPermission() async {
    exactAlarmPermissionRequests++;
    exactAlarmsAllowed = exactAlarmPermissionResult;
    return exactAlarmPermissionResult;
  }

  @override
  Future<void> cancelAllPendingNotifications() async {
    cancelAllCalls++;
    scheduled.clear();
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
  }) async {
    scheduled.add(
      _ScheduledCall(
        id: id,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
        notificationDetails: notificationDetails,
        androidScheduleMode: androidScheduleMode,
        matchDateTimeComponents: matchDateTimeComponents,
        payload: payload,
      ),
    );
  }
}

void main() {
  const vaultPath = '/virtual/reminders-vault';
  late FakeVaultService vault;
  late TrackerState trackerState;
  late _FakeReminderNotificationClient client;
  var disposeStateInTearDown = true;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      TrackerState.vaultPathPreferenceKey: vaultPath,
    });
    vault = FakeVaultService();
    trackerState = TrackerState(vaultService: vault);
    await trackerState.init();
    client = _FakeReminderNotificationClient();
    disposeStateInTearDown = true;
  });

  tearDown(() {
    if (disposeStateInTearDown) {
      trackerState.dispose();
    }
  });

  test('schedules meal reminders even when daily summary is off', () async {
    final fixedNow = DateTime.utc(2026, 12, 4, 7, 30);
    final service = CalorieReminderService.forTesting(
      client: client,
      getLocalTimezone: () async => 'UTC',
      now: () => fixedNow,
    );

    await service.initialize();
    service.attach(trackerState);
    await trackerState.setMealReminderEnabled(MealReminderType.breakfast, true);
    await service.syncNow(trackerState);

    expect(client.scheduled, hasLength(1));
    final breakfast = client.scheduled.single;
    expect(breakfast.title, 'Breakfast reminder');
    expect(breakfast.scheduledDate.hour, 8);
    expect(breakfast.scheduledDate.minute, 0);
    expect(breakfast.scheduledDate.day, 4);
    expect(breakfast.matchDateTimeComponents, DateTimeComponents.time);
    expect(
      breakfast.androidScheduleMode,
      AndroidScheduleMode.exactAllowWhileIdle,
    );
  });

  test('schedules meal reminder for next day when time has passed', () async {
    final fixedNow = DateTime.utc(2026, 12, 4, 20, 0);
    final service = CalorieReminderService.forTesting(
      client: client,
      getLocalTimezone: () async => 'UTC',
      now: () => fixedNow,
    );

    await service.initialize();
    await trackerState.setMealReminderEnabled(MealReminderType.dinner, true);
    await service.syncNow(trackerState);

    expect(client.scheduled, hasLength(1));
    final dinner = client.scheduled.single;
    expect(dinner.title, 'Dinner reminder');
    expect(dinner.scheduledDate.year, 2026);
    expect(dinner.scheduledDate.month, 12);
    expect(dinner.scheduledDate.day, 5);
    expect(dinner.scheduledDate.hour, 19);
    expect(dinner.scheduledDate.minute, 0);
  });

  test('updates daily summary when calories or protein change', () async {
    final realToday = DateTime.now();
    final fixedNow = DateTime.utc(
      realToday.year,
      realToday.month,
      realToday.day,
      0,
      1,
    );
    final service = CalorieReminderService.forTesting(
      client: client,
      getLocalTimezone: () async => 'UTC',
      now: () => fixedNow,
    );

    await service.initialize();
    await trackerState.setDailyReminderEnabled(true);
    await service.syncNow(trackerState);

    expect(client.scheduled, hasLength(30));
    expect(client.scheduled.first.body, '0 of 2,200 kcal logged today.');

    await trackerState.addFoodEntry(
      FoodEntry(
        id: 'entry-1',
        foodName: 'Oats',
        calories: 350,
        category: 'Healthy',
        protein: 14,
        timestamp: DateTime(
          realToday.year,
          realToday.month,
          realToday.day,
          8,
          0,
        ),
      ),
    );
    await service.syncNow(trackerState);

    expect(client.cancelAllCalls, greaterThanOrEqualTo(2));
    expect(client.scheduled, hasLength(30));
    expect(client.scheduled.first.body, contains('350 of 2,200 kcal'));
    expect(client.scheduled.first.body, contains('14'));
  });

  test('falls back to inexact scheduling when exact alarms are denied', () async {
    client.exactAlarmsAllowed = false;
    final fixedNow = DateTime.utc(2026, 12, 4, 7, 0);
    final service = CalorieReminderService.forTesting(
      client: client,
      getLocalTimezone: () async => 'UTC',
      now: () => fixedNow,
    );

    await service.initialize();
    await trackerState.setMealReminderEnabled(MealReminderType.lunch, true);
    await service.syncNow(trackerState);

    expect(client.scheduled, hasLength(1));
    expect(
      client.scheduled.single.androidScheduleMode,
      AndroidScheduleMode.inexactAllowWhileIdle,
    );

    // Granting exact alarms later upgrades the schedule automatically.
    client.exactAlarmsAllowed = true;
    await service.syncNow(trackerState);
    expect(
      client.scheduled.single.androidScheduleMode,
      AndroidScheduleMode.exactAllowWhileIdle,
    );
  });

  test('offset timezone fallback uses valid ISO ZoneId offset', () async {
    final fixedNow = DateTime.utc(2026, 12, 4, 7, 0);
    final service = CalorieReminderService.forTesting(
      client: client,
      getLocalTimezone: () async => 'GMT+05:30',
      now: () => fixedNow,
    );

    await service.initialize();
    await trackerState.setMealReminderEnabled(MealReminderType.lunch, true);
    await service.syncNow(trackerState);

    expect(client.scheduled, hasLength(1));
    expect(client.scheduled.single.scheduledDate.location.name, '+05:30');
  });

  test('requestPermission prompts for exact alarms once when needed', () async {
    client.notificationsEnabled = false;
    client.notificationPermissionResult = true;
    client.exactAlarmsAllowed = false;
    client.exactAlarmPermissionResult = false;

    final service = CalorieReminderService.forTesting(
      client: client,
      getLocalTimezone: () async => 'UTC',
    );

    final firstAllowed = await service.requestPermission();
    expect(firstAllowed, isTrue);
    expect(client.notificationPermissionRequests, 1);
    expect(client.exactAlarmPermissionRequests, 1);

    // Notifications are now enabled and exact alarms were already prompted once.
    client.notificationsEnabled = true;
    final secondAllowed = await service.requestPermission();
    expect(secondAllowed, isTrue);
    expect(client.notificationPermissionRequests, 1);
    expect(client.exactAlarmPermissionRequests, 1);
  });

  test('disabling all reminders cancels scheduled notifications', () async {
    final fixedNow = DateTime.utc(2026, 12, 4, 7, 0);
    final service = CalorieReminderService.forTesting(
      client: client,
      getLocalTimezone: () async => 'UTC',
      now: () => fixedNow,
    );

    await service.initialize();
    await trackerState.setMealReminderEnabled(MealReminderType.breakfast, true);
    await service.syncNow(trackerState);
    expect(client.scheduled, isNotEmpty);

    await trackerState.setMealReminderEnabled(
      MealReminderType.breakfast,
      false,
    );
    await service.syncNow(trackerState);
    expect(client.scheduled, isEmpty);
  });

  testWidgets('settings screen toggles meal reminders independently', (
    tester,
  ) async {
    disposeStateInTearDown = false;
    await tester.pumpWidget(JunkFoodTrackerApp(trackerState: trackerState));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-settings-button')));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const Key('meal-reminder-breakfast-switch')),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('meal-reminder-breakfast-switch')));
    await tester.pumpAndSettle();

    expect(trackerState.config.dailyReminderEnabled, isFalse);
    expect(trackerState.config.breakfastReminder.enabled, isTrue);
    expect(vault.config.breakfastReminder.enabled, isTrue);
  });
}
