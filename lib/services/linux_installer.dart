import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;

import '../core/asset_matcher.dart';
import '../models/gitstore_manifest.dart';
import '../models/installed_app.dart';
import '../models/platform_info.dart';

typedef CommandRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments,
);

class LinuxInstallResult {
  final InstalledAppRecord record;
  final bool requiresReboot;
  final bool requiresRestart;

  const LinuxInstallResult({
    required this.record,
    this.requiresReboot = false,
    this.requiresRestart = false,
  });
}

class LinuxInstaller {
  final Directory appsDir;
  final Directory binDir;
  final Directory applicationsDir;
  final Directory iconsDir;
  final CommandRunner _run;

  LinuxInstaller({
    Directory? appsDir,
    Directory? binDir,
    Directory? applicationsDir,
    Directory? iconsDir,
    CommandRunner? commandRunner,
  })  : appsDir = appsDir ?? Directory(_defaultDataPath('gitstore/apps')),
        binDir = binDir ?? Directory(_defaultHomePath('.local/bin')),
        applicationsDir =
            applicationsDir ?? Directory(_defaultDataPath('applications')),
        iconsDir = iconsDir ?? Directory(_defaultDataPath('gitstore/icons')),
        _run = commandRunner ?? Process.run;

  static String _defaultHomePath(String rel) {
    final home = Platform.environment['HOME'] ?? '.';
    return p.join(home, rel);
  }

  static String _defaultDataPath(String rel) {
    final xdg = Platform.environment['XDG_DATA_HOME'];
    final base = (xdg != null && xdg.isNotEmpty)
        ? xdg
        : _defaultHomePath('.local/share');
    return p.join(base, rel);
  }

  static String slugify(String repoFullName) {
    return repoFullName
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
  }

  Future<LinuxInstallResult> install({
    required String serverId,
    required String repoFullName,
    required String displayName,
    required String tagName,
    required int releaseId,
    required String assetName,
    required File downloadedFile,
    required AssetFormat format,
    required PlatformInfo platform,
    String? sha256Hex,
    GitstoreManifest? manifest,
    bool isSelfApp = false,
    InstalledAppRecord? previousRecord,
  }) async {
    final slug = slugify(repoFullName);

    switch (format) {
      case AssetFormat.appImage:
        return _installAppImage(
          serverId: serverId,
          repoFullName: repoFullName,
          slug: slug,
          displayName: displayName,
          tagName: tagName,
          releaseId: releaseId,
          assetName: assetName,
          downloadedFile: downloadedFile,
          sha256Hex: sha256Hex,
          manifest: manifest,
          isSelfApp: isSelfApp,
        );
      case AssetFormat.rawBinary:
        return _installRawBinary(
          serverId: serverId,
          repoFullName: repoFullName,
          slug: slug,
          displayName: displayName,
          tagName: tagName,
          releaseId: releaseId,
          assetName: assetName,
          downloadedFile: downloadedFile,
          sha256Hex: sha256Hex,
          manifest: manifest,
        );
      case AssetFormat.archive:
        return _installArchive(
          serverId: serverId,
          repoFullName: repoFullName,
          slug: slug,
          displayName: displayName,
          tagName: tagName,
          releaseId: releaseId,
          assetName: assetName,
          downloadedFile: downloadedFile,
          sha256Hex: sha256Hex,
          manifest: manifest,
        );
      case AssetFormat.flatpak:
        return _installFlatpak(
          serverId: serverId,
          repoFullName: repoFullName,
          tagName: tagName,
          releaseId: releaseId,
          assetName: assetName,
          downloadedFile: downloadedFile,
          sha256Hex: sha256Hex,
        );
      case AssetFormat.deb:
        return _installDeb(
          serverId: serverId,
          repoFullName: repoFullName,
          tagName: tagName,
          releaseId: releaseId,
          assetName: assetName,
          downloadedFile: downloadedFile,
          sha256Hex: sha256Hex,
        );
      case AssetFormat.rpm:
        return _installRpm(
          serverId: serverId,
          repoFullName: repoFullName,
          tagName: tagName,
          releaseId: releaseId,
          assetName: assetName,
          downloadedFile: downloadedFile,
          sha256Hex: sha256Hex,
          isOstree: platform.linuxDistro.isImmutableOstree,
        );
      case AssetFormat.apk:
        throw UnsupportedError('APK installation is only supported on Android');
    }
  }

