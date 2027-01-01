import '../core/asset_matcher.dart';
import '../core/version_comparator.dart';
import 'gitea_repo.dart';
import 'gitstore_manifest.dart';
import 'installed_app.dart';
import 'server_config.dart';

enum InstallStatus {
  notInstalled,
  installed,
  updateAvailable,
  incompatible,
  noReleases,
}

class CatalogEntry {
  final ServerConfig server;
  final GiteaRepo repo;
  final GitstoreManifest? manifest;
  final List<GiteaRelease> releases;
  final bool includePrereleases;
  final GiteaRelease? latestCompatibleRelease;
  final List<MatchedAsset> matchedAssets;
  final InstalledAppRecord? installedRecord;
  final DeviceInstalledApp? liveAndroidApp;
  final DeviceInstalledApp? suggestedAndroidApp;
  final bool isSelfApp;
  final String? selfVersionName;

  const CatalogEntry({
    required this.server,
    required this.repo,
    this.manifest,
    this.releases = const [],
    this.includePrereleases = false,
    this.latestCompatibleRelease,
    this.matchedAssets = const [],
    this.installedRecord,
    this.liveAndroidApp,
    this.suggestedAndroidApp,
    this.isSelfApp = false,
    this.selfVersionName,
  });

  String get appKey => '${server.id}::${repo.fullName}';

  String get displayName => manifest?.name ?? repo.name;

  String get summary {
    if (manifest?.summary != null) return manifest!.summary!;
    if (repo.description.trim().isNotEmpty) return repo.description.trim();
    return repo.fullName;
  }

  String? get iconUrl {
    final fromManifest = GitstoreManifest.resolveAssetUrl(
      pathOrUrl: manifest?.icon,
      apiBaseUrl: server.apiBaseUrl,
      repoFullName: repo.fullName,
      defaultBranch: repo.defaultBranch,
      provider: server.provider,
      baseUrl: server.normalizedBaseUrl,
    );
    if (fromManifest != null) return fromManifest;
    if (repo.avatarUrl.isNotEmpty) return repo.avatarUrl;
    return null;
  }

  List<String> get screenshotUrls => (manifest?.screenshots ?? const [])
      .map((s) => GitstoreManifest.resolveAssetUrl(
            pathOrUrl: s,
            apiBaseUrl: server.apiBaseUrl,
            repoFullName: repo.fullName,
            defaultBranch: repo.defaultBranch,
            provider: server.provider,
            baseUrl: server.normalizedBaseUrl,
          ))
      .whereType<String>()
      .toList();

  MatchedAsset? get preferredAsset =>
      matchedAssets.isNotEmpty ? matchedAssets.first : null;

  bool get hasCompatibleRelease =>
      latestCompatibleRelease != null && matchedAssets.isNotEmpty;

  bool get isInstalled => installedRecord != null || liveAndroidApp != null || isSelfApp;

  String? get currentVersionLabel {
    if (installedRecord != null && installedRecord!.installedTag.isNotEmpty) {
      return installedRecord!.installedTag;
    }
    if (liveAndroidApp != null && liveAndroidApp!.versionName.isNotEmpty) {
      return liveAndroidApp!.versionName;
    }
    if (isSelfApp && selfVersionName != null && selfVersionName!.isNotEmpty) {
      return selfVersionName;
    }
    return null;
  }

  InstallStatus get status {
    if (isInstalled && latestCompatibleRelease != null) {
      final current = currentVersionLabel ?? '';
      if (current.isNotEmpty &&
          isNewerVersion(
            latestCompatibleRelease!.tagName,
            current,
            candidateReleaseId: latestCompatibleRelease!.id,
            currentReleaseId: installedRecord?.installedReleaseId,
            candidatePublishedAt: latestCompatibleRelease!.publishedAt,
            currentInstalledAt: installedRecord?.installedAt,
          )) {
        return InstallStatus.updateAvailable;
      }
      return InstallStatus.installed;
    }
    if (isInstalled) return InstallStatus.installed;
    if (releases.isEmpty) return InstallStatus.noReleases;
    if (!hasCompatibleRelease) return InstallStatus.incompatible;
    return InstallStatus.notInstalled;
  }

  bool get hasUpdate => status == InstallStatus.updateAvailable;

  CatalogEntry copyWith({
    bool? includePrereleases,
    InstalledAppRecord? installedRecord,
    DeviceInstalledApp? liveAndroidApp,
    DeviceInstalledApp? suggestedAndroidApp,
  }) {
    return CatalogEntry(
      server: server,
      repo: repo,
      manifest: manifest,
      releases: releases,
      includePrereleases: includePrereleases ?? this.includePrereleases,
      latestCompatibleRelease: latestCompatibleRelease,
      matchedAssets: matchedAssets,
      installedRecord: installedRecord ?? this.installedRecord,
      liveAndroidApp: liveAndroidApp ?? this.liveAndroidApp,
      suggestedAndroidApp: suggestedAndroidApp ?? this.suggestedAndroidApp,
      isSelfApp: isSelfApp,
      selfVersionName: selfVersionName,
    );
  }
}
