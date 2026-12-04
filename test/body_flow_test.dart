import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:junk_food_tracker/core/state/tracker_state.dart';
import 'package:junk_food_tracker/features/body/models/body_entry.dart';
import 'package:junk_food_tracker/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_vault_service.dart';

void main() {
  const vaultPath = '/virtual/body-vault';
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

  BodyEntry entry(String id, DateTime at, double weight, {double? bodyFat}) {
    return BodyEntry(
      id: id,
      timestamp: at,
      weightKg: weight,
      bodyFatPercent: bodyFat,
    );
  }

  Future<void> openBody(WidgetTester tester) async {
    await tester.pumpWidget(JunkFoodTrackerApp(trackerState: trackerState));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-body-button')));
    await tester.pumpAndSettle();
  }

  testWidgets('body screen logs a weigh-in', (tester) async {
    await openBody(tester);

    expect(find.text('Weight & Body'), findsOneWidget);
    expect(find.text('No weigh-ins yet'), findsOneWidget);

    await tester.tap(find.byKey(const Key('add-body-entry-button')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('body-weight-field')), '72.4');
    await tester.enterText(find.byKey(const Key('body-fat-field')), '18.5');

    final saveButton = find.byKey(const Key('save-body-button'));
    await tester.ensureVisible(saveButton);
    await tester.pumpAndSettle();
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(find.text('72.4 kg'), findsWidgets);
    expect(find.textContaining('18.5%'), findsWidgets);
    expect(find.text('No weigh-ins yet'), findsNothing);
    expect(find.text('Log one more weigh-in to see a trend.'), findsOneWidget);
  });

  testWidgets('body screen charts a multi-day trend', (tester) async {
    final now = DateTime.now();
    await trackerState.saveBodyEntry(
      entry(
        'b1',
        DateTime(now.year, now.month, now.day - 2, 7),
        73.2,
        bodyFat: 19,
      ),
    );
    await trackerState.saveBodyEntry(
      entry(
        'b2',
        DateTime(now.year, now.month, now.day - 1, 7),
        72.8,
        bodyFat: 18.8,
      ),
    );
    await trackerState.saveBodyEntry(
      entry(
        'b3',
        DateTime(now.year, now.month, now.day, 7),
        72.4,
        bodyFat: 18.5,
      ),
    );

    await openBody(tester);

    expect(find.byType(LineChart), findsOneWidget);
    expect(find.textContaining('since'), findsOneWidget);
    expect(find.text('72.4 kg'), findsWidgets);
    expect(find.textContaining('18.5%'), findsWidgets);
    expect(find.textContaining('3 weigh-ins'), findsWidgets);
  });

  testWidgets('empty range still reports the last known weigh-in', (
    tester,
  ) async {
    final now = DateTime.now();
    await trackerState.saveBodyEntry(
      entry('old', DateTime(now.year, now.month, now.day - 45, 7), 74.0),
    );

    await openBody(tester);

    expect(
      find.textContaining('No weigh-ins in the last 30 days'),
      findsOneWidget,
    );
    expect(find.textContaining('Your last weigh-in was'), findsOneWidget);
    expect(find.text('No weigh-ins yet'), findsNothing);
  });

  testWidgets('body entry can be deleted from the edit sheet', (tester) async {
    final now = DateTime.now();
    await trackerState.saveBodyEntry(
      entry('b1', DateTime(now.year, now.month, now.day, 7), 72.4),
    );

    await openBody(tester);

    final tile = find.byKey(const ValueKey('body-entry-b1'));
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();

    final deleteButton = find.byKey(const Key('delete-body-button'));
    await tester.ensureVisible(deleteButton);
    await tester.pumpAndSettle();
    await tester.tap(deleteButton);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.text('No weigh-ins yet'), findsOneWidget);
  });

  test('saving twice on the same day replaces the weigh-in', () async {
    final now = DateTime.now();
    await trackerState.saveBodyEntry(
      entry('b1', DateTime(now.year, now.month, now.day, 7), 72.4),
    );
    await trackerState.saveBodyEntry(
      entry('b2', DateTime(now.year, now.month, now.day, 8), 72.0),
    );

    final today = trackerState.bodyEntriesForDate(now);
    expect(today, hasLength(1));
    expect(today.single.weightKg, 72.0);
  });

  test('editing a weigh-in replaces its old day', () async {
    final first = entry('b1', DateTime(2026, 12, 1, 7), 73.0);
    await trackerState.saveBodyEntry(first);

    final moved = first.copyWith(
      timestamp: DateTime(2026, 12, 2, 7),
      weightKg: 72.6,
    );
    await trackerState.saveBodyEntry(moved, previous: first);

    expect(trackerState.bodyEntriesForDate(DateTime(2026, 12, 1)), isEmpty);
    final day = trackerState.bodyEntriesForDate(DateTime(2026, 12, 2));
    expect(day.single.id, 'b1');
    expect(day.single.weightKg, 72.6);
  });

  test(
    'editing a weigh-in removes the stale copy from the old month',
    () async {
      final first = entry('b1', DateTime(2026, 11, 30, 7), 73.0);
      await trackerState.saveBodyEntry(first);

      final moved = first.copyWith(timestamp: DateTime(2026, 12, 1, 7));
      await trackerState.saveBodyEntry(moved, previous: first);

      expect(trackerState.bodyEntriesForDate(DateTime(2026, 11, 30)), isEmpty);
      expect(
        trackerState.bodyEntriesForDate(DateTime(2026, 12, 1)).single.id,
        'b1',
      );
      expect(vault.bodyLogs['2026-11'], isEmpty);
      expect(vault.bodyLogs['2026-12'], hasLength(1));
    },
  );
}
