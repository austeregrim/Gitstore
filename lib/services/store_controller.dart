import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/asset_matcher.dart';
import '../core/checksum_parser.dart';
import '../models/catalog_entry.dart';
import '../models/gitea_repo.dart';
import '../models/gitstore_manifest.dart';
import '../models/installed_app.dart';
import '../models/platform_info.dart';
import '../models/server_config.dart';
import 'android_installer.dart';
import 'database_service.dart';
import 'gitea_api_client.dart';
import 'linux_installer.dart';
import 'platform_detector.dart';
import 'secret_store.dart';

enum TransferPhase { downloading, verifying, installing, done, failed }

class TransferState {
  final TransferPhase phase;
  final double? progress;
  final String message;
  final bool? checksumVerified;
  final String? checksumNote;

  const TransferState({
    required this.phase,
    this.progress,
    required this.message,
    this.checksumVerified,
    this.checksumNote,
  });
}

class InstallActionResult {
  final bool success;
  final String message;
  final bool requiresReboot;
  final bool requiresRestart;
  final AndroidInstallResult? androidConflict;

  const InstallActionResult({
    required this.success,
    required this.message,
    this.requiresReboot = false,
    this.requiresRestart = false,
    this.androidConflict,
  });
}

class StoreController extends ChangeNotifier {
  static const String selfPackageId = 'com.austeregrim.gitstore';

  final DatabaseService db;
  final SecretStore secrets;
  final GiteaApiClient api;
  final PlatformDetector platformDetector;
  final AndroidInstaller androidInstaller;
  final LinuxInstaller linuxInstaller;

  PlatformInfo platformInfo = const PlatformInfo(
    platform: DevicePlatform.linux,
    arch: CpuArch.x86_64,
  );
  PackageInfo? packageInfo;

  bool initialized = false;
  bool isRefreshing = false;
  bool showAllRepos = false;
  ThemeMode themeMode = ThemeMode.system;
  String searchQuery = '';
  String? selectedServerId;

  List<ServerConfig> servers = const [];
  List<CatalogEntry> catalog = const [];
  Map<String, String> serverWarnings = const {};
  List<DeviceInstalledApp> androidInstalledApps = const [];
  final Map<String, TransferState> transfers = {};

  Map<String, InstalledAppRecord> _installedByKey = {};
  final Map<String, bool> _prereleasePrefs = {};

  StoreController({
    DatabaseService? db,
    SecretStore? secrets,
    GiteaApiClient? api,
    PlatformDetector? platformDetector,
    AndroidInstaller? androidInstaller,
    LinuxInstaller? linuxInstaller,
  })  : db = db ?? DatabaseService(),
        secrets = secrets ?? SecretStore(),
        api = api ?? GiteaApiClient(),
        platformDetector = platformDetector ?? PlatformDetector(),
        androidInstaller = androidInstaller ?? AndroidInstaller(),
        linuxInstaller = linuxInstaller ?? LinuxInstaller();

  String get currentVersionName => packageInfo?.version ?? '0.1.0';