  Future<LinuxInstallResult> _installAppImage({
    required String serverId,
    required String repoFullName,
    required String slug,
    required String displayName,
    required String tagName,
    required int releaseId,
    required String assetName,
    required File downloadedFile,
    String? sha256Hex,
    GitstoreManifest? manifest,
    bool isSelfApp = false,
  }) async {
    if (await downloadedFile.length() == 0) {
      throw const FileSystemException('Downloaded AppImage is empty');
    }

    // If self-updating while running from an AppImage, atomically replace $APPIMAGE.
    final envAppImage = Platform.environment['APPIMAGE'];
    if (isSelfApp && envAppImage != null && envAppImage.isNotEmpty) {
      final target = File(envAppImage);
      final tmp = File('$envAppImage.new');
      await downloadedFile.copy(tmp.path);
      await _makeExecutable(tmp.path);
      await tmp.rename(target.path);
      return LinuxInstallResult(
        requiresRestart: true,
        record: InstalledAppRecord(
          serverId: serverId,
          repoFullName: repoFullName,
          installMethod: InstallMethod.linuxAppImage,
          installedTag: tagName,
          installedReleaseId: releaseId,
          installedVersionName: tagName,
          installedAssetName: assetName,
          installedAssetSha256: sha256Hex,
          linuxInstallPath: target.parent.path,
          linuxExecPath: target.path,
          installedAt: DateTime.now(),
        ),
      );
    }

    final appDir = Directory(p.join(appsDir.path, slug));
    await appDir.create(recursive: true);
    final destPath = p.join(appDir.path, '$slug.AppImage');
    final tmpPath = '$destPath.new';
    await downloadedFile.copy(tmpPath);
    await _makeExecutable(tmpPath);
    await File(tmpPath).rename(destPath);

    final symlinkPath = await _createSymlink(slug, destPath);
    final desktopPath = await _writeDesktopEntry(
      slug: slug,
      name: manifest?.linux?.desktopName ?? displayName,
      execPath: destPath,
      categories: manifest?.linux?.categories,
    );

    return LinuxInstallResult(
      record: InstalledAppRecord(
        serverId: serverId,
        repoFullName: repoFullName,
        installMethod: InstallMethod.linuxAppImage,
        installedTag: tagName,
        installedReleaseId: releaseId,
        installedVersionName: tagName,
        installedAssetName: assetName,
        installedAssetSha256: sha256Hex,
        linuxInstallPath: appDir.path,
        linuxExecPath: destPath,
        linuxDesktopFile: desktopPath,
        linuxSymlinkPath: symlinkPath,
        installedAt: DateTime.now(),
      ),
    );
  }

  Future<LinuxInstallResult> _installRawBinary({
    required String serverId,
    required String repoFullName,
    required String slug,
    required String displayName,
    required String tagName,
    required int releaseId,
    required String assetName,
    required File downloadedFile,
    String? sha256Hex,
    GitstoreManifest? manifest,
  }) async {
    if (!await _isElfBinary(downloadedFile)) {
      throw const FormatException('Downloaded file is not a valid Linux ELF binary');
    }
    final appDir = Directory(p.join(appsDir.path, slug));
    await appDir.create(recursive: true);
    final destPath = p.join(appDir.path, slug);
    final tmpPath = '$destPath.new';
    await downloadedFile.copy(tmpPath);
    await _makeExecutable(tmpPath);
    await File(tmpPath).rename(destPath);

    final symlinkPath = await _createSymlink(slug, destPath);
    final desktopPath = await _writeDesktopEntry(
      slug: slug,
      name: manifest?.linux?.desktopName ?? displayName,
      execPath: destPath,
      categories: manifest?.linux?.categories,
    );

    return LinuxInstallResult(
      record: InstalledAppRecord(
        serverId: serverId,
        repoFullName: repoFullName,
        installMethod: InstallMethod.linuxRawBinary,
        installedTag: tagName,
        installedReleaseId: releaseId,
        installedVersionName: tagName,
        installedAssetName: assetName,
        installedAssetSha256: sha256Hex,
        linuxInstallPath: appDir.path,
        linuxExecPath: destPath,
        linuxDesktopFile: desktopPath,
        linuxSymlinkPath: symlinkPath,
        installedAt: DateTime.now(),
      ),
    );
  }

