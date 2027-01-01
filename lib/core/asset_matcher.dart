import '../models/gitea_repo.dart';
import '../models/gitstore_manifest.dart';
import '../models/platform_info.dart';

enum AssetFormat {
  apk,
  appImage,
  flatpak,
  deb,
  rpm,
  rawBinary,
  archive,
}

extension AssetFormatLabel on AssetFormat {
  String get shortLabel => switch (this) {
        AssetFormat.apk => 'APK',
        AssetFormat.appImage => 'AppImage',
        AssetFormat.flatpak => 'Flatpak',
        AssetFormat.deb => 'DEB',
        AssetFormat.rpm => 'RPM',
        AssetFormat.rawBinary => 'Binary',
        AssetFormat.archive => 'Archive',
      };
}

class MatchedAsset {
  final GiteaAsset asset;
  final AssetFormat format;
  final int score;
  final String reason;
  final bool requiresReboot;

  const MatchedAsset({
    required this.asset,
    required this.format,
    required this.score,
    required this.reason,
    this.requiresReboot = false,
  });
}

final _rejectExtensions = [
  '.sha256',
  '.sha256sum',
  '.sha512',
  '.md5',
  '.sig',
  '.asc',
  '.txt',
  '.aab',
  '.dmg',
  '.pkg',
  '.exe',
  '.msi',
  '.ipa',
  '.json',
  '.yaml',
  '.yml',
];

final _otherOsTokens = RegExp(
  r'(?:^|[-_.])(macos|darwin|osx|windows|win32|win64|win-x64|ios)(?:$|[-_.])',
  caseSensitive: false,
);

final _linuxToken = RegExp(
  r'(?:^|[-_.])(linux|ubuntu|debian|fedora|appimage)(?:$|[-_.])',
  caseSensitive: false,
);

final _arm64Token = RegExp(
  r'(?:^|[-_.])(arm64-v8a|arm64|aarch64)(?:$|[-_.])',
  caseSensitive: false,
);

final _arm32Token = RegExp(
  r'(?:^|[-_.])(armeabi-v7a|armv7|armv7l|arm32|armhf)(?:$|[-_.])',
  caseSensitive: false,
);

final _x8664Token = RegExp(
  r'(?:^|[-_.])(x86_64|amd64|x64)(?:$|[-_.])',
  caseSensitive: false,
);

final _x86Token = RegExp(
  r'(?:^|[-_.])(i386|i686|x86)(?:$|[-_.])',
  caseSensitive: false,
);

final _androidToken = RegExp(
  r'(?:^|[-_.])android(?:$|[-_.])',
  caseSensitive: false,
);

List<MatchedAsset> matchAssets(
  List<GiteaAsset> assets,
  PlatformInfo platform, {
  GitstoreManifest? manifest,
}) {
  final results = <MatchedAsset>[];
  for (final asset in assets) {
    final matched = platform.isAndroid
        ? _matchAndroid(asset, platform, manifest?.android)
        : _matchLinux(asset, platform, manifest?.linux);
    if (matched != null) {
      results.add(matched);
    }
  }
  results.sort((a, b) {
    final cmp = b.score.compareTo(a.score);
    if (cmp != 0) return cmp;
    return a.asset.name.compareTo(b.asset.name);
  });
  return results;
}

bool _isRejectedBase(String lower) {
  if (lower.contains('sha256sums') ||
      lower.contains('sha512sums') ||
      lower.contains('checksums')) {
    return true;
  }
  for (final ext in _rejectExtensions) {
    if (lower.endsWith(ext)) return true;
  }
  if (_otherOsTokens.hasMatch(lower)) return true;
  return false;
}

MatchedAsset? _matchAndroid(
  GiteaAsset asset,
  PlatformInfo platform,
  AndroidManifestConfig? androidCfg,
) {
  final lower = asset.name.toLowerCase();
  if (_isRejectedBase(lower)) return null;
  if (!lower.endsWith('.apk')) return null;

  final hasPattern = androidCfg?.assetPattern != null;
  final patternBonus =
      hasPattern && _safeRegexMatch(androidCfg!.assetPattern!, asset.name)
          ? 20
          : 0;

  final detectedAbi = _detectArch(lower);
  if (detectedAbi == CpuArch.unknown) {
    return MatchedAsset(
      asset: asset,
      format: AssetFormat.apk,
      score: 70 + patternBonus,
      reason: 'Universal APK',
    );
  }

  final abis = platform.androidAbis.isNotEmpty
      ? platform.androidAbis.map(PlatformInfo.parseArch).toList()
      : [platform.arch];

  final idx = abis.indexOf(detectedAbi);
  if (idx == -1) return null; // Incompatible ABI.

  final score = idx == 0 ? 100 : (90 - idx * 5);
  return MatchedAsset(
    asset: asset,
    format: AssetFormat.apk,
    score: score + patternBonus,
    reason: idx == 0
        ? 'Matches device ABI (${detectedAbi.name})'
        : 'Compatible ABI (${detectedAbi.name})',
  );
}