  List<CatalogEntry> get filteredExploreEntries {
    final q = searchQuery.trim().toLowerCase();
    return catalog.where((entry) {
      if (selectedServerId != null && entry.server.id != selectedServerId) {
        return false;
      }
      if (!showAllRepos) {
        if (entry.repo.isArchived || entry.repo.isEmpty) return false;
        if (!entry.hasCompatibleRelease && !entry.isInstalled) return false;
      }
      if (q.isNotEmpty) {
        final hay = '${entry.displayName} ${entry.repo.fullName} ${entry.summary}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  List<CatalogEntry> get installedEntries =>
      catalog.where((e) => e.isInstalled).toList();

  List<CatalogEntry> get updateEntries =>
      catalog.where((e) => e.hasUpdate).toList();

  CatalogEntry? get selfUpdateEntry {
    for (final e in catalog) {
      if (e.isSelfApp && e.hasUpdate) return e;
    }
    return null;
  }

  Future<void> initialize() async {
    platformInfo = await platformDetector.detect();
    try {
      packageInfo = await PackageInfo.fromPlatform();
    } catch (_) {}

    final savedTheme = await db.getPref('theme_mode');
    themeMode = switch (savedTheme) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    showAllRepos = (await db.getPref('show_all_repos')) == 'true';

    servers = await db.getServers();
    await _loadInstalledRecords();
    await _loadCachedCatalog();
    initialized = true;
    notifyListeners();

    if (servers.isNotEmpty) {
      await refreshAll();
    }
  }

  Future<void> _loadInstalledRecords() async {
    final records = await db.getInstalledApps();
    _installedByKey = {for (final r in records) r.appKey: r};

    if (platformInfo.isAndroid) {
      try {
        androidInstalledApps = await androidInstaller.getInstalledPackages();
      } catch (_) {}
      final byPkg = {for (final a in androidInstalledApps) a.packageName: a};
      for (final rec in List<InstalledAppRecord>.from(_installedByKey.values)) {
        if (rec.androidPackageId != null && !byPkg.containsKey(rec.androidPackageId)) {
          await db.deleteInstalledApp(rec.serverId, rec.repoFullName);
          _installedByKey.remove(rec.appKey);
        }
      }
    } else {
      for (final rec in List<InstalledAppRecord>.from(_installedByKey.values)) {
        final stillThere = await linuxInstaller.isStillInstalled(rec);
        if (!stillThere) {
          await db.deleteInstalledApp(rec.serverId, rec.repoFullName);
          _installedByKey.remove(rec.appKey);
        }
      }
    }
  }

  Future<void> _loadCachedCatalog() async {
    final entries = <CatalogEntry>[];
    for (final server in servers) {
      final repos = await db.getCachedRepos(server.id);
      for (final repo in repos) {
        final releases = await db.getCachedReleases(server.id, repo.fullName);
        final manifest = await db.getCachedManifest(server.id, repo.fullName);
        final pre = await _getPrereleasePref(server.id, repo.fullName);
        entries.add(_buildEntry(server, repo, releases, manifest, pre));
      }
    }
    catalog = entries;
    _sortCatalog();
  }

  Future<void> refreshInstalledStateOnly() async {
    await _loadInstalledRecords();
    catalog = catalog
        .map((e) => _buildEntry(
              e.server,
              e.repo,
              e.releases,
              e.manifest,
              e.includePrereleases,
            ))
        .toList();
    _sortCatalog();
    notifyListeners();
  }

  Future<void> refreshAll() async {
    if (isRefreshing) return;
    isRefreshing = true;
    final warnings = <String, String>{};
    notifyListeners();

    try {
      await _loadInstalledRecords();
      final nextEntries = <CatalogEntry>[];

      for (final server in servers) {
        final token = server.hasToken ? await secrets.readToken(server.id) : null;
        try {
          final reposEtagKey = '${server.id}::repos';
          final reposRes = await api.fetchRepositoriesWithEtag(
            server,
            token: token,
            etag: await db.getEtag(reposEtagKey),
          );
          final List<GiteaRepo> repos;
          if (reposRes.notModified) {
            repos = await db.getCachedRepos(server.id);
          } else {
            repos = reposRes.data ?? const [];
            await db.replaceCachedRepos(server.id, repos);
            if (reposRes.etag != null && reposRes.etag!.isNotEmpty) {
              await db.saveEtag(reposEtagKey, reposRes.etag!);
            }
          }

          for (final repo in repos) {
            List<GiteaRelease> releases = const [];
            GitstoreManifest? manifest;
            try {
              final relEtagKey = '${server.id}::rel::${repo.fullName}';
              final relRes = await api.fetchReleasesWithEtag(
                server,
                repo.fullName,
                token: token,
                etag: await db.getEtag(relEtagKey),
              );
              if (relRes.notModified) {
                releases = await db.getCachedReleases(server.id, repo.fullName);
              } else {
                releases = relRes.data ?? const [];
                await db.saveCachedReleases(server.id, repo.fullName, releases);
                if (relRes.etag != null && relRes.etag!.isNotEmpty) {
                  await db.saveEtag(relEtagKey, relRes.etag!);
                }
              }
            } catch (e) {
              final msg = e.toString();
              if (msg.contains('403') || msg.contains('429') || msg.toLowerCase().contains('rate limit')) {
                warnings[server.id] = msg;
              }
              releases = await db.getCachedReleases(server.id, repo.fullName);
            }

            if (releases.isNotEmpty) {
              try {
                manifest = await api.fetchManifest(
                  server,
                  repo.fullName,
                  repo.defaultBranch,
                  token: token,
                );
                await db.saveCachedManifest(server.id, repo.fullName, manifest);
              } catch (_) {
                manifest = await db.getCachedManifest(server.id, repo.fullName);
              }
            } else {
              manifest = await db.getCachedManifest(server.id, repo.fullName);
            }
            final pre = await _getPrereleasePref(server.id, repo.fullName);
            nextEntries.add(_buildEntry(server, repo, releases, manifest, pre));
          }
        } catch (e) {
          warnings[server.id] = 'Offline or unreachable: $e';
          final cachedRepos = await db.getCachedRepos(server.id);
          for (final repo in cachedRepos) {
            final releases = await db.getCachedReleases(server.id, repo.fullName);
            final manifest = await db.getCachedManifest(server.id, repo.fullName);
            final pre = await _getPrereleasePref(server.id, repo.fullName);
            nextEntries.add(_buildEntry(server, repo, releases, manifest, pre));
          }
        }
      }

      serverWarnings = warnings;
      catalog = nextEntries;
      _sortCatalog();
    } finally {
      isRefreshing = false;
      notifyListeners();
    }
  }

  CatalogEntry _buildEntry(
    ServerConfig server,
    GiteaRepo repo,
    List<GiteaRelease> releases,
    GitstoreManifest? manifest,
    bool includePrereleases,
  ) {
    final key = '${server.id}::${repo.fullName}';
    final rec = _installedByKey[key];

    final candidateReleases = releases
        .where((r) => !r.isDraft && (includePrereleases || !r.isPrerelease))
        .toList();

    GiteaRelease? latestCompat;
    List<MatchedAsset> matched = const [];
    for (final rel in candidateReleases) {
      final m = matchAssets(rel.assets, platformInfo, manifest: manifest);
      if (m.isNotEmpty) {
        latestCompat = rel;
        matched = m;
        break;
      }
    }

    DeviceInstalledApp? liveAndroid;
    DeviceInstalledApp? suggestedAndroid;
    if (platformInfo.isAndroid) {
      final targetPkg = rec?.androidPackageId ?? manifest?.android?.packageId;
      if (targetPkg != null && targetPkg.isNotEmpty) {
        for (final app in androidInstalledApps) {
          if (app.packageName == targetPkg) {
            liveAndroid = app;
            break;
          }
        }
      }
      if (liveAndroid == null && rec == null) {
        suggestedAndroid = AndroidInstaller.findFuzzyMatch(
          repoName: manifest?.name ?? repo.name,
          installedApps: androidInstalledApps,
        );
      }
    }

    final isSelf = (platformInfo.isAndroid &&
            (manifest?.android?.packageId == selfPackageId ||
                repo.name.toLowerCase() == 'gitstore')) ||
        (platformInfo.isLinux && repo.name.toLowerCase() == 'gitstore');

    return CatalogEntry(
      server: server,
      repo: repo,
      manifest: manifest,
      releases: releases,
      includePrereleases: includePrereleases,
      latestCompatibleRelease: latestCompat,
      matchedAssets: matched,
      installedRecord: rec,
      liveAndroidApp: liveAndroid,
      suggestedAndroidApp: suggestedAndroid,
      isSelfApp: isSelf,
      selfVersionName: isSelf ? currentVersionName : null,
    );
  }

  void _sortCatalog() {
    catalog.sort((a, b) {
      final aPri = a.hasUpdate ? 0 : (a.isInstalled ? 1 : (a.hasCompatibleRelease ? 2 : 3));
      final bPri = b.hasUpdate ? 0 : (b.isInstalled ? 1 : (b.hasCompatibleRelease ? 2 : 3));
      if (aPri != bPri) return aPri.compareTo(bPri);
      return a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase());
    });
  }

  // --- Server CRUD ---
  Future<void> saveServer(ServerConfig server, {String? token, bool clearToken = false}) async {
    var hasToken = server.hasToken;
    if (clearToken) {
      await secrets.deleteToken(server.id);
      hasToken = false;
    } else if (token != null && token.trim().isNotEmpty) {
      await secrets.saveToken(server.id, token.trim());
      hasToken = true;
    }
    final saved = server.copyWith(hasToken: hasToken);
    await db.upsertServer(saved);
    servers = await db.getServers();
    notifyListeners();
    await refreshAll();
  }

  Future<void> deleteServer(String serverId) async {
    await secrets.deleteToken(serverId);
    await db.deleteServer(serverId);
    if (selectedServerId == serverId) selectedServerId = null;
    servers = await db.getServers();
    catalog = catalog.where((e) => e.server.id != serverId).toList();
    notifyListeners();
  }

  Future<ConnectionCheckResult> testServer(ServerConfig server, {String? token}) async {
    final effectiveToken = (token != null && token.trim().isNotEmpty)
        ? token.trim()
        : (server.hasToken ? await secrets.readToken(server.id) : null);
    return api.testConnection(server, token: effectiveToken);
  }

  // --- Preferences ---
  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode = mode;
    await db.setPref('theme_mode', mode.name);
    notifyListeners();
  }

  Future<void> setShowAllRepos(bool value) async {
    showAllRepos = value;
    await db.setPref('show_all_repos', value ? 'true' : 'false');
    notifyListeners();
  }

  void setSearchQuery(String query) {
    searchQuery = query;
    notifyListeners();
  }

  void setSelectedServer(String? serverId) {
    selectedServerId = serverId;
    notifyListeners();
  }

  Future<bool> _getPrereleasePref(String serverId, String repoFullName) async {
    final key = 'prerelease:$serverId:$repoFullName';
    if (_prereleasePrefs.containsKey(key)) return _prereleasePrefs[key]!;
    final val = (await db.getPref(key)) == 'true';
    _prereleasePrefs[key] = val;
    return val;
  }

  Future<void> togglePrereleases(CatalogEntry entry) async {
    final next = !entry.includePrereleases;
    final key = 'prerelease:${entry.server.id}:${entry.repo.fullName}';
    _prereleasePrefs[key] = next;
    await db.setPref(key, next ? 'true' : 'false');
    await refreshInstalledStateOnly();
    catalog = catalog.map((e) {
      if (e.appKey == entry.appKey) {
        return _buildEntry(e.server, e.repo, e.releases, e.manifest, next);
      }
      return e;
    }).toList();
    _sortCatalog();
    notifyListeners();
  }

  Future<void> clearCache() async {
    await db.clearCache();
    catalog = const [];
    notifyListeners();
    await refreshAll();
  }

  // --- README ---
  Future<String?> loadReadme(CatalogEntry entry) async {
    final token = entry.server.hasToken ? await secrets.readToken(entry.server.id) : null;
    return api.fetchReadme(
      entry.server,
      entry.repo.fullName,
      entry.repo.defaultBranch,
      token: token,
    );
  }

  // --- Install / Update / Uninstall ---
  Future<InstallActionResult> installOrUpdate({
    required CatalogEntry entry,
    required GiteaRelease release,
    required MatchedAsset matchedAsset,
  }) async {
    final key = entry.appKey;
    final token = entry.server.hasToken ? await secrets.readToken(entry.server.id) : null;

    try {
      transfers[key] = TransferState(
        phase: TransferPhase.downloading,
        progress: 0,
        message: 'Downloading ${matchedAsset.asset.name}...',
      );
      notifyListeners();

      final tempDir = await getTemporaryDirectory();
      final dlDir = Directory(p.join(tempDir.path, 'downloads'));
      await dlDir.create(recursive: true);
      final safeName = matchedAsset.asset.name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final destPath = p.join(dlDir.path, safeName);

      final downloaded = await api.downloadAsset(
        entry.server,
        matchedAsset.asset.downloadUrl,
        destPath,
        token: token,
        onProgress: (received, total) {
          final pct = total > 0 ? (received / total).clamp(0.0, 1.0) : null;
          transfers[key] = TransferState(
            phase: TransferPhase.downloading,
            progress: pct,
            message: 'Downloading ${matchedAsset.asset.name}...',
          );
          notifyListeners();
        },
      );

      // Verify SHA-256 checksum if published.
      transfers[key] = const TransferState(
        phase: TransferPhase.verifying,
        message: 'Verifying SHA-256 integrity...',
      );
      notifyListeners();

      final actualSha = await computeFileSha256(downloaded);
      bool? checksumOk;
      String checksumNote = 'No checksum file published';
      final checksumAsset = findChecksumAsset(release.assets, matchedAsset.asset.name);
      if (checksumAsset != null) {
        final checksumText = await api.fetchTextAsset(
          entry.server,
          checksumAsset.downloadUrl,
          token: token,
        );
        if (checksumText != null) {
          final expected = parseExpectedSha256(checksumText, matchedAsset.asset.name);
          if (expected != null) {
            if (expected == actualSha) {
              checksumOk = true;
              checksumNote = 'Verified via ${checksumAsset.name}';
            } else {
              checksumOk = false;
              checksumNote = 'SHA-256 mismatch against ${checksumAsset.name}';
              if (await downloaded.exists()) await downloaded.delete();
              transfers[key] = TransferState(
                phase: TransferPhase.failed,
                message: checksumNote,
                checksumVerified: false,
                checksumNote: checksumNote,
              );
              notifyListeners();
              return InstallActionResult(success: false, message: checksumNote);
            }
          }
        }
      }

      transfers[key] = TransferState(
        phase: TransferPhase.installing,
        message: 'Installing ${entry.displayName}...',
        checksumVerified: checksumOk,
        checksumNote: checksumNote,
      );
      notifyListeners();

      if (platformInfo.isAndroid) {
        final res = await androidInstaller.prepareAndInstallApk(downloaded.path);
        if (res.outcome != AndroidInstallOutcome.launchedInstaller) {
          transfers[key] = TransferState(
            phase: TransferPhase.failed,
            message: res.message ?? 'Install blocked',
            checksumVerified: checksumOk,
            checksumNote: checksumNote,
          );
          notifyListeners();
          return InstallActionResult(
            success: false,
            message: res.message ?? 'Install blocked',
            androidConflict: res,
          );
        }

        final rec = InstalledAppRecord(
          serverId: entry.server.id,
          repoFullName: entry.repo.fullName,
          installMethod: InstallMethod.androidApk,
          installedTag: release.tagName,
          installedReleaseId: release.id,
          installedVersionName: res.apkInfo?.versionName ?? release.tagName,
          installedVersionCode: res.apkInfo?.versionCode,
          installedAssetName: matchedAsset.asset.name,
          installedAssetSha256: actualSha,
          androidPackageId: res.apkInfo?.packageName,
          androidCertSha256: res.apkInfo?.certSha256,
          installedAt: DateTime.now(),
        );
        await db.upsertInstalledApp(rec);
        _installedByKey[key] = rec;
        transfers[key] = TransferState(
          phase: TransferPhase.done,
          message: 'Installer opened',
          checksumVerified: checksumOk,
          checksumNote: checksumNote,
        );
        await refreshInstalledStateOnly();
        return const InstallActionResult(
          success: true,
          message: 'Android installer opened. Complete installation to finish.',
        );
      } else {
        final res = await linuxInstaller.install(
          serverId: entry.server.id,
          repoFullName: entry.repo.fullName,
          displayName: entry.displayName,
          tagName: release.tagName,
          releaseId: release.id,
          assetName: matchedAsset.asset.name,
          downloadedFile: downloaded,
          format: matchedAsset.format,
          platform: platformInfo,
          sha256Hex: actualSha,
          manifest: entry.manifest,
          isSelfApp: entry.isSelfApp,
          previousRecord: entry.installedRecord,
        );
        await db.upsertInstalledApp(res.record);
        _installedByKey[key] = res.record;
        transfers[key] = TransferState(
          phase: TransferPhase.done,
          message: res.requiresReboot
              ? 'Installed (reboot required)'
              : res.requiresRestart
                  ? 'Updated (restart Gitstore)'
                  : 'Installed ${release.tagName}',
          checksumVerified: checksumOk,
          checksumNote: checksumNote,
        );
        await refreshInstalledStateOnly();
        return InstallActionResult(
          success: true,
          message: res.requiresReboot
              ? 'Installed via rpm-ostree. Reboot to apply.'
              : res.requiresRestart
                  ? 'Gitstore updated. Restart Gitstore to use the new version.'
                  : 'Installed ${entry.displayName} (${release.tagName}).',
          requiresReboot: res.requiresReboot,
          requiresRestart: res.requiresRestart,
        );
      }
    } catch (e) {
      transfers[key] = TransferState(
        phase: TransferPhase.failed,
        message: 'Failed: $e',
      );
      notifyListeners();
      return InstallActionResult(success: false, message: 'Install failed: $e');
    }
  }

  Future<void> uninstall(CatalogEntry entry) async {
    final rec = entry.installedRecord;
    if (platformInfo.isAndroid) {
      final pkg = rec?.androidPackageId ?? entry.liveAndroidApp?.packageName;
      if (pkg != null && pkg.isNotEmpty) {
        await androidInstaller.uninstallPackage(pkg);
      }
      return;
    }
    if (rec != null) {
      await linuxInstaller.uninstall(rec);
      await db.deleteInstalledApp(rec.serverId, rec.repoFullName);
      _installedByKey.remove(entry.appKey);
      await refreshInstalledStateOnly();
    }
  }

  Future<bool> launch(CatalogEntry entry) async {
    if (platformInfo.isAndroid) {
      final pkg = entry.installedRecord?.androidPackageId ?? entry.liveAndroidApp?.packageName;
      if (pkg == null || pkg.isEmpty) return false;
      return androidInstaller.launchPackage(pkg);
    }
    final rec = entry.installedRecord;
    if (rec == null) return false;
    return linuxInstaller.launch(rec);
  }

  Future<void> linkAndroidPackage(CatalogEntry entry, DeviceInstalledApp app) async {
    final rec = InstalledAppRecord(
      serverId: entry.server.id,
      repoFullName: entry.repo.fullName,
      installMethod: InstallMethod.androidLinked,
      installedTag: app.versionName.isNotEmpty ? app.versionName : 'installed',
      installedReleaseId: 0,
      installedVersionName: app.versionName,
      installedVersionCode: app.versionCode,
      installedAssetName: '(linked)',
      androidPackageId: app.packageName,
      androidCertSha256: app.certSha256,
      installedAt: DateTime.now(),
    );
    await db.upsertInstalledApp(rec);
    _installedByKey[entry.appKey] = rec;
    await refreshInstalledStateOnly();
  }

  Future<void> unlinkAndroidPackage(CatalogEntry entry) async {
    await db.deleteInstalledApp(entry.server.id, entry.repo.fullName);
    _installedByKey.remove(entry.appKey);
    await refreshInstalledStateOnly();
  }
}