  Future<LinuxInstallResult> _installArchive({
    required String serverId,
    required String repoFullName,
    required String slug,
    required String displayName,
    required String tagName,
    required int releaseId,
    required String assetName,
    required File downloadedFile,
    String? sha256Hex,
    GitstoreManifest? manifest,
  }) async {
    final appRoot = Directory(p.join(appsDir.path, slug));
    final stagingDir = Directory(p.join(appRoot.path, 'staging'));
    final currentDir = Directory(p.join(appRoot.path, 'current'));
    if (await stagingDir.exists()) {
      await stagingDir.delete(recursive: true);
    }
    await stagingDir.create(recursive: true);

    final lower = assetName.toLowerCase();
    if (lower.endsWith('.tar.gz') || lower.endsWith('.tgz')) {
      final bytes = await downloadedFile.readAsBytes();
      final tarBytes = GZipDecoder().decodeBytes(bytes);
      final archive = TarDecoder().decodeBytes(tarBytes);
      _extractArchiveTo(archive, stagingDir.path);
    } else if (lower.endsWith('.zip')) {
      final bytes = await downloadedFile.readAsBytes();
      final archive = ZipDecoder().decodeBytes(bytes);
      _extractArchiveTo(archive, stagingDir.path);
    } else if (lower.endsWith('.tar.xz')) {
      final res = await _run('tar', ['-xJf', downloadedFile.path, '-C', stagingDir.path]);
      if (res.exitCode != 0) {
        throw ProcessException('tar', ['-xJf', downloadedFile.path], '${res.stderr}', res.exitCode);
      }
    } else {
      throw UnsupportedError('Unsupported archive format: $assetName');
    }

    // Unwrap single top-level directory if present.
    var payloadDir = stagingDir;
    final topEntries = await stagingDir.list().toList();
    if (topEntries.length == 1 && topEntries.first is Directory) {
      payloadDir = topEntries.first as Directory;
    }

    final repoSimpleName = repoFullName.split('/').last.toLowerCase();
    final execFile = await _findExecutable(
      payloadDir,
      hint: manifest?.linux?.executable,
      repoName: repoSimpleName,
    );
    if (execFile == null) {
      throw const FormatException('Could not locate a Linux executable inside archive');
    }
    await _makeExecutable(execFile.path);

    // Swap staging payload into current/.
    final relExec = p.relative(execFile.path, from: payloadDir.path);
    if (await currentDir.exists()) {
      await currentDir.delete(recursive: true);
    }
    await payloadDir.rename(currentDir.path);
    if (await stagingDir.exists()) {
      await stagingDir.delete(recursive: true);
    }

    final finalExecPath = p.join(currentDir.path, relExec);
    await _makeExecutable(finalExecPath);
    final symlinkPath = await _createSymlink(slug, finalExecPath);
    final desktopPath = await _writeDesktopEntry(
      slug: slug,
      name: manifest?.linux?.desktopName ?? displayName,
      execPath: finalExecPath,
      categories: manifest?.linux?.categories,
    );

    return LinuxInstallResult(
      record: InstalledAppRecord(
        serverId: serverId,
        repoFullName: repoFullName,
        installMethod: InstallMethod.linuxArchive,
        installedTag: tagName,
        installedReleaseId: releaseId,
        installedVersionName: tagName,
        installedAssetName: assetName,
        installedAssetSha256: sha256Hex,
        linuxInstallPath: appRoot.path,
        linuxExecPath: finalExecPath,
        linuxDesktopFile: desktopPath,
        linuxSymlinkPath: symlinkPath,
        installedAt: DateTime.now(),
      ),
    );
  }

