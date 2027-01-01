import 'package:flutter/services.dart';

import '../models/installed_app.dart';

enum AndroidInstallOutcome {
  launchedInstaller,
  needsUnknownSourcesPermission,
  signatureMismatch,
  downgradeBlocked,
  invalidApk,
}

class AndroidInstallResult {
  final AndroidInstallOutcome outcome;
  final DeviceInstalledApp? apkInfo;
  final DeviceInstalledApp? existingInfo;
  final String? message;

  const AndroidInstallResult({
    required this.outcome,
    this.apkInfo,
    this.existingInfo,
    this.message,
  });
}

class AndroidInstaller {
  static const _channel = MethodChannel('com.austeregrim.gitstore/platform');

  Future<List<DeviceInstalledApp>> getInstalledPackages() async {
    final raw = await _channel.invokeListMethod<dynamic>('getInstalledPackages');
    if (raw == null) return const [];
    return raw
        .whereType<Map<Object?, Object?>>()
        .map(DeviceInstalledApp.fromMap)
        .toList();
  }

  Future<DeviceInstalledApp?> getPackageInfo(String packageName) async {
    final raw = await _channel.invokeMapMethod<Object?, Object?>(
      'getPackageInfo',
      {'packageName': packageName},
    );
    if (raw == null) return null;
    return DeviceInstalledApp.fromMap(raw);
  }

  Future<DeviceInstalledApp?> inspectApk(String filePath) async {
    final raw = await _channel.invokeMapMethod<Object?, Object?>(
      'inspectApk',
      {'filePath': filePath},
    );
    if (raw == null) return null;
    return DeviceInstalledApp.fromMap(raw);
  }

  Future<bool> canRequestPackageInstalls() async {
    return await _channel.invokeMethod<bool>('canRequestPackageInstalls') ?? false;
  }

  Future<void> openUnknownSourcesSettings() async {
    await _channel.invokeMethod<void>('openUnknownSourcesSettings');
  }

  Future<AndroidInstallResult> prepareAndInstallApk(String filePath) async {
    final allowed = await canRequestPackageInstalls();
    if (!allowed) {
      return const AndroidInstallResult(
        outcome: AndroidInstallOutcome.needsUnknownSourcesPermission,
        message: 'Allow Gitstore to install unknown apps, then try again.',
      );
    }

    final apk = await inspectApk(filePath);
    if (apk == null || apk.packageName.isEmpty) {
      return const AndroidInstallResult(
        outcome: AndroidInstallOutcome.invalidApk,
        message: 'Could not read APK package metadata.',
      );
    }

    final existing = await getPackageInfo(apk.packageName);
    if (existing != null) {
      if (existing.certSha256 != null &&
          apk.certSha256 != null &&
          existing.certSha256 != apk.certSha256) {
        return AndroidInstallResult(
          outcome: AndroidInstallOutcome.signatureMismatch,
          apkInfo: apk,
          existingInfo: existing,
          message:
              '${apk.packageName} is already installed with a different signing certificate. Uninstall the existing app first to install this build.',
        );
      }
      if (apk.versionCode < existing.versionCode) {
        return AndroidInstallResult(
          outcome: AndroidInstallOutcome.downgradeBlocked,
          apkInfo: apk,
          existingInfo: existing,
          message:
              'This APK (${apk.versionName}, code ${apk.versionCode}) is older than the installed version (${existing.versionName}, code ${existing.versionCode}). Uninstall first to roll back.',
        );
      }
    }

    await _channel.invokeMethod<void>('installApk', {'filePath': filePath});
    return AndroidInstallResult(
      outcome: AndroidInstallOutcome.launchedInstaller,
      apkInfo: apk,
      existingInfo: existing,
    );
  }

  Future<void> uninstallPackage(String packageName) async {
    await _channel.invokeMethod<void>(
      'uninstallPackage',
      {'packageName': packageName},
    );
  }

  Future<bool> launchPackage(String packageName) async {
    return await _channel.invokeMethod<bool>(
          'launchPackage',
          {'packageName': packageName},
        ) ??
        false;
  }

  /// Finds a likely matching non-system Android app for a Gitea repo name.
  static DeviceInstalledApp? findFuzzyMatch({
    required String repoName,
    required List<DeviceInstalledApp> installedApps,
  }) {
    final normRepo = _normalize(repoName);
    if (normRepo.length < 3) return null;

    for (final app in installedApps) {
      if (app.isSystemApp) continue;
      final normApp = _normalize(app.appName);
      final pkgSuffix = _normalize(app.packageName.split('.').last);
      if (normApp == normRepo || pkgSuffix == normRepo) {
        return app;
      }
    }
    return null;
  }

  static String _normalize(String input) {
    return input.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  }
}
