enum InstallMethod {
  androidApk,
  androidLinked,
  linuxAppImage,
  linuxRawBinary,
  linuxArchive,
  linuxFlatpak,
  linuxDeb,
  linuxRpm,
  linuxRpmOstree,
}

class InstalledAppRecord {
  final int? id;
  final String serverId;
  final String repoFullName;
  final InstallMethod installMethod;
  final String installedTag;
  final int installedReleaseId;
  final String installedVersionName;
  final int? installedVersionCode;
  final String installedAssetName;
  final String? installedAssetSha256;
  final String? androidPackageId;
  final String? androidCertSha256;
  final String? linuxInstallPath;
  final String? linuxExecPath;
  final String? linuxDesktopFile;
  final String? linuxSymlinkPath;
  final String? linuxSystemPackageName;
  final DateTime installedAt;

  const InstalledAppRecord({
    this.id,
    required this.serverId,
    required this.repoFullName,
    required this.installMethod,
    required this.installedTag,
    required this.installedReleaseId,
    required this.installedVersionName,
    this.installedVersionCode,
    required this.installedAssetName,
    this.installedAssetSha256,
    this.androidPackageId,
    this.androidCertSha256,
    this.linuxInstallPath,
    this.linuxExecPath,
    this.linuxDesktopFile,
    this.linuxSymlinkPath,
    this.linuxSystemPackageName,
    required this.installedAt,
  });

  String get appKey => '$serverId::$repoFullName';

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'server_id': serverId,
        'repo_full_name': repoFullName,
        'install_method': installMethod.name,
        'installed_tag': installedTag,
        'installed_release_id': installedReleaseId,
        'installed_version_name': installedVersionName,
        'installed_version_code': installedVersionCode,
        'installed_asset_name': installedAssetName,
        'installed_asset_sha256': installedAssetSha256,
        'android_package_id': androidPackageId,
        'android_cert_sha256': androidCertSha256,
        'linux_install_path': linuxInstallPath,
        'linux_exec_path': linuxExecPath,
        'linux_desktop_file': linuxDesktopFile,
        'linux_symlink_path': linuxSymlinkPath,
        'linux_system_package_name': linuxSystemPackageName,
        'installed_at': installedAt.toIso8601String(),
      };

  factory InstalledAppRecord.fromMap(Map<String, Object?> map) {
    final methodName = (map['install_method'] ?? '').toString();
    final method = InstallMethod.values.firstWhere(
      (m) => m.name == methodName,
      orElse: () => InstallMethod.linuxAppImage,
    );
    return InstalledAppRecord(
      id: map['id'] as int?,
      serverId: map['server_id']! as String,
      repoFullName: map['repo_full_name']! as String,
      installMethod: method,
      installedTag: (map['installed_tag'] ?? '').toString(),
      installedReleaseId: (map['installed_release_id'] as int?) ?? 0,
      installedVersionName: (map['installed_version_name'] ?? '').toString(),
      installedVersionCode: map['installed_version_code'] as int?,
      installedAssetName: (map['installed_asset_name'] ?? '').toString(),
      installedAssetSha256: map['installed_asset_sha256'] as String?,
      androidPackageId: map['android_package_id'] as String?,
      androidCertSha256: map['android_cert_sha256'] as String?,
      linuxInstallPath: map['linux_install_path'] as String?,
      linuxExecPath: map['linux_exec_path'] as String?,
      linuxDesktopFile: map['linux_desktop_file'] as String?,
      linuxSymlinkPath: map['linux_symlink_path'] as String?,
      linuxSystemPackageName: map['linux_system_package_name'] as String?,
      installedAt: DateTime.tryParse((map['installed_at'] ?? '').toString()) ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}

class DeviceInstalledApp {
  final String packageName;
  final String appName;
  final String versionName;
  final int versionCode;
  final String? certSha256;
  final bool isSystemApp;

  const DeviceInstalledApp({
    required this.packageName,
    required this.appName,
    required this.versionName,
    required this.versionCode,
    this.certSha256,
    this.isSystemApp = false,
  });

  factory DeviceInstalledApp.fromMap(Map<Object?, Object?> map) =>
      DeviceInstalledApp(
        packageName: (map['packageName'] ?? '').toString(),
        appName: (map['appName'] ?? '').toString(),
        versionName: (map['versionName'] ?? '').toString(),
        versionCode: (map['versionCode'] as num?)?.toInt() ?? 0,
        certSha256: map['certSha256'] as String?,
        isSystemApp: map['isSystemApp'] == true,
      );
}