  Future<LinuxInstallResult> _installFlatpak({
    required String serverId,
    required String repoFullName,
    required String tagName,
    required int releaseId,
    required String assetName,
    required File downloadedFile,
    String? sha256Hex,
  }) async {
    final before = await _listUserFlatpaks();
    final res = await _run(
      'flatpak',
      ['install', '--user', '-y', '--noninteractive', downloadedFile.path],
    );
    if (res.exitCode != 0) {
      throw ProcessException('flatpak', ['install'], '${res.stderr}', res.exitCode);
    }
    final after = await _listUserFlatpaks();
    final added = after.difference(before);
    final appId = added.isNotEmpty ? added.first : null;

    return LinuxInstallResult(
      record: InstalledAppRecord(
        serverId: serverId,
        repoFullName: repoFullName,
        installMethod: InstallMethod.linuxFlatpak,
        installedTag: tagName,
        installedReleaseId: releaseId,
        installedVersionName: tagName,
        installedAssetName: assetName,
        installedAssetSha256: sha256Hex,
        linuxSystemPackageName: appId,
        installedAt: DateTime.now(),
      ),
    );
  }

  Future<LinuxInstallResult> _installDeb({
    required String serverId,
    required String repoFullName,
    required String tagName,
    required int releaseId,
    required String assetName,
    required File downloadedFile,
    String? sha256Hex,
  }) async {
    String? pkgName;
    final infoRes = await _run('dpkg-deb', ['-f', downloadedFile.path, 'Package']);
    if (infoRes.exitCode == 0) {
      pkgName = (infoRes.stdout as String).trim();
    }
    final installRes = await _run('pkexec', ['apt-get', 'install', '-y', downloadedFile.absolute.path]);
    if (installRes.exitCode != 0) {
      throw ProcessException('pkexec', ['apt-get', 'install'], '${installRes.stderr}', installRes.exitCode);
    }
    return LinuxInstallResult(
      record: InstalledAppRecord(
        serverId: serverId,
        repoFullName: repoFullName,
        installMethod: InstallMethod.linuxDeb,
        installedTag: tagName,
        installedReleaseId: releaseId,
        installedVersionName: tagName,
        installedAssetName: assetName,
        installedAssetSha256: sha256Hex,
        linuxSystemPackageName: pkgName,
        installedAt: DateTime.now(),
      ),
    );
  }

  Future<LinuxInstallResult> _installRpm({
    required String serverId,
    required String repoFullName,
    required String tagName,
    required int releaseId,
    required String assetName,
    required File downloadedFile,
    String? sha256Hex,
    required bool isOstree,
  }) async {
    String? pkgName;
    final infoRes = await _run('rpm', ['-qp', '--qf', '%{NAME}', downloadedFile.path]);
    if (infoRes.exitCode == 0) {
      pkgName = (infoRes.stdout as String).trim();
    }
    final args = isOstree
        ? ['rpm-ostree', 'install', downloadedFile.absolute.path]
        : ['dnf', 'install', '-y', downloadedFile.absolute.path];
    final installRes = await _run('pkexec', args);
    if (installRes.exitCode != 0) {
      throw ProcessException('pkexec', args, '${installRes.stderr}', installRes.exitCode);
    }
    return LinuxInstallResult(
      requiresReboot: isOstree,
      record: InstalledAppRecord(
        serverId: serverId,
        repoFullName: repoFullName,
        installMethod: isOstree ? InstallMethod.linuxRpmOstree : InstallMethod.linuxRpm,
        installedTag: tagName,
        installedReleaseId: releaseId,
        installedVersionName: tagName,
        installedAssetName: assetName,
        installedAssetSha256: sha256Hex,
        linuxSystemPackageName: pkgName,
        installedAt: DateTime.now(),
      ),
    );
  }

