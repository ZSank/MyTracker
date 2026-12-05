import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Metadata describing the installed app build.
class AppBuildInfo {
  const AppBuildInfo({
    required this.appName,
    required this.packageName,
    required this.versionName,
    required this.versionCode,
    required this.buildType,
    this.builtAt,
  });

  factory AppBuildInfo.fromMap(Map<Object?, Object?> map) {
    final appName = map['appName'];
    final packageName = map['packageName'];
    final versionName = map['versionName'];
    final versionCode = map['versionCode'];
    final buildType = map['buildType'];
    final buildTimestamp = map['buildTimestamp'];

    return AppBuildInfo(
      appName: appName is String && appName.isNotEmpty
          ? appName
          : _fallback.appName,
      packageName: packageName is String && packageName.isNotEmpty
          ? packageName
          : _fallback.packageName,
      versionName: versionName is String && versionName.isNotEmpty
          ? versionName
          : _fallback.versionName,
      versionCode: versionCode is int ? versionCode : _fallback.versionCode,
      buildType: buildType is String && buildType.isNotEmpty
          ? buildType
          : _fallback.buildType,
      builtAt: buildTimestamp is String
          ? DateTime.tryParse(buildTimestamp)?.toLocal()
          : null,
    );
  }

  static const AppBuildInfo _fallback = AppBuildInfo(
    appName: 'StrideTracker',
    packageName: 'com.example.junk_food_tracker',
    versionName: '1.0.0',
    versionCode: 1,
    buildType: kReleaseMode ? 'release' : 'debug',
  );

  final String appName;
  final String packageName;
  final String versionName;
  final int versionCode;
  final String buildType;
  final DateTime? builtAt;

  String get versionLabel => '$versionName ($versionCode)';
}

/// Reads app version and build timestamp from the Android host.
class AppInfoService {
  AppInfoService._() : _isAndroidOverride = null;

  /// Creates an isolated instance for unit tests.
  @visibleForTesting
  AppInfoService.forTesting({bool isAndroid = true})
    : _isAndroidOverride = isAndroid;

  static final AppInfoService instance = AppInfoService._();

  static const MethodChannel _settingsChannel = MethodChannel(
    'stride_tracker/settings',
  );

  final bool? _isAndroidOverride;
  AppBuildInfo? _cached;

  bool get _isAndroid => _isAndroidOverride ?? Platform.isAndroid;

  /// Loads build metadata, caching the platform response for the session.
  Future<AppBuildInfo> load() async {
    if (_cached != null) return _cached!;
    if (!_isAndroid) {
      return AppBuildInfo._fallback;
    }

    try {
      final raw = await _settingsChannel.invokeMethod<Map<Object?, Object?>>(
        'getAppInfo',
      );
      if (raw == null) return AppBuildInfo._fallback;
      final info = AppBuildInfo.fromMap(raw);
      _cached = info;
      return info;
    } catch (error) {
      debugPrint('Could not load app build info: $error');
      return AppBuildInfo._fallback;
    }
  }
}