MatchedAsset? _matchLinux(
  GiteaAsset asset,
  PlatformInfo platform,
  LinuxManifestConfig? linuxCfg,
) {
  final lower = asset.name.toLowerCase();
  if (_isRejectedBase(lower)) return null;
  if (lower.endsWith('.apk') || _androidToken.hasMatch(lower)) return null;

  final detectedArch = _detectArch(lower);
  if (detectedArch != CpuArch.unknown &&
      platform.arch != CpuArch.unknown &&
      detectedArch != platform.arch) {
    return null; // Wrong CPU architecture.
  }

  final explicitPatternMatch = linuxCfg?.assetPattern != null &&
      _safeRegexMatch(linuxCfg!.assetPattern!, asset.name);
  final patternBonus = explicitPatternMatch ? 25 : 0;

  final distro = platform.linuxDistro;
  final immutable = distro.isImmutableOstree;

  if (lower.endsWith('.appimage')) {
    return MatchedAsset(
      asset: asset,
      format: AssetFormat.appImage,
      score: 100 + patternBonus,
      reason: 'Portable AppImage',
    );
  }

  if (lower.endsWith('.flatpak')) {
    if (!distro.hasFlatpak && !explicitPatternMatch) return null;
    return MatchedAsset(
      asset: asset,
      format: AssetFormat.flatpak,
      score: (immutable ? 95 : 90) + patternBonus,
      reason: 'Flatpak bundle (user install)',
    );
  }

  if (lower.endsWith('.deb')) {
    if (!distro.hasApt && !explicitPatternMatch) return null;
    return MatchedAsset(
      asset: asset,
      format: AssetFormat.deb,
      score: 80 + patternBonus,
      reason: 'Debian package (.deb)',
    );
  }

  if (lower.endsWith('.rpm')) {
    if (!(distro.hasDnf || distro.hasRpmOstree) && !explicitPatternMatch) {
      return null;
    }
    return MatchedAsset(
      asset: asset,
      format: AssetFormat.rpm,
      score: (immutable ? 30 : 80) + patternBonus,
      reason: immutable ? 'RPM via rpm-ostree (requires reboot)' : 'RPM package',
      requiresReboot: immutable,
    );
  }

  final isArchive = lower.endsWith('.tar.gz') ||
      lower.endsWith('.tgz') ||
      lower.endsWith('.tar.xz') ||
      lower.endsWith('.zip');
  if (isArchive) {
    final hasLinuxOrMatchingArch = _linuxToken.hasMatch(lower) ||
        (detectedArch != CpuArch.unknown && detectedArch == platform.arch);
    if (!hasLinuxOrMatchingArch && !explicitPatternMatch) {
      // Avoid matching helper/docs/skill zips like comfyui-canvasui-helper-*.zip.
      return null;
    }
    return MatchedAsset(
      asset: asset,
      format: AssetFormat.archive,
      score: (immutable ? 65 : 60) + patternBonus,
      reason: 'Linux archive',
    );
  }

  // Raw Linux binary (e.g., OrbPals.x86_64 or OrbPals.arm64).
  final isRawBinary = detectedArch == platform.arch &&
      (lower.endsWith('.x86_64') ||
          lower.endsWith('.amd64') ||
          lower.endsWith('.arm64') ||
          lower.endsWith('.aarch64') ||
          lower.endsWith('.bin') ||
          _linuxToken.hasMatch(lower));
  if (isRawBinary || explicitPatternMatch) {
    return MatchedAsset(
      asset: asset,
      format: AssetFormat.rawBinary,
      score: (immutable ? 75 : 70) + patternBonus,
      reason: 'Standalone Linux binary (${platform.arch.name})',
    );
  }

  return null;
}

CpuArch _detectArch(String lower) {
  // Check x86_64 before x86 so x86_64 doesn't partially match.
  if (_x8664Token.hasMatch(lower)) return CpuArch.x86_64;
  if (_arm64Token.hasMatch(lower)) return CpuArch.arm64;
  if (_arm32Token.hasMatch(lower)) return CpuArch.arm32;
  if (_x86Token.hasMatch(lower)) return CpuArch.x86;
  return CpuArch.unknown;
}

bool _safeRegexMatch(String pattern, String value) {
  try {
    return RegExp(pattern, caseSensitive: false).hasMatch(value);
  } catch (_) {
    return false;
  }
}