  Future<void> uninstall(InstalledAppRecord record) async {
    switch (record.installMethod) {
      case InstallMethod.linuxAppImage:
      case InstallMethod.linuxRawBinary:
      case InstallMethod.linuxArchive:
        if (record.linuxSymlinkPath != null) {
          final link = Link(record.linuxSymlinkPath!);
          if (await link.exists()) await link.delete();
        }
        if (record.linuxDesktopFile != null) {
          final desk = File(record.linuxDesktopFile!);
          if (await desk.exists()) await desk.delete();
        }
        if (record.linuxInstallPath != null) {
          final dir = Directory(record.linuxInstallPath!);
          if (await dir.exists()) await dir.delete(recursive: true);
        }
        break;
      case InstallMethod.linuxFlatpak:
        final pkg = record.linuxSystemPackageName;
        if (pkg != null && pkg.isNotEmpty) {
          await _run('flatpak', ['uninstall', '--user', '-y', pkg]);
        }
        break;
      case InstallMethod.linuxDeb:
        final pkg = record.linuxSystemPackageName;
        if (pkg != null && pkg.isNotEmpty) {
          await _run('pkexec', ['apt-get', 'remove', '-y', pkg]);
        }
        break;
      case InstallMethod.linuxRpm:
        final pkg = record.linuxSystemPackageName;
        if (pkg != null && pkg.isNotEmpty) {
          await _run('pkexec', ['dnf', 'remove', '-y', pkg]);
        }
        break;
      case InstallMethod.linuxRpmOstree:
        final pkg = record.linuxSystemPackageName;
        if (pkg != null && pkg.isNotEmpty) {
          await _run('pkexec', ['rpm-ostree', 'uninstall', pkg]);
        }
        break;
      case InstallMethod.androidApk:
      case InstallMethod.androidLinked:
        break;
    }
  }

  Future<bool> isStillInstalled(InstalledAppRecord record) async {
    switch (record.installMethod) {
      case InstallMethod.linuxAppImage:
      case InstallMethod.linuxRawBinary:
      case InstallMethod.linuxArchive:
        final execPath = record.linuxExecPath;
        if (execPath == null || execPath.isEmpty) return false;
        return File(execPath).exists();
      case InstallMethod.linuxFlatpak:
        final pkg = record.linuxSystemPackageName;
        if (pkg == null || pkg.isEmpty) return true;
        final apps = await _listUserFlatpaks();
        return apps.contains(pkg);
      case InstallMethod.linuxDeb:
        final pkg = record.linuxSystemPackageName;
        if (pkg == null || pkg.isEmpty) return true;
        final res = await _run('dpkg-query', ['-W', '-f=${r"${Status}"}', pkg]);
        return res.exitCode == 0 && (res.stdout as String).contains('install ok installed');
      case InstallMethod.linuxRpm:
      case InstallMethod.linuxRpmOstree:
        final pkg = record.linuxSystemPackageName;
        if (pkg == null || pkg.isEmpty) return true;
        final res = await _run('rpm', ['-q', pkg]);
        return res.exitCode == 0;
      case InstallMethod.androidApk:
      case InstallMethod.androidLinked:
        return false;
    }
  }

  Future<bool> launch(InstalledAppRecord record) async {
    if (record.installMethod == InstallMethod.linuxFlatpak &&
        record.linuxSystemPackageName != null) {
      await Process.start(
        'flatpak',
        ['run', record.linuxSystemPackageName!],
        mode: ProcessStartMode.detached,
      );
      return true;
    }
    if (record.linuxExecPath != null && await File(record.linuxExecPath!).exists()) {
      await Process.start(
        record.linuxExecPath!,
        const [],
        workingDirectory: File(record.linuxExecPath!).parent.path,
        mode: ProcessStartMode.detached,
      );
      return true;
    }
    if (record.linuxSystemPackageName != null) {
      final whichRes = await _run('which', [record.linuxSystemPackageName!]);
      if (whichRes.exitCode == 0) {
        final bin = (whichRes.stdout as String).trim();
        if (bin.isNotEmpty) {
          await Process.start(bin, const [], mode: ProcessStartMode.detached);
          return true;
        }
      }
    }
    return false;
  }

