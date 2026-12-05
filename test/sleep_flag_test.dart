import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:junk_food_tracker/core/state/tracker_state.dart';
import 'package:junk_food_tracker/features/settings/screens/settings_screen.dart';
import 'package:junk_food_tracker/features/sleep/models/sleep_entry.dart';
import 'package:junk_food_tracker/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_vault_service.dart';

void main() {
  const vaultPath = '/virtual/sleep-flag-vault';
  late FakeVaultService vault;
  late TrackerState trackerState;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      TrackerState.vaultPathPreferenceKey: vaultPath,
    });
    vault = FakeVaultService();
    trackerState = TrackerState(vaultService: vault);
    await trackerState.init();
  });

  SleepEntry todaySleep() {
    final now = DateTime.now();
    final wakeTime = DateTime(now.year, now.month, now.day, 7);
    return SleepEntry(
      id: 'today',
      bedtime: wakeTime.subtract(const Duration(hours: 8)),
      wakeTime: wakeTime,
    );
  }

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(JunkFoodTrackerApp(trackerState: trackerState));
    await tester.pumpAndSettle();
  }

  testWidgets('shows the sleep flag when today has no log', (tester) async {
    await pumpApp(tester);

    expect(find.byKey(const Key('sleep-log-flag')), findsOneWidget);
    expect(find.text("Log today's sleep"), findsOneWidget);
  });

  testWidgets('hides the sleep flag once today is logged', (tester) async {
    await trackerState.saveSleepEntry(todaySleep());

    await pumpApp(tester);

    expect(find.byKey(const Key('sleep-log-flag')), findsNothing);
  });

  testWidgets('hides the sleep flag when the reminder is disabled', (
    tester,
  ) async {
    await trackerState.setSleepLogReminderEnabled(false);

    await pumpApp(tester);

    expect(find.byKey(const Key('sleep-log-flag')), findsNothing);
  });

  testWidgets('tapping the flag opens the sheet and logging hides it', (
    tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.byKey(const Key('sleep-log-flag')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('save-sleep-button')), findsOneWidget);

    final saveButton = find.byKey(const Key('save-sleep-button'));
    await tester.ensureVisible(saveButton);
    await tester.pumpAndSettle();
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('sleep-log-flag')), findsNothing);
    final saved = vault.sleepLogs.values.expand((entries) => entries).toList();
    expect(saved, hasLength(1));
    expect(saved.single.duration, const Duration(hours: 8));
  });

  testWidgets('the settings switch toggles and persists the flag', (
    tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.byKey(const Key('open-settings-button')));
    await tester.pumpAndSettle();

    final toggle = find.byKey(const Key('sleep-flag-switch'));
    await tester.scrollUntilVisible(
      toggle,
      300,
      scrollable: find
          .descendant(
            of: find.byType(SettingsScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();

    expect(trackerState.config.sleepLogReminderEnabled, isFalse);
    expect(vault.config.sleepLogReminderEnabled, isFalse);

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('sleep-log-flag')), findsNothing);
  });
}
