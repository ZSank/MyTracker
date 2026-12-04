import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:junk_food_tracker/core/state/tracker_state.dart';
import 'package:junk_food_tracker/features/sleep/models/sleep_entry.dart';
import 'package:junk_food_tracker/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_vault_service.dart';

void main() {
  const vaultPath = '/virtual/sleep-vault';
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

  SleepEntry entry(
    String id,
    DateTime wakeTime, {
    Duration duration = const Duration(hours: 8),
    int? quality,
    String? note,
  }) {
    return SleepEntry(
      id: id,
      bedtime: wakeTime.subtract(duration),
      wakeTime: wakeTime,
      quality: quality,
      note: note,
    );
  }

  Future<void> openSleep(WidgetTester tester) async {
    await tester.pumpWidget(JunkFoodTrackerApp(trackerState: trackerState));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-sleep-button')));
    await tester.pumpAndSettle();
  }

  testWidgets('sleep screen logs a night', (tester) async {
    await openSleep(tester);

    expect(find.text('Sleep'), findsOneWidget);
    expect(find.text('No sleep logged yet'), findsOneWidget);

    await tester.tap(find.byKey(const Key('add-sleep-entry-button')));
    await tester.pumpAndSettle();

    final quality = find.byKey(const Key('sleep-quality-4'));
    await tester.ensureVisible(quality);
    await tester.pumpAndSettle();
    await tester.tap(quality);
    await tester.pumpAndSettle();

    final saveButton = find.byKey(const Key('save-sleep-button'));
    await tester.ensureVisible(saveButton);
    await tester.pumpAndSettle();
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(find.text('No sleep logged yet'), findsNothing);
    expect(find.text('Log one more night to see your trend.'), findsOneWidget);
    final saved = vault.sleepLogs.values.expand((entries) => entries).toList();
    expect(saved, hasLength(1));
    expect(saved.single.quality, 4);
    expect(saved.single.duration, const Duration(hours: 8));
  });

  testWidgets('sleep screen charts a multi-night trend', (tester) async {
    final now = DateTime.now();
    final todayWake = DateTime(now.year, now.month, now.day, 7);

    await trackerState.saveSleepEntry(
      entry(
        's1',
        DateTime(todayWake.year, todayWake.month, todayWake.day - 2, 7),
        duration: const Duration(hours: 7),
        quality: 3,
      ),
    );
    await trackerState.saveSleepEntry(
      entry(
        's2',
        DateTime(todayWake.year, todayWake.month, todayWake.day - 1, 7),
        duration: const Duration(hours: 7, minutes: 30),
        quality: 4,
      ),
    );
    await trackerState.saveSleepEntry(
      entry('s3', todayWake, duration: const Duration(hours: 8), quality: 5),
    );

    await openSleep(tester);

    expect(find.byType(BarChart), findsOneWidget);
    expect(find.text('Range summary'), findsOneWidget);
    expect(find.text('7h 30m'), findsWidgets);
    expect(find.textContaining('+45m vs 7-night average'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('History'), 300);
    expect(find.text('3 nights'), findsOneWidget);
    await tester.scrollUntilVisible(find.textContaining('5/5 stars'), 200);
    expect(find.textContaining('5/5 stars'), findsWidgets);
  });

  testWidgets('sleep entry can be deleted from the edit sheet', (tester) async {
    final now = DateTime.now();
    await trackerState.saveSleepEntry(
      entry('s1', DateTime(now.year, now.month, now.day, 7)),
    );

    await openSleep(tester);

    final tile = find.byKey(const ValueKey('sleep-entry-s1'));
    await tester.scrollUntilVisible(tile, 300);
    await tester.tap(tile);
    await tester.pumpAndSettle();

    final deleteButton = find.byKey(const Key('delete-sleep-button'));
    await tester.ensureVisible(deleteButton);
    await tester.pumpAndSettle();
    await tester.tap(deleteButton);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.text('No sleep logged yet'), findsOneWidget);
  });

  testWidgets('empty range reports the last known night', (tester) async {
    final now = DateTime.now();
    await trackerState.saveSleepEntry(
      entry('old', DateTime(now.year, now.month, now.day - 45, 7)),
    );

    await openSleep(tester);

    expect(
      find.textContaining('No sleep logged in the last 7 nights'),
      findsOneWidget,
    );
    expect(find.textContaining('Your last log was'), findsOneWidget);
    expect(find.text('No sleep logged yet'), findsNothing);
  });

  test('saving twice on the same wake-up date replaces the night', () async {
    final now = DateTime.now();
    await trackerState.saveSleepEntry(
      entry('s1', DateTime(now.year, now.month, now.day, 7)),
    );
    await trackerState.saveSleepEntry(
      entry('s2', DateTime(now.year, now.month, now.day, 8)),
    );

    final today = trackerState.sleepEntriesForDate(now);
    expect(today, hasLength(1));
    expect(today.single.id, 's2');
  });

  test('editing a night removes the stale copy from the old month', () async {
    final first = SleepEntry(
      id: 's1',
      bedtime: DateTime(2026, 11, 29, 23),
      wakeTime: DateTime(2026, 11, 30, 7),
    );
    await trackerState.saveSleepEntry(first);

    final moved = SleepEntry(
      id: 's1',
      bedtime: DateTime(2026, 11, 30, 23),
      wakeTime: DateTime(2026, 12, 1, 7),
    );
    await trackerState.saveSleepEntry(moved, previous: first);

    expect(trackerState.sleepEntriesForDate(DateTime(2026, 11, 30)), isEmpty);
    expect(
      trackerState.sleepEntriesForDate(DateTime(2026, 12, 1)).single.id,
      's1',
    );
    expect(vault.sleepLogs['2026-11'], isEmpty);
    expect(vault.sleepLogs['2026-12'], hasLength(1));
  });
}