  void _extractArchiveTo(Archive archive, String destDir) {
    final normalizedDest = p.normalize(p.absolute(destDir));
    for (final file in archive) {
      final targetPath = p.normalize(p.join(normalizedDest, file.name));
      if (!p.isWithin(normalizedDest, targetPath) && targetPath != normalizedDest) {
        continue; // Zip-slip guard.
      }
      if (file.isFile) {
        final outFile = File(targetPath);
        outFile.parent.createSync(recursive: true);
        outFile.writeAsBytesSync(file.content as List<int>);
      } else {
        Directory(targetPath).createSync(recursive: true);
      }
    }
  }

  Future<File?> _findExecutable(
    Directory dir, {
    String? hint,
    required String repoName,
  }) async {
    if (hint != null && hint.trim().isNotEmpty) {
      final hinted = File(p.join(dir.path, hint.trim()));
      if (await hinted.exists()) return hinted;
    }

    File? exactMatch;
    File? largestElf;
    var largestSize = -1;

    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final base = p.basename(entity.path).toLowerCase();
      if (base.endsWith('.so') ||
          base.contains('.so.') ||
          base.endsWith('.txt') ||
          base.endsWith('.md') ||
          base.endsWith('.json') ||
          base.endsWith('.png') ||
          base.endsWith('.svg')) {
        continue;
      }
      if (!await _isElfBinary(entity)) continue;
      final size = await entity.length();
      if (base == repoName || base == '$repoName.bin' || base == '$repoName.x86_64') {
        exactMatch = entity;
      }
      if (size > largestSize) {
        largestSize = size;
        largestElf = entity;
      }
    }
    return exactMatch ?? largestElf;
  }

  Future<bool> _isElfBinary(File file) async {
    if (!await file.exists()) return false;
    final raf = await file.open();
    try {
      final header = await raf.read(4);
      return header.length == 4 &&
          header[0] == 0x7f &&
          header[1] == 0x45 &&
          header[2] == 0x4c &&
          header[3] == 0x46;
    } finally {
      await raf.close();
    }
  }

  Future<void> _makeExecutable(String path) async {
    final res = await _run('chmod', ['+x', path]);
    if (res.exitCode != 0) {
      throw ProcessException('chmod', ['+x', path], '${res.stderr}', res.exitCode);
    }
  }

  Future<String> _createSymlink(String slug, String targetExecPath) async {
    await binDir.create(recursive: true);
    final link = Link(p.join(binDir.path, slug));
    if (await link.exists()) {
      await link.delete();
    }
    await link.create(targetExecPath);
    return link.path;
  }

  Future<String> _writeDesktopEntry({
    required String slug,
    required String name,
    required String execPath,
    List<String>? categories,
  }) async {
    await applicationsDir.create(recursive: true);
    final cats = (categories != null && categories.isNotEmpty)
        ? '${categories.join(';')};'
        : 'Utility;';
    final desktopFile = File(p.join(applicationsDir.path, 'gitstore-$slug.desktop'));
    final content = '''[Desktop Entry]
Type=Application
Name=$name
Exec="$execPath"
Terminal=false
Categories=$cats
Comment=Installed via Gitstore
''';
    await desktopFile.writeAsString(content);
    return desktopFile.path;
  }

  Future<Set<String>> _listUserFlatpaks() async {
    final res = await _run(
      'flatpak',
      ['list', '--user', '--app', '--columns=application'],
    );
    if (res.exitCode != 0) return const {};
    return (res.stdout as String)
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet();
  }
}
