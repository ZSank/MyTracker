import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:junk_food_tracker/core/services/app_info_service.dart';
import 'package:junk_food_tracker/core/state/tracker_state.dart';
import 'package:junk_food_tracker/main.dart';
import 'package:junk_food_tracker/shared/utils/formatters.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_vault_service.dart';

void main() {
  const channel = MethodChannel('stride_tracker/settings');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('AppInfoService parses Android build metadata from channel', () async {
    final builtUtc = DateTime.utc(2026, 12, 5, 15, 45, 12);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'getAppInfo') {
            return <String, Object?>{
              'appName': 'StrideTracker',
              'packageName': 'com.example.junk_food_tracker',
              'versionName': '1.2.3',
              'versionCode': 42,
              'buildType': 'release',
              'buildTimestamp': builtUtc.toIso8601String(),
            };
          }
          return null;
        });

    final service = AppInfoService.forTesting(isAndroid: true);
    final info = await service.load();

    expect(info.appName, 'StrideTracker');
    expect(info.packageName, 'com.example.junk_food_tracker');
    expect(info.versionLabel, '1.2.3 (42)');
    expect(info.buildType, 'release');
    expect(info.builtAt?.isAtSameMomentAs(builtUtc), isTrue);
    expect(
      formatBuildDateTime(info.builtAt!),
      formatBuildDateTime(builtUtc.toLocal()),
    );
  });

  test('AppInfoService returns fallback when not on Android', () async {
    final service = AppInfoService.forTesting(isAndroid: false);
    final info = await service.load();

    expect(info.appName, 'StrideTracker');
    expect(info.versionLabel, '1.0.0 (1)');
    expect(info.builtAt, isNull);
  });

  testWidgets('settings screen opens About dialog with app details', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      TrackerState.vaultPathPreferenceKey: '/virtual/about-vault',
    });
    final trackerState = TrackerState(vaultService: FakeVaultService());
    await trackerState.init();

    await tester.pumpWidget(JunkFoodTrackerApp(trackerState: trackerState));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-settings-button')));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const Key('open-about-button')),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('open-about-button')));
    await tester.pumpAndSettle();

    expect(find.text('StrideTracker'), findsOneWidget);
    expect(find.text('Version'), findsOneWidget);
    expect(find.text('1.0.0 (1)'), findsOneWidget);
    expect(find.text('Built on'), findsOneWidget);
    expect(find.text('Package'), findsOneWidget);
    expect(find.text('com.example.junk_food_tracker'), findsOneWidget);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Built on'), findsNothing);
  });
}
